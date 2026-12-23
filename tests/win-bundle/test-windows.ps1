# Windows test bundle for the Home Lab Starter Kit (maintainer tool, not part of the kit).
# Run in Windows PowerShell 5.1 as a normal user, from the unpacked bundle folder:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\test-windows.ps1
# Works only in %TEMP%\hlk-wintest (removed and recreated at the start). Prints PASS/FAIL per case, then "failures: N".
$ErrorActionPreference = "Stop"
Set-StrictMode -Version 2.0
$B = $PSScriptRoot
$isWin = ($env:OS -eq "Windows_NT")
$psExe = (Get-Process -Id $PID).Path
$tmpRoot = [IO.Path]::GetTempPath()
$W = Join-Path $tmpRoot "hlk-wintest"
if (Test-Path -LiteralPath $W) { Remove-Item -LiteralPath $W -Recurse -Force }
New-Item -ItemType Directory -Force $W | Out-Null
$lat = [Text.Encoding]::GetEncoding(28591)
$utf8 = New-Object System.Text.UTF8Encoding($false)
$script:fails = 0
$today = (Get-Date -Format "yyyy-MM-dd")
function Res([bool]$ok, [string]$name, [string]$why) {
  if ($ok) { Write-Host "PASS $name" } else { Write-Host "FAIL $name : $why"; $script:fails++ }
}
function RunPs([string[]]$a) {  # runs this PowerShell with arguments; returns @(exit code, output text)
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $psExe
  $psi.Arguments = (@($a | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join " ")
  $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
  $p = [Diagnostics.Process]::Start($psi)
  $e = $p.StandardError.ReadToEndAsync(); $o = $p.StandardOutput.ReadToEnd(); $p.WaitForExit()
  return @($p.ExitCode, ($o + $e.Result))
}
function Has([string]$text, [string]$needle) {  # error texts are wrapped at the console width: compare without whitespace
  return ($text -replace '\s', '').Contains(($needle -replace '\s', ''))
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Unzip([string]$dir) { New-Item -ItemType Directory -Force $dir | Out-Null; [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $B "kit.zip"), $dir) }
function Fwd([string]$p) { return $p.Replace("\", "/") }
function HashOf([string]$f) { return (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLower() }

Write-Host "PowerShell $($PSVersionTable.PSVersion) on $(if ($isWin) { 'Windows' } else { 'another system' })"
Write-Host "== A. render.ps1 against the render.sh references"
$cases = Get-Content -Raw (Join-Path $B "cases.json") | ConvertFrom-Json
$homes = @{}
foreach ($c in $cases) {
  $vaultDir = Join-Path (Join-Path $W $c.name) $c.vault
  Unzip $vaultDir
  $h = Join-Path $vaultDir "Home Lab"
  $vp = Fwd $vaultDir
  if (-not $isWin) { $vp = "C:/HLKTEST/" + $c.vault }   # self-check of this script on another system: no real Windows path there
  $conf = [IO.File]::ReadAllText((Join-Path (Join-Path $B "cases") "$($c.name).conf"), $utf8).Replace("@@VP@@", $vp)
  [IO.File]::WriteAllText((Join-Path (Join-Path $h "Transfer") "site.conf"), $conf, $utf8)
  $prog = Join-Path (Join-Path $h "Setup") "Progress.md"
  [IO.File]::AppendAllText($prog, "`n| x | {{PI_HOST}} |`n", $utf8)
  $r = RunPs @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", (Join-Path (Join-Path (Join-Path $h "Kit") "source") "render.ps1"))
  $hasErr = @($c.PSObject.Properties | Where-Object { $_.Name -eq "error" }).Count -gt 0
  if ($hasErr) {
    $want = $c.error.Replace("@@VP@@", $vp)
    Res (($r[0] -ne 0) -and (Has $r[1] ("ERROR: " + $want))) "render $($c.name) refused" "exit $($r[0]); wanted: $want"
    continue
  }
  if ($r[0] -ne 0) { Res $false "render $($c.name)" ("exit $($r[0]): " + ($r[1] -split "`n" | Select-Object -Last 3 | Out-String)); continue }
  $homes[$c.name] = $h
  $problems = @()
  $ref = Join-Path (Join-Path $B "ref") $c.name
  $n = 0
  foreach ($f in Get-ChildItem -LiteralPath $ref -Recurse -File -Force) {
    $rel = $f.FullName.Substring($ref.Length + 1); $n++
    $act = Join-Path $h $rel
    if (-not (Test-Path -LiteralPath $act)) { $problems += "missing $rel"; continue }
    if ($f.Name -eq "SHA256SUMS" -and $c.checked) { continue }   # holds hashes of files that name this computer's path: checked below
    $want = $lat.GetString([IO.File]::ReadAllBytes($f.FullName)).Replace("@@VP@@", $lat.GetString($utf8.GetBytes($vp))).Replace("@@TODAY@@", $today)
    $got = $lat.GetString([IO.File]::ReadAllBytes($act))
    if ($want -cne $got) { $problems += "differs $rel" }
  }
  # no file that the reference does not have (outside Kit\source, pi.tgz, marker, site.conf)
  foreach ($f in Get-ChildItem -LiteralPath $h -Recurse -File -Force) {
    $rel = $f.FullName.Substring($h.Length + 1)
    if ($rel -like "Kit*source*" -or $rel -eq (Join-Path "Kit" "pi.tgz") -or $rel -eq (Join-Path "Kit" ".vault-rendered") -or $rel -eq (Join-Path "Transfer" "site.conf")) { continue }
    if (-not (Test-Path -LiteralPath (Join-Path $ref $rel))) { $problems += "extra $rel" }
  }
  foreach ($d in @("pi", "pc")) {   # the hash lists must match the rendered files
    $dir = Join-Path (Join-Path $h "Kit") $d
    foreach ($l in [IO.File]::ReadAllLines((Join-Path $dir "SHA256SUMS"))) {
      $hh, $pp = $l -split '  ', 2
      if ((HashOf (Join-Path $dir $pp.Substring(2))) -ne $hh) { $problems += "SHA256SUMS $d $pp" }
    }
  }
  if ($isWin) {
    $wantLoc = "vault location: not checked on this system"; if ($c.checked) { $wantLoc = "vault location: checked" }
    if (-not $r[1].Contains($wantLoc)) { $problems += "no line '$wantLoc'" }
  }
  if (-not (Test-Path -LiteralPath (Join-Path (Join-Path $h "Kit") "pi.tgz"))) { $problems += "pi.tgz missing" }
  foreach ($l in @($c.lines)) { if (-not (Has $r[1] $l)) { $problems += "no line '$l'" } }   # DHCP pool line and warnings, as render.sh printed them
  if (@([regex]::Matches($r[1], 'WARNING:')).Count -ne @($c.lines | Where-Object { $_ -like 'WARNING:*' }).Count) { $problems += "number of WARNING lines differs from render.sh" }
  Res ($problems.Count -eq 0) "render $($c.name) ($n files)" (($problems | Select-Object -First 5) -join "; ")
}
if ($isWin) {   # the real location check: a VAULT_PATH that is not where the kit sits
  $vaultDir = Join-Path (Join-Path $W "bad-loc") "Notes"; Unzip $vaultDir; $h = Join-Path $vaultDir "Home Lab"
  $other = Join-Path (Join-Path $W "elsewhere") "Notes"; New-Item -ItemType Directory -Force $other | Out-Null
  $conf = [IO.File]::ReadAllText((Join-Path (Join-Path $B "cases") "win-full.conf"), $utf8).Replace("@@VP@@", (Fwd $other))
  [IO.File]::WriteAllText((Join-Path (Join-Path $h "Transfer") "site.conf"), $conf, $utf8)
  $r = RunPs @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", (Join-Path (Join-Path (Join-Path $h "Kit") "source") "render.ps1"))
  Res (($r[0] -ne 0) -and (Has $r[1] "VAULT_PATH must be the folder that holds Home Lab")) "render bad-loc refused (real path check)" "exit $($r[0])"
}

Write-Host "== B. claude-config.ps1"
function Tool([string]$kitHome, [string]$mode, [string]$cfg, [bool]$uv, [bool]$patched) {
  $t = Join-Path (Join-Path (Join-Path $kitHome "Kit") "pc") "claude-config.ps1"
  if ($patched) {   # a copy that looks for a process name that does not exist, so a running Claude does not block the tests
    $p = Join-Path (Split-Path -Parent $t) "claude-config-test.ps1"
    [IO.File]::WriteAllText($p, [IO.File]::ReadAllText($t, $utf8).Replace('Get-Process -Name "claude"', 'Get-Process -Name "hlk-no-such-process"'), $utf8)
    $t = $p
  }
  $a = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $t, "-Mode", $mode, "-Config", $cfg)
  if ($uv) { $a += @("-Uv", $PSCommandPath) }
  return (RunPs $a)
}
function Canon($o) { return (ConvertTo-Json -InputObject $o -Depth 100 -Compress) }
if ($homes.ContainsKey("win-full") -and $homes.ContainsKey("win-min") -and $homes.ContainsKey("win-reports-only")) {
  $hf = $homes["win-full"]; $cc = Join-Path $W "cc"; New-Item -ItemType Directory -Force $cc | Out-Null
  $can = "CANARY-7f3a"
  # 1 missing file
  $cfg = Join-Path $cc "m1.json"
  $r = Tool $hf "dry-run" $cfg $true $true
  Res (($r[0] -eq 0) -and $r[1].Contains("homepi-home-assistant: will be added") -and $r[1].Contains("homepi-report: will be added") -and -not (Test-Path $cfg)) "cc dry-run on a missing file" $r[1]
  $r = Tool $hf "apply" $cfg $true $true
  $ok = ($r[0] -eq 0) -and (Test-Path $cfg)
  if ($ok) { $j = Get-Content -Raw $cfg | ConvertFrom-Json; $names = @($j.mcpServers.PSObject.Properties | ForEach-Object { $_.Name }); $ok = ($names -join ",") -eq "homepi-home-assistant,homepi-report" -and $j.mcpServers.'homepi-report'.command -eq $PSCommandPath -and $j.mcpServers.'homepi-report'.args[-1] -eq 'C:\Users\alex\mcp\homepi-report\server.py' }
  Res $ok "cc apply creates the file with both entries" $r[1]
  # 2 rich file: everything else kept, values never printed
  $cfg = Join-Path $cc "rich.json"
  $rich = '{"preferences":{"theme":"dark","quickEntry":{"shortcut":["Alt","Space"],"nested":{"a":{"b":{"c":{"d":{"e":"deep"}}}}}}},"remoteChatFolderGrants":{"chat-1":[{"path":"/x/' + $can + '","mode":"read"}],"chat-2":[]},"mcpServers":{"home-assistant":{"command":"/usr/bin/ssh","args":["-T","otherpi-mcp"]},"otherpi-report":{"command":"C:\\tools\\uv.exe","args":["run","C:\\Users\\alex\\mcp\\otherpi-report\\server.py"],"env":{"TOKEN":"' + $can + '"}},"web":{"url":"https://mcp.example.net/private_' + $can + '/mcp"}},"text":"<tag> & ''quote''","one":[1],"empty":[],"n":1.5,"flag":true,"nothing":null}'
  [IO.File]::WriteAllText($cfg, $rich, $utf8)
  $before = Canon (ConvertFrom-Json $rich)
  $r = Tool $hf "show" $cfg $false $false
  Res (($r[0] -eq 0) -and -not $r[1].Contains($can) -and $r[1].Contains("otherpi-report: command .../uv.exe") -and $r[1].Contains("env keys TOKEN") -and $r[1].Contains("url https://mcp.example.net/...")) "cc show prints structure, no values" $r[1]
  $r = Tool $hf "dry-run" $cfg $true $false
  Res (($r[0] -eq 0) -and -not $r[1].Contains($can) -and ([IO.File]::ReadAllText($cfg, $utf8) -ceq $rich)) "cc dry-run changes nothing, no values" $r[1]
  $r = Tool $hf "apply" $cfg $true $true
  $ok = ($r[0] -eq 0) -and -not $r[1].Contains($can)
  if ($ok) {
    $j = Get-Content -Raw $cfg | ConvertFrom-Json
    $names = @($j.mcpServers.PSObject.Properties | ForEach-Object { $_.Name })
    $ok = (($names -join ",") -eq "home-assistant,otherpi-report,web,homepi-home-assistant,homepi-report")
    $j.mcpServers.PSObject.Properties.Remove("homepi-home-assistant"); $j.mcpServers.PSObject.Properties.Remove("homepi-report")
    $ok = $ok -and ((Canon $j) -ceq $before)
    $baks = @(Get-ChildItem $cc -Filter "rich.json.bak-*")
    $ok = $ok -and ($baks.Count -eq 1) -and ([IO.File]::ReadAllText($baks[0].FullName, $utf8) -ceq $rich) -and (@(Get-ChildItem $cc -Filter "*.tmp-*").Count -eq 0)
  }
  Res $ok "cc apply keeps every other setting (deep nesting, arrays, order), backup made" $r[1]
  # 3 identical entries: second apply writes nothing
  $t1 = [IO.File]::ReadAllText($cfg, $utf8)
  $r = Tool $hf "apply" $cfg $true $true
  Res (($r[0] -eq 0) -and $r[1].Contains("Nothing to add") -and ([IO.File]::ReadAllText($cfg, $utf8) -ceq $t1) -and (@(Get-ChildItem $cc -Filter "rich.json.bak-*").Count -eq 1)) "cc second apply leaves identical entries alone" $r[1]
  # 4 clash
  $cfg = Join-Path $cc "clash.json"; $t0 = '{"mcpServers":{"homepi-report":{"command":"x","args":[]}},"k":1}'; [IO.File]::WriteAllText($cfg, $t0, $utf8)
  $r = Tool $hf "apply" $cfg $true $true
  Res (($r[0] -eq 1) -and $r[1].Contains("homepi-report: CLASH") -and ([IO.File]::ReadAllText($cfg, $utf8) -ceq $t0) -and (@(Get-ChildItem $cc -Filter "clash.json.bak-*").Count -eq 0)) "cc clash stops, nothing written" $r[1]
  # 5 invalid JSON, non-object mcpServers
  $cfg = Join-Path $cc "bad.json"; [IO.File]::WriteAllText($cfg, '{"a": 1,', $utf8)
  $r = Tool $hf "apply" $cfg $true $true
  $ok = ($r[0] -eq 1) -and $r[1].Contains("is not valid JSON")
  [IO.File]::WriteAllText($cfg, '{"mcpServers": [1]}', $utf8)
  $r2 = Tool $hf "apply" $cfg $true $true
  Res ($ok -and ($r2[0] -eq 1) -and $r2[1].Contains("mcpServers in") -and (@(Get-ChildItem $cc -Filter "bad.json.bak-*").Count -eq 0)) "cc invalid JSON and bad mcpServers refused" ($r[1] + $r2[1])
  # 6 modules: none chosen; reports without uv; reports only
  $r = Tool $homes["win-min"] "dry-run" (Join-Path $cc "n.json") $true $true
  Res (($r[0] -eq 1) -and $r[1].Contains("neither claude-ha nor reports")) "cc no module chosen: refused" $r[1]
  $r = Tool $homes["win-reports-only"] "dry-run" (Join-Path $cc "n.json") $false $true
  Res (($r[0] -eq 1) -and $r[1].Contains("needs the path of uv")) "cc report entry without uv refused" $r[1]
  $cfg = Join-Path $cc "ro.json"; $r = Tool $homes["win-reports-only"] "apply" $cfg $true $true
  $ok = ($r[0] -eq 0); if ($ok) { $ok = (@((Get-Content -Raw $cfg | ConvertFrom-Json).mcpServers.PSObject.Properties | ForEach-Object { $_.Name }) -join ",") -eq "homepi-report" }
  Res $ok "cc only the chosen module's entry is added" $r[1]
  # 7 apply refused while a process named claude runs (the unpatched tool)
  if ($isWin) {
    $fake = $null
    if (@(Get-Process -Name "claude" -ErrorAction SilentlyContinue).Count -eq 0) {
      $fx = Join-Path $cc "claude.exe"; Copy-Item (Join-Path $env:SystemRoot "System32\ping.exe") $fx
      $fake = Start-Process -FilePath $fx -ArgumentList "-n 30 127.0.0.1" -WindowStyle Hidden -PassThru; Start-Sleep -Milliseconds 800
    }
    $cfg = Join-Path $cc "run.json"; [IO.File]::WriteAllText($cfg, '{"x": 1}', $utf8)
    $r = Tool $hf "apply" $cfg $true $false
    $r2 = Tool $hf "dry-run" $cfg $true $false
    if ($fake) { Stop-Process -Id $fake.Id -Force -ErrorAction SilentlyContinue }
    Res (($r[0] -eq 1) -and $r[1].Contains("process named claude is running") -and ([IO.File]::ReadAllText($cfg, $utf8) -ceq '{"x": 1}') -and ($r2[0] -eq 0)) "cc apply refused while claude runs, dry-run still works" ($r[1] + $r2[1])
  }
} else { Res $false "cc" "render cases missing" }

Write-Host "== C. PowerShell boxes of the rendered notes"
if ($homes.ContainsKey("win-full")) {
  $hf = $homes["win-full"]
  $boxes = @(); $bad = @()
  foreach ($f in Get-ChildItem -LiteralPath $hf -Recurse -File -Filter "*.md" | Where-Object { $_.FullName -notlike "*Kit*" }) {
    $t = [IO.File]::ReadAllText($f.FullName, $utf8)
    foreach ($m in [regex]::Matches($t, '(?ms)^```powershell\r?\n(.*?)^```')) {
      $code = $m.Groups[1].Value; $boxes += $code
      $err = $null; $tok = $null
      [void][System.Management.Automation.Language.Parser]::ParseInput($code, [ref]$tok, [ref]$err)
      if ($err.Count) { $bad += "$($f.Name): $($err[0].Message)" }
    }
  }
  Res (($boxes.Count -ge 45) -and ($bad.Count -eq 0)) "all $($boxes.Count) PowerShell boxes parse" (($bad | Select-Object -First 4) -join "; ")

  function Box([string]$note, [string]$step, [string]$label) {
    $t = [IO.File]::ReadAllText((Join-Path (Join-Path $hf "Setup") $note), $utf8).Replace("`r", "")
    $i = $t.IndexOf("`n## $step "); $sec = $t.Substring($i + 1)
    $j = $sec.IndexOf("`n## "); if ($j -gt 0) { $sec = $sec.Substring(0, $j) }
    if ($label) { $sec = $sec.Substring($sec.IndexOf($label)) }
    return [regex]::Match($sec, '(?ms)^```powershell\n(.*?)^```').Groups[1].Value
  }
  function RunBox([string]$code, [string]$userHome) {   # the box word for word, with the user folder redirected into the test folder
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $psExe
    $psi.Arguments = "-NoProfile -NonInteractive -OutputFormat Text -ExecutionPolicy Bypass -EncodedCommand " + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
    $psi.EnvironmentVariables["USERPROFILE"] = $userHome
    $psi.EnvironmentVariables["LOCALAPPDATA"] = (Join-Path $userHome "AppData\Local")
    $p = [Diagnostics.Process]::Start($psi)
    $e = $p.StandardError.ReadToEndAsync(); $o = $p.StandardOutput.ReadToEnd(); $p.WaitForExit()
    return @($p.ExitCode, ($o + $e.Result))
  }
  if ($isWin) {
    $nl = "`n"
    # 2.9 SSH config: new blocks start on a new line, once
    $u = Join-Path $W "u29"; New-Item -ItemType Directory -Force (Join-Path $u ".ssh") | Out-Null
    $c = Join-Path $u ".ssh\config"; [IO.File]::WriteAllText($c, "Host otherpi`n  User x", $utf8)
    $box = Box "02 PC and 1Password.md" "2.9" "**Windows**"
    $r = RunBox $box $u; $t = [IO.File]::ReadAllText($c).Replace("`r", "")
    $ok = $r[1].Contains("added") -and $t.StartsWith("Host otherpi`n  User x`n") -and $t.Contains("`nHost homepi`n") -and -not $t.Contains("User x#") -and -not $t.Contains("User xHost")
    $r2 = RunBox $box $u
    Res ($ok -and $r2[1].Contains("already present") -and ([IO.File]::ReadAllText($c).Replace("`r", "") -ceq $t)) "box 2.9 adds the blocks on a new line, once" $r[1]
    # 2.7 C agent.toml: existing blocks kept, second run refused
    $u = Join-Path $W "u27"; $ad = Join-Path $u "AppData\Local\1Password\config\ssh"; New-Item -ItemType Directory -Force $ad | Out-Null
    $a = Join-Path $ad "agent.toml"; $old = "# mine`n[[ssh-keys]]`nitem = `"otherpi admin`"`nvault = `"Other Lab`""; [IO.File]::WriteAllText($a, $old, $utf8)
    $box = Box "02 PC and 1Password.md" "2.7" "**C, Windows**"
    $r = RunBox $box $u; $t = [IO.File]::ReadAllText($a, $utf8).Replace("`r", "")
    $ok = ($r[0] -eq 0) -and $t.StartsWith($old + "`n") -and ([regex]::Matches($t, '\[\[ssh-keys\]\]').Count -eq 4) -and $t.Contains('item = "homepi claude-ro"') -and (@(Get-ChildItem $ad -Filter "agent.toml.bak-*").Count -eq 1)
    $r2 = RunBox $box $u
    Res ($ok -and (Has $r2[1] "already lists") -and ([IO.File]::ReadAllText($a, $utf8).Replace("`r", "") -ceq $t) -and (@(Get-ChildItem $ad -Filter "agent.toml.bak-*").Count -eq 1)) "box 2.7 C keeps existing blocks, refuses a second run" ($r[1] + $r2[1])
    # 8.1 scripts to mcp: fresh, then stops before overwriting
    $u = Join-Path $W "u81"; New-Item -ItemType Directory -Force $u | Out-Null
    $box = Box "08 Claude access on the Pi.md" "8.1" "**Windows**"
    $r = RunBox $box $u
    $got = (@(Get-ChildItem (Join-Path $u "mcp") | Sort-Object Name | ForEach-Object { $_.Name }) -join ",")
    $ok = ($got -eq "check-backup.ps1,homepi-report,offpc-copy-backups.ps1,offpc-mirror-vault.ps1,pull-backups.ps1") -and (Test-Path (Join-Path $u "mcp\homepi-report\server.py"))
    $u2 = Join-Path $W "u81b"; New-Item -ItemType Directory -Force (Join-Path $u2 "mcp\otherpi-report") | Out-Null; [IO.File]::WriteAllText((Join-Path $u2 "mcp\pull-backups.ps1"), "mine", $utf8)
    $r2 = RunBox $box $u2
    $got2 = (@(Get-ChildItem (Join-Path $u2 "mcp") | Sort-Object Name | ForEach-Object { $_.Name }) -join ",")
    Res ($ok -and (Has $r2[1] "already in") -and ($got2 -eq "otherpi-report,pull-backups.ps1") -and ([IO.File]::ReadAllText((Join-Path $u2 "mcp\pull-backups.ps1")) -ceq "mine")) "box 8.1 copies once, stops before overwriting" ("first: $got; second: $got2; " + $r2[1])
    # 1.3 read-only facts with an existing home lab (names and counts only)
    $u = Join-Path $W "u13"; New-Item -ItemType Directory -Force (Join-Path $u ".ssh") | Out-Null; New-Item -ItemType Directory -Force (Join-Path $u "mcp\otherpi-report") | Out-Null
    [IO.File]::WriteAllText((Join-Path $u ".ssh\config"), "Host otherpi`n  HostName 10.0.0.9`nHost *`n  User x`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $u ".ssh\otherpi-admin.pub"), "ssh-ed25519 AAAATESTKEY x`n", $utf8)
    $ad = Join-Path $u "AppData\Local\1Password\config\ssh"; New-Item -ItemType Directory -Force $ad | Out-Null
    [IO.File]::WriteAllText((Join-Path $ad "agent.toml"), "[[ssh-keys]]`nitem = `"otherpi admin`"`nvault = `"Other Lab`"`n", $utf8)
    $t = [IO.File]::ReadAllText((Join-Path (Join-Path $hf "Setup") "01 Start.md"), $utf8).Replace("`r", "")
    $sec = $t.Substring($t.IndexOf("`n## 1.3 ")); $box = [regex]::Match($sec, '(?ms)^```powershell\n(.*?)^```').Groups[1].Value.Replace("<vault path>", (Fwd (Split-Path -Parent $hf)))
    $r = RunBox $box $u; $o = ($r[1] -replace '\s+', ' ')
    Res ($o.Contains("SshHostBlocks : 2") -and $o.Contains("PubFiles : otherpi-admin.pub") -and $o.Contains("AgentTomlVaults : Other Lab") -and $o.Contains("McpFolder : otherpi-report") -and $o.Contains("VaultFound : True") -and -not $o.Contains("AAAATESTKEY") -and -not $o.Contains("10.0.0.9")) "box 1.3 shows an existing home lab by names only" "output did not match"
    # 9.3 and 9.4 dry run through the boxes (hash check of Kit\pc, then the tool)
    $cf = Join-Path $W "cfgdir"; New-Item -ItemType Directory -Force $cf | Out-Null; [IO.File]::WriteAllText((Join-Path $cf "claude_desktop_config.json"), '{"a":{"b":1}}', $utf8)
    $box = (Box "09 Claude Desktop.md" "9.3" "**Windows**").Replace("<config folder>", $cf)
    $r = RunBox $box (Join-Path $W "u93")
    Res ($r[1].Contains("pc/SHA256SUMS: " + (HashOf (Join-Path (Join-Path (Join-Path $hf "Kit") "pc") "SHA256SUMS"))) -and $r[1].Contains("top-level keys: a") -and $r[1].Contains("mcpServers: (none)")) "box 9.3 checks Kit\pc and shows the structure" $r[1]
    $box = (Box "09 Claude Desktop.md" "9.4" "**Windows:**").Replace("<config folder>", $cf)
    $r = RunBox $box (Join-Path $W "u93")
    $ok = ($r[1].Contains("homepi-home-assistant: will be added") -and $r[1].Contains("homepi-report: will be added")) -or $r[1].Contains("needs the path of uv")
    Res ($ok -and ([IO.File]::ReadAllText((Join-Path $cf "claude_desktop_config.json")) -ceq '{"a":{"b":1}}')) "box 9.4 dry run (with uv, or the uv message without it)" $r[1]
    # D.6 and D.7 (docs mode) and 11.4: the move boxes for real. They work on kit folders inside the test folder;
    # what they move lands in this user's Recycle Bin (kit notes, filled-in copies, test files; safe to empty afterwards).
    function Names([string]$d) { $n = [string[]]@(Get-ChildItem -LiteralPath $d -Force | ForEach-Object { $_.Name }); [Array]::Sort($n, [StringComparer]::Ordinal); return ($n -join "|") }
    $dv = Join-Path (Join-Path $W "docs") "HLK test vault"; Unzip $dv; $dh = Join-Path $dv "Home Lab"
    $dt = [IO.File]::ReadAllText((Join-Path (Join-Path $dh "Setup") "D Document an existing setup.md"), $utf8).Replace("`r", "")
    function DBox([string]$step) { $sec = $dt.Substring($dt.IndexOf("`n## $step ")); return [regex]::Match($sec, '(?ms)^```powershell\n(.*?)^```').Groups[1].Value.Replace("<vault path>", $dv) }
    $u = Join-Path $W "udocs"; New-Item -ItemType Directory -Force $u | Out-Null
    $box = DBox "D.6"; $r = RunBox $box $u; $left = Names $dh
    $ok = ($r[0] -eq 0) -and ([regex]::Matches($r[1], '(?m)^moved: ').Count -eq 11) -and ($left -ceq "Backup and recovery best practices.md|Claude Setup.md|Hardening best practices.md|Kit|Kit Feedback.md|Patterns.md|Setup|Start here.md|Templates|Transfer|Working with Claude.md")
    $r2 = RunBox $box $u
    Res ($ok -and ($r2[0] -eq 0) -and -not $r2[1].Contains("moved: ") -and ((Names $dh) -ceq $left)) "box D.6 moves the eleven kit notes to the Recycle Bin, a second run moves nothing" ("exit $($r[0]); left: $left; " + $r[1])
    foreach ($n in @("Network.md", "Decisions.md")) { [IO.File]::WriteAllText((Join-Path $dh $n), "written by docs mode`n", $utf8) }   # notes docs mode writes: they must stay
    New-Item -ItemType Directory -Force (Join-Path $dh "Hosts") | Out-Null
    foreach ($n in @("audit-pi4.txt", "audit-nas host.txt", "unifi-export.json")) { [IO.File]::WriteAllText((Join-Path (Join-Path $dh "Transfer") $n), "raw`n", $utf8) }
    $setup0 = Names (Join-Path $dh "Setup"); $box = DBox "D.7"; $r = RunBox $box $u
    $left = Names $dh; $ls = Names (Join-Path $dh "Setup"); $lt = Names (Join-Path $dh "Transfer")
    $ok = ($r[0] -eq 0) -and ([regex]::Matches($r[1], '(?m)^moved: ').Count -eq 3) -and ($left -ceq "Backup and recovery best practices.md|Claude Setup.md|Decisions.md|Hardening best practices.md|Hosts|Kit|Kit Feedback.md|Network.md|Patterns.md|Setup|Start here.md|Templates|Transfer|Working with Claude.md") -and ($ls -ceq $setup0) -and ((Names (Join-Path $dh "Kit")) -ceq "KIT-SHA256SUMS|VERSION|source") -and ($lt -ceq "README.md")
    $r2 = RunBox $box $u
    Res ($ok -and ($r2[0] -eq 0) -and -not $r2[1].Contains("moved: ") -and ((Names $dh) -ceq $left)) "box D.7 moves only the raw files to the Recycle Bin, Kit and Setup stay, a second run moves nothing" ("exit $($r[0]); left: $left; Setup: $ls; Transfer: $lt; " + $r[1])
    # the check of the kept originals (Patterns), on the docs vault: clean, then one changed and one planted file
    $pt = [IO.File]::ReadAllText((Join-Path $dh "Patterns.md"), $utf8).Replace("`r", "")
    $box = [regex]::Match($pt.Substring($pt.IndexOf("### Checking the kept originals")), '(?ms)^```powershell\n(.*?)^```').Groups[1].Value.Replace("<vault path>", $dv)
    $r = RunBox $box $u
    Res (($r[0] -eq 0) -and ($r[1] -match 'files checked: [1-9][0-9]*, problems: 0') -and $r[1].Contains("KIT-SHA256SUMS: " + (HashOf (Join-Path (Join-Path $dh "Kit") "KIT-SHA256SUMS")))) "originals check passes on the untouched kit" $r[1]
    $st = Join-Path (Join-Path (Join-Path $dh "Kit") "source") "stacks"
    [IO.File]::AppendAllText((Join-Path $st "save.sh"), "x"); [IO.File]::WriteAllText((Join-Path $st "save"), "x")
    $r = RunBox $box $u
    Res ($r[1].Contains("CHANGED OR MISSING: ./Kit/source/stacks/save.sh") -and (Has $r[1] ("NOT IN THE LIST: " + (Join-Path $st "save"))) -and $r[1].Contains("problems: 2")) "originals check names a changed and a planted file" $r[1]
    if ($homes.ContainsKey("win-space")) {   # 11.4 last: it removes the filled-in copies from a rendered case (a vault path with a space)
      $hf = $homes["win-space"]; $vs = Split-Path -Parent $hf
      [IO.File]::WriteAllText((Join-Path $vs "home-lab-starter-kit-test.zip"), "x", $utf8)
      $box = Box "11 Final check and handover.md" "11.4" "**Windows**"
      $r = RunBox $box $u
      $ok = ($r[0] -eq 0) -and $r[1].Contains("moved: Kit/pi.tgz") -and ([regex]::Matches($r[1], '(?m)^moved: ').Count -eq 3) -and ((Names (Join-Path $hf "Kit")) -ceq ".vault-rendered|KIT-SHA256SUMS|VERSION|source") -and (Has $r[1] ("ZIP: " + (Join-Path $vs "home-lab-starter-kit-test.zip"))) -and $r[1].Contains("vault folder:")
      $r2 = RunBox $box $u
      Res ($ok -and ($r2[0] -eq 0) -and $r2[1].Contains("nothing to move (already done)")) "box 11.4 moves the filled-in copies to the Recycle Bin, keeps the originals, names a zip in the vault folder, says so on a second run" ("exit $($r[0]); " + $r[1] + $r2[1])
    } else { Res $false "box 11.4" "render case win-space missing" }
  }
}
Write-Host "failures: $($script:fails)"
