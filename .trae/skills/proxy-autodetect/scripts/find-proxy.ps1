[CmdletBinding()]
param(
    [int]$TimeoutSec = 4,
    [switch]$SkipVerify
)

$ErrorActionPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Normalize-Proxy {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $v = $Value.Trim()
    if ($v -match '^\d{1,3}(\.\d{1,3}){3}:\d+$' -or $v -match '^[^:]+:\d+$') {
        $v = 'http://' + $v
    }
    return $v.TrimEnd('/')
}

function Redact-Proxy {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $Value }
    return ($Value -replace '://[^/@]+@', '://***:***@')
}

function Get-EnvEntry {
    param([string]$Name)
    $p = [Environment]::GetEnvironmentVariable($Name, 'Process')
    if (-not [string]::IsNullOrWhiteSpace($p)) { return [PSCustomObject]@{ value = $p; source = 'process' } }
    $u = [Environment]::GetEnvironmentVariable($Name, 'User')
    if (-not [string]::IsNullOrWhiteSpace($u)) { return [PSCustomObject]@{ value = $u; source = 'user' } }
    $m = [Environment]::GetEnvironmentVariable($Name, 'Machine')
    if (-not [string]::IsNullOrWhiteSpace($m)) { return [PSCustomObject]@{ value = $m; source = 'machine' } }
    return $null
}

function Get-WinInetProxy {
    $result = [PSCustomObject]@{
        enabled       = $false
        server        = $null
        proxy         = $null
        autoConfigUrl = $null
        override      = $null
    }
    try {
        $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        $props = Get-ItemProperty -Path $key -ErrorAction Stop
        $result.enabled = [bool]$props.ProxyEnable
        $result.server = [string]$props.ProxyServer
        $result.autoConfigUrl = [string]$props.AutoConfigURL
        $result.override = [string]$props.ProxyOverride

        if ($result.enabled -and $result.server) {
            $server = $result.server
            if ($server -match 'https=([^;]+)') {
                $result.proxy = Normalize-Proxy $Matches[1]
            } elseif ($server -match 'http=([^;]+)') {
                $result.proxy = Normalize-Proxy $Matches[1]
            } else {
                $result.proxy = Normalize-Proxy $server
            }
        }
    } catch { }
    return $result
}

function Get-WinHttpProxy {
    $result = [PSCustomObject]@{ enabled = $false; server = $null; proxy = $null }
    $netsh = Join-Path $env:SystemRoot 'System32\netsh.exe'
    if (-not (Test-Path $netsh)) { return $result }
    $output = & $netsh winhttp show proxy 2>$null | Out-String
    if ($output -notmatch 'Direct access|直接访问') {
        $server = $null
        if ($output -match 'Proxy Server\(s\)\s*:\s*(\S+)') {
            $server = $Matches[1]
        } elseif ($output -match '(\d{1,3}(\.\d{1,3}){3}:\d+)') {
            $server = $Matches[1]
        }
        if ($server) {
            $result.enabled = $true
            $result.server = $server
            $result.proxy = Normalize-Proxy $server
        }
    }
    return $result
}

function Get-GitProxy {
    $result = [PSCustomObject]@{ http = $null; https = $null }
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { return $result }
    $http = & git config --global --get http.proxy 2>$null | Select-Object -First 1
    $https = & git config --global --get https.proxy 2>$null | Select-Object -First 1
    $result.http = Normalize-Proxy $http
    $result.https = Normalize-Proxy $https
    return $result
}

function Get-ListeningPorts {
    param([int[]]$Ports)
    $found = @()
    $tcp = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue
    if ($tcp) {
        foreach ($conn in $tcp) {
            if ($Ports -contains $conn.LocalPort) {
                if ($conn.LocalAddress -in @('127.0.0.1', '0.0.0.0', '::', '::1')) {
                    $found += $conn.LocalPort
                }
            }
        }
    } else {
        $lines = netstat -ano | Select-String 'LISTENING'
        foreach ($line in $lines) {
            if ($line.Line -match ':(\d+)\s') {
                $port = [int]$Matches[1]
                if ($Ports -contains $port) { $found += $port }
            }
        }
    }
    return ($found | Sort-Object -Unique)
}

$commonPorts = @(7890, 7891, 7892, 7893, 7897, 1080, 1081, 10808, 10809, 10810, 2080, 6152, 8080, 8888, 9910, 20171, 20172, 33210)
$socksPorts = @(1080, 10808)

$envEntries = [ordered]@{}
foreach ($name in @('HTTP_PROXY', 'HTTPS_PROXY', 'ALL_PROXY', 'NO_PROXY')) {
    $entry = Get-EnvEntry $name
    if ($entry) { $envEntries[$name] = $entry }
}

$wininet = Get-WinInetProxy
$winhttp = Get-WinHttpProxy
$gitProxy = Get-GitProxy

$processes = @(
    Get-Process |
        Where-Object { $_.ProcessName -match 'clash|mihomo|verge|v2ray|sing-box|nekoray|shadowsocks|trojan' } |
        Select-Object -ExpandProperty ProcessName -Unique
)

$candidates = New-Object System.Collections.ArrayList

function Add-Candidate {
    param([string]$Proxy, [string]$Source)
    $normalized = Normalize-Proxy $Proxy
    if ([string]::IsNullOrWhiteSpace($normalized)) { return }
    foreach ($item in $candidates) {
        if ($item.proxy -eq $normalized) { return }
    }
    [void]$candidates.Add([PSCustomObject]@{
        proxy    = $normalized
        display  = Redact-Proxy $normalized
        source   = $Source
        verified = $false
        status   = $null
        target   = $null
    })
}

foreach ($name in $envEntries.Keys) {
    if ($name -eq 'NO_PROXY') { continue }
    Add-Candidate $envEntries[$name].value ("env:{0} ({1})" -f $name, $envEntries[$name].source)
}
if ($wininet.proxy) { Add-Candidate $wininet.proxy 'wininet:system-proxy' }
if ($winhttp.proxy) { Add-Candidate $winhttp.proxy 'winhttp:system-proxy' }
if ($gitProxy.http) { Add-Candidate $gitProxy.http 'git:global-http' }
if ($gitProxy.https) { Add-Candidate $gitProxy.https 'git:global-https' }

foreach ($port in (Get-ListeningPorts $commonPorts)) {
    if ($socksPorts -contains $port) {
        Add-Candidate ("socks5h://127.0.0.1:{0}" -f $port) ("listening:{0}" -f $port)
    } else {
        Add-Candidate ("http://127.0.0.1:{0}" -f $port) ("listening:{0}" -f $port)
    }
}

$testUrls = @(
    'https://github.com',
    'https://registry.npmjs.org',
    'https://www.gstatic.com/generate_204'
)

if (-not $SkipVerify) {
    foreach ($candidate in $candidates) {
        foreach ($url in $testUrls) {
            try {
                $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
                if ($curl) {
                    $code = & curl.exe -s -o NUL -w '%{http_code}' --max-time $TimeoutSec -x $candidate.proxy $url
                    if ($code -match '^[23]\d\d$') {
                        $candidate.verified = $true
                        $candidate.status = [int]$code
                        $candidate.target = $url
                        break
                    }
                } else {
                    $response = Invoke-WebRequest -Uri $url -Proxy $candidate.proxy -TimeoutSec $TimeoutSec -UseBasicParsing -Method Get
                    if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 400) {
                        $candidate.verified = $true
                        $candidate.status = $response.StatusCode
                        $candidate.target = $url
                        break
                    }
                }
            } catch { }
        }
        if ($candidate.verified) { break }
    }
}

$recommended = $null
foreach ($candidate in $candidates) {
    if ($candidate.verified) {
        $recommended = $candidate
        break
    }
}
$notes = @(
    'Only probes loopback addresses and a fixed list of common ports; no LAN scanning.',
    'AutoConfigURL/PAC is reported, not executed.',
    'Does not write system proxy, registry, or global Git config.'
)

$result = [PSCustomObject]@{
    timestamp   = (Get-Date).ToString('o')
    environment = [PSCustomObject]@{
        HTTP_PROXY  = if ($envEntries.Contains('HTTP_PROXY')) { Redact-Proxy $envEntries['HTTP_PROXY'].value } else { $null }
        HTTPS_PROXY = if ($envEntries.Contains('HTTPS_PROXY')) { Redact-Proxy $envEntries['HTTPS_PROXY'].value } else { $null }
        ALL_PROXY   = if ($envEntries.Contains('ALL_PROXY')) { Redact-Proxy $envEntries['ALL_PROXY'].value } else { $null }
        NO_PROXY    = if ($envEntries.Contains('NO_PROXY')) { $envEntries['NO_PROXY'].value } else { $null }
    }
    wininet     = $wininet
    winhttp     = $winhttp
    git         = $gitProxy
    processes   = $processes
    candidates  = $candidates
    recommended = if ($recommended) {
        [PSCustomObject]@{
            proxy    = $recommended.proxy
            display  = $recommended.display
            source   = $recommended.source
            target   = $recommended.target
            status   = $recommended.status
            verified = $true
        }
    } else { $null }
    notes       = $notes
}

$result | ConvertTo-Json -Depth 6
