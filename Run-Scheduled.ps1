#Requires -Version 5.1
#Requires -RunAsAdministrator
param()
$ErrorActionPreference = 'Stop'
$stateDir = Join-Path $env:ProgramData 'WireGuard-Domain-Bypass'
$logFile = Join-Path $stateDir 'activity.log'
$statusFile = Join-Path $stateDir 'status.json'
$lock = $null
for ($i=0; $i -lt 30; $i++) {
    try { $lock = [IO.File]::Open((Join-Path $stateDir 'runner.lock'),'OpenOrCreate','ReadWrite','None'); break }
    catch [IO.IOException] { Start-Sleep -Seconds 1 }
}
if (-not $lock) { throw 'Another refresh is running.' }
function Write-Activity([string]$message) {
    if ((Test-Path -LiteralPath $logFile) -and (Get-Item -LiteralPath $logFile).Length -ge 512KB) {
        Move-Item -LiteralPath $logFile -Destination "$logFile.1" -Force
    }
    Add-Content -LiteralPath $logFile -Encoding UTF8 -Value ('{0:yyyy-MM-dd HH:mm:ss zzz} {1}' -f (Get-Date), $message)
}
$status = [ordered]@{ LastRefresh = ''; Tunnel = ''; Interface = ''; Gateway = ''; Message = ''; Error = $false; Offline = $false; Warnings = @() }
$code = 0
$previous = $null
try {
    if (Test-Path -LiteralPath $statusFile) {
        try { $previous = Get-Content -LiteralPath $statusFile -Raw | ConvertFrom-Json } catch { $previous = $null }
    }
    $settings = Get-Content -LiteralPath (Join-Path $stateDir 'settings.json') -Raw | ConvertFrom-Json
    $main = Join-Path $PSScriptRoot 'WireGuard-Domain-Bypass.ps1'
    $argsMap = @{}
    if (-not $settings.Enabled) { $argsMap.Remove = $true }
    & $main @argsMap *>&1 | ForEach-Object {
        $line = [string]$_
        if ($_ -is [System.Management.Automation.WarningRecord]) {
            $status.Warnings += $line
            # Compare the domain, not the resolver's potentially changing error detail.
            if ($line -match '^DNS failed for (.+?)\. Retaining last known addresses') {
                $prefix = "DNS failed for $($Matches[1]). Retaining last known addresses"
                $already = @($previous.Warnings | Where-Object { ([string]$_).StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
                if (-not $already) { Write-Activity "WARNING: $line" }
            } else { Write-Activity "WARNING: $line" }
        } elseif ($_ -is [System.Management.Automation.ErrorRecord]) {
            throw $_
        } else {
            if ($line -match '^Tunnel:\s*(.+)$') { $status.Tunnel = $Matches[1] }
            if ($line -match '^Bypass:\s*(.+) \[ifIndex \d+\] via (.+)$') { $status.Interface = $Matches[1]; $status.Gateway = $Matches[2] }
            if ($line -match '^(ADDED|REMOVED|ADOPTED)\s') { Write-Activity $line }
            if ($line -match '^Done\.|^Cleanup complete\.|^No compatible|^Waiting for network connection\.') { $status.Message = $line }
            if ($line -eq 'Waiting for network connection.') { $status.Offline = $true }
        }
        Write-Output $line
    }
    if (-not $settings.Enabled) { $status.Message = 'Bypass disabled. Managed routes cleared.' }
    if ($status.Offline -and -not $previous.Offline) { Write-Activity 'INFO: Waiting for network connection.' }
    if (-not $status.Offline -and $previous.Offline -and $status.Gateway) { Write-Activity 'INFO: Physical network connection restored.' }
} catch {
    $status.Error = $true; $status.Message = $_.Exception.Message; $code = 1
    Write-Activity "ERROR: $($status.Message)"
    Write-Output "ERROR: $($status.Message)"
} finally {
    try {
        $status.LastRefresh = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
        $status | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$statusFile.tmp" -Encoding UTF8
        Move-Item -LiteralPath "$statusFile.tmp" -Destination $statusFile -Force
    } finally { $lock.Dispose() }
}
exit $code
