# Shared action fixture: keep canonical environment launcher and legacy tasks
# distinct. Never pretend powershell.exe is the DDNSTO client process.
# Transaction fixtures isolate host checks; doctor behavior is tested separately
# in tests/ddnsto_doctor_windows_test.ps1, including aggregated failures.
function Invoke-DDNSTODoctor { return $true }
function New-DDNSTOFixtureAction($Binary, $Config, $Directory) {
    $environment = if (Test-Path -LiteralPath $Config) { Get-DDNSTORecordedEnvironment $Config } else { '' }
    if ($environment) { return Get-DDNSTOEnvironmentAction $Binary $Config $Directory $environment }
    return [pscustomobject]@{Execute=$Binary; Arguments=('--config "'+$Config+'"'); WorkingDirectory=$Directory}
}
