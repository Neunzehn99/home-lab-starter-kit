# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: with -Mode apply only: adds this home lab's entries to Claude Desktop's config file, after a
#     timestamped backup next to it, written to a temporary file and then swapped in.
#   Never: change, rename or remove an existing entry or any other setting; write while Claude Desktop runs;
#     print the config file's values (show and dry-run print its structure only); write on a name clash.
# claude-config.ps1: this home lab's Claude Desktop entries ({{PI_HOST}}-home-assistant, {{PI_HOST}}-report),
# for the modules chosen in Phase 1. Windows PowerShell 5.1 (also PowerShell 7). Setup note 09.
#   powershell -ExecutionPolicy Bypass -File claude-config.ps1 -Mode show    -Config <claude_desktop_config.json>
#   powershell -ExecutionPolicy Bypass -File claude-config.ps1 -Mode dry-run -Config <file> [-Uv <uv.exe>]
#   powershell -ExecutionPolicy Bypass -File claude-config.ps1 -Mode apply   -Config <file> [-Uv <uv.exe>]
# show: the structure (top-level keys; per server its command, arguments with paths shortened to the last
# part, env key names). dry-run: what apply would do, then the merged structure; changes nothing. apply:
# Claude Desktop must be quit first. A missing or empty file counts as {}. Exit 1 on a clash or an error.
param(
  [Parameter(Mandatory = $true)][ValidateSet("show", "dry-run", "apply")][string]$Mode,
  [Parameter(Mandatory = $true)][string]$Config,
  [string]$Uv = ""
)
$ErrorActionPreference = "Stop"
Set-StrictMode -Version 2.0
$Modules = " {{MODULES}} "
$HaName = "{{PI_HOST}}-home-assistant"
$ReportName = "{{PI_HOST}}-report"
$Template = Join-Path $PSScriptRoot "claude_desktop_config.json"
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Fail([string]$m) { Write-Host "ERROR: $m"; exit 1 }
function Short([string]$s) {
  # Paths shortened to their last part, URL paths hidden (an MCP URL can carry a secret path)
  if ($s -match '^[a-z][a-z0-9+.-]*://') { return ($s -replace '^([a-z][a-z0-9+.-]*://[^/]+).*$', '$1/...') }
  if ($s -match '[\\/]') { return ".../" + ($s -split '[\\/]')[-1] }
  return $s
}
function Props($o) { if ($null -eq $o -or $o -isnot [psobject]) { return @() }; return @($o.PSObject.Properties | Where-Object { $_.MemberType -eq "NoteProperty" }) }
function Has($o, [string]$n) { return @(Props $o | Where-Object { $_.Name -ceq $n }).Count -gt 0 }
function Canon($o) { return (ConvertTo-Json -InputObject $o -Depth 100 -Compress) }
function Structure($cfg, [string]$title) {
  Write-Host $title
  $top = @(Props $cfg | ForEach-Object { $_.Name })
  Write-Host ("   top-level keys: " + $(if ($top.Count) { $top -join ", " } else { "(none)" }))
  if (-not (Has $cfg "mcpServers")) { Write-Host "   mcpServers: (none)"; return }
  $srv = @(Props $cfg.mcpServers)
  Write-Host "   mcpServers: $($srv.Count)"
  foreach ($p in $srv) {
    $e = $p.Value; $line = "   - $($p.Name):"
    if (Has $e "command") { $line += " command " + (Short ([string]$e.command)) }
    if (Has $e "args") { $line += "; args " + ((@($e.args) | ForEach-Object { Short ([string]$_) }) -join " ") }
    if (Has $e "url") { $line += "; url " + (Short ([string]$e.url)) }
    if (Has $e "env") { $line += "; env keys " + ((@(Props $e.env) | ForEach-Object { $_.Name }) -join ", ") }
    $other = @(Props $e | Where-Object { @("command", "args", "url", "env") -cnotcontains $_.Name } | ForEach-Object { $_.Name })
    if ($other.Count) { $line += "; other keys " + ($other -join ", ") }
    Write-Host $line
  }
}
function ReadJson([string]$f) {
  if (-not (Test-Path -LiteralPath $f)) { return (New-Object psobject) }
  $t = [IO.File]::ReadAllText($f, $utf8)
  if ($t.Trim() -eq "") { return (New-Object psobject) }
  try { $o = ConvertFrom-Json -InputObject $t } catch { Fail "$f is not valid JSON: $($_.Exception.Message)" }
  if ($o -isnot [psobject] -or $o -is [array]) { Fail "$f does not hold a JSON object" }
  return $o
}

$cfg = ReadJson $Config
if ($Mode -eq "show") { Structure $cfg "Config: $Config"; exit 0 }

# The entries for the chosen modules, from the rendered template next to this script
$want = @()
if ($Modules.Contains(" claude-ha ")) { $want += $HaName }
if ($Modules.Contains(" reports ")) { $want += $ReportName }
if ($want.Count -eq 0) { Fail "neither claude-ha nor reports was chosen: nothing to add (skip Phase 9)" }
$tpl = ReadJson $Template
if (-not (Has $tpl "mcpServers")) { Fail "$Template has no mcpServers" }
$add = @()
foreach ($n in $want) {
  if (-not (Has $tpl.mcpServers $n)) { Fail "$Template has no entry $n" }
  $e = $tpl.mcpServers.$n
  if ([string]$e.command -ceq "UV_EXE") {
    if ($Uv -eq "") { Fail "the $n entry needs the path of uv.exe: add -Uv (Get-Command uv).Source" }
    if (-not (Test-Path -LiteralPath $Uv)) { Fail "uv not found at $Uv" }
    $e.command = $Uv
  }
  $add += , @($n, $e)
}

# Plan: add, already present (identical), or a clash with an entry of the same name
if (-not (Has $cfg "mcpServers")) { $cfg | Add-Member -NotePropertyName "mcpServers" -NotePropertyValue (New-Object psobject) }
if ($cfg.mcpServers -isnot [psobject] -or $cfg.mcpServers -is [array]) { Fail "mcpServers in $Config is not a JSON object" }
$clash = 0; $todo = @()
foreach ($a in $add) {
  $n = $a[0]; $e = $a[1]
  if (Has $cfg.mcpServers $n) {
    if ((Canon $cfg.mcpServers.$n) -ceq (Canon $e)) { Write-Host "   $($n): already present (identical), left as it is" }
    else { Write-Host "   $($n): CLASH: an entry with this name exists and differs; nothing will be written"; $clash++ }
  } else { Write-Host "   $($n): will be added"; $todo += , $a }
}
if ($clash) { Fail "name clash: stop and ask (an existing entry is never changed)" }
foreach ($a in $todo) { $cfg.mcpServers | Add-Member -NotePropertyName $a[0] -NotePropertyValue $a[1] }

if ($Mode -eq "dry-run") { Structure $cfg "After apply (dry run, nothing written):"; exit 0 }

# apply
if (@(Get-Process -Name "claude" -ErrorAction SilentlyContinue).Count -gt 0) { Fail "a process named claude is running: quit Claude Desktop completely (tray icon, Quit; Claude Code too, if it runs on this PC), then run this box again" }
if ($todo.Count -eq 0) { Structure $cfg "Nothing to add; config unchanged:"; exit 0 }
$dir = Split-Path -Parent ([IO.Path]::GetFullPath($Config))
if (-not (Test-Path -LiteralPath $dir)) { Fail "folder not found: $dir" }
if (Test-Path -LiteralPath $Config) {
  $bak = "$Config.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
  Copy-Item -LiteralPath $Config -Destination $bak
  Write-Host "   backup: $(Split-Path -Leaf $bak)"
}
$json = ConvertTo-Json -InputObject $cfg -Depth 100
$tmp = Join-Path $dir ("claude_desktop_config.json.tmp-" + [guid]::NewGuid().ToString("N"))
[IO.File]::WriteAllText($tmp, $json + "`n", $utf8)
try { $null = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($tmp, $utf8)) } catch { Remove-Item -LiteralPath $tmp; Fail "the merged file did not parse; nothing changed" }
if (Test-Path -LiteralPath $Config) { [IO.File]::Replace($tmp, ([IO.Path]::GetFullPath($Config)), [NullString]::Value) } else { [IO.File]::Move($tmp, ([IO.Path]::GetFullPath($Config))) }
$check = ReadJson $Config
foreach ($a in $add) { if (-not (Has $check.mcpServers $a[0])) { Fail "after writing, $($a[0]) is missing: restore the backup" } }
Structure $check "Written: $Config"
