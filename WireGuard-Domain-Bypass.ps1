#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param(
    [switch]$AdoptExistingRoutes,
    [switch]$Remove,
    [string]$TunnelName
)

$ErrorActionPreference = 'Stop'
$version = '0.3.9'
$metric = 1
$stateDir = Join-Path $env:ProgramData 'WireGuard-Domain-Bypass'
$installDir = Join-Path $env:ProgramFiles 'WireGuard-Domain-Bypass'
$domainFile = if ($PSScriptRoot -eq $installDir) { Join-Path $stateDir 'domains.txt' } else { Join-Path $PSScriptRoot 'domains.txt' }
$stateFile = Join-Path $stateDir 'state.json'
New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
# Serialize access across elevated interactive and SYSTEM sessions.
$lock = $null
for ($attempt = 0; $attempt -lt 30; $attempt++) {
    try {
        $lock = [System.IO.File]::Open((Join-Path $stateDir 'state.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
        break
    } catch [System.IO.IOException] { Start-Sleep -Seconds 1 }
}
if ($null -eq $lock) { throw 'Another bypass update is running. Try again later.' }
try {
$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime()
$state = [pscustomobject]@{ Boot = $boot.ToString('o'); Routes = @(); Dns = @() }
if (Test-Path -LiteralPath $stateFile) {
    $previous = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json
    # JSON timestamps can deserialize as DateTime or as strings, depending on PowerShell.
    if ($previous.Boot -is [datetime]) {
        $previousBoot = $previous.Boot.ToUniversalTime()
    } else {
        $previousBoot = [datetime]::Parse([string]$previous.Boot, `
            [System.Globalization.CultureInfo]::InvariantCulture, `
            [System.Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
    }
    if ($previousBoot.Ticks -eq $boot.Ticks) {
        $state = $previous
        $state.Boot = $boot.ToString('o')
    }
}
function Save-State {
    $temp = "$stateFile.tmp"
    $state | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $temp -Encoding UTF8
    Move-Item -LiteralPath $temp -Destination $stateFile -Force
}
function Get-MatchingRoute($r, [string]$store = 'ActiveStore') {
    Get-NetRoute -AddressFamily IPv4 -DestinationPrefix $r.Prefix `
        -InterfaceIndex $r.Index -NextHop $r.Gateway -PolicyStore $store `
        -ErrorAction SilentlyContinue
}
function Get-RouteKey($r) { "$($r.Prefix)|$($r.Index)|$($r.Gateway)" }
function Remove-OwnedRoute($r) {
    $current = @(Get-MatchingRoute $r | Where-Object { $_.RouteMetric -eq $r.Metric })
    $persistent = @(Get-MatchingRoute $r 'PersistentStore')
    if ($current.Count -gt 0 -and $persistent.Count -eq 0) {
        Remove-NetRoute -DestinationPrefix $r.Prefix -InterfaceIndex $r.Index `
            -NextHop $r.Gateway -PolicyStore ActiveStore -Confirm:$false
        Write-Host "REMOVED  $($r.Prefix) via $($r.Gateway)"
    } elseif ($persistent.Count -gt 0) {
        Write-Warning "Leaving persistent route untouched: $($r.Prefix)"
    }
    $key = Get-RouteKey $r
    $state.Routes = @($state.Routes | Where-Object { (Get-RouteKey $_) -ne $key })
    Save-State
}
function Test-PublicIPv4([string]$address) {
    $parsed = $null
    if (-not [System.Net.IPAddress]::TryParse($address, [ref]$parsed)) { return $false }
    if ($parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    $b = $parsed.GetAddressBytes()
    if ($b[0] -in @(0,10,127) -or $b[0] -ge 224) { return $false }
    if ($b[0] -eq 169 -and $b[1] -eq 254) { return $false }
    if ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) { return $false }
    if ($b[0] -eq 192 -and $b[1] -eq 168) { return $false }
    if ($b[0] -eq 100 -and $b[1] -ge 64 -and $b[1] -le 127) { return $false }
    return $true
}
Write-Host "WireGuard Domain Bypass v$version"

if ($Remove) {
    foreach ($r in @($state.Routes)) { Remove-OwnedRoute $r }
    $state.Dns = @(); Save-State
    Write-Host 'Cleanup complete.'
}

# Report network status even during cleanup. Never apply routes in Remove mode.
# The intended WireGuard profile uses two IPv4 /1 routes (no /0 kill switch).
$low = @(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/1' -PolicyStore ActiveStore -ErrorAction SilentlyContinue)
$high = @(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '128.0.0.0/1' -PolicyStore ActiveStore -ErrorAction SilentlyContinue)
$tunnels = @($low | Where-Object { $_.InterfaceIndex -in @($high.InterfaceIndex) } | Where-Object {
    $adapter = Get-NetAdapter -InterfaceIndex $_.InterfaceIndex -IncludeHidden -ErrorAction SilentlyContinue
    if ($TunnelName) { $_.InterfaceAlias -eq $TunnelName } else { $adapter.InterfaceDescription -match 'WireGuard' }
} | Sort-Object InterfaceIndex -Unique)
if ($tunnels.Count -eq 0 -and -not $Remove) {
    foreach ($r in @($state.Routes)) { Remove-OwnedRoute $r }
    $state.Dns = @(); Save-State
    Write-Host 'No compatible active WireGuard tunnel found. No bypass routes applied.'
}
if ($tunnels.Count -eq 1) {
    $tunnel = $tunnels[0]
    Write-Host "Tunnel:  $($tunnel.InterfaceAlias)"
} elseif ($tunnels.Count -gt 1) {
    if (-not $Remove) { throw 'Multiple compatible tunnels. Specify -TunnelName.' }
    Write-Host "Tunnel:  $($tunnels.InterfaceAlias -join ', ') (multiple compatible tunnels)"
}

$gateways = @(Get-NetRoute -AddressFamily IPv4 -PolicyStore ActiveStore | Where-Object {
    $_.DestinationPrefix -eq '0.0.0.0/0' -and $_.InterfaceIndex -notin @($tunnels.InterfaceIndex) -and $_.NextHop -ne '0.0.0.0'
} | ForEach-Object {
    $r = $_
    $iface = Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $r.InterfaceIndex -ErrorAction SilentlyContinue
    $adapter = Get-NetAdapter -InterfaceIndex $r.InterfaceIndex -IncludeHidden -ErrorAction SilentlyContinue
    if ($iface.ConnectionState -eq 'Connected' -and $adapter.HardwareInterface -eq $true) {
        [pscustomobject]@{ Index = $r.InterfaceIndex; Gateway = $r.NextHop; Alias = $r.InterfaceAlias; Cost = ([int]$r.RouteMetric + [int]$iface.InterfaceMetric) }
    }
} | Sort-Object Cost,Index)
if ($gateways.Count -gt 0) {
    $gateway = $gateways[0]
    Write-Host "Bypass:  $($gateway.Alias) [ifIndex $($gateway.Index)] via $($gateway.Gateway)"
} elseif (-not $Remove) {
    foreach ($r in @($state.Routes)) { Remove-OwnedRoute $r }
    Write-Host 'Waiting for network connection.'
    return
}
if ($Remove -or $tunnels.Count -eq 0) { return }

$domains = @(Get-Content -LiteralPath $domainFile | ForEach-Object { ($_ -replace '#.*$','').Trim().TrimEnd('.').ToLowerInvariant() } | Where-Object { $_ } | Sort-Object -Unique)
foreach ($domain in $domains) {
    if (-not (Test-PublicIPv4 $domain) -and ([Uri]::CheckHostName($domain) -ne [UriHostNameType]::Dns -or $domain -notmatch '\.' -or $domain -match '^[0-9.]+$')) { throw "Invalid domain or public IPv4 in domains.txt: $domain" }
}
$dns = @()
foreach ($domain in $domains) {
    try {
        if (Test-PublicIPv4 $domain) { $ips = @($domain) } else {
            $ips = @(Resolve-DnsName -Name $domain -Type A -DnsOnly -NoHostsFile -ErrorAction Stop | Where-Object { $_.Type -eq 'A' -and (Test-PublicIPv4 $_.IPAddress) } | Select-Object -ExpandProperty IPAddress -Unique)
        }
        if ($ips.Count -eq 0) { throw 'No usable public IPv4 address returned.' }
        Write-Host "DNS      $domain -> $($ips -join ', ')"
    } catch {
        $ips = @($state.Dns | Where-Object { $_.Domain -eq $domain } | ForEach-Object { $_.IPs } | Where-Object { $_ })
        Write-Warning "DNS failed for $domain. Retaining last known addresses (if any). $($_.Exception.Message)"
    }
    $dns += [pscustomobject]@{ Domain = $domain; IPs = @($ips) }
}
$state.Dns = @($dns); Save-State
$desired = @($dns | ForEach-Object { $_.IPs } | Sort-Object -Unique | ForEach-Object {
    [pscustomobject]@{ Prefix = "$_/32"; Index = $gateway.Index; Gateway = $gateway.Gateway; Metric = $metric }
})
$desiredKeys = @($desired | ForEach-Object { Get-RouteKey $_ })
foreach ($r in @($state.Routes)) {
    if ((Get-RouteKey $r) -notin $desiredKeys) { Remove-OwnedRoute $r }
}
foreach ($r in $desired) {
    $key = Get-RouteKey $r
    $owned = @($state.Routes | Where-Object { (Get-RouteKey $_) -eq $key }).Count -gt 0
    $current = @(Get-MatchingRoute $r)
    if ($current.Count -gt 0) {
        if ($owned -and @($current | Where-Object { $_.RouteMetric -eq $metric }).Count -gt 0 -and @(Get-MatchingRoute $r 'PersistentStore').Count -eq 0) { Write-Host "KEEP     $($r.Prefix)"; continue }
        if ($owned) { $state.Routes = @($state.Routes | Where-Object { (Get-RouteKey $_) -ne $key }); Save-State }
        if ($AdoptExistingRoutes -and @($current | Where-Object { $_.RouteMetric -eq $metric }).Count -gt 0 -and @(Get-MatchingRoute $r 'PersistentStore').Count -eq 0) {
            $state.Routes = @($state.Routes) + $r; Save-State
            Write-Host "ADOPTED  $($r.Prefix)"
        } else { Write-Warning "Existing external route left untouched: $($r.Prefix)" }
        continue
    }
    New-NetRoute -DestinationPrefix $r.Prefix -InterfaceIndex $r.Index -NextHop $r.Gateway `
        -RouteMetric $metric -PolicyStore ActiveStore | Out-Null
    if (-not $owned) { $state.Routes = @($state.Routes) + $r; Save-State }
    Write-Host "ADDED    $($r.Prefix) via $($r.Gateway)"
}
Write-Host "Done. Managed routes: $(@($state.Routes).Count)"

} finally { $lock.Dispose() }
