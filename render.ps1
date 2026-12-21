# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: renders Kit\pi, Kit\pc and the vault notes in place.
#   Never: run before Kit\source matches Kit\KIT-SHA256SUMS; accept a site.conf value outside its
#     pattern; write outside the Home Lab folder; produce output that differs from render.sh.
# render.ps1: fill the {{PLACEHOLDERS}} of the Home Lab Starter Kit from site.conf (Windows PowerShell 5.1).
# Same result as render.sh on macOS/Linux. Run it in a normal (not admin) PowerShell:
#   powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\<vault>\Home Lab\Kit\source\render.ps1"
# Options: -Vault <Home Lab folder> (default: two folders above this script), -Conf <file> (default:
# <vault>\Transfer\site.conf), -KitOnly (render Kit\pi and Kit\pc only, leave the vault notes alone).
# Steps: verify Kit\source against Kit\KIT-SHA256SUMS, validate site.conf, render Kit\source into
# Kit\pi (stacks for the Pi, SHA256SUMS, pi.tgz) and Kit\pc (PC scripts, SHA256SUMS), render the
# vault notes in place (once), refuse leftover placeholders. Line endings stay LF; files are UTF-8 without BOM.
param(
  [string]$Vault = "",
  [string]$Conf = "",
  [switch]$KitOnly
)
$ErrorActionPreference = "Stop"
Set-StrictMode -Version 2.0
function Fail([string]$m) { throw "ERROR: $m" }
function P([string]$a, [string]$b) { return [IO.Path]::Combine($a, $b) }
function HashOf([string]$f) { return (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLower() }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$sep = [string][IO.Path]::DirectorySeparatorChar
if ($env:OS -eq "Windows_NT") { $tarExe = P $env:SystemRoot "System32\tar.exe" } else { $tarExe = "tar" }

if ($Vault -eq "") { $Vault = [IO.Path]::GetFullPath((P (P $PSScriptRoot "..") "..")) } else { $Vault = [IO.Path]::GetFullPath($Vault) }
if ($Conf -eq "") { $Conf = P (P $Vault "Transfer") "site.conf" }
$Kit = P $Vault "Kit"; $Src = P $Kit "source"
if (-not (Test-Path -LiteralPath (P $Src "stacks")) -or -not (Test-Path -LiteralPath (P $Src "windows")) -or -not (Test-Path -LiteralPath (P $Src "mac"))) { Fail "$Src\stacks, $Src\windows or $Src\mac missing" }
if (-not (Test-Path -LiteralPath $Conf)) { Fail "$Conf not found (Claude writes it in Phase 1 from Kit\source\site.conf.example)" }

Write-Host "== Verify Kit\source against Kit\KIT-SHA256SUMS"
$sumsFile = P $Kit "KIT-SHA256SUMS"
if (-not (Test-Path -LiteralPath $sumsFile)) { Fail "$sumsFile missing" }
$n = 0
foreach ($l in [IO.File]::ReadAllLines($sumsFile)) {
  if ($l -notmatch '^([0-9a-f]{64})  (\./.+)$') { continue }
  $h = $Matches[1]; $p = $Matches[2]
  if (-not $p.StartsWith("./Kit/source/")) { continue }
  $f = P $Vault ($p.Substring(2) -replace '/', $sep)
  if (-not (Test-Path -LiteralPath $f)) { Fail "missing: $p" }
  if ((HashOf $f) -ne $h) { Fail "changed since packing: $p (stop: compare with the published hashes)" }
  $n++
}
if ($n -eq 0) { Fail "no Kit/source entries in KIT-SHA256SUMS" }
Write-Host "   $n files OK. SHA-256 of KIT-SHA256SUMS: $(HashOf $sumsFile)"

Write-Host "== Read and check $Conf"
$keys = @("MODE","MODULES","PI_HOST","PI_USER","PI_IP","LAN_CIDR","CLIENT_IP","CLIENT_IP_HELD","ADMIN_IPS","ROUTER_IP","ROUTER_NAME","ROUTER_KIND","ROUTER_CHANGES","DHCP_POOL","MCP_SUBNET","CLAUDE_HA_UID","TZ","PC_OS","PC_USER","VAULT","VAULT_PATH","OWNER","OP_VAULT","HA_BACKUP_TIME","PIHOLE_CONTAINER","HA_CONTAINER","HA_CONFIG")
$Vals = @{}; foreach ($k in $keys) { $Vals[$k] = "" }
foreach ($raw in [IO.File]::ReadAllLines($Conf)) {
  $line = ($raw -replace '(^|\s)#.*$', '').Trim()
  if ($line -eq "") { continue }
  $i = $line.IndexOf("=")
  if ($i -lt 1) { Fail "site.conf: cannot read line: $line" }
  $k = $line.Substring(0, $i); $val = $line.Substring($i + 1)
  if ($keys -notcontains $k) { Fail "site.conf: unknown key $k" }
  if ($val -match '[''"`$\\&#|]') { Fail "site.conf: $k contains a character that is not allowed" }
  $Vals[$k] = $val
}
$ipRe = '^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])$'
function Check([string]$k, [string]$re, [string]$hint = "") {
  if ($Vals[$k] -cnotmatch $re) { if ($hint) { Fail "$k='$($Vals[$k])' is not valid ($hint)" } else { Fail "$k='$($Vals[$k])' is not valid" } }
}
Check "PI_HOST" '^[a-z][a-z0-9-]{0,30}$' "lowercase letters, digits, -"
Check "PI_USER" '^[a-z_][a-z0-9_-]{0,30}$' "lowercase"
Check "PI_IP" $ipRe; Check "CLIENT_IP" $ipRe; Check "ROUTER_IP" $ipRe
Check "LAN_CIDR" '^[0-9.]+/(8|9|[12][0-9]|30)$'
Check "CLIENT_IP_HELD" '^(reservation|static)$' "reservation or static"
Check "ROUTER_NAME" '^[A-Za-z0-9][A-Za-z0-9 ._!+()-]{0,39}$' "the name the household uses for the router: letters, digits, spaces, . _ ! + ( ) -"
Check "ROUTER_KIND" '^(fritzbox|other)$' "fritzbox or other"
Check "ROUTER_CHANGES" '^(yes|no)$' "yes or no"
$poolRe = '^' + $ipRe.Trim('^', '$') + '-' + $ipRe.Trim('^', '$') + '$'
if ($Vals["DHCP_POOL"] -ne "") { Check "DHCP_POOL" $poolRe "first and last address of the router's DHCP range, like 192.168.178.20-192.168.178.200, or leave it empty" }
Check "MCP_SUBNET" '^172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.0/24$' "172.16-31.x.0/24"
Check "CLAUDE_HA_UID" '^[1-9][0-9]{2}$' "three digits"
Check "TZ" '^[A-Za-z_]+/[A-Za-z_]+(/[A-Za-z_]+)?$'
Check "PC_OS" '^(windows|macos)$' "windows or macos"
Check "PC_USER" '^[A-Za-z0-9._-]{1,40}$'
Check "VAULT" '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$' "letters, digits, spaces, . _ -"
Check "VAULT_PATH" '^([A-Za-z]:)?(/[A-Za-z0-9 ._~-]+)+$' "the vault folder's full path with forward slashes, like C:/Users/<name>/<vault> or /Users/<name>/<vault>"
if (("/" + $Vals["VAULT_PATH"] + "/").Contains("/./") -or ("/" + $Vals["VAULT_PATH"] + "/").Contains("/../")) { Fail "VAULT_PATH='$($Vals['VAULT_PATH'])' is not valid (no . or .. in the path)" }
if ($Vals["VAULT_PATH"].Length -gt 200) { Fail "VAULT_PATH is longer than 200 characters" }
Check "OWNER" '^[A-Za-z][A-Za-z .-]{0,39}$' "plain letters"
Check "OP_VAULT" '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$'
Check "HA_BACKUP_TIME" '^([01][0-9]|2[0-3]):[0-5][0-9]$' "HH:MM"
Check "PIHOLE_CONTAINER" '^[a-zA-Z0-9][a-zA-Z0-9_.-]{1,62}$' "a container name"
Check "HA_CONTAINER" '^[a-zA-Z0-9][a-zA-Z0-9_.-]{1,62}$' "a container name"
Check "HA_CONFIG" '^(/[A-Za-z0-9._-]+)+$' "an absolute path"
if (("/" + $Vals["HA_CONFIG"] + "/").Contains("/./") -or ("/" + $Vals["HA_CONFIG"] + "/").Contains("/../")) { Fail "HA_CONFIG='$($Vals['HA_CONFIG'])' is not valid (no . or .. in the path)" }
if ($Vals["HA_CONFIG"].Length -gt 200) { Fail "HA_CONFIG is longer than 200 characters" }
Check "MODE" '^(new|adopt|docs)$' "new, adopt or docs"
if ($Vals["MODE"] -ceq "docs") { Fail "MODE=docs needs no site.conf and no rendering: docs mode starts in Setup/01 Start, step 1.4a" }
# Modules: known names, no duplicates, dependencies met. Same rules and messages as render.sh.
$allModules = @("vault","admin","pi-base","router","pihole","ha","claude-ha","reports","backups","harden-pc")
$mods = @($Vals["MODULES"].Split(" ", [StringSplitOptions]::RemoveEmptyEntries))
$Vals["MODULES"] = $mods -join " "
if ($mods.Count -eq 0) { Fail "MODULES is empty" }
$seen = @()
foreach ($m in $mods) {
  if ($allModules -cnotcontains $m) { Fail "MODULES: unknown module $m (known: $($allModules -join ' '))" }
  if ($seen -ccontains $m) { Fail "MODULES: $m is listed twice" }
  $seen += $m
}
function Need([string]$m, [string]$req) { if (($mods -ccontains $m) -and ($mods -cnotcontains $req)) { Fail "MODULES: $m needs $req" } }
Need "admin" "vault"; Need "pi-base" "admin"; Need "router" "vault"; Need "pihole" "pi-base"; Need "ha" "pi-base"
Need "claude-ha" "ha"; Need "claude-ha" "admin"; Need "reports" "pi-base"; Need "reports" "admin"; Need "backups" "pi-base"; Need "harden-pc" "admin"
if (($mods -ccontains "backups") -and ($mods -cnotcontains "pihole") -and ($mods -cnotcontains "ha")) { Fail "MODULES: backups needs pihole or ha" }
foreach ($m in @("vault","admin","pi-base","harden-pc")) { if ($mods -cnotcontains $m) { Fail "MODULES: MODE=$($Vals['MODE']) needs $m" } }
if (($mods -ccontains "router") -and ($Vals["ROUTER_CHANGES"] -ceq "no")) { Fail "MODULES: router changes the router's settings, but ROUTER_CHANGES=no (leave the router module out, or set ROUTER_CHANGES=yes)" }
$kitName = Split-Path -Leaf $Vault; $vaultName = Split-Path -Leaf (Split-Path -Parent $Vault)
if ($kitName -cne "Home Lab") { Fail "the kit folder must be called Home Lab, not $kitName" }
if ($vaultName -cne $Vals["VAULT"]) { Fail "VAULT=$($Vals['VAULT']), but the Home Lab folder is inside $($vaultName): VAULT must be the name of the vault folder that holds Home Lab" }
$vpLast = $Vals["VAULT_PATH"].Substring($Vals["VAULT_PATH"].LastIndexOf("/") + 1)
if ($vpLast -cne $Vals["VAULT"]) { Fail "VAULT=$($Vals['VAULT']), but VAULT_PATH ends in $($vpLast): VAULT must be the last folder of VAULT_PATH" }
if ($Vals["PC_OS"] -ceq "windows") {
  if ($Vals["VAULT_PATH"] -cnotmatch '^[A-Za-z]:/') { Fail "PC_OS=windows needs VAULT_PATH with a drive letter, like C:/Users/$($Vals['PC_USER'])/$($Vals['VAULT'])" }
} else {
  if (-not $Vals["VAULT_PATH"].StartsWith("/")) { Fail "PC_OS=macos needs VAULT_PATH as a full Mac path, like /Users/$($Vals['PC_USER'])/$($Vals['VAULT'])" }
}
# The full path can only be compared on the admin computer itself: Windows here, a Mac in render.sh.
# Rendering for another system (a helper preparing the kit, the tests) skips the comparison and says so.
if ($env:OS -eq "Windows_NT" -and $Vals["PC_OS"] -ceq "windows") {
  $vaultDir = Split-Path -Parent $Vault
  if ([IO.Path]::GetFullPath($Vals["VAULT_PATH"]).TrimEnd('\') -ine $vaultDir.TrimEnd('\')) { Fail "VAULT_PATH=$($Vals['VAULT_PATH']), but the Home Lab folder is in $($vaultDir): VAULT_PATH must be the folder that holds Home Lab" }
  $loc = "checked"
} else { $loc = "not checked on this system" }
if ($Vals["CLAUDE_HA_UID"] -eq "999") { Fail "CLAUDE_HA_UID must not be 999 (mcpuser in the ha-mcp image)" }
if (@("claude-ha","claude-ro","root","pi") -contains $Vals["PI_USER"]) { Fail "PI_USER must not be $($Vals['PI_USER'])" }
if ($Vals["MCP_SUBNET"].StartsWith("172.17.")) { Fail "172.17.0.0/16 is Docker's default bridge" }
if ($Vals["PI_IP"] -eq $Vals["CLIENT_IP"]) { Fail "PI_IP and CLIENT_IP are the same" }
if ($Vals["PI_IP"] -eq $Vals["ROUTER_IP"]) { Fail "PI_IP and ROUTER_IP are the same" }
if ($Vals["CLIENT_IP"] -eq $Vals["ROUTER_IP"]) { Fail "CLIENT_IP and ROUTER_IP are the same" }
function IpToN([string]$ip) { $o = $ip.Split("."); return ([uint64]$o[0] -shl 24) + ([uint64]$o[1] -shl 16) + ([uint64]$o[2] -shl 8) + [uint64]$o[3] }
$net = $Vals["LAN_CIDR"].Split("/")[0]; $bits = [int]$Vals["LAN_CIDR"].Split("/")[1]
if ($net -notmatch $ipRe) { Fail "LAN_CIDR network address is not valid" }
$mask = ([uint64]4294967295 -shl (32 - $bits)) -band [uint64]4294967295
$netN = (IpToN $net) -band $mask
foreach ($k in @("PI_IP","CLIENT_IP","ROUTER_IP")) {
  if (((IpToN $Vals[$k]) -band $mask) -ne $netN) { Fail "$k $($Vals[$k]) is not inside LAN_CIDR $($Vals['LAN_CIDR'])" }
}
# ADMIN_IPS is optional: fixed addresses of further admin computers. The admin user may log in over SSH
# from CLIENT_IP and from these, nowhere else (AllowUsers in 10-hardening.conf).
$adminIps = @($Vals["ADMIN_IPS"].Split(" ", [StringSplitOptions]::RemoveEmptyEntries))
$Vals["ADMIN_IPS"] = $adminIps -join " "
$adminAllow = "$($Vals['PI_USER'])@$($Vals['CLIENT_IP'])"; $seenIps = @($Vals["CLIENT_IP"])
foreach ($a in $adminIps) {
  if ($a -cnotmatch $ipRe) { Fail "ADMIN_IPS: '$a' is not an IPv4 address (the fixed addresses of further admin computers, space-separated, or leave it empty)" }
  if ($seenIps -ccontains $a) { Fail "ADMIN_IPS: $a is listed twice or equals CLIENT_IP (CLIENT_IP is always allowed)" }
  if ($a -ceq $Vals["PI_IP"] -or $a -ceq $Vals["ROUTER_IP"]) { Fail "ADMIN_IPS: $a is PI_IP or ROUTER_IP" }
  if (((IpToN $a) -band $mask) -ne $netN) { Fail "ADMIN_IPS $a is not inside LAN_CIDR $($Vals['LAN_CIDR'])" }
  $seenIps += $a; $adminAllow += " $($Vals['PI_USER'])@$a"
}
if ($adminIps.Count -gt 4) { Fail "ADMIN_IPS: more than 4 addresses" }
# DHCP_POOL is optional: without it the renderer cannot compare the fixed addresses with the pool
$poolNote = "DHCP pool: not given, fixed addresses not compared with it"; $poolWarn = @()
$rPool = "TODO"
if ($Vals["DHCP_POOL"] -ne "") {
  $p1 = $Vals["DHCP_POOL"].Split("-")[0]; $p2 = $Vals["DHCP_POOL"].Split("-")[1]; $n1 = IpToN $p1; $n2 = IpToN $p2
  if ($n1 -gt $n2) { Fail "DHCP_POOL=$($Vals['DHCP_POOL']): the first address is after the last" }
  foreach ($a in @($p1, $p2)) { if (((IpToN $a) -band $mask) -ne $netN) { Fail "DHCP_POOL address $a is not inside LAN_CIDR $($Vals['LAN_CIDR'])" } }
  $poolNote = "DHCP pool: $($Vals['DHCP_POOL'])"
  foreach ($k in @("PI_IP","CLIENT_IP")) {
    $kn = IpToN $Vals[$k]
    if ($kn -ge $n1 -and $kn -le $n2) { $poolWarn += "   WARNING: $k $($Vals[$k]) is inside DHCP_POOL $($Vals['DHCP_POOL']): a fixed address belongs outside the pool (step 1.5), or record why it stays" }
  }
  foreach ($a in $adminIps) {
    $kn = IpToN $a
    if ($kn -ge $n1 -and $kn -le $n2) { $poolWarn += "   WARNING: ADMIN_IPS $a is inside DHCP_POOL $($Vals['DHCP_POOL']): a fixed address belongs outside the pool (step 1.5), or record why it stays" }
  }
  $kn = IpToN $Vals["ROUTER_IP"]
  if ($kn -ge $n1 -and $kn -le $n2) { Fail "ROUTER_IP $($Vals['ROUTER_IP']) is inside DHCP_POOL $($Vals['DHCP_POOL'])" }
  $rPool = $Vals["DHCP_POOL"]
}
if (((IpToN $Vals["MCP_SUBNET"].Split("/")[0]) -band $mask) -eq $netN) { Fail "MCP_SUBNET overlaps the home network" }
# Containers: MODE=new creates them with the kit's names; adopt describes the existing ones
if ($Vals["PIHOLE_CONTAINER"] -ceq $Vals["HA_CONTAINER"]) { Fail "PIHOLE_CONTAINER and HA_CONTAINER are the same" }
foreach ($k in @("PIHOLE_CONTAINER","HA_CONTAINER")) { if ($Vals[$k] -ceq "ha-mcp") { Fail "$k must not be ha-mcp (the kit's ha-mcp container)" } }
if ($Vals["MODE"] -ceq "new") {
  if ($Vals["PIHOLE_CONTAINER"] -cne "pihole") { Fail "MODE=new needs PIHOLE_CONTAINER=pihole (the kit's container name)" }
  if ($Vals["HA_CONTAINER"] -cne "homeassistant") { Fail "MODE=new needs HA_CONTAINER=homeassistant (the kit's container name)" }
  if ($Vals["HA_CONFIG"] -cne "/home/$($Vals['PI_USER'])/stacks/homeassistant/config") { Fail "MODE=new needs HA_CONFIG=/home/$($Vals['PI_USER'])/stacks/homeassistant/config (the kit's folder)" }
}
# Adopt, this kit version: the Teleporter export, pi-report and the pull scripts still use the kit's names
if ($Vals["MODE"] -ceq "adopt") {
  if (($mods -ccontains "pihole") -and ($Vals["PIHOLE_CONTAINER"] -cne "pihole")) { Fail "MODE=adopt: an adopted Pi-hole container must be named pihole in this kit version (its export script uses that name)" }
  if (($mods -ccontains "ha") -and (($mods -ccontains "reports") -or ($mods -ccontains "backups")) -and ($Vals["HA_CONFIG"] -cne "/home/$($Vals['PI_USER'])/stacks/homeassistant/config")) { Fail "MODE=adopt: HA_CONFIG outside the kit's folder works with reports or backups only in a later kit version (their scripts use the kit's folder)" }
}
$Vals["TODAY"] = (Get-Date -Format "yyyy-MM-dd")
$kv = P $Kit "VERSION"
$Vals["KIT_VERSION"] = if (Test-Path -LiteralPath $kv) { ([IO.File]::ReadAllText($kv) -replace '[\s]', '') } else { "" }
if ($Vals["KIT_VERSION"] -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta|rc)\.[0-9]+)?$') { Fail "Kit\VERSION missing or not a version: the kit is incomplete (check step 1.2)" }
Write-Host "   all values valid; modules: $($Vals['MODULES'])"
Write-Host "   vault location: $loc"
Write-Host "   $poolNote"
foreach ($w in $poolWarn) { Write-Host $w }
$Vals["DHCP_POOL"] = $rPool
if ($Vals["ADMIN_IPS"] -eq "") { $Vals["ADMIN_IPS"] = "none" }
$Vals["ADMIN_ALLOW"] = $adminAllow
# Claude's two SSH users are allowed only when their module is chosen: an entry for a user this setup
# does not have would let that name log in the day someone creates it.
$claudeAllow = ""
if ($mods -ccontains "reports") { $claudeAllow += " claude-ro@$($Vals['CLIENT_IP'])" }
if ($mods -ccontains "claude-ha") { $claudeAllow += " claude-ha@$($Vals['CLIENT_IP'])" }
$Vals["CLAUDE_ALLOW"] = $claudeAllow

function Render([string]$text) {
  foreach ($k in $Vals.Keys) { $text = $text.Replace("{{" + $k + "}}", $Vals[$k]) }
  return $text
}
function RenderFile([string]$in, [string]$out) {
  $dir = Split-Path -Parent $out
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  [IO.File]::WriteAllText($out, (Render ([IO.File]::ReadAllText($in, $utf8))), $utf8)
}
function RenderTree([string]$from, [string]$to) {
  foreach ($f in Get-ChildItem -Force -LiteralPath $from -Recurse -File | Where-Object { $_.Name -ne ".DS_Store" -and -not $_.Name.StartsWith("._") }) {
    RenderFile $f.FullName (P $to $f.FullName.Substring($from.Length).TrimStart('\', '/'))
  }
}
function Sums([string]$dir) {
  $lines = New-Object System.Collections.Generic.List[string]
  $files = Get-ChildItem -Force -LiteralPath $dir -Recurse -File | Where-Object { $_.Name -ne "SHA256SUMS" } |
    ForEach-Object { "./" + ($_.FullName.Substring($dir.Length).TrimStart('\', '/') -replace '\\', '/') }
  $files = [string[]]@($files); [Array]::Sort($files, [StringComparer]::Ordinal)
  foreach ($rel in $files) { $lines.Add("$(HashOf (P $dir ($rel.Substring(2) -replace '/', $sep)))  $rel") }
  [IO.File]::WriteAllText((P $dir "SHA256SUMS"), (($lines -join "`n") + "`n"), $utf8)
  return $lines.Count
}

Write-Host "== Render Kit\source into Kit\pi and Kit\pc"
foreach ($d in @((P $Kit "pi"), (P $Kit "pc"), (P $Kit "pi.tgz"))) { if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force } }
RenderTree (P $Src "stacks") (P (P $Kit "pi") "stacks")
RenderTree (P $Src "windows") (P $Kit "pc")
RenderTree (P $Src "windows") (P (P (P $Kit "pi") "stacks") "windows")
RenderTree (P $Src "mac") (P $Kit "pc")
RenderTree (P $Src "mac") (P (P (P $Kit "pi") "stacks") "mac")
$np = Sums (P $Kit "pi"); $nc = Sums (P $Kit "pc")
& $tarExe -czf (P $Kit "pi.tgz") -C (P $Kit "pi") stacks SHA256SUMS
if ($LASTEXITCODE -ne 0) { Fail "tar failed (exit $LASTEXITCODE)" }
Write-Host "   Kit\pi: $np files, Kit\pc: $nc files"

$marker = P $Kit ".vault-rendered"
$progress = P (P $Vault "Setup") "Progress.md"
if ($KitOnly) { Write-Host "== Vault notes: skipped (-KitOnly)" }
elseif (Test-Path -LiteralPath $marker) { Write-Host "== Vault notes: already rendered on $([IO.File]::ReadAllText($marker).Trim()), left as they are" }
else {
  Write-Host "== Render the vault notes in place"
  $kitPrefix = $Kit + [IO.Path]::DirectorySeparatorChar
  # Setup\Progress.md is Claude's record of this setup: never rendered, it may quote {{PLACEHOLDERS}} on purpose
  foreach ($f in Get-ChildItem -Force -LiteralPath $Vault -Recurse -File -Filter "*.md" | Where-Object { -not $_.FullName.StartsWith($kitPrefix) -and $_.FullName -notmatch '[\\/]\.obsidian[\\/]' -and $_.FullName -ne $progress }) {
    $t = [IO.File]::ReadAllText($f.FullName, $utf8)
    if ($t -cmatch '\{\{[A-Z_]+\}\}') { [IO.File]::WriteAllText($f.FullName, (Render $t), $utf8); Write-Host "   $($f.FullName.Substring($Vault.Length + 1))" }
  }
  [IO.File]::WriteAllText($marker, $Vals["TODAY"] + "`n", $utf8)
}

Write-Host "== Leftover placeholders"
$check = @(Get-ChildItem -Force -LiteralPath (P $Kit "pi"), (P $Kit "pc") -Recurse -File)
if (-not $KitOnly) {
  $kitPrefix = $Kit + [IO.Path]::DirectorySeparatorChar
  $check += @(Get-ChildItem -Force -LiteralPath $Vault -Recurse -File -Filter "*.md" | Where-Object { -not $_.FullName.StartsWith($kitPrefix) -and $_.FullName -ne $progress })
}
$left = @($check | Where-Object { [IO.File]::ReadAllText($_.FullName, $utf8) -cmatch '\{\{[A-Z_]+\}\}' } | ForEach-Object { $_.FullName })
if ($left.Count -gt 0) { $left | ForEach-Object { Write-Host "   $_" }; Fail "placeholders left in the files above" }
Write-Host "   none"

Write-Host ""
Write-Host "Done. Record these in Setup\Progress:"
Write-Host "   pi.tgz           $(HashOf (P $Kit 'pi.tgz'))"
Write-Host "   pi/SHA256SUMS    $(HashOf (P (P $Kit 'pi') 'SHA256SUMS'))"
Write-Host "   pc/SHA256SUMS    $(HashOf (P (P $Kit 'pc') 'SHA256SUMS'))"
