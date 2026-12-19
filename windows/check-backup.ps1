# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: nothing (temporary files only, removed at the end).
#   Never: print file contents beyond the listed fields; ask for or use an encryption key; write next to
#     the checked files; produce output that differs from check-backup.sh.
# check-backup.ps1: read-only check of backup files on this PC before anything is restored or wiped.
#   powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\mcp\check-backup.ps1" <file> [<file> ...]
# For each file: size, SHA-256, type (Pi-hole v6 Teleporter zip, Pi-hole v5 Teleporter tar.gz,
# Home Assistant backup), a full read of the archive and the members a restore needs. For a Home
# Assistant backup also selected fields of backup.json (date, versions, encryption, database, add-ons,
# folders) and, if it is not encrypted, a test of the inner archive. Prints no file contents beyond
# those fields and the file's own name. Changes nothing (temporary files only, removed at the end).
# Exit code 0 if every file passes, 1 otherwise. Same checks and output as check-backup.sh.
# Windows PowerShell 5.1 and the tar.exe (bsdtar) built into Windows 10 1803 and later.
$ErrorActionPreference = "Stop"
$Version = "1.0.0"
if ($args.Count -lt 1) { Write-Output "usage: check-backup.ps1 <file> [<file> ...]"; exit 2 }
$tar = Join-Path $env:SystemRoot "System32\tar.exe"
if (-not (Test-Path -LiteralPath $tar)) { Write-Output "tar.exe not found in System32 (needs Windows 10 1803 or later)"; exit 2 }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("check-backup-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmp | Out-Null
$script:failed = 0

function Member([string[]]$list, [string]$base) {   # the stored name whose last path part is $base
  foreach ($l in $list) { $n = $l.TrimEnd('/'); if (($n -split '/')[-1] -ceq $base) { return $n } }
  return $null
}
function V($x) { if ($null -eq $x -or "$x" -eq "") { "-" } else { "$x" } }
function RunTar([string[]]$a) {   # returns @(exit code, first error line)
  $err = Join-Path $tmp "err.txt"
  $p = Start-Process -FilePath $tar -ArgumentList $a -NoNewWindow -Wait -PassThru -RedirectStandardError $err -RedirectStandardOutput (Join-Path $tmp "out.txt")
  $e = ""; if (Test-Path $err) { $e = (Get-Content $err -TotalCount 1) -replace '^[^:]*: ', '' }
  return @($p.ExitCode, $e)
}
function Q([string]$s) { '"' + $s + '"' }   # quote one argument for Start-Process

function Check([string]$f) {
  $name = Split-Path -Leaf $f
  Write-Output ""; Write-Output "== $name"
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { Write-Output "   not a readable file"; Write-Output "RESULT: FAIL (not a readable file)"; $script:failed = 1; return }
  $f = (Resolve-Path -LiteralPath $f).ProviderPath
  $bad = @()
  Write-Output "   check-backup $Version"
  Write-Output ("   size: {0} bytes" -f (Get-Item -LiteralPath $f).Length)
  Write-Output ("   sha256: " + (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLower())
  $r = RunTar @("-tf", (Q $f))
  if ($r[0] -ne 0) { Write-Output "   listing: FAILED ($($r[1]))"; Write-Output "RESULT: FAIL (archive cannot be read to the end)"; $script:failed = 1; return }
  $list = @(Get-Content -LiteralPath (Join-Path $tmp "out.txt") | Where-Object { $_ -ne "" })
  $kind = "unknown"
  if ((Member $list "pihole.toml") -and (Member $list "gravity.db")) { $kind = "pihole-v6" }
  elseif (Member $list "setupVars.conf") { $kind = "pihole-v5" }
  elseif (Member $list "backup.json") { $kind = "ha-backup" }
  Write-Output "   type: $kind"
  Write-Output "   listing: ok ($($list.Count) entries)"
  switch ($kind) {
    "pihole-v6" { $req = @("pihole.toml", "gravity.db") }
    "pihole-v5" { $req = @("setupVars.conf", "adlist.json") }
    "ha-backup" { $req = @("backup.json", "homeassistant.tar.gz") }
    default { Write-Output "RESULT: FAIL (not a Pi-hole Teleporter archive or Home Assistant backup)"; $script:failed = 1; return }
  }
  foreach ($q in $req) {
    if (Member $list $q) { Write-Output "   member ${q}: present" } else { Write-Output "   member ${q}: MISSING"; $bad += "missing:$q" }
  }
  $x = Join-Path $tmp "x"; if (Test-Path $x) { Remove-Item -Recurse -Force $x }; New-Item -ItemType Directory -Path $x | Out-Null
  if ($kind -ne "ha-backup") {
    # Small archives: extract every member once into the temporary folder, which checks the stored checksums
    $r = RunTar @("-xf", (Q $f), "-C", (Q $x))
    if ($r[0] -eq 0) { Write-Output "   content: every member decompresses" } else { Write-Output "   content: FAILED ($($r[1]))"; $bad += "content" }
  } else {
    $m = Member $list "backup.json"
    $r = RunTar @("-xf", (Q $f), "-C", (Q $x), (Q $m))
    $o = @(); $ok = $false
    try {
      $raw = Get-Content -LiteralPath (Join-Path $x $m) -Raw -Encoding UTF8
      $j = $raw | ConvertFrom-Json
      # the date as written (PowerShell 7 would turn it into a local DateTime)
      $date = $null; if ($raw -match '"date"\s*:\s*"([^"]*)"') { $date = $Matches[1] }
      $h = $j.homeassistant; $ok = $true
      $o += "json: ok"
      $o += "name: " + (V $j.name)
      $o += "date: " + (V $date)
      $o += "backup type: " + (V $j.type)
      $o += "home assistant version: " + (V $h.version)
      $o += "database included: " + $(if ($h.exclude_database -eq $true) { "no" } elseif ($h.version) { "yes" } else { "-" })
      $o += "encrypted: " + $(if ($j.protected -eq $true) { "yes" } elseif ($j.protected -eq $false) { "no" } else { "-" })
      $o += "crypto: " + (V $j.crypto)
      $o += "supervisor version: " + (V $j.supervisor_version)
      $ad = @($j.addons | Where-Object { $_ } | ForEach-Object { "{0} ({1}, {2})" -f (V $_.slug), (V $_.name), (V $_.version) })
      $o += "add-ons: " + $(if ($ad.Count) { $ad -join "; " } else { "none" })
      $fo = @($j.folders | Where-Object { $_ })
      $o += "folders: " + $(if ($fo.Count) { $fo -join ", " } else { "none" })
    } catch { $o = @("json: not readable"); $ok = $false }
    foreach ($l in $o) { Write-Output "   $l" }
    if (-not $ok) { $bad += "backup.json" }
    $inner = Member $list "homeassistant.tar.gz"
    if ($inner) {
      $r = RunTar @("-xf", (Q $f), "-C", (Q $x), (Q $inner))
      $ip = Join-Path $x $inner
      $first = ""
      if (Test-Path -LiteralPath $ip) {
        $fs = [IO.File]::OpenRead($ip); try { $b = New-Object byte[] 10; $got = $fs.Read($b, 0, 10); $first = -join ($b[0..($got - 1)] | ForEach-Object { "{0:x2}" -f $_ }) } finally { $fs.Close() }
      }
      $enc = ($o -contains "encrypted: yes"); $plain = ($o -contains "encrypted: no")
      if ($first.StartsWith("1f8b")) {
        $r = RunTar @("-tzf", (Q $ip))
        if ($r[0] -eq 0) { Write-Output "   inner homeassistant.tar.gz: not encrypted, reads to the end" } else { Write-Output "   inner homeassistant.tar.gz: not encrypted, FAILED to read"; $bad += "inner" }
        if ($enc) { Write-Output "   note: backup.json says encrypted, the inner archive is not" }
      } else {
        if ($first.StartsWith("536563757265546172") -and $first.Length -ge 20) { $st = "SecureTar v" + [Convert]::ToInt32($first.Substring(18, 2), 16) } else { $st = "SecureTar v1 or unknown" }
        Write-Output "   inner homeassistant.tar.gz: encrypted, $st (the key is tested at the restore)"
        if ($plain) { Write-Output "   note: backup.json says not encrypted, the inner archive is"; $bad += "inner" }
      }
    }
  }
  Remove-Item -Recurse -Force $x
  if ($bad.Count -eq 0) { Write-Output "RESULT: OK" } else { Write-Output ("RESULT: FAIL (" + ($bad -join " ") + ")"); $script:failed = 1 }
}

try { foreach ($a in $args) { Check $a } } finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
exit $script:failed
