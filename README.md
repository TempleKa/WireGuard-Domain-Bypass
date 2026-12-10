# WireGuard Domain Bypass

Ever had a website that wouldn't open while connected to your WireGuard VPN? This little Windows app lets you open selected websites through your normal internet connection without having to disconnect the VPN.

It's a simple way to set up split tunneling by domain or IPv4 address. You choose what goes outside the VPN, and everything else continues to follow your normal WireGuard configuration.

[**Download WireGuard Domain Bypass v0.4.0**](https://github.com/TempleKa/WireGuard-Domain-Bypass/releases/latest)

Download and run the installer. **No manual PowerShell commands or compilation required.**

## About this project

I'm not a developer and have very limited programming knowledge. I built and tested this utility with the help of ChatGPT, which guided me through implementation, testing, debugging, and different optimization approaches.

The idea came from a problem I had with my own VPN. Some websites were either blocking my VPN's IP address or simply wouldn't load. I wanted to keep WireGuard connected and make exceptions for those websites instead of constantly turning the VPN off and on.

![Main window](screenshots/main-window.png)

## Features

- Add websites, URLs or individual public IPv4 addresses to your bypass list.
- Import and export your list as a text file.
- Automatically detect your WireGuard tunnel and network gateway.
- Refresh routes automatically every 1, 5 or 10 minutes.
- Refresh routes in the background and optionally launch minimized to the system tray when you sign in.
- View managed routes and activity logs.
- Turn bypass on or off without losing your list.
- Install and uninstall through Windows, with an option to keep your saved data.

## Requirements

- 64-bit Windows 10 or 11 on an x64 PC (.NET Framework 4.x). Tested on Windows 11; Windows 10 has not been tested separately.
- The official WireGuard for Windows client, with one active compatible tunnel.
- Administrator rights and PowerShell (already included in Windows).
- A normal network connection with an IPv4 gateway, such as Ethernet or Wi-Fi.

## Configure WireGuard

Before using the app, open WireGuard, select your tunnel and click **Edit**.

If your tunnel currently uses `AllowedIPs = 0.0.0.0/0`, replace that IPv4 entry with:

```ini
AllowedIPs = 0.0.0.0/1, 128.0.0.0/1
```

Together, these two ranges still cover all IPv4 addresses. They allow Windows to use the more specific routes created by this app.

If your VPN also carries IPv6 traffic, an existing `::/0` entry can activate the kill switch and block the bypass routes created by this app. For the app to work correctly, replace `::/0` with `::/1, 8000::/1`.

**Example for an IPv4 and IPv6 VPN:**

Before:

```ini
AllowedIPs = 0.0.0.0/0, ::/0
```

After:

```ini
AllowedIPs = 0.0.0.0/1, 128.0.0.0/1, ::/1, 8000::/1
```

**Example for an IPv4-only VPN:**

Before:

```ini
AllowedIPs = 0.0.0.0/0
```

After:

```ini
AllowedIPs = 0.0.0.0/1, 128.0.0.0/1
```

Do not add IPv6 entries if your VPN does not support IPv6.
Keep any other required entries in your configuration.

Make sure **Block untunneled traffic (kill-switch)** is disabled. Save your changes and reconnect the tunnel.

See the [WireGuard networking documentation](https://git.zx2c4.com/wireguard-windows/tree/docs/netquirk.md) for more details.

> [!WARNING]
> With the kill switch disabled, your internet traffic may use your normal connection if the VPN disconnects. This app is designed to let selected traffic bypass the VPN, not to prevent leaks. Don't use it if you need all traffic to be blocked whenever the VPN is down.

The app does not change your WireGuard configuration for you.

## Installation

1. Download `WireGuard-Domain-Bypass-Setup-v0.4.0.exe` from [Releases](https://github.com/TempleKa/WireGuard-Domain-Bypass/releases/latest).
2. Run the installer and follow the instructions.
3. Launch WireGuard Domain Bypass from the Start Menu, or use the optional desktop shortcut.

Administrator privileges are required. No manual PowerShell commands or compilation are needed. The installer is unsigned, so only run it if you trust its source.

To upgrade an existing installation, close the app completely (including the system tray) and run the new installer. Your list, settings and logs are kept. You can also upgrade directly from v0.3.9 without uninstalling it first.

If setup reports a security error, check the reported file or folder rather than bypassing the check.

## How to use

Connect your WireGuard tunnel, open WireGuard Domain Bypass and add a website you want to access outside the VPN. For example, enter `example.com` and click **Add**. Add `www.example.com` separately if the site uses that address. Make sure **Enable domain bypass** is on.

The app looks up the site's IPv4 addresses and tells Windows to send traffic to those addresses through your normal connection instead of the VPN. You can also enter a public IPv4 address directly.

**Refresh routes** refreshes the resolved IPv4 addresses and managed routes immediately. **View routes** shows the routes recorded by the app. **Open logs** shows what was added, removed or could not be resolved. **Clear routes** turns bypass off and removes its routes without deleting your list.

![Managed routes](screenshots/managed-routes.png)

![Activity log](screenshots/activity-log.png)

### Import and export

Import a TXT file with one domain or IPv4 address per line. **Merge** adds entries to your current list, while **Replace** replaces it. Use **Export** to save a backup.

![Import options](screenshots/import-menu.png)

### Startup and automatic route refresh

| Option | What it does |
| --- | --- |
| Enable domain bypass | Turns domain bypass on or off. Turning it off removes all managed routes without deleting your list of domains and IPv4 addresses. |
| Start at Windows startup | Uses Windows Task Scheduler to refresh routes at Windows startup and, if automatic route refresh is enabled, at the selected interval, even when the app is closed. |
| Launch minimized to tray at startup | Available when **Start at Windows startup** is enabled. Launches the app in the system tray when you sign in to Windows. |
| Automatic route refresh | Automatically refreshes routes at the selected interval (1, 5 or 10 minutes). |

With **Start at Windows startup** disabled, automatic route refresh only runs while the app is open or minimized to the system tray.

With **Start at Windows startup** enabled but **Automatic route refresh** disabled, the app attempts one route refresh at Windows startup.

You can also refresh routes manually at any time using the **Refresh routes** button, as long as domain bypass is enabled.

Click **To Tray** to minimize the app to the system tray. Click the tray icon once to reopen the app, or right-click it and select **Open** or **Exit**.

Closing the app does not remove existing managed routes. If **Start at Windows startup** and **Automatic route refresh** are both enabled, routes will continue to be refreshed in the background even when the app is closed.

| Green | Red |
| :---: | :---: |
| ![Active tray icon](screenshots/tray-active.webp) | ![Inactive tray icon](screenshots/tray-inactive.webp) |
| Bypass is enabled and routes are reported | Bypass is off, no routes are reported, or there is a connection or status problem |

The tray icon shows the result of the last refresh, not a live VPN connection test.

## Things to keep in mind

- The app works with IPv4 only. It does not change how IPv6 or DNS traffic is handled.
- Websites sometimes share IP addresses. If two websites use the same IP, both may bypass the VPN even if you only added one of them.
- Add each required subdomain separately. Wildcards are not supported.
- Websites may change IP addresses or use different addresses in your browser. Automatic route refresh helps, but a website may still need additional entries or fail to load. If a DNS lookup fails, the app may keep the last known addresses.
- Connection changes and route status are picked up during refreshes, not instantly. The app is designed for one WireGuard tunnel at a time.

I've tested the app on my Windows 11 PC, including startup, automatic route refresh, network changes, installation and removal. Other systems may behave differently. Sleep/resume and some installer security edge cases have not been tested, and the project has not undergone an independent security audit.

## Uninstall

Open **Windows Settings > Apps > Installed apps**, find **WireGuard Domain Bypass** and select **Uninstall**. If the app is running, close it completely, including the system tray, when prompted.

You will be asked whether you want to delete your saved domains, settings and logs as well:

- **Yes:** permanently removes the app and all its saved data.
- **No:** removes the app, scheduled tasks and managed routes, but keeps your list, settings and logs for a future installation. Domain bypass and both startup options are switched off.
- **Cancel:** stops uninstalling.

Use the **Export** button to save your list of excluded domains and IPv4 addresses before uninstalling if you plan to delete your saved data.

Uninstalling does not remove or reconfigure WireGuard.

## Building from source

If you prefer to build the app yourself, clone this repository or download the source code as a ZIP and extract it. You will need the Windows .NET Framework 4.x C# compiler (included with .NET Framework) and [Inno Setup 7.1 or later](https://jrsoftware.org/inno-setup/downloads) to build the installer. Check Inno Setup's licensing terms if using it commercially.

Open PowerShell in the source folder and run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Build-Setup.ps1"
```

This builds the app and creates the installer in the `Output` folder. Run that installer to install the app. You do not need administrator rights to build it, Visual Studio or any additional packages.

To compile only the GUI, run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Build.ps1"
```

The GUI executable on its own is not a portable version of the app. The PowerShell scripts are part of the installer and route management system.

See [CHANGELOG.md](CHANGELOG.md) for the development history.

## Feedback and license

If you run into a problem or have a suggestion, feel free to [open an issue](https://github.com/TempleKa/WireGuard-Domain-Bypass/issues). Please remove private network details before sharing logs.

[MIT License](LICENSE) - Copyright (c) 2026 TempleKa.

This is an independent project and is not affiliated with WireGuard.
