param([Parameter(Mandatory=$true)][string]$SourceText)
$ErrorActionPreference = 'Stop'
function Assert-True($Value, $Message) { if (-not $Value) { throw $Message } }
$tail = 'exit (Invoke-DDNSTOGuiInstall)'
Assert-True ($SourceText.TrimEnd().EndsWith($tail)) 'Unexpected GUI entry structure'
. ([scriptblock]::Create($SourceText.Substring(0,$SourceText.LastIndexOf($tail))))
$oldArch=$env:PROCESSOR_ARCHITECTURE; $oldWow=$env:PROCESSOR_ARCHITEW6432
try {
    $env:PROCESSOR_ARCHITECTURE='x86';$env:PROCESSOR_ARCHITEW6432='ARM64'
    Assert-True ((Get-DDNSTOGuiArchitecture) -eq 'arm64') 'WOW ARM64 not detected'
    $env:PROCESSOR_ARCHITECTURE='AMD64';$env:PROCESSOR_ARCHITEW6432=''
    Assert-True ((Get-DDNSTOGuiArchitecture) -eq 'amd64') 'AMD64 not detected'
} finally { $env:PROCESSOR_ARCHITECTURE=$oldArch; $env:PROCESSOR_ARCHITEW6432=$oldWow }
$root = New-DDNSTOGuiDirectory
Assert-True ((Get-Acl -LiteralPath $root).AreAccessRulesProtected) 'Test directory DACL not protected'
$script:fixtureRoot=$root
function Get-DDNSTOGuiArchitecture { return $script:testArch }
function New-DDNSTOGuiDirectory { $p=Join-Path $script:fixtureRoot ([Guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $p | Out-Null; return $p }
function Receive-DDNSTOGuiFile($Url,$Destination,$Limit) {
    $script:requests += $Url
    if ($script:failure -eq 'download') { throw 'fixture download failure' }
    $name="ddnsto-0.2.2-windows-$script:testArch-setup.exe"
    if ($Url.EndsWith('latest.json')) {
        $relative="0.2.2/$name";if($script:failure -eq 'path'){$relative='../bad.exe'}
        $data=@{schema=1;platforms=@{windows=@{version='0.2.2';downloads=@{$script:testArch=@{exe=$relative}}}}}
        [IO.File]::WriteAllText($Destination,($data|ConvertTo-Json -Depth 8))
    } elseif ($Url.EndsWith('SHA256SUMS')) {
        $hash=$script:payloadHash;if($script:failure -eq 'hash'){$hash='0'*64}
        $line=$hash+'  '+$name+"`n";if($script:failure -eq 'duplicate'){$line+=$line}
        [IO.File]::WriteAllText($Destination,$line)
    } else { [IO.File]::WriteAllBytes($Destination,$script:payload) }
}
function Get-AuthenticodeSignature($LiteralPath) {
    $status='Valid';$thumb='CEAAFD77B7F5AC9A1091A860975A1F07140ABBD4';$stamp=@{Subject='fixture timestamp'}
    if($script:failure -eq 'signature'){$status='NotSigned'}
    if($script:failure -eq 'publisher'){$thumb='WRONG'}
    if($script:failure -eq 'timestamp'){$stamp=$null}
    return [pscustomobject]@{Status=$status;SignerCertificate=@{Thumbprint=$thumb};TimeStamperCertificate=$stamp}
}
function Test-DDNSTOGuiSession { return $script:failure -ne 'headless' }
function Start-Process($FilePath,[switch]$PassThru,$ErrorAction) {
    if($script:failure -eq 'launch'){throw 'fixture launch failure'}
    Assert-True ((Get-FileHash -LiteralPath $FilePath).Hash.ToLowerInvariant() -eq $script:payloadHash) 'Wrong launch payload'
    $script:opened=$true
}
$script:payload=[Text.Encoding]::UTF8.GetBytes('fixture, never executable')
$sha=[Security.Cryptography.SHA256]::Create();$script:payloadHash=([BitConverter]::ToString($sha.ComputeHash($script:payload))).Replace('-','').ToLowerInvariant();$sha.Dispose()
$passed=0
try {
    foreach($architecture in @('amd64','arm64')) {
        foreach($failureMode in @('','download','hash','duplicate','path','signature','publisher','timestamp','launch','headless')) {
            $script:testArch=$architecture;$script:failure=$failureMode;$script:opened=$false;$script:requests=@()
            $result=Invoke-DDNSTOGuiInstall
            $expected=if($failureMode -in @('','headless')){0}else{11}
            Assert-True ($result -eq $expected) "Unexpected result for $architecture/$failureMode : $result"
            Assert-True ($script:opened -eq ($failureMode -eq '')) "Unexpected launch for $failureMode"
            $passed++
        }
    }
    $Environment='test';$script:requests=@();$result=Invoke-DDNSTOGuiInstall
    Assert-True ($result -ne 0 -and $script:requests.Count -eq 0) 'Test environment silently changed'
    $Environment='production';$Version='4.2.10';$result=Invoke-DDNSTOGuiInstall
    Assert-True ($result -ne 0 -and $script:requests.Count -eq 0) 'CLI version silently changed'
    $Version='';$Plan=$true;$result=Invoke-DDNSTOGuiInstall
    Assert-True ($result -eq 0 -and $script:requests.Count -eq 0) 'Plan downloaded files'
    Write-Host "PASS: $($passed+3) native Windows GUI handoff scenarios; no installer executed"
} finally { Remove-Item -LiteralPath $root -Recurse -Force }
