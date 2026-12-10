#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$FromSetup)
$ErrorActionPreference = 'Stop'

# Use native Windows PowerShell modules, not inherited PowerShell 7 paths.
if ($PSVersionTable.PSEdition -eq 'Desktop') {
    $env:PSModulePath = [IO.Path]::Combine($PSHOME, 'Modules')
}
if (-not $FromSetup) {
    throw 'Run the Inno Setup installer instead of Install.ps1 directly.'
}
$taskName = 'WireGuard-Domain-Bypass'
$taskNames = @($taskName, "$taskName-Tray")
$installDir = Join-Path $env:ProgramFiles $taskName
$stateDir = Join-Path $env:ProgramData $taskName
$setupDir = Join-Path $env:ProgramFiles "$taskName-Setup"
$trusted = @('S-1-5-18','S-1-5-32-544')
$admins = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')
$sidType = [System.Security.Principal.SecurityIdentifier]
$readMask = [int]([System.Security.AccessControl.FileSystemRights]::ReadAndExecute -bor [System.Security.AccessControl.FileSystemRights]::Synchronize)
$fullMask = [int][System.Security.AccessControl.FileSystemRights]::FullControl
$knownInstall = @('WireGuardDomainBypass.exe','WireGuard-Domain-Bypass.ps1','Run-Scheduled.ps1','Configure-Task.ps1','Uninstall.ps1','Install.ps1','Build.ps1','README.txt','app.ico','domains.txt','settings.json','Main.cs','app.manifest','tray-active.ico','tray-inactive.ico')
$knownData = @('domains.txt','settings.json','state.json','status.json','activity.log','activity.log.1','runner.lock','state.lock','state.json.tmp','status.json.tmp','settings.json.tmp','domains.txt.gui.tmp','settings.json.gui.tmp')
$payload = @('WireGuard-Domain-Bypass.ps1','Run-Scheduled.ps1','Configure-Task.ps1','Uninstall.ps1','README.txt','WireGuardDomainBypass.exe')
$disabledTasks = @()
$commitStarted = $false
$stage = 'Preflight'
$lock = $null

# Build the intended ACL before creating any directories. New directories must
# never briefly inherit the more permissive default ProgramData permissions.
$acl = New-Object System.Security.AccessControl.DirectorySecurity
$acl.SetAccessRuleProtection($true, $false)
$acl.SetOwner($admins)
foreach ($sid in @('S-1-5-18','S-1-5-32-544','S-1-5-32-545')) {
    $identity = New-Object System.Security.Principal.SecurityIdentifier($sid)
    $rights = if ($sid -eq 'S-1-5-32-545') { 'ReadAndExecute' } else { 'FullControl' }
    $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($identity, $rights, 'ContainerInherit, ObjectInherit', 'None', 'Allow')
    $acl.AddAccessRule($rule)
}
function Assert-TrustedAcl([string]$path) {
    $actual = Get-Acl -LiteralPath $path
    $owner = $actual.GetOwner($sidType).Value
    if ($owner -notin $trusted) { throw "SECURITY: Untrusted owner ($owner): $path. Expected SYSTEM or Administrators. No automatic ownership takeover is performed." }
    $raw = [System.Security.AccessControl.RawSecurityDescriptor]::new($actual.GetSecurityDescriptorBinaryForm(), 0)
    if ($null -eq $raw.DiscretionaryAcl) { throw "SECURITY: Missing discretionary ACL: $path" }
    foreach ($ace in $raw.DiscretionaryAcl) {
        if ($ace.AceType -ne [System.Security.AccessControl.AceType]::AccessAllowed) { throw "SECURITY: Unexpected ACL entry ($($ace.AceType)): $path" }
    }
    $grants = @{}
    foreach ($rule in $actual.GetAccessRules($true, $true, $sidType)) {
        $sid = $rule.IdentityReference.Value
        $mask = [int]$rule.FileSystemRights
        if ($rule.AccessControlType -ne 'Allow') { throw "SECURITY: Unexpected deny rule ($sid): $path. Review permissions before retrying." }
        if ($sid -notin $trusted -and ($mask -band (-bnot $readMask)) -ne 0) {
            throw "SECURITY: Write or administrative permissions granted to an untrusted identity ($sid): $path"
        }
        if ($sid -in $trusted -and -not ($rule.PropagationFlags -band [System.Security.AccessControl.PropagationFlags]::InheritOnly)) {
            $grants[$sid] = [int]$grants[$sid] -bor $mask
        }
    }
    foreach ($sid in $trusted) {
        if (([int]$grants[$sid] -band $fullMask) -ne $fullMask) { throw "SECURITY: Required full control for $sid is missing: $path" }
    }
}
function Assert-Directory([string]$path) {
    $item = Get-Item -LiteralPath $path -Force
    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "SECURITY: Expected an ordinary directory, not a file, junction or symbolic link: $path"
    }
    Assert-TrustedAcl $path
    $directoryAcl = Get-Acl -LiteralPath $path
    if (-not $directoryAcl.AreAccessRulesProtected) { throw "SECURITY: Directory inherits external permissions: $path. Review its ACL before retrying." }
    $requiredInheritance = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    foreach ($sid in $trusted) {
        $inheritable = @($directoryAcl.GetAccessRules($true, $true, $sidType) | Where-Object {
            $_.IdentityReference.Value -eq $sid -and
            ($_.InheritanceFlags -band $requiredInheritance) -eq $requiredInheritance -and
            $_.PropagationFlags -eq [System.Security.AccessControl.PropagationFlags]::None -and
            ([int]$_.FileSystemRights -band $fullMask) -eq $fullMask
        })
        if ($inheritable.Count -eq 0) { throw "SECURITY: Required inheritable full control for $sid is missing: $path" }
    }
}
function Get-ExistingDirectory([string]$path) {
    try { Get-Item -LiteralPath $path -Force -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] { return $null }
}
function Initialize-SecureDirectory([string]$path) {
    if (-not (Get-ExistingDirectory $path)) {
        if ($PSVersionTable.PSEdition -eq 'Core') {
            [IO.FileSystemAclExtensions]::CreateDirectory($acl, $path) | Out-Null
        } else {
            [IO.Directory]::CreateDirectory($path, $acl) | Out-Null
        }
    }
    # Also validates a directory that appeared concurrently during creation.
    Assert-Directory $path
    # Never reset the ACL of an existing directory before checking its children:
    # propagation could modify an unexpected hard-linked file. Existing roots
    # must already pass the ownership, protected ACL and access checks.
    Write-Host "[OK] Secure directory: $path"
}
# Hard links are not reparse points. Refuse multiply linked files instead of
# resetting permissions or writing through a name that aliases another file.
function Initialize-FileCheck {
    if ('WgdbInstallFileCheck' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class WgdbInstallFileCheck {
    [StructLayout(LayoutKind.Sequential)]
    private struct Info {
        public uint Attributes, CreationLow, CreationHigh, AccessLow, AccessHigh,
            WriteLow, WriteHigh, VolumeSerial, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
    }
    [DllImport("kernel32.dll", SetLastError=true)]
    private static extern bool GetFileInformationByHandle(SafeFileHandle h, out Info info);
    public static uint LinkCount(string path) {
        using (var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
            Info info;
            if (!GetFileInformationByHandle(file.SafeFileHandle, out info))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            return info.Links;
        }
    }
}
'@
}
function Assert-KnownFiles([string]$path, [string[]]$known) {
    foreach ($item in @(Get-ChildItem -LiteralPath $path -Force)) {
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "SECURITY: Unexpected directory, junction or symbolic link: $($item.FullName)"
        }
        if ($item.Name -notin $known) { throw "SECURITY: Unexpected file: $($item.FullName). Review it and move it outside the application folder if appropriate." }
        Assert-TrustedAcl $item.FullName
        try { $links = [WgdbInstallFileCheck]::LinkCount($item.FullName) }
        catch { throw "Cannot verify file link count: $($item.FullName). $($_.Exception.Message)" }
        if ($links -ne 1) { throw "SECURITY: Multiple hard links detected: $($item.FullName)" }
    }
}
function Reset-FilePermissions([string]$path) {
    & "$env:SystemRoot\System32\icacls.exe" $path /reset | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Failed to reset permissions: $path (icacls exit $LASTEXITCODE)" }
    & "$env:SystemRoot\System32\icacls.exe" $path /setowner '*S-1-5-32-544' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Failed to set owner: $path (icacls exit $LASTEXITCODE)" }
    Assert-TrustedAcl $path
}
function Get-AppTasks {
    Get-ScheduledTask | Where-Object { $_.TaskPath -eq '\' -and $_.TaskName -in $taskNames }
}
try {
    Write-Host 'WireGuard Domain Bypass v0.4.0 - setup'
    foreach ($dir in @($installDir,$stateDir,$setupDir)) {
        if ($PSScriptRoot -eq $dir -or $PSScriptRoot.StartsWith($dir + '\',[StringComparison]::OrdinalIgnoreCase)) {
            throw 'Run Install.ps1 from a separate extracted release folder, not an installed application/data folder.'
        }
        if (Get-ExistingDirectory $dir) { Assert-Directory $dir }
    }
    if (Get-Process -Name 'WireGuardDomainBypass' -ErrorAction SilentlyContinue) { throw 'Close the GUI (including its tray icon using Exit), then retry.' }
    $stage = 'Prepare GUI'
    Write-Host '[1/6] Preparing GUI...'
    Initialize-FileCheck
    $guiPath = Join-Path $PSScriptRoot 'WireGuardDomainBypass.exe'
    if (Test-Path -LiteralPath $guiPath) {
        $gui = Get-Item -LiteralPath $guiPath -Force
        if ($gui.PSIsContainer -or ($gui.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Expected an ordinary executable file: $guiPath"
        }
        Write-Host "Using prebuilt GUI: $guiPath"
    } else {
        Write-Host 'Prebuilt GUI not found. Building from source...'
        & (Join-Path $PSScriptRoot 'Build.ps1')
    }
    $guiVersion = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($guiPath).FileVersion
    if ($guiVersion -ne '0.4.0.0') {
        throw "Unexpected GUI file version ($guiVersion): $guiPath. Expected 0.4.0.0. Use the matching release archive or rebuild from its source."
    }
    $stage = 'Secure directories'
    Write-Host '[2/6] Securing application directories...'
    foreach ($dir in @($installDir,$stateDir,$setupDir)) { Initialize-SecureDirectory $dir }
    $knownSetup = @('Uninstall.ps1','unins000.exe','unins000.dat','unins000.msg')
    Assert-KnownFiles $setupDir $knownSetup
    $stage = 'Pause scheduled tasks'
    Write-Host '[3/6] Pausing existing application tasks...'
    $tasks = @(Get-AppTasks)
    # The COM API exposes running instances even when the registered task is disabled.
    $scheduler = New-Object -ComObject 'Schedule.Service'
    $scheduler.Connect()
    $root = $scheduler.GetFolder('\')
    foreach ($task in $tasks) {
        if ($task.Settings.Enabled) {
            $disabledTasks += $task.TaskName
            Disable-ScheduledTask -TaskName $task.TaskName -TaskPath '\' | Out-Null
            Write-Host "[OK] Disabled new launches: $($task.TaskName)"
        }
    }
    $deadline = (Get-Date).AddSeconds(90)
    do {
        $running = @($tasks | Where-Object { $root.GetTask($_.TaskName).GetInstances(0).Count -gt 0 })
        if ($running.Count -eq 0) { break }
        if ((Get-Date) -ge $deadline) { throw "Still running: $($running.TaskName -join ', '). No task was forcibly terminated. Retry after it completes." }
        Start-Sleep -Seconds 1
    } while ($true)
    if (Get-Process -Name 'WireGuardDomainBypass' -ErrorAction SilentlyContinue) { throw 'A GUI instance is still running. Exit it and retry.' }
    $stage = 'Validate existing files'
    Write-Host '[4/6] Validating existing application files...'
    Assert-KnownFiles $installDir $knownInstall
    Assert-KnownFiles $stateDir $knownData
    # Prevent a normal refresh from starting while replacing installed scripts.
    try { $lock = [IO.File]::Open((Join-Path $stateDir 'runner.lock'), 'OpenOrCreate', 'ReadWrite', 'None') }
    catch { throw "Cannot acquire the refresh lock in $stateDir. Close the GUI and retry after any refresh completes. $($_.Exception.Message)" }
    $stage = 'Install files'
    Write-Host '[5/6] Removing old task registrations and installing files...'
    $commitStarted = $true
    foreach ($task in $tasks) {
        Unregister-ScheduledTask -TaskName $task.TaskName -TaskPath '\' -Confirm:$false
        Write-Host "[OK] Removed task: $($task.TaskName)"
    }
    if (@(Get-AppTasks).Count -ne 0) { throw 'An application task is still registered. Close the GUI and retry.' }
    foreach ($name in @('domains.txt','settings.json')) {
        $dest = Join-Path $stateDir $name
        $legacy = Join-Path $installDir $name
        if (-not (Test-Path -LiteralPath $dest)) {
            $source = if (Test-Path -LiteralPath $legacy) { $legacy } else { Join-Path $PSScriptRoot $name }
            Copy-Item -LiteralPath $source -Destination $dest
        }
        Reset-FilePermissions $dest
    }
    foreach ($name in $payload) {
        $source = Join-Path $PSScriptRoot $name
        $dest = Join-Path $installDir $name
        Copy-Item -LiteralPath $source -Destination $dest -Force
        Reset-FilePermissions $dest
    }
    foreach ($name in @('domains.txt','settings.json')) {
        $legacy = Join-Path $installDir $name
        if (Test-Path -LiteralPath $legacy) { Remove-Item -LiteralPath $legacy -Force }
    }
    $lock.Dispose(); $lock = $null
    Reset-FilePermissions (Join-Path $stateDir 'runner.lock')
    Assert-KnownFiles $installDir $knownInstall
    Assert-KnownFiles $stateDir $knownData
    $stage = 'Configure startup and shortcut'
    Write-Host '[6/6] Restoring configured startup tasks and Start Menu shortcut...'
    & (Join-Path $installDir 'Configure-Task.ps1')
    $linkDir = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Join-Path $linkDir 'WireGuard Domain Bypass.lnk'))
    $link.TargetPath = Join-Path $installDir 'WireGuardDomainBypass.exe'
    $link.WorkingDirectory = $installDir
    $link.Description = 'WireGuard Domain Bypass'
    $link.Save()
    Write-Host 'WireGuard Domain Bypass v0.4.0 installed successfully.' -ForegroundColor Green
    Write-Host "GUI: $(Join-Path $installDir 'WireGuardDomainBypass.exe')"
} catch {
    if ($lock) { $lock.Dispose(); $lock = $null }
    $failure = $_.Exception.Message
    Write-Host "INSTALLATION FAILED [$stage]: $failure" -ForegroundColor Red
    if (-not $commitStarted) {
        foreach ($name in $disabledTasks) {
            try { Enable-ScheduledTask -TaskName $name -TaskPath '\' | Out-Null }
            catch { Write-Warning "Could not restore task $name : $($_.Exception.Message)" }
        }
        Write-Host 'Installed scripts and saved configuration were not replaced.'
        Write-Host 'Review the reported problem before retrying. Do not delete retained data or bypass security checks.'
    } else {
        # Do not let a partially installed backend launch automatically. Retain all user data for retry.
        try {
            foreach ($task in @(Get-AppTasks)) {
                Disable-ScheduledTask -TaskName $task.TaskName -TaskPath '\' | Out-Null
            }
        } catch { Write-Warning "Could not disable all application tasks: $($_.Exception.Message)" }
        Write-Warning 'Installation did not finish. Application tasks were disabled where possible. Saved configuration was not intentionally reset. Fix the reported problem and rerun setup before using the application.'
    }
    exit 1
} finally {
    if ($lock) { $lock.Dispose() }
}
