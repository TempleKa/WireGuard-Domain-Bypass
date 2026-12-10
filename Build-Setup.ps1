#Requires -Version 5.1
[CmdletBinding()]
param([string]$CompilerPath)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

# Build only; do not install or elevate.
$required = @('Setup.iss','Build.ps1','Main.cs','app.manifest','app.ico',
    'tray-active.ico','tray-inactive.ico','LICENSE','Install.ps1','Uninstall.ps1',
    'WireGuard-Domain-Bypass.ps1','Run-Scheduled.ps1','Configure-Task.ps1',
    'README.txt','domains.txt','settings.json')
foreach ($name in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $name) -PathType Leaf)) {
        throw "Missing build file: $name"
    }
}

# Never package personal runtime data or non-default startup settings.
$entries = @(Get-Content -LiteralPath (Join-Path $root 'domains.txt') | Where-Object { ($_ -split '#',2)[0].Trim() })
if ($entries.Count -ne 0) { throw 'The packaged domains.txt must have no active entries.' }
$settings = Get-Content -LiteralPath (Join-Path $root 'settings.json') -Raw | ConvertFrom-Json
if ($settings.Enabled -ne $true -or $settings.Startup -ne $false -or
    $settings.TrayStartup -ne $false -or $settings.Automatic -ne $true -or
    $settings.Interval -ne 1) { throw 'Packaged settings.json does not contain the expected defaults.' }

# ISCC.exe may have empty Windows file-version metadata. Query the compiler
# itself instead. The --version option was introduced in Inno Setup 7.1.
function Get-InnoCompilerVersion([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        $reported = & $Path --version 2>$null
        if ($LASTEXITCODE -ne 0) { return $null }
        $match = [regex]::Match(($reported -join "`n"), '\b(\d+\.\d+(?:\.\d+){0,2})\b')
        if ($match.Success) { return [version]$match.Groups[1].Value }
    } catch { return $null }
    return $null
}

$minimumCompiler = [version]'7.1'
if (-not $CompilerPath) {
    $candidates = @()
    $command = Get-Command ISCC.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { $candidates += $command.Source }
    foreach ($base in @($env:LOCALAPPDATA, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $base) { continue }
        foreach ($pattern in @('Inno Setup*\ISCC.exe','Programs\Inno Setup*\ISCC.exe')) {
            $candidates += @(Get-ChildItem -Path (Join-Path $base $pattern) -File -ErrorAction SilentlyContinue | ForEach-Object FullName)
        }
    }
    $registryPaths = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')
    foreach ($item in @(Get-ItemProperty -Path $registryPaths -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like 'Inno Setup*' -and $_.InstallLocation })) {
        $candidates += Join-Path $item.InstallLocation 'ISCC.exe'
    }
    foreach ($candidate in ($candidates | Select-Object -Unique)) {
        $detected = Get-InnoCompilerVersion $candidate
        if ($null -ne $detected -and $detected -ge $minimumCompiler) {
            $CompilerPath = $candidate
            break
        }
    }
}
if (-not $CompilerPath -or -not (Test-Path -LiteralPath $CompilerPath -PathType Leaf)) {
    throw 'Inno Setup 7.1 or later compiler not found. Install a supported version or supply -CompilerPath.'
}
$CompilerPath = (Resolve-Path -LiteralPath $CompilerPath).Path
$compilerVersion = Get-InnoCompilerVersion $CompilerPath
if ($null -eq $compilerVersion -or $compilerVersion -lt $minimumCompiler) {
    throw 'Inno Setup 7.1 or later is required. Could not verify a supported compiler using --version.'
}
Write-Host "Compiler: $CompilerPath"
Write-Host "Inno Setup version: $compilerVersion"

$iss = Join-Path $root 'Setup.iss'
$source = Get-Content -LiteralPath $iss -Raw
if ($source -notmatch '(?m)^#define AppVersion "(\d+\.\d+\.\d+)"\s*$') { throw 'AppVersion not found in Setup.iss.' }
$version = $Matches[1]
$exe = Join-Path $root 'WireGuardDomainBypass.exe'
$output = Join-Path $root "Output\WireGuard-Domain-Bypass-Setup-v$version.exe"
if (Test-Path -LiteralPath $exe) { Remove-Item -LiteralPath $exe -Force }
if (Test-Path -LiteralPath $output) { Remove-Item -LiteralPath $output -Force }

Write-Host 'Building GUI...'
& (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'Build.ps1')
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'GUI build failed.' }
$actual = (Get-Item -LiteralPath $exe).VersionInfo.FileVersion
if ($actual -ne "$version.0") { throw "GUI file version $actual does not match $version.0." }

Write-Host 'Building installer...'
& $CompilerPath $iss
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $output -PathType Leaf)) { throw 'Installer build failed.' }
Get-Item -LiteralPath $output | Select-Object FullName, Length
Get-FileHash -LiteralPath $output -Algorithm SHA256
Write-Host 'Build complete. Nothing has been installed.' -ForegroundColor Green
