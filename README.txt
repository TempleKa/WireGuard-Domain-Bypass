WireGuard Domain Bypass v0.3.9 - Automation settings optimization
=======================================================================
Windows 10/11 (Windows 11 tested), IPv4 only. C# WinForms (.NET Framework 4.x) GUI and
PowerShell routing backend. No network downloads or third-party packages.

INSTALL / UPGRADE
Extract the entire archive. Exit the installed GUI (including the tray) if running. Open an
administrator PowerShell in the extracted directory:
  pwsh -NoProfile -ExecutionPolicy Bypass -File ".\Install.ps1"
If pwsh is not installed, use powershell.exe instead.
The release ZIP includes the unsigned prebuilt WireGuardDomainBypass.exe.
Setup installs it with the scripts to Program Files, creates a Start Menu
shortcut and opens the GUI. If the EXE is missing, setup builds it locally
using Build.ps1 and Windows' .NET Framework csc.exe. Build.ps1 can also be
run manually. Setup checks the GUI file version; this is not an authenticity
check. The EXE alone is not a portable application.
Existing v0.3.x domains and settings are migrated from Program Files to the
application's ProgramData directory. Existing data there takes precedence.
Route ownership state and logs are preserved. No uninstall is required.
Fresh installations start with an empty domain list, bypass ON, startup and
tray startup OFF, automatic refresh ON, interval 1 minute.
Use a trusted local extraction directory. Backend uses standard Program Files
PowerShell 7 if present, otherwise Windows PowerShell 5.1.

INSTALLER SECURITY (v0.3.8)
Existing application directories must be owned by SYSTEM or Administrators,
with protected ACLs and no untrusted write access. New directories are created
with restricted ACLs. Unexpected entries, reparse points, and files with
multiple hard links are refused. Setup does not automatically take ownership
of unsafe paths or delete unknown files. Close the GUI and do not start it or
another setup instance during an upgrade. Only the two application tasks are
paused; running instances are allowed up to 90 seconds to finish before files
are replaced. Tasks are restored according to retained settings.
Errors name the failed stage and reason. Before file replacement, previously
enabled tasks are restored where possible. After replacement has started,
failed setup attempts to disable application tasks and retain configuration.
There is no transactional binary rollback. Resolve the error and rerun setup;
do not bypass security checks. Local Users have read access to application data.
These checks are not an independent security audit.

USAGE
Add or remove hostnames, HTTP(S) URLs (host extracted), or public IPv4.
Each subdomain must be listed separately. No wildcards or CIDR entries.
Import dropdown: Merge appends unique entries; Replace asks for confirmation.
Export writes a plain TXT list. Resolved IPv4 values are sorted numerically.
Refresh routes runs immediately. View routes shows last saved managed routes,
including interface name and index. Open logs reads current and rotated logs,
scrolls to the end, wraps long lines to the window width, and offers Refresh,
Copy all and Clear log (confirmation
required; both files cleared). Clear routes disables bypass and removes only
managed routes; the list is preserved. Enable bypass again to recreate routes.
The GUI requires administrator rights.
To Tray hides the window. Left-click the tray icon or choose Open to restore.
Right-click offers Open and Exit. X still exits; scheduled refresh is unchanged.
Start Menu requests the existing instance to show. The three enlarged nodes
are green when bypass is enabled and routes are managed at the last successful
refresh, red otherwise (including unavailable tunnel/network or status error).
The tooltip shows bypass state and last reported route count. The matching
green-node executable icon is static; only the tray icon indicates live reports.

AUTOMATION
Start at Windows startup enables the SYSTEM scheduled refresh task.
Launch minimized to tray at startup adds an interactive logon task for the
elevated account that configured it. The GUI starts hidden at sign-in.
When startup is ON the GUI does not run its own periodic route refresh.
Automatic refresh ON + startup ON: updates even with GUI closed.
Automatic ON + startup OFF: updates only while the GUI is running (including tray).
Automatic OFF + startup ON: one attempt at boot, no periodic updates.
Both OFF: manual updates, plus refresh on GUI open or domain/bypass changes. Disabling bypass removes the task and managed routes. The saved startup
preference is restored on re-enabling bypass. Intervals: 1, 5, 10 minutes.
When automation is off, temporary routes remain until a refresh/clear/reboot.
Startup, tray startup, interval changes and turning automatic refresh OFF do
not request a route refresh. Turning automatic refresh ON refreshes immediately
if bypass is enabled. An already-running scheduled refresh may still finish.
Last refresh reflects actual backend runs, not settings saves.
The automation message reflects all current settings. The refresh interval
is editable only when bypass and periodic refresh are enabled.
If no connected physical IPv4 gateway is available, the utility waits rather
than reporting a task failure; the next scheduled refresh tries again.
The log records offline/restored transitions. Repeated DNS failure warnings
for the same domain are suppressed in the log while still shown in status.

FILES
Installed executables and scripts: %ProgramFiles%\WireGuard-Domain-Bypass
Configuration and runtime data: %ProgramData%\WireGuard-Domain-Bypass
The latter contains domains.txt, settings.json, state.json, status.json,
lock files and activity.log (rotated at 512 KiB).

REQUIREMENTS AND LIMITATIONS
Official WireGuard Windows tunnel with IPv4 AllowedIPs split into
0.0.0.0/1 and 128.0.0.0/1; blocking untunneled traffic must be disabled.
The utility does not edit WireGuard configuration or server settings.
This is not a fail-closed VPN. With the kill switch disabled, traffic may
use your normal connection if the VPN disconnects. Any IPv6 /0 route may
also trigger restrictive firewall behavior. See official WireGuard Windows
networking documentation for IPv6 split-default routes, if supported.
Only one compatible tunnel is supported in the GUI. A physical connected
Ethernet/Wi-Fi adapter with an IPv4 default gateway is required.
Routes are /32 entries. Shared CDN addresses may bypass for other sites too.
No IPv6 bypass or protection against IPv6 traffic outside the tunnel.
DNS answers are those seen by the Windows resolver. Browser DoH, cached or
varying CDN answers may differ. DNS failure keeps last known addresses,
which may become stale. A manual refresh uses the Windows DNS resolver,
not necessarily a fresh authoritative DNS lookup.
Tunnel/network status is last refresh, not continuous live monitoring.
View routes shows recorded managed routes; it is not an independent routing test.

UNINSTALL
The Uninstall dropdown offers Exit and uninstall and Exit and uninstall
(purge). Both confirm first and start a separate helper that waits for the
GUI to exit. A result dialog reports success or failure.
Alternatively, exit GUI (including tray). From administrator PowerShell in the extracted archive:
  pwsh -NoProfile -ExecutionPolicy Bypass -File ".\Uninstall.ps1"
Removes the installation directory, Start Menu shortcut, scheduled tasks and
managed routes. Domains, settings and logs are retained in ProgramData.
Bypass, startup and tray startup are disabled before cleanup. Automatic
refresh and the interval remain saved. Re-enable desired options after
reinstalling.
For complete removal, including all retained application data:
  pwsh -NoProfile -ExecutionPolicy Bypass -File ".\Uninstall.ps1" -Purge
Purge permanently deletes the domain list, settings, state and logs. Export
any data you want to keep first. Unknown files or reparse points are refused
rather than silently deleted. Keep a copy of the archive for later purge.
WireGuard itself is not removed or reconfigured. If the extracted archive
folder remains locked, close the PowerShell window using it or change its
working directory (Set-Location $HOME).

CHANGELOG v0.3.9
- Separate route refresh and task configuration; scope task changes.
- Refresh immediately on automatic refresh enable when bypass is ON.
- Specific progress messages; Last refresh reflects backend runs only.

CHANGELOG v0.3.8
- Check ownership and ACLs before using pre-existing application directories.
- Create new directories with restricted ACLs; reject unsafe or unknown entries.
- Pause both application tasks, drain running instances, and restore settings.
- Stage-specific installation errors and best-effort task recovery.
- MIT license, Copyright (c) 2026 TempleKa.
- Routing and GUI behavior unchanged apart from version metadata.

CHANGELOG v0.3.7
- Unified shield/routing icon with three larger nodes; removed overlay dot.
- Three green/red nodes report managed-route state in the tray.
- Tooltip includes bypass setting and last reported route count.
- Routing and scheduled automation unchanged.

CHANGELOG v0.3.6
- Direct To Tray button and single-click restore.
- Optional tray launch at Windows sign-in, independent from routing task.
- Existing GUI activation, red/green status indicator, minimum log window size.
- Remove both scheduled tasks on uninstall.

CHANGELOG v0.3.5
- Add Exit/To Tray dropdown, tray icon with Open and Exit, and double-click restore.
- Add Uninstall dropdown with confirmed normal removal or purge after GUI exit.
- Preserve scheduled refresh and the existing routing backend.

CHANGELOG v0.3.4
- Wrap long activity log lines to the available window width.
- Prepare GitHub documentation and version metadata.

CHANGELOG v0.3.3
- Treat missing physical gateway as a normal waiting state, not task failure.
- Report waiting for network in the GUI and log offline/recovery transitions.
- Suppress recurring DNS failure warnings for the same domain in the log.
- Migrate domain list and settings to ProgramData.
- Complete uninstall from Program Files; optional -Purge for retained data.
- Original multi-resolution executable icon.
- Empty domain list on fresh installation; preserve existing user lists.

TEST STATUS
All 18 manual v0.3.7 checklist scenarios passed on a Windows 11 desktop
on December 10, 2026, including local build, tray indicators, single instance,
both startup modes, independent backend, log window sizing, uninstall,
reinstall with retained domains and complete purge. No automated test suite
or independent security audit has been performed. Earlier desktop tests
covered network migration, offline recovery, DNS failure isolation and
import/export. Windows 10, sleep/resume, offline GUI display, and cached
DNS retention after a subsequent lookup failure remain unverified.

All 11 planned v0.3.8 Windows 11 manual tests passed. Link-specific
rejection remains untested.
All 11 planned v0.3.9 checklist items were completed on the same Windows 11
desktop, with no regressions reported. These include startup and tray settings,
automatic refresh and interval changes, GUI and scheduled refresh, bypass
toggling, status messages, and startup after reboot. Individual timing and
every Last refresh transition were not separately logged. The combined 40
checklist items across v0.3.7-v0.3.9 are not 40 independent final-build tests.
See README.md for screenshots and detailed validation limitations.
