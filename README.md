# WireGuard Domain Bypass

A small Windows utility that lets selected IPv4 destinations use your regular internet connection while the rest of your traffic uses a compatible WireGuard tunnel. Useful when a website rejects your VPN exit IP.

The app resolves hostnames to IPv4 addresses and maintains temporary Windows host routes (`/32`) through the physical network gateway. It does not modify WireGuard or its server configuration.

![WireGuard Domain Bypass v0.3.9 main window with domain and IPv4 exclusions](screenshots/main-window.png)

**Current release: v0.3.9.** Download the installation ZIP from the repository’s Releases section. The release ZIP includes the prebuilt GUI and all required scripts. No local GUI build is needed for normal installation.

## Features

- Add or remove hostnames, HTTP(S) URLs, and individual public IPv4 addresses. Multi-selection is supported.
- Import (merge or replace) and export plain-text lists.
- Detect a compatible WireGuard tunnel and the current physical gateway automatically.
- Refresh routes manually or at 1, 5, or 10 minute intervals, with optional Windows startup automation.
- Migrate managed routes when switching between Ethernet, Wi-Fi, or a mobile hotspot.
- Inspect resolved IPv4 addresses, recorded routes and activity logs. Logs support wrapping, refresh, copy and clear.
- Disable bypass or clear managed routes without deleting the list.
- Minimize to the notification area (system tray), with an optional tray launch at Windows sign-in and a red/green managed-route indicator.
- Uninstall from the GUI while retaining user data, or purge it explicitly.

## Requirements

- Windows 10/11 desktop (Windows 11 tested; Windows 10 compatibility has not been independently verified).
- Official WireGuard for Windows, one compatible active tunnel.
- Administrator access, Windows PowerShell 5.1 or PowerShell 7, and .NET Framework 4.x. The .NET Framework C# compiler is needed only if building the GUI from source.
- A physical Ethernet or Wi-Fi adapter with an IPv4 default gateway.

**Required WireGuard configuration:** IPv4 `AllowedIPs` must include both `0.0.0.0/1` and `128.0.0.0/1` instead of `0.0.0.0/0`. WireGuard's block-untunneled-traffic option must be disabled. Any IPv6 `/0` entry may also trigger the client's restrictive firewall behavior; if you intend to route all IPv6 traffic through the tunnel without that behavior, use `::/1` and `8000::/1` instead, provided the VPN supports IPv6. See the [official WireGuard for Windows networking documentation](https://git.zx2c4.com/wireguard-windows/tree/docs/netquirk.md?h=v1.1.1).

**Privacy warning:** Disabling the kill switch means traffic can use your normal internet connection when the tunnel is down. The app deliberately creates exceptions to VPN routing and does not provide leak protection, firewall enforcement, or hostname-level isolation. Do not use it if your threat model requires a fail-closed VPN.

## Install or upgrade

Extract the full release archive, exit any running copy of the GUI (including the tray), and open **PowerShell as Administrator** in the extracted directory:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Install.ps1"
```

You can use `pwsh` instead of `powershell.exe` if PowerShell 7 is installed. The installed GUI and tasks prefer the standard `%ProgramFiles%\PowerShell\7\pwsh.exe` location; otherwise they use Windows PowerShell 5.1. A Microsoft Store installation of PowerShell 7 does not necessarily mean the backend uses PowerShell 7. The execution policy override applies only to that invocation. Review the included scripts before running them with administrator rights.

The installer uses the unsigned prebuilt `WireGuardDomainBypass.exe` included in the release ZIP, installs it with the required scripts under Program Files, creates a Start Menu shortcut, and opens it. No Visual Studio, external packages, or network downloads are required. If the executable is absent (for example, in a source checkout), setup automatically builds the GUI locally from `Main.cs` using `Build.ps1`. You can also run `Build.ps1` yourself to build from source. Setup checks the GUI file version before installing it; this is not a digital signature or authenticity check. The installer still uses PowerShell to perform its existing security checks. The EXE is not a standalone portable application. Upgrades preserve existing domain lists, settings and logs; no prior uninstall is needed. Fresh installations start with an empty list, bypass enabled, startup and tray startup disabled, automatic refresh enabled, and a one-minute interval. Install only from a trusted local directory; do not install from an untrusted or shared writable directory.

### Installer security and upgrade behavior

Starting with v0.3.8, setup checks both application directories before using existing contents. It requires SYSTEM or Administrators ownership, protected directory ACLs, inherited administrative access for new files, and no write access for untrusted identities. New directories are created with their restricted ACLs in place. Setup refuses unexpected entries, reparse points (including junctions and symbolic links), and files with multiple hard links. It does not take ownership of an untrusted pre-existing directory or delete unexpected files to make installation succeed.

During an upgrade, exit the GUI completely and do not launch it or another setup process until setup finishes. The installer pauses only `WireGuard-Domain-Bypass` and `WireGuard-Domain-Bypass-Tray`, waits for running instances to finish (up to 90 seconds), checks the refresh lock, replaces installed files, and restores tasks according to the saved settings. The domain list and settings are retained. The installer does not change the ACLs of Program Files or ProgramData themselves.

An error identifies the failed stage and reason. If validation fails before replacing files, setup attempts to restore previously enabled tasks. If file replacement has started and installation fails, setup attempts to disable the application tasks, retains configuration, and asks you to resolve the issue and rerun setup. This is not a transactional rollback of the installed binaries. Do not ignore a security error or grant broad write access to work around it. Inspect the reported path with an administrator first; back up legitimate data before moving anything.

These checks reduce installer risks on standard Windows installations. They do not constitute an independent security audit or protect against an already compromised administrator account. Use only a trusted extraction directory. Runtime logs and settings remain readable by local Users; do not treat them as confidential from other local accounts.

## Usage

1. Connect the compatible WireGuard tunnel.
2. Open **WireGuard Domain Bypass** from the Start Menu.
3. Add a hostname, e.g. `example.com` (only add sites you actually want outside the tunnel).
4. Add any necessary subdomains separately, e.g. `www.example.com`.
5. Enable domain bypass and optionally enable startup and periodic refresh.

Use **Refresh routes** to update immediately, **View routes** to inspect last saved route records, and **Open logs** to troubleshoot. **Clear routes** disables bypass and removes only managed routes, preserving the list.

### Route inspection and activity logs

![Managed IPv4 routes](screenshots/managed-routes.png)

![Activity log with route additions and removals](screenshots/activity-log.png)

### Import and export

Use **Merge** to add unique entries from a text list, or **Replace** to replace the current list after confirmation. **Export** saves a plain-text copy.

![Import menu with Merge and Replace options](screenshots/import-menu.png)

### Automation

| Startup | Automatic refresh | Behavior |
| --- | --- | --- |
| On | On | Periodic refresh even when the GUI is closed |
| On | Off | One refresh attempt at Windows startup |
| Off | On | Periodic refresh only while the GUI is running (including tray) |
| Off | Off | No periodic refresh; manual, GUI-open, list or bypass-change refresh |

**To Tray** hides the window with one click. Left-click the tray icon (or select Open) to restore it. Right-click for Open/Exit. The title bar X exits completely. Reopening from Start Menu requests the existing GUI instance to show, rather than starting another one. The three enlarged nodes are green when bypass is enabled and at least one managed route is reported by the last successful refresh; they are red when bypass is disabled, there are no routes, the tunnel/network is unavailable, or a status error is reported. The tooltip shows bypass state and the last reported route count. The executable and Start Menu use the matching green-node artwork as a static application icon. The indicator is not a continuous traffic or VPN-health test. Closing the GUI leaves managed routes and scheduled automation unchanged.

| Active bypass | Inactive bypass |
| :---: | :---: |
| ![Green tray indicator](screenshots/tray-active.webp) | ![Red tray indicator](screenshots/tray-inactive.webp) |
| Enabled with managed routes | Disabled, no managed routes, or unavailable/error state |

The application icon is shown next to the official WireGuard icon in these captures. Supporting screenshots were taken during v0.3.8 testing; the main window shows v0.3.9. They illustrate different example configurations, not a single simultaneous routing state.

Changing startup, tray startup, refresh interval or turning automatic refresh off does not request an immediate route refresh. Turning automatic refresh on requests one immediately when bypass is enabled. A scheduled refresh already in progress may still finish, and Last refresh changes only when the routing backend runs. When startup is off, automatic refresh and interval changes use the in-app timer instead of configuring scheduled tasks.

Startup configures the SYSTEM route-refresh task. Enable **Launch minimized to tray at startup** as well to start the GUI hidden in the tray at sign-in of the elevated account that configured it (a separate interactive logon task). The GUI does not run its own periodic route refresh when Startup is on. Disabling bypass suspends route automation and clears managed routes; the optional tray can remain available. When refresh is disabled, existing temporary routes may remain until a refresh, clear or reboot. The startup and periodic-refresh tasks are system-wide; the GUI is intended for a single interactive administrator session.

## Important limitations

- This is IPv4 **address-based** routing, not hostname-aware packet filtering. All traffic to a selected IP may bypass the VPN, regardless of which application or hostname initiated it. Other domains sharing a CDN address may also bypass the VPN. Matching pre-existing routes are normally left untouched; the app does not arbitrate all possible routing conflicts.
- IPv6 bypass is not implemented. The utility does not prevent IPv4, IPv6 or DNS leaks or guarantee a particular DNS privacy policy. DNS resolution itself follows Windows resolver behavior.
- DNS answers may vary by resolver, caching, browser DoH and CDN behavior. Wildcards and CIDR entries are not supported. A failed DNS lookup retains last known addresses (if any), which can become stale.
- Status and the route viewer reflect saved state from the last refresh, not independent live connectivity verification. Network or tunnel changes are handled at the next successful refresh, not instantaneously. A stalled or disabled refresh can leave stale status or temporary routes. Multiple compatible tunnels are not supported in the GUI.
- The application does not guarantee that any particular website will be accessible via your normal ISP.
- Sleep/resume, the offline GUI display and retention of a previously successful DNS answer during a later lookup failure have not been independently validated. Windows 10 and other hardware configurations have not been separately validated.

## Uninstall

Use **Uninstall → Exit and uninstall** or **Exit and uninstall (purge)**. Both ask for confirmation, close the GUI (including its tray icon), and run the installed uninstaller in a separate process after the GUI exits. A dialog reports success or failure. Purge permanently deletes retained data.

Alternatively, exit the GUI and run from the extracted archive in administrator PowerShell:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Uninstall.ps1"
```

Removes installed files, the Start Menu shortcut, startup and tray tasks and managed routes. Retains the domain list, settings and logs in ProgramData; bypass, startup and tray startup are explicitly reset to off. Automatic refresh and its interval are retained. Re-enable bypass and startup manually after reinstalling if desired.

To also permanently remove retained application data (export anything you wish to keep first):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Uninstall.ps1" -Purge
```

WireGuard itself is not removed or reconfigured.

## Files and troubleshooting

- Installation: `%ProgramFiles%\WireGuard-Domain-Bypass`
- Configuration and logs: `%ProgramData%\WireGuard-Domain-Bypass`
- The activity log rotates at 512 KiB. The GUI can copy both current and rotated logs. Review logs and redact private network information before sharing them.
- If setup reports a running task or a locked file, close the GUI (including the tray), let the active refresh finish, then retry. If it reports an unsafe path or ACL, inspect the path rather than bypassing the check.
- If a second Start Menu launch asks for elevation even though the app is in the tray, this is expected: Windows elevates the new process before it can activate the existing window. Clicking the tray icon does not need another UAC prompt.
- If the extracted kit folder cannot be deleted after uninstalling, close the PowerShell window using it, or change its working directory with `Set-Location $HOME`.
- The shipped domain list is empty. Do not commit your own runtime domain list, logs or network details to a public repository.

For technical details, see [README.txt](README.txt) and [CHANGELOG.md](CHANGELOG.md).

## Validation

v0.3.7 was locally compiled, installed and manually tested on a Windows 11 desktop on December 10, 2026. All 18 scenarios in the release-candidate checklist passed, including installation and retained data, tray indicator states, tunnel disconnect/reconnect, single-click restore, single-instance activation, both startup modes, backend refresh with the GUI closed, log-window resizing, normal uninstall/reinstall, and purge. Reinstall after normal uninstall intentionally preserves domains while disabling bypass and both startup options. These are manual checks on one system, not an automated cross-platform test suite or a security audit.

Earlier versions also exercised Ethernet/Wi-Fi and hotspot gateway migration, IPv4/URL input, import/export, DNS failure isolation, offline recovery and log warning deduplication. Windows 10, sleep/resume, offline GUI display and retaining a previously resolved IP after a later DNS failure remain unverified.

v0.3.8 passed all 11 planned manual Windows 11 scenarios, including clean installation, upgrades with both tasks enabled, retained data and restrictive ACLs, startup, refusal without elevation or with the GUI open, rejection of an unexpected file and an untrusted pre-existing directory, normal uninstall/reinstall and purge. Reparse-point and hard-link rejection have not been independently exercised.

v0.3.9 completed the 11-item manual Windows 11 settings and automation checklist on December 10, 2026, with no regressions reported. Checks covered upgrade, startup and tray settings, automatic refresh and interval changes, both GUI and scheduled refresh, bypass toggling, status messages, and automatic tray launch after reboot. The user reported noticeably faster settings changes; individual timing measurements were not collected. The expected Last refresh behavior for the grouped automatic-refresh/interval test was inferred from the successful test exchange rather than separately logged for every action.

The public release includes the locally compiled v0.3.9 GUI binary supplied by the tester. The installer now prefers that binary instead of rebuilding it; the GUI and routing code are unchanged.

Across v0.3.7–v0.3.9, 40 checklist items were completed on the same Windows 11 system. This is a cumulative manual test record, not 40 independent tests of the final build. No independent security audit or automated end-to-end Windows test suite has been performed.

## License

[MIT License](LICENSE), Copyright (c) 2026 TempleKa.

Independent project; not affiliated with or endorsed by WireGuard.
