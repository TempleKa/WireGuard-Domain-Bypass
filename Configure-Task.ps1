#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param([ValidateSet('All','Backend','Tray')][string]$Scope = 'All')
$ErrorActionPreference = 'Stop'
$taskName = 'WireGuard-Domain-Bypass'
$installDir = Join-Path $env:ProgramFiles $taskName
if ($PSScriptRoot -ne $installDir) { throw 'Run this script from the installed Program Files folder only.' }
$settings = Get-Content -LiteralPath (Join-Path (Join-Path $env:ProgramData $taskName) 'settings.json') -Raw | ConvertFrom-Json
$interval = [int]$settings.Interval
if ($interval -notin @(1,5,10)) { throw 'Invalid refresh interval.' }
if ($Scope -in @('All','Tray')) {
    $trayTaskName = "$taskName-Tray"
    $trayTask = Get-ScheduledTask -TaskName $trayTaskName -TaskPath '\' -ErrorAction SilentlyContinue
    if ($settings.Startup -and $settings.TrayStartup) {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $guiAction = New-ScheduledTaskAction -Execute (Join-Path $installDir 'WireGuardDomainBypass.exe') -Argument '--tray' -WorkingDirectory $installDir
        $guiTrigger = New-ScheduledTaskTrigger -AtLogOn -User $identity.Name
        $guiPrincipal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Highest
        $guiSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero)
        Register-ScheduledTask -TaskName $trayTaskName -TaskPath '\' -Action $guiAction -Trigger $guiTrigger -Principal $guiPrincipal -Settings $guiSettings -Description 'Launch WireGuard Domain Bypass in the interactive tray at sign-in.' -Force | Out-Null
    } elseif ($trayTask) {
        Unregister-ScheduledTask -TaskName $trayTaskName -TaskPath '\' -Confirm:$false
    }
    Write-Output 'Tray startup task configuration applied.'
}
if ($Scope -eq 'Tray') { return }
$task = Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue
if (-not $settings.Startup -or -not $settings.Enabled) {
    if ($task) { Unregister-ScheduledTask -TaskName $taskName -TaskPath '\' -Confirm:$false }
    Write-Output 'Startup task disabled.'
    return
}
$engine = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
if (-not (Test-Path -LiteralPath $engine -PathType Leaf)) { $engine = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
$runner = Join-Path $installDir 'Run-Scheduled.ps1'
$action = New-ScheduledTaskAction -Execute $engine -Argument ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $runner) -WorkingDirectory $installDir
$triggers = @(New-ScheduledTaskTrigger -AtStartup)
if ($settings.Automatic) { $triggers += New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes($interval) -RepetitionInterval (New-TimeSpan -Minutes $interval) }
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
Register-ScheduledTask -TaskName $taskName -TaskPath '\' -Action $action -Trigger $triggers -Principal $principal -Settings $taskSettings -Description 'Refresh IPv4 WireGuard domain bypass routes.' -Force | Out-Null
Write-Output 'Startup task configured.'
