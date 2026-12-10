WireGuard Domain Bypass v0.3.9
==============================

A small Windows app that lets selected websites use your normal internet
connection while you stay connected to WireGuard.

I'm not a developer and have very limited programming knowledge. I built
and tested this utility with the help of ChatGPT, which guided me through
implementation, testing, debugging, and different optimization approaches.

GETTING STARTED

You need Windows 10/11 (tested on Windows 11), .NET Framework 4.x,
administrator rights and the official WireGuard for Windows client.

Edit your WireGuard tunnel. Replace the IPv4 AllowedIPs entry 0.0.0.0/0
with 0.0.0.0/1, 128.0.0.0/1 and disable Block untunneled traffic (kill-switch).
Keep any other required entries. If your VPN supports full IPv6 routing,
::/1, 8000::/1 can replace ::/0 to avoid the same blocking behavior. Do not
add IPv6 routes if your VPN does not support them. See the online README
for details. Save and reconnect.

WARNING: Turning the kill switch off may allow traffic outside the VPN
if the tunnel disconnects. This app is not a VPN leak protection tool.
It does not edit your WireGuard configuration.

INSTALL OR UPDATE

1. Extract the complete release ZIP to a trusted local folder.
2. Close the app completely if it is already running (including the tray).
3. Open PowerShell as Administrator and navigate to the extracted folder.
4. Run:

   powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Install.ps1"

   You can also use pwsh if you have PowerShell 7 installed.

The ZIP includes the unsigned executable. No compilation is required.
The installer creates a Start Menu shortcut and opens the app.
Updates keep your saved domains and settings. If setup reports a security
error, inspect the reported path instead of bypassing the check.

HOW TO USE

Connect WireGuard. Open the app and add the domains or public IPv4 addresses
you want to bypass the VPN. Add subdomains (such as www.example.com)
separately. Full HTTP/HTTPS URLs also work. Enable domain bypass.

Refresh routes: update addresses and routes now.
View routes: see the routes recorded by the app.
Open logs: check recent activity and errors.
Clear routes: turn bypass off and remove its routes, keeping your list.
Import: Merge adds entries; Replace replaces your list.
Export: save your list as a text file.

AUTOMATIC UPDATES AND TRAY

Start at Windows startup allows background updates even when the app is
closed. If automatic refresh is off, it attempts one refresh at startup.
Launch minimized to tray at startup also opens the tray icon at sign-in.
Automatic route refresh updates routes every 1, 5 or 10 minutes. With
startup off, it runs only while the app is open or in the tray.

To Tray hides the app; click the icon to reopen it. Right-click and choose
Exit to close it. Green means bypass is enabled and routes were reported
at the last refresh. Red means bypass is off, there are no reported routes,
or there is a connection/status problem. It is not a live VPN-health test.

LIMITATIONS

IPv4 only. The app does not change DNS or IPv6 routing. Other websites
sharing an excluded IP may also bypass the VPN. Website addresses can
change or differ from those used by your browser; refresh or add necessary
subdomains. Wildcards are not supported. Failed DNS lookups can leave old
addresses in place. Connection changes are detected on refresh, not instantly.
Designed for one compatible WireGuard tunnel at a time.

Tested on my Windows 11 PC. Sleep/resume and some security edge cases have
not been tested. There has been no independent security audit.

UNINSTALL

Use the Uninstall menu. Exit and uninstall keeps your list and settings,
with bypass and startup switched off. Exit and uninstall (purge) also
permanently deletes saved data and logs. Neither removes WireGuard.

MORE INFORMATION

https://github.com/TempleKa/WireGuard-Domain-Bypass

MIT License - Copyright (c) 2026 TempleKa.
Independent project, not affiliated with WireGuard.
