# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: writes one JSON file and refuses an existing one.
#   Never: send anything but GET to the fixed path list; request clients, RADIUS profiles, vouchers, WiFi
#     broadcast details or single objects other than network, device and traffic matching list details; take the key from an argument, file or environment variable, or write it anywhere;
#     drop the secret-field removal, the masking or the certificate pin; produce JSON that differs from
#     unifi-export.sh.
# unifi-export.ps1: read-only export of a UniFi console's network setup for the Home Lab Starter Kit
# (docs mode). Windows PowerShell 5.1 and PowerShell 7; the Mac twin is unifi-export.sh and writes the same JSON.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File unifi-export.ps1 <console address[:port]> <output file>
#
# Asks for an API key at a hidden prompt (or reads one line from stdin when input is redirected).
# The key is never an argument, file or environment variable.
# GET only, against a fixed list of UniFi Network Integration API paths (/proxy/network/integration/v1):
# info, sites, and per site devices, networks, wifi/broadcasts, firewall/zones, firewall/policies,
# dns/policies, acl-rules, wans, vpn/servers, vpn/site-to-site-tunnels, traffic-matching-lists, switching/lags,
# switching/switch-stacks, switching/mc-lag-domains (every page), then the details of each network, device and
# traffic matching list (one GET per id taken from those lists, at most 500 per list).
# Clients, RADIUS profiles, vouchers, WiFi broadcast details and other single-object paths are never requested.
# Removes every field named like passphrase, password, psk, presharedKeys, secret, token, privateKey,
# credential, certificate or code (names of removed fields are listed), then masks runs of 40 or more
# token-like characters. The console's self-signed certificate is accepted for this run only:
# it is pinned at the first connection and its SHA-256 fingerprint goes into the output.
param([Parameter(Position = 0)][string]$Address, [Parameter(Position = 1)][string]$OutFile)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$Version = '1.1.0'
$Base = '/proxy/network/integration'
$SitePaths = @('devices', 'networks', 'wifi/broadcasts', 'firewall/zones', 'firewall/policies', 'dns/policies', 'acl-rules',
  'wans', 'vpn/servers', 'vpn/site-to-site-tunnels', 'traffic-matching-lists', 'switching/lags', 'switching/switch-stacks',
  'switching/mc-lag-domains')
$DetailPaths = @('networks', 'devices', 'traffic-matching-lists')
$Fields = '^(psk|presharedkeys?|code|certificates?|credentials?)$|secret|token|password|passphrase|privatekey'
$Token = '[A-Za-z0-9+=_-]{40,}'
$Page = 200
$MaxPages = 50
$MaxDetails = 500
$Uuid = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'

function Fail([string]$msg, [int]$rc) { [Console]::Error.WriteLine($msg); exit $rc }

if (-not $Address -or -not $OutFile) { Fail "usage: unifi-export.ps1 <console address[:port]> <output file>" 2 }
if ($Address -cnotmatch '^[A-Za-z0-9.-]+(:[0-9]{1,5})?$') { Fail "not an address: $Address" 2 }
$OutFile = [IO.Path]::GetFullPath($OutFile)
if (Test-Path -LiteralPath $OutFile) { Fail "output file exists already: $OutFile (move it away first)" 2 }

# ---- HTTP: one GET-only helper; the certificate seen at the first connection is pinned for the run
$cs = @'
using System;
using System.Net;
using System.Net.Http;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
public static class UnifiGet {
    static string pinned;
    static HttpClient client;
    static string Hex(byte[] b) { return BitConverter.ToString(SHA256.Create().ComputeHash(b)).Replace("-", "").ToLowerInvariant(); }
    public static string Fingerprint(string host, int port) {
        using (TcpClient tcp = new TcpClient()) {
            tcp.Connect(host, port);
            using (SslStream ssl = new SslStream(tcp.GetStream(), false, delegate { return true; })) {
                ssl.AuthenticateAsClient(host);
                pinned = Hex(new X509Certificate2(ssl.RemoteCertificate).RawData);
            }
        }
        HttpClientHandler h = new HttpClientHandler();
        h.AllowAutoRedirect = false;
        h.UseCookies = false;
        h.UseProxy = false;
        h.ServerCertificateCustomValidationCallback = delegate (HttpRequestMessage m, X509Certificate2 c, X509Chain ch, SslPolicyErrors e) {
            return c != null && Hex(c.RawData) == pinned;
        };
        client = new HttpClient(h);
        client.Timeout = TimeSpan.FromSeconds(30);
        return pinned;
    }
    // Returns "status\nbody"; status 0 means the connection failed (body holds the reason)
    public static string Get(string url, string key) {
        try {
            using (HttpRequestMessage req = new HttpRequestMessage(HttpMethod.Get, url)) {
                req.Headers.Add("X-API-KEY", key);
                req.Headers.Add("Accept", "application/json");
                using (HttpResponseMessage res = client.SendAsync(req).Result) {
                    return ((int)res.StatusCode).ToString() + "\n" + res.Content.ReadAsStringAsync().Result;
                }
            }
        } catch (Exception ex) {
            Exception x = ex; while (x.InnerException != null) { x = x.InnerException; }
            return "0\n" + x.Message;
        }
    }
}
'@
if ($PSVersionTable.PSEdition -eq 'Desktop') {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Add-Type -TypeDefinition $cs -ReferencedAssemblies System.Net.Http
} else { Add-Type -TypeDefinition $cs }

$hn = $Address; $port = 443
if ($Address -match '^(.*):([0-9]+)$') { $hn = $Matches[1]; $port = [int]$Matches[2] }
try { $fp = [UnifiGet]::Fingerprint($hn, $port) } catch { Fail "no TLS connection to ${hn}:$port" 1 }
Write-Output "Console $Address, certificate SHA-256 $fp"

# ---- key: hidden prompt, or one line from stdin when input is redirected
if ([Console]::IsInputRedirected) { $key = [Console]::In.ReadLine() }
else {
  $sec = Read-Host -AsSecureString 'API key (input hidden)'
  $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try { $key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}
if ($null -eq $key -or $key -cnotmatch '^[A-Za-z0-9._~+/=-]{16,512}$') { Fail 'that does not look like an API key' 2 }

function Get-Api([string]$path, [string]$query) {
  $url = "https://$Address$Base$path"; if ($query) { $url += "?$query" }
  $r = [UnifiGet]::Get($url, $script:key)
  $i = $r.IndexOf("`n")
  return @{ Status = [int]$r.Substring(0, $i); Body = $r.Substring($i + 1) }
}

# Status-Of: $null for 200; otherwise the {status} object for the endpoint (or stops the run)
function Status-Of($r) {
  switch ($r.Status) {
    200 { return $null }
    401 { Fail 'the console rejected the API key (HTTP 401)' 1 }
    403 { return [ordered]@{ status = 'no permission (HTTP 403)' } }
    404 { return [ordered]@{ status = 'not available on this version' } }
    0 { Fail ('connection failed: ' + $r.Body.Substring(0, [Math]::Min(200, $r.Body.Length))) 1 }
  }
  return [ordered]@{ status = "error HTTP $($r.Status)" }
}

function Get-List([string]$path) {
  $items = New-Object System.Collections.Generic.List[object]
  $off = 0; $n = 0; $total = 0
  while ($true) {
    $r = Get-Api $path "offset=$off&limit=$Page"
    $bad = Status-Of $r
    if ($null -ne $bad) { return $bad }
    try { $p = $r.Body | ConvertFrom-Json } catch { $p = $null }
    $isPage = $p -is [Management.Automation.PSCustomObject] -and @($p.PSObject.Properties | ForEach-Object { $_.Name }) -contains 'data' -and
      @($p.PSObject.Properties | ForEach-Object { $_.Name }) -contains 'totalCount' -and ($p.data -is [array]) -and ($p.totalCount -is [ValueType])
    if (-not $isPage) { return [ordered]@{ status = 'unexpected answer (not a page)' } }
    foreach ($x in $p.data) { $items.Add($x) }
    $total = $p.totalCount
    $cnt = @($p.data).Count
    $off += $cnt; $n++
    if ($off -ge $total -or $cnt -eq 0 -or $n -ge $MaxPages) { break }
  }
  return [ordered]@{ status = 'ok'; totalCount = $total; items = $items.ToArray() }
}

# Get-Details: one GET per id of an ok list, into one {status,totalCount,items} object
function Get-Details([string]$path, $list) {
  if ($list.status -ne 'ok') { return [ordered]@{ status = 'list not available' } }
  if (@($list.items).Count -gt $MaxDetails) { return [ordered]@{ status = "more than $MaxDetails items, details skipped" } }
  $items = New-Object System.Collections.Generic.List[object]
  foreach ($x in $list.items) {
    $id = $null
    if ($x -is [Management.Automation.PSCustomObject] -and @($x.PSObject.Properties | ForEach-Object { $_.Name }) -contains 'id') { $id = $x.id }
    if ($id -isnot [string] -or $id -cnotmatch $Uuid) { return [ordered]@{ status = 'unexpected id in the list' } }
    $r = Get-Api "$path/$id" ''
    $bad = Status-Of $r
    if ($null -ne $bad) { return $bad }
    try { $d = $r.Body | ConvertFrom-Json } catch { $d = $null }
    if ($d -isnot [Management.Automation.PSCustomObject]) { return [ordered]@{ status = 'unexpected answer (not an object)' } }
    $items.Add($d)
  }
  return [ordered]@{ status = 'ok'; totalCount = $items.Count; items = $items.ToArray() }
}

# ---- info
$r = Get-Api '/v1/info' ''
switch ($r.Status) {
  200 { }
  401 { Fail 'the console rejected the API key (HTTP 401)' 1 }
  0 { Fail ('connection failed: ' + $r.Body.Substring(0, [Math]::Min(200, $r.Body.Length))) 1 }
  default { Fail "/v1/info answered HTTP $($r.Status): is this a UniFi console with Network 9.4 or later?" 1 }
}
try { $info = $r.Body | ConvertFrom-Json } catch { Fail '/v1/info is not JSON' 1 }
if ($info -isnot [Management.Automation.PSCustomObject]) { Fail '/v1/info is not JSON' 1 }

# ---- sites and per-site lists
$sites = Get-List '/v1/sites'
if ($sites.status -ne 'ok') { Fail "could not list sites: $($sites.status)" 1 }
function Show-Status([string]$sid, [string]$k, $e) {
  $msg = if ($e.status -eq 'ok') { "ok, $($e.totalCount) item(s)" } else { $e.status }
  Write-Output ('   site {0}  {1,-27} {2}' -f $sid.Substring(0, 8), $k, $msg)
}
$all = New-Object System.Collections.Generic.List[object]
foreach ($s in $sites.items) {
  $sid = $s.id
  if ($sid -isnot [string] -or $sid -cnotmatch $Uuid) {
    [Console]::Error.WriteLine('skipping a site with an unexpected id'); continue
  }
  $eps = [ordered]@{}
  foreach ($p in $SitePaths) { $eps[$p] = Get-List "/v1/sites/$sid/$p"; Show-Status $sid $p $eps[$p] }
  foreach ($p in $DetailPaths) { $k = "$p/{id}"; $eps[$k] = Get-Details "/v1/sites/$sid/$p" $eps[$p]; Show-Status $sid $k $eps[$k] }
  $all.Add([ordered]@{ site = $s; endpoints = $eps })
}
$key = $null

# ---- remove secret fields (names listed), mask long tokens
$removed = New-Object 'System.Collections.Generic.SortedSet[string]' ([StringComparer]::Ordinal)
function Clean($v, [string]$path) {
  if ($null -eq $v) { return $null }
  if ($v -is [string]) { return [regex]::Replace($v, $Token, '[masked]') }
  if ($v -is [Management.Automation.PSCustomObject] -or $v -is [Collections.IDictionary]) {
    $o = [ordered]@{}
    # assignments inside the branches: an if-expression would unwrap a one-item array
    if ($v -is [Collections.IDictionary]) { $names = @($v.Keys) } else { $names = @($v.PSObject.Properties | ForEach-Object { $_.Name }) }
    foreach ($k in $names) {
      if ($v -is [Collections.IDictionary]) { $child = $v[$k] } else { $child = $v.$k }
      $p = if ($path) { "$path.$k" } else { $k }
      if ($k -match $Fields) { [void]$script:removed.Add($p); continue }
      $o[$k] = Clean $child $p
    }
    return $o
  }
  if ($v -is [Collections.IEnumerable]) {
    $l = New-Object System.Collections.Generic.List[object]
    foreach ($x in $v) { $l.Add((Clean $x "$path[]")) }
    return , $l.ToArray()
  }
  return $v
}
$clean = Clean ([ordered]@{ info = $info; sites = $all.ToArray() }) ''
$out = [ordered]@{
  tool = 'unifi-export'; version = $Version; generated = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
  console = [ordered]@{ address = $Address; certificateSha256 = $fp; applicationVersion = $(if ($clean.info.Contains('applicationVersion')) { $clean.info['applicationVersion'] } else { $null }) }
  info = $clean.info; sites = $clean.sites; removedFields = @($removed)
}
$json = ConvertTo-Json -InputObject $out -Depth 64
[IO.File]::WriteAllText($OutFile, $json, (New-Object System.Text.UTF8Encoding($false)))
$items = 0; foreach ($s in $all) { foreach ($e in $s.endpoints.Values) { if ($e.status -eq 'ok') { $items += $e.totalCount } } }
Write-Output "Written: $OutFile ($items items, $($removed.Count) secret field name(s) removed)"
Write-Output 'Nothing was changed on the console. Delete the API key in the UniFi console now.'
