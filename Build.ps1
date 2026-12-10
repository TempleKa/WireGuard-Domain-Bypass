#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { $csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path -LiteralPath $csc)) { throw '.NET Framework 4.x C# compiler not found.' }
$exe = Join-Path $PSScriptRoot 'WireGuardDomainBypass.exe'
& $csc /nologo /target:winexe /platform:anycpu /optimize+ /langversion:5 /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll /r:System.Core.dll ("/win32icon:" + (Join-Path $PSScriptRoot 'app.ico')) ("/win32manifest:" + (Join-Path $PSScriptRoot 'app.manifest')) ("/resource:" + (Join-Path $PSScriptRoot 'tray-active.ico') + ",tray-active.ico") ("/resource:" + (Join-Path $PSScriptRoot 'tray-inactive.ico') + ",tray-inactive.ico") ("/out:" + $exe) (Join-Path $PSScriptRoot 'Main.cs')
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { throw 'GUI build failed.' }
Write-Host "Built: $exe"
