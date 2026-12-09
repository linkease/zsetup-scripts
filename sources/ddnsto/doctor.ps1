# PowerShell 5.1 counterpart of doctor.sh. No task or configuration mutations.
function Test-DDNSTODoctorAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } finally { $identity.Dispose() }
}

function Invoke-DDNSTODoctor([string]$Directory) {
    $results = New-Object 'System.Collections.Generic.List[string]'
    $blocked = 0
    try { $arch = Get-DDNSTOHostArchitecture; if ($arch -ne 'AMD64') { throw 'architecture' }
        $results.Add('rule=CORE_ARCH state=pass')
    } catch { $blocked++; $results.Add('rule=CORE_ARCH state=blocked'); Write-Host '需要 Windows x64。' }
    foreach ($tool in @('Get-ScheduledTask', 'Get-Acl', 'Get-CimInstance')) {
        if (Get-Command $tool -ErrorAction SilentlyContinue) { $results.Add('rule=CORE_TOOLS state=pass') }
        else { $blocked++; $results.Add('rule=CORE_TOOLS state=blocked'); Write-Host "缺少系统组件：$tool；不会自动安装。" }
    }
    try { Assert-DDNSTOSafePaths $Directory; $results.Add('rule=WIN_PATH state=pass') }
    catch {
        $blocked++; $results.Add('rule=WIN_PATH state=blocked')
        Write-Host '安装目录类型或重解析路径异常，未修改。使用 Get-Item -LiteralPath 检查实际安装目录，不递归重置权限。'
        if ($Directory -notmatch '[\x00-\x1f\x7f]') {
            Write-Host ("只读检查：Get-Item -Force -LiteralPath '" + $Directory.Replace("'", "''") + "'")
        }
    }
    try {
        if (-not (Test-DDNSTODoctorAdministrator)) { throw 'admin' }
        $results.Add('rule=WIN_ADMIN state=pass')
    } catch {
        $blocked++; $results.Add('rule=WIN_ADMIN state=blocked')
        Write-Host '请打开管理员 PowerShell 后重新执行；doctor 不提权。'
        Write-Host '手动打开管理员终端：Start-Process powershell -Verb RunAs'
    }
    $results.Add('rule=WIN_ACCOUNT_TASK state=pending')
    Write-Host '账号、任务归属、版本和空间由安装事务复查；本次不启动/停止客户端，不检查云端在线。'
    foreach ($record in $results) {
        Write-Host $record
        # Existing diagnostic stream is private and owned by the entry wrapper.
        if ($script:DDNSTODiagnostic -and $script:DDNSTODiagnostic.Stream) {
            try {
                $parts = $record.Split(' ')
                $json = [ordered]@{schema=1; installer=$script:DDNSTOInstallerVersion; platform='windows'; rule=$parts[0].Substring(5); state=$parts[1].Substring(6)} | ConvertTo-Json -Compress
                $data = [Text.Encoding]::UTF8.GetBytes($json + "`n")
                $script:DDNSTODiagnostic.Stream.Write($data, 0, $data.Length)
                $script:DDNSTODiagnostic.Stream.Flush()
            } catch { $script:DDNSTODiagnostic.Healthy = $false }
        }
    }
    Write-Host "自检结束：阻塞项=$blocked；处理后重新执行原命令。"
    return ($blocked -eq 0)
}
