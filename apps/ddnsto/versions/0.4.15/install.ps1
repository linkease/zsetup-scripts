param([string]$Token = '', [string]$TokenFile = '', [string]$Environment = 'production',
      [string]$Version = '', [string]$Action = 'ensure', [switch]$Plan)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function Get-DDNSTOGuiArchitecture {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'Windows is required' }
    $architecture = $env:PROCESSOR_ARCHITEW6432
    if (-not $architecture) { $architecture = $env:PROCESSOR_ARCHITECTURE }
    switch ($architecture.ToUpperInvariant()) {
        'AMD64' { return 'amd64' }
        'ARM64' { return 'arm64' }
        default { throw 'MyGO GUI仅支持Windows x64/ARM64。' }
    }
}

function Receive-DDNSTOGuiFile([string]$Url, [string]$Destination, [long]$Limit) {
    # Normal TLS validation; manual HTTPS-only redirects and bounded streaming.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $uri = [Uri]$Url
    $watch = [Diagnostics.Stopwatch]::StartNew()
    for ($redirect = 0; $redirect -le 3; $redirect++) {
        if ($uri.Scheme -ne 'https' -or $uri.UserInfo) { throw 'Only credential-free HTTPS downloads are allowed' }
        $request = [Net.HttpWebRequest]::Create($uri)
        $request.AllowAutoRedirect = $false
        $request.Timeout = 15000
        $request.ReadWriteTimeout = 15000
        $response = $request.GetResponse()
        try {
            $code = [int]$response.StatusCode
            if ($code -in @(301,302,303,307,308)) {
                if ($redirect -eq 3 -or -not $response.Headers['Location']) { throw 'Too many or invalid redirects' }
                $uri = [Uri]::new($uri, $response.Headers['Location'])
                continue
            }
            if ($code -ne 200 -or $response.ContentLength -gt $Limit) { throw 'Invalid or oversized download response' }
            $inputStream = $response.GetResponseStream()
            $outputStream = [IO.File]::Open($Destination, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
            try {
                $buffer = New-Object byte[] 65536
                [long]$total = 0
                while (($count = $inputStream.Read($buffer,0,$buffer.Length)) -gt 0) {
                    $total += $count
                    if ($total -gt $Limit -or $watch.Elapsed.TotalSeconds -gt 600) { throw 'Download size or time limit exceeded' }
                    $outputStream.Write($buffer,0,$count)
                }
                if ($total -eq 0) { throw 'Empty download' }
            } finally { $outputStream.Dispose(); $inputStream.Dispose() }
            return
        } finally { $response.Dispose() }
    }
    throw 'Download did not complete'
}

function New-DDNSTOGuiDirectory {
    # Current user's private temp root; independent directory for each attempt.
    $path = Join-Path ([IO.Path]::GetTempPath()) ('ddnsto-gui-' + [Guid]::NewGuid().ToString('N'))
    $security = New-Object Security.AccessControl.DirectorySecurity
    $security.SetAccessRuleProtection($true,$false)
    $current = [Security.Principal.WindowsIdentity]::GetCurrent().User
    foreach ($sid in @($current, [Security.Principal.SecurityIdentifier]::new('S-1-5-18'), [Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))) {
        $rule = [Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
        $security.AddAccessRule($rule)
    }
    # .NET Framework creates the directory with its protected DACL, not afterwards.
    [IO.Directory]::CreateDirectory($path,$security) | Out-Null
    return $path
}

function Test-DDNSTOGuiSession {
    return [Environment]::UserInteractive -and [Diagnostics.Process]::GetCurrentProcess().SessionId -ne 0
}

function Invoke-DDNSTOGuiInstall {
    $directory = $null
    $keep = $false
    try {
        if ($Environment -ne 'production' -or $Version -or $Action -ne 'ensure') {
            throw 'GUI稳定版不接受CLI版本、测试环境或服务管理动作；请使用已确认支持相应环境的GUI通道。'
        }
        $architecture = Get-DDNSTOGuiArchitecture
        Write-Host "[1/4] MyGO GUI：Windows/$architecture，读取当前稳定版。"
        Write-Host 'GUI使用自己的登录/扫码流程，不传递CLI Token，不停止或迁移已有CLI服务。'
        if ($Plan) { Write-Host '计划：HTTPS下载 → SHA256/Authenticode/时间戳校验 → 打开安装向导 → 启动DDNSTO并登录。'; return 0 }
        $directory = New-DDNSTOGuiDirectory
        $base = 'https://fw.koolcenter.com/binary/ddnsto/gui'
        $metadataPath = Join-Path $directory 'latest.json'
        Receive-DDNSTOGuiFile "$base/latest.json" $metadataPath 65536
        $metadata = Get-Content -Raw -LiteralPath $metadataPath | ConvertFrom-Json
        $version = [string]$metadata.platforms.windows.version
        if ($metadata.schema -ne 1 -or $version -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$') { throw 'Invalid stable GUI metadata' }
        $name = "ddnsto-$version-windows-$architecture-setup.exe"
        if ([string]$metadata.platforms.windows.downloads.$architecture.exe -cne "$version/$name") { throw 'GUI download path does not match platform/version' }
        $checksums = Join-Path $directory 'SHA256SUMS'
        $installer = Join-Path $directory $name
        Write-Host "[2/4] 正在下载MyGO GUI $version；请稍候。"
        Receive-DDNSTOGuiFile "$base/$version/SHA256SUMS" $checksums 65536
        Receive-DDNSTOGuiFile "$base/$version/$name" $installer 536870912
        $hashes = @(foreach ($line in (Get-Content -LiteralPath $checksums)) {
            if ($line -cmatch ('^([0-9a-f]{64})  ' + [Regex]::Escape($name) + '$')) { $Matches[1] }
        })
        if ($hashes.Count -ne 1 -or (Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash.ToLowerInvariant() -cne $hashes[0]) { throw 'SHA256校验失败，未打开安装包。' }
        Write-Host '[3/4] 正在验证Authenticode发布者签名及时间戳。'
        $signature = Get-AuthenticodeSignature -LiteralPath $installer
        # Reviewed stable publisher certificate. Certificate rotation needs a reviewed update.
        if ($signature.Status -ne 'Valid' -or $null -eq $signature.SignerCertificate -or $null -eq $signature.TimeStamperCertificate -or
            $signature.SignerCertificate.Thumbprint -ne 'CEAAFD77B7F5AC9A1091A860975A1F07140ABBD4') {
            throw '签名、时间戳或发布者校验失败，未打开安装包。'
        }
        $keep = $true
        if (Test-DDNSTOGuiSession) {
            Start-Process -FilePath $installer -PassThru -ErrorAction Stop | Out-Null
            Write-Host '[4/4] GUI_INSTALLER_OPENED：已打开安装向导。请按向导完成安装，随后启动DDNSTO。'
        } else {
            Write-Host '[4/4] GUI_DOWNLOADED：当前没有可用的交互桌面；请在目标电脑登录后双击以下已校验安装包，继续安装。'
        }
        Write-Host "安装包：$installer"
        Write-Host '下一步：启动DDNSTO，按界面完成登录/扫码连接；确认GUI显示连接状态后再验收。'
        Write-Host '此时仅完成下载校验/安装程序交接，不代表已安装或登录成功。安装完成后可删除本次临时安装包目录。'
        return 0
    } catch {
        [Console]::Error.WriteLine('MyGO GUI安装交接未完成：' + $_.Exception.Message)
        if ($keep) { [Console]::Error.WriteLine('已校验安装包保留在：' + $directory + '；请手动打开或重试。') }
        [Console]::Error.WriteLine('已有CLI服务和配置保持不变。可从https://web.ddnsto.com/继续手动下载。')
        return 11
    } finally {
        if ($directory -and -not $keep) { Remove-Item -LiteralPath $directory -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
exit (Invoke-DDNSTOGuiInstall)
