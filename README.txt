WireGuard Domain Bypass v0.4.0
==============================

A small Windows app that lets selected websites use your normal internet
connection while you stay connected to WireGuard.

I'm not a developer and have very limited programming knowledge. I built
and tested this utility with the help of ChatGPT, which guided me through
implementation, testing, debugging, and different optimization approaches.

GETTING STARTED

You need 64-bit Windows 10/11 on an x64 PC (tested on Windows 11), .NET Framework 4.x,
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

1. Download WireGuard-Domain-Bypass-Setup-v0.4.0.exe from the Releases page.
2. Run the installer and follow the instructions.
3. Open the app from the Start Menu or the optional desktop shortcut.

Administrator privileges are required. No manual PowerShell commands or
compilation are needed. The installer is unsigned; only run software you trust.
To upgrade, close the app completely (including the system tray) and run
the new installer. Your saved domains, settings and logs are kept.
If setup reports a security error, inspect the reported path instead of
bypassing the check.

HOW TO USE

Connect WireGuard. Open the app and add the domains or public IPv4 addresses
you want to bypass the VPN. Add subdomains (such as www.example.com)
separately. Full HTTP/HTTPS URLs also work. Enable domain bypass.

Refresh routes: refresh resolved IPv4 addresses and managed routes now.
View routes: see the routes recorded by the app.
Open logs: check recent activity and errors.
Clear routes: turn bypass off and remove its routes, keeping your list.
Import: Merge adds entries; Replace replaces your list.
Export: save your list as a text file.

AUTOMATIC ROUTE REFRESH AND SYSTEM TRAY

Start at Windows startup uses Task Scheduler to refresh routes at startup
and at the selected interval if Automatic route refresh is enabled, even
when the app is closed. If Automatic route refresh is off, the app attempts
one route refresh at Windows startup.
Launch minimized to tray at startup is available when Start at Windows
startup is enabled and opens the app in the system tray when you sign in.
Automatic route refresh refreshes routes every 1, 5 or 10 minutes. With
Start at Windows startup off, it runs only while the app is open or in the
system tray.

To Tray minimizes the app to the system tray. Click the icon to reopen it,
or right-click and select Open or Exit. Closing the app does not remove
managed routes. If both startup and automatic route refresh are enabled,
routes continue to be refreshed in the background.
Green means bypass is enabled and routes were reported at the last refresh.
Red means bypass is off, no routes are reported, or there is a connection
or status problem. It is not a live VPN connection test.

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

Open Windows Settings > Apps > Installed apps, find WireGuard Domain Bypass
and select Uninstall. Close the app completely when prompted.
When asked whether to delete your saved domains, settings and logs:
Yes: remove all saved data as well as the app.
No: keep your data for later. Domain bypass and both startup options are
    switched off. Scheduled tasks and managed routes are removed.
Cancel: stop uninstalling.
Use Export to save your list of excluded domains and IPv4 addresses before
choosing to delete your saved data. WireGuard itself is not removed.

BUILDING FROM SOURCE

See the online README for instructions. Build-Setup.ps1 builds the GUI and
installer using the .NET Framework C# compiler and Inno Setup 7.1 or later.
Build.ps1 compiles only the GUI.

MORE INFORMATION

https://github.com/TempleKa/WireGuard-Domain-Bypass

MIT License - Copyright (c) 2026 TempleKa.
Independent project, not affiliated with WireGuard.
