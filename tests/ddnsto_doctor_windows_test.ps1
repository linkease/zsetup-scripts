$ErrorActionPreference = 'Stop'
foreach($file in @('../sources/ddnsto/install.ps1','../apps/ddnsto/versions/0.4.0/install.ps1')) {
    $tokens=$null; $errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot $file),[ref]$tokens,[ref]$errors)
    if($errors.Count){throw ($errors | Out-String)}
}
. (Join-Path $PSScriptRoot '../sources/ddnsto/doctor.ps1')
$script:DDNSTOInstallerVersion = 'fixture'
$stream = New-Object IO.MemoryStream
$script:DDNSTODiagnostic = [pscustomobject]@{Stream=$stream; Healthy=$true}
$script:Blocked=$false
function Get-DDNSTOHostArchitecture { if($script:Blocked){return 'ARM64'}; return 'AMD64' }
function Get-Command { param($Name,$ErrorAction); return [pscustomobject]@{Name=$Name} }
function Assert-DDNSTOSafePaths { param($Path); if($script:Blocked){throw 'unsafe'} }
function Test-DDNSTODoctorAdministrator { return (-not $script:Blocked) }
function Register-ScheduledTask { throw 'MUTATION' }
function Start-ScheduledTask { throw 'MUTATION' }
function Stop-ScheduledTask { throw 'MUTATION' }
for($i=0;$i -lt 2;$i++) {
    if(-not (Invoke-DDNSTODoctor 'C:\ProgramData\DDNSTO')){throw 'healthy doctor failed'}
}
$script:Blocked=$true
if(Invoke-DDNSTODoctor 'C:\ProgramData\DDNSTO'){throw 'blocked doctor succeeded'}
$records=[Text.Encoding]::UTF8.GetString($stream.ToArray()).Trim().Split("`n") | ForEach-Object { $_ | ConvertFrom-Json }
if(@($records | Where-Object {$_.state -eq 'blocked'}).Count -ne 3){throw 'did not aggregate failures'}
if(@($records | Where-Object {$_.rule -eq 'WIN_ACCOUNT_TASK' -and $_.state -eq 'pending'}).Count -ne 3){throw 'unverified account passed'}
Write-Output 'Windows doctor: repeated read-only checks, aggregate blockers and JSONL passed'
