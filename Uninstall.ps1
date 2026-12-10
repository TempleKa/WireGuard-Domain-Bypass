#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$Purge, [ValidateRange(1,2147483647)][int]$WaitForGuiProcessId)
$ErrorActionPreference = 'Stop'
$taskName = 'WireGuard-Domain-Bypass'
$installDir = Join-Path $env:ProgramFiles $taskName
$stateDir = Join-Path $env:ProgramData $taskName
# GUI-launched removal must wait until the executable and tray process release their handles.
if ($PSBoundParameters.ContainsKey('WaitForGuiProcessId')) {
    $gui = Get-Process -Id $WaitForGuiProcessId -ErrorAction SilentlyContinue
    if ($gui) {
        try {
            if ($gui.ProcessName -ne 'WireGuardDomainBypass') { throw 'Unexpected GUI process. Close the application and retry.' }
            if (-not $gui.WaitForExit(30000)) { throw 'The GUI did not exit. Close it and retry uninstalling.' }
        } finally { $gui.Dispose() }
    }
}
if (Get-Process -Name 'WireGuardDomainBypass' -ErrorAction SilentlyContinue) { throw 'Close the GUI before uninstalling.' }
# Only operate on the two known application directories; never follow links.
foreach ($dir in @($installDir,$stateDir)) {
    if (Test-Path -LiteralPath $dir) {
        $item = Get-Item -LiteralPath $dir -Force
        if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected application path: $dir" }
        foreach ($child in @(Get-ChildItem -LiteralPath $dir -Force)) {
            if ($child.PSIsContainer -or ($child.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected directory entry: $($child.FullName)" }
        }
    }
}
$installed = Test-Path -LiteralPath $installDir
$runner = Join-Path $installDir 'Run-Scheduled.ps1'
$settingsPath = Join-Path $stateDir 'settings.json'
if ($installed -and (-not (Test-Path -LiteralPath $runner) -or -not (Test-Path -LiteralPath $settingsPath))) {
    throw 'Installed backend or migrated settings missing. Install v0.3.9 before uninstalling.'
}
# Refuse to remove unexpected files from Program Files (e.g. user backups).
if ($installed) {
    $known = @('WireGuardDomainBypass.exe','WireGuard-Domain-Bypass.ps1','Run-Scheduled.ps1','Configure-Task.ps1','Uninstall.ps1','Install.ps1','Build.ps1','README.txt','app.ico','domains.txt','settings.json','Main.cs','app.manifest')
    foreach ($item in @(Get-ChildItem -LiteralPath $installDir -Force)) {
        if ($item.Name -notin $known) { throw "Move unexpected file out of the installation folder first: $($item.FullName)" }
    }
}
# Purge only known application data, not arbitrary files stored alongside it.
if ($Purge -and (Test-Path -LiteralPath $stateDir)) {
    $knownData = @('domains.txt','settings.json','state.json','status.json','activity.log','activity.log.1','runner.lock','state.lock','state.json.tmp','status.json.tmp','settings.json.tmp','domains.txt.gui.tmp','settings.json.gui.tmp')
    foreach ($item in @(Get-ChildItem -LiteralPath $stateDir -Force)) {
        if ($item.Name -notin $knownData) { throw "Move unexpected file out of the data folder first: $($item.FullName)" }
    }
}
$task = Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue
$trayTask = Get-ScheduledTask -TaskName "$taskName-Tray" -TaskPath '\' -ErrorAction SilentlyContinue
if ($trayTask) { Unregister-ScheduledTask -TaskName "$taskName-Tray" -TaskPath '\' -Confirm:$false }
if ($installed) {
    # Persist disabled settings before unregistering the task. The runner lock
    # serializes final cleanup with any refresh that was already in progress.
    $settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
    $settings.Enabled = $false; $settings.Startup = $false
    $settings | Add-Member -NotePropertyName TrayStartup -NotePropertyValue $false -Force
    $settings | ConvertTo-Json | Set-Content -LiteralPath "$settingsPath.tmp" -Encoding UTF8
    Move-Item -LiteralPath "$settingsPath.tmp" -Destination $settingsPath -Force
    if ($task) { Unregister-ScheduledTask -TaskName $taskName -TaskPath '\' -Confirm:$false }
    $engine = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
    if (-not (Test-Path -LiteralPath $engine)) { $engine = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
    & $engine -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $runner
    if ($LASTEXITCODE -ne 0) { throw 'Route cleanup failed. Check activity.log.' }
} else {
    if ($task) { throw 'Startup task exists but installed backend is missing. Reinstall before cleanup.' }
    $savedState = Join-Path $stateDir 'state.json'
    if (Test-Path -LiteralPath $savedState) {
        $state = Get-Content -LiteralPath $savedState -Raw | ConvertFrom-Json
        if (@($state.Routes | Where-Object { $_ }).Count -gt 0) { throw 'Managed routes still recorded. Reinstall before cleanup.' }
    }
}
$link = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\WireGuard Domain Bypass.lnk'
if (Test-Path -LiteralPath $link) { Remove-Item -LiteralPath $link -Force }
# Allow invocation from the installed folder itself.
Set-Location -LiteralPath $env:ProgramFiles
if ($installed) { Remove-Item -LiteralPath $installDir -Recurse -Force }
if ($Purge -and (Test-Path -LiteralPath $stateDir)) { Remove-Item -LiteralPath $stateDir -Recurse -Force }
if ($Purge) { Write-Host 'Application, startup task, managed routes and retained application data removed.' }
else { Write-Host 'Application and startup task removed. Managed routes cleared. Domains, settings and logs retained in ProgramData.' }
