# Changelog

## 0.4.0

- Added a Windows installer using Inno Setup. No manual PowerShell commands are needed.
- Added Windows Installed Apps integration and an optional desktop shortcut.
- Moved uninstall from the GUI to Windows, with a choice to keep or delete saved data.
- Added `Build-Setup.ps1` to build the GUI and installer from source.
- Fixed installation when launched from PowerShell 7.
- Preserved existing settings and lists when upgrading from v0.3.9.
- Kept the existing route management and startup behavior.
- Simplified installation and uninstall instructions.

## 0.3.9 - 2026-12-10 - First public release

- Separate task configuration from route refresh; startup, tray startup, interval changes and disabling periodic refresh do not trigger immediate route updates.
- Refresh immediately when enabling automatic refresh while bypass is enabled. Disabling bypass still clears managed routes immediately.
- Configure only the affected task(s); use the GUI timer when startup is off.
- Show operation-specific status messages and keep Last refresh tied to actual backend runs.
- Retain v0.3.8 installer hardening and routing behavior. Completed the 11-item manual Windows 11 settings and automation checklist; no regressions reported.

- Include authentic screenshots and public release documentation.
- Ship the prebuilt unsigned GUI in the release ZIP; setup uses it by default and falls back to a local GUI build when the executable is absent. The GUI and routing code are unchanged.

## 0.3.8 - Installer security release candidate (internal)

- Require trusted ownership and protected, non-user-writable ACLs before using pre-existing application directories. Create new directories with restricted ACLs in place.
- Reject unknown entries, reparse points and multiply linked files before replacing installed files.
- Pause the two application tasks and allow running instances to finish before replacing files. Restore startup configuration afterward.
- Report installation failures by stage, with specific paths or task names and best-effort task recovery.
- Finalize MIT licensing (Copyright (c) 2026 TempleKa).
- Preserve routing logic and GUI behavior; update version metadata. All 11 planned manual Windows 11 scenarios passed; link-specific rejection and other security edge cases remain untested.

## 0.3.7 - 2026-12-10 (internal)

- Unify executable and tray artwork with three enlarged routing nodes; remove the separate status dot.
- Color all three tray nodes green for enabled bypass with managed routes at the last successful check, red otherwise.
- Include bypass state and managed-route count in the tray tooltip.
- Preserve routing logic and task scheduling.
- Complete the 18-scenario manual Windows 11 release-candidate checklist.
- Clarify privacy limitations, startup behavior and uninstall/reinstall semantics in the documentation.

## 0.3.6

- Replace Exit/To Tray dropdown with a direct To Tray button; single-click tray restore.
- Add optional hidden GUI startup at Windows sign-in and restore an existing GUI from Start Menu.
- Add green/red tray indicators based on the last managed-route report and status tooltip.
- Keep periodic route refresh owned by the backend when startup is enabled.
- Remove both scheduled tasks on uninstall; preserve existing configuration on upgrade.
- Set a minimum activity log window size.

## 0.3.5

- Add Exit/To Tray dropdown, notification-area icon and restore/exit controls.
- Add confirmed GUI uninstall and purge, with a separate helper waiting for GUI exit.
- Clarify that GUI-only periodic refresh also runs in tray mode.
- Preserve route handling and scheduled task behavior.

## 0.3.4

- Wrap long activity log lines to the window width; vertical scrolling only.
- Preserve existing log file format, clipboard copy, and routing behavior.
- Prepare public-facing documentation and repository ignore rules.

## 0.3.3

- Treat unavailable physical gateways as a waiting state; log offline and recovery transitions.
- Suppress recurring DNS failure warnings while retaining them in status.
- Migrate configuration to ProgramData; start fresh installations with an empty list.
- Complete uninstall and optional data purge; add custom application icon.

## 0.3.2

- Separate VPN detection from bypass status.
- Sort IPv4 addresses numerically; add Import dropdown with Merge and Replace.
- Improve log viewer with autoscroll, Refresh, Copy all and Clear log.
- Show interface names in managed routes viewer.

## 0.3.1

- Display automation information according to all settings.
- Disable interval selection when periodic refresh is inactive.

## 0.3.0

- Introduce WinForms GUI with list editing, import/export, route and log viewers, and automation settings.

## 0.2.0

- Introduce scheduled refresh, installation/uninstallation and activity logging.

## 0.1.1

- Fix boot timestamp comparison across PowerShell JSON versions.

## 0.1.0

- Initial PowerShell route management and domain list.
