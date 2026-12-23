# Test of examples/scheduled-pull/scheduled-pull.ps1 and register-task.ps1 (maintainer tool, not in the zip).
#   Windows:  powershell -NoProfile -ExecutionPolicy Bypass -File tests\examples\win-pull.ps1
#   Linux:    pwsh -NoProfile -File tests/examples/win-pull.ps1          (PowerShell 7, as a self-check)
# Works only in a folder of its own under the temp folder and ends with "failures: N". The script under test runs
# unmodified except for the values at its top. Folder sources always; a host over SSH only when -SshHost is given:
#   ... -File win-pull.ps1 -SshHost <address> -SshUser <read-only user> -SshKey <key file> -HaPath <folder> -TpPath <folder>
# The SSH part only reads on the host. It expects at least one *.tar in -HaPath and one *.zip in -TpPath, and the
# host's key in this user's known_hosts. It registers no scheduled task.
param([string]$Kit = "", [string]$SshHost = "", [string]$SshUser = "", [string]$SshKey = "", [int]$SshPort = 22, [string]$HaPath = "", [string]$TpPath = "")
$ErrorActionPreference = "Stop"
if (-not $Kit) { $Kit = Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }
$Src = Get-Content -Raw -LiteralPath (Join-Path $Kit "examples/scheduled-pull/scheduled-pull.ps1")
$Reg = Join-Path $Kit "examples/scheduled-pull/register-task.ps1"
$Shell = (Get-Process -Id $PID).Path
$OnWindows = ($env:OS -eq "Windows_NT")
$W = Join-Path ([IO.Path]::GetTempPath()) ("hlk-pulltest-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Path $W | Out-Null
$script:Failures = 0
$TarExe = if ($OnWindows) { Join-Path $env:SystemRoot "System32\tar.exe" } else { $b = Get-Command bsdtar -ErrorAction SilentlyContinue; if ($b) { $b.Source } else { (Get-Command tar).Source } }   # like tar.exe on Windows, bsdtar also reads zip files
$SftpExe = if ($OnWindows) { Join-Path $env:SystemRoot "System32\OpenSSH\sftp.exe" } else { $c = Get-Command sftp -ErrorAction SilentlyContinue; if ($c) { $c.Source } else { "" } }

function Check([bool]$ok, [string]$what) { if (-not $ok) { $script:Failures++; "      - $what" } }
function Merge([hashtable]$a, [hashtable]$b) { $m = @{}; foreach ($k in $a.Keys) { $m[$k] = $a[$k] }; foreach ($k in $b.Keys) { $m[$k] = $b[$k] }; return $m }
function Q([string]$s) { "'" + $s.Replace("'", "''") + "'" }
function Put([string]$dir, [string]$name, [string]$text, [int]$day) {
  $p = Join-Path $dir $name
  [IO.File]::WriteAllText($p, $text + "`n")
  (Get-Item -LiteralPath $p).LastWriteTimeUtc = (Get-Date "2026-01-01T00:00:00Z").ToUniversalTime().AddDays($day)
}
function NewCase([string]$name, [hashtable]$over = @{}) {
  $d = Join-Path $W $name
  $k = @{ Dir = $d; Home = (Join-Path $d "home dir"); Ha = (Join-Path $d "source/ha"); Tp = (Join-Path $d "source/tp"); Dest = (Join-Path $d "target dir"); Sh = (Join-Path $d "scheduled-pull.ps1") }
  foreach ($p in $k.Home, $k.Ha, $k.Tp, (Join-Path $k.Home "AppData/Local")) { New-Item -ItemType Directory -Force -Path $p | Out-Null }
  $k.State = Join-Path (Join-Path $k.Home "AppData/Local") "home-lab-pull"
  $k.Check = Join-Path $d "check.ps1"
  Set-Content -LiteralPath $k.Check -Encoding ASCII -Value 'if ((Get-Content -Raw -LiteralPath $args[0]) -match "DAMAGED") { "RESULT: PROBLEM"; exit 1 }; "RESULT: OK"; exit 0'
  $sources = '$Sources   = @(@{ Name = "ha-backups"; Path = ' + (Q $k.Ha) + '; Filter = "*.tar"; Rotate = "Automatic_backup_*.tar"; Keep = 3; Check = "kit" }, @{ Name = "pihole-teleporter"; Path = ' + (Q $k.Tp) + '; Filter = "*.zip"; Rotate = "*.zip"; Keep = 2; Check = "kit" })'
  $v = @{ SshHost = '""'; SshUser = '""'; SshKey = '""'; Dest = (Q $k.Dest); Check = (Q $k.Check); Tar = (Q $TarExe); Sftp = (Q $SftpExe) }
  foreach ($key in $over.Keys) { if ($key -eq "Sources") { $sources = $over[$key] } else { $v[$key] = $over[$key] } }
  $t = $Src
  foreach ($key in $v.Keys) {
    $rx = [regex]("(?m)^\`$" + $key + "\s*=.*$")
    if ($rx.Matches($t).Count -ne 1) { throw "value $key not found exactly once" }
    $t = $rx.Replace($t, ("`$$key = " + $v[$key]).Replace('$', '$$'))
  }
  $rx = [regex]'(?ms)^\$Sources\s*=\s*@\(.*?^\)\s*$'
  if ($rx.Matches($t).Count -ne 1) { throw "the Sources block was not found exactly once" }
  $t = $rx.Replace($t, $sources.Replace('$', '$$'))
  Set-Content -LiteralPath $k.Sh -Value $t -Encoding ASCII
  foreach ($i in 1..5) { Put $k.Ha "Automatic_backup_$i.tar" "auto $i" $i }
  Put $k.Ha "before update.tar" "by hand" 0
  foreach ($i in 1..3) { Put $k.Tp "pi-hole_$i.zip" "tp $i" $i }
  return $k
}
function Run($k, [string[]]$more = @()) {   # returns @(exit code, output as one string)
  $old = @{ USERPROFILE = $env:USERPROFILE; LOCALAPPDATA = $env:LOCALAPPDATA }
  $env:USERPROFILE = $k.Home; $env:LOCALAPPDATA = (Join-Path $k.Home "AppData/Local")
  $ErrorActionPreference = "Continue"
  try { $o = & $Shell -NoProfile -ExecutionPolicy Bypass -File $k.Sh @more 2>&1; $rc = $LASTEXITCODE }
  finally { $env:USERPROFILE = $old.USERPROFILE; $env:LOCALAPPDATA = $old.LOCALAPPDATA }
  return @($rc, (@($o | ForEach-Object { "$_" }) -join "`n"))
}
# No function here may share its name with an alias of Windows PowerShell (ls, cat, cp, ...): an alias wins over a function.
function TargetNames($k, [string]$sub) { $p = Join-Path $k.Dest $sub; if (Test-Path -LiteralPath $p) { @(Get-ChildItem -LiteralPath $p -File -Force | Sort-Object Name | ForEach-Object { $_.Name }) -join "|" } else { "" } }
function SourceState($k) { @(Get-ChildItem -LiteralPath (Join-Path $k.Dir "source") -Recurse -File | Sort-Object FullName | ForEach-Object { $_.FullName + ":" + (Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash + ":" + $_.LastWriteTimeUtc.Ticks }) -join "`n" }
function StateOf($k, [string]$n) { $p = Join-Path $k.State $n; if (Test-Path -LiteralPath $p) { (Get-Content -LiteralPath $p -TotalCount 1).Trim() } else { $null } }
function Case([string]$name, [scriptblock]$body) {
  $before = $script:Failures
  $lines = @()
  try { $lines = @(& $body) } catch { $script:Failures++; $lines += "      - exception: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
  "{0,-66} {1}" -f $name, $(if ($script:Failures -eq $before) { "PASS" } else { "FAIL" })
  $lines
}
$AUTO = "Automatic_backup_3.tar|Automatic_backup_4.tar|Automatic_backup_5.tar"

Case "the scripts parse and are plain ASCII" {
  foreach ($f in (Join-Path $Kit "examples/scheduled-pull/scheduled-pull.ps1"), $Reg) {
    $err = $null; [void][System.Management.Automation.Language.Parser]::ParseFile($f, [ref]$null, [ref]$err)
    Check (@($err).Count -eq 0) "$f does not parse: $err"
    Check (-not ([IO.File]::ReadAllBytes($f) | Where-Object { $_ -gt 127 })) "$f has a character outside ASCII (Windows PowerShell 5.1 would misread it)"
  }
}
Case "folder: first run, rotation, source untouched, quiet second run" {
  $k = NewCase "f1"; $before = SourceState $k; $r = Run $k
  Check ($r[0] -eq 0 -and $r[1] -match "== done: 9 new") "first run: $($r[0]) $($r[1])"
  Check ((TargetNames $k "ha-backups") -eq "$AUTO|before update.tar" -and (TargetNames $k "pihole-teleporter") -eq "pi-hole_2.zip|pi-hole_3.zip") "target: $(TargetNames $k 'ha-backups') / $(TargetNames $k 'pihole-teleporter')"
  Check ((SourceState $k) -eq $before) "the source changed"
  Check ((Get-Item -LiteralPath (Join-Path $k.Dest "ha-backups/Automatic_backup_5.tar")).LastWriteTimeUtc -eq (Get-Item -LiteralPath (Join-Path $k.Ha "Automatic_backup_5.tar")).LastWriteTimeUtc) "the copy lost the file date"
  $r = Run $k; Check ($r[0] -eq 0 -and $r[1] -eq "") "second run the same day did something: $($r[1])"
}
Case "folder: deletions are not copied, nothing is overwritten" {
  $k = NewCase "f2"; [void](Run $k)
  Remove-Item -LiteralPath (Join-Path $k.Ha "before update.tar"); Put $k.Ha "Automatic_backup_5.tar" "changed at the source" 9
  $r = Run $k @("-Force")
  Check ($r[0] -eq 0 -and (TargetNames $k "ha-backups") -match "before update.tar" -and (Get-Content -Raw -LiteralPath (Join-Path $k.Dest "ha-backups/Automatic_backup_5.tar")) -eq "auto 5`n") "$($r[1]) $(TargetNames $k 'ha-backups')"
}
Case "folder: a damaged file is refused, reported and stops the rotation" {
  $k = NewCase "f3"; Put $k.Ha "Automatic_backup_6.tar" "DAMAGED" 6; $r = Run $k
  Check ($r[0] -eq 1 -and $r[1] -match "check failed: Automatic_backup_6.tar" -and $r[1] -match "MESSAGE: Pull failed") "$($r[0]) $($r[1])"
  $have = TargetNames $k "ha-backups"
  Check (@($have -split "\|").Count -eq 6 -and $have -notmatch "_6|partial" -and $null -eq (StateOf $k "last-success")) "target: $have"
  Check (Test-Path -LiteralPath (Join-Path $k.Dest "PULL-FAILED.txt")) "no PULL-FAILED.txt in the target"
  $r = Run $k; Check ($r[0] -eq 0 -and $r[1] -eq "") "a failed day was tried again without -Force"
  Put $k.Ha "Automatic_backup_6.tar" "auto 6" 6; $r = Run $k @("-Force")
  Check ($r[0] -eq 0 -and -not (Test-Path -LiteralPath (Join-Path $k.Dest "PULL-FAILED.txt")) -and (TargetNames $k "ha-backups") -eq "Automatic_backup_4.tar|Automatic_backup_5.tar|Automatic_backup_6.tar|before update.tar") "after the repair: $($r[1]) $(TargetNames $k 'ha-backups')"
}
Case "folder: an empty source is a failure" {
  $k = NewCase "f4"; Get-ChildItem -LiteralPath $k.Ha -File | Remove-Item; $r = Run $k
  Check ($r[0] -eq 1 -and $r[1] -match "no \*\.tar file for ha-backups at the source" -and $r[1] -match "MESSAGE: Pull failed") "$($r[0]) $($r[1])"
}
Case "folder: not there is quiet at first, a message after a week" {
  $k = NewCase "f5"; [void](Run $k); Rename-Item -LiteralPath $k.Ha -NewName "ha-gone"
  Remove-Item -LiteralPath (Join-Path $k.State "last-attempt")
  foreach ($t in @(@(3, $false), @(9, $true))) {
    Set-Content -LiteralPath (Join-Path $k.State "last-success") -Value (Get-Date).AddDays(-$t[0]).ToString("yyyy-MM-dd") -Encoding ASCII
    $r = Run $k
    Check ($r[0] -eq 0 -and $r[1] -match "nothing done" -and (($r[1] -match "MESSAGE: No pull for more than") -eq $t[1])) "$($t[0]) days: $($r[0]) $($r[1])"
  }
  Check ($null -eq (StateOf $k "last-attempt")) "a source that is not there used up the day's attempt"
}
Case "folder: only one kind of backup" {
  $d = Join-Path $W "one/source/tp"
  $k = NewCase "one" @{ Sources = ('$Sources   = @(@{ Name = "pihole-teleporter"; Path = ' + (Q $d) + '; Filter = "*.zip"; Rotate = "*.zip"; Keep = 14; Check = "kit" })') }
  $r = Run $k; Check ($r[0] -eq 0 -and $r[1] -match "== done: 3 new" -and (TargetNames $k "ha-backups") -eq "") "$($r[0]) $($r[1])"
}
Case "folder: the archive check reads a real tar and refuses a cut one" {
  $d = Join-Path $W "arc/source/ha"
  $k = NewCase "arc" @{ Sources = ('$Sources   = @(@{ Name = "ha-backups"; Path = ' + (Q $d) + '; Filter = "*.tar"; Rotate = "Automatic_backup_*.tar"; Keep = 7; Check = "archive" })') }
  Get-ChildItem -LiteralPath $k.Ha -File | Remove-Item
  $payload = Join-Path $k.Dir "payload"; New-Item -ItemType Directory -Path $payload | Out-Null
  $bytes = New-Object byte[] 200000; (New-Object Random 7).NextBytes($bytes); [IO.File]::WriteAllBytes((Join-Path $payload "data.bin"), $bytes)
  & $TarExe -cf (Join-Path $k.Ha "Automatic_backup_1.tar") -C $payload "data.bin"
  $r = Run $k; Check ($r[0] -eq 0 -and $r[1] -match "== done: 1 new") "whole tar: $($r[0]) $($r[1])"
  $all = [IO.File]::ReadAllBytes((Join-Path $k.Ha "Automatic_backup_1.tar")); $cut = New-Object byte[] 90000; [Array]::Copy($all, $cut, 90000)
  [IO.File]::WriteAllBytes((Join-Path $k.Ha "Automatic_backup_2.tar"), $cut)
  $r = Run $k @("-Force"); Check ($r[0] -eq 1 -and $r[1] -match "check failed: Automatic_backup_2.tar" -and (TargetNames $k "ha-backups") -eq "Automatic_backup_1.tar") "cut tar: $($r[0]) $($r[1]) $(TargetNames $k 'ha-backups')"
}
Case "folder: a file with an unusual name is not copied and is reported" {
  $k = NewCase "f8"; Put $k.Ha 'odd$name;x.tar' "odd" 7; $r = Run $k
  Check ($r[0] -eq 1 -and $r[1] -match "unusual file name, not copied" -and (TargetNames $k "ha-backups") -notmatch "odd") "$($r[0]) $($r[1])"
}
Case "unfilled values are refused, nothing is created" {
  $h = Join-Path $W "raw"; New-Item -ItemType Directory -Path $h | Out-Null; $p = Join-Path $h "s.ps1"; Set-Content -LiteralPath $p -Value $Src -Encoding ASCII
  $k = @{ Home = $h; Sh = $p }; New-Item -ItemType Directory -Force -Path (Join-Path $h "AppData/Local") | Out-Null
  $r = Run $k
  Check ($r[0] -eq 2 -and $r[1] -match "fill in the values" -and -not (Test-Path -LiteralPath (Join-Path (Join-Path $h "AppData/Local") "home-lab-pull"))) "$($r[0]) $($r[1])"
}
Case "register-task.ps1 refuses a placeholder, a missing file and a wrong time" {
  $ErrorActionPreference = "Continue"
  foreach ($a in @(@("-Script", "<full path>"), @("-Script", (Join-Path $W "nothere.ps1")), @("-Script", $Reg, "-Time", "25:00"))) {
    $o = & $Shell -NoProfile -ExecutionPolicy Bypass -File $Reg @a 2>&1; $rc = $LASTEXITCODE
    Check ($rc -ne 0) "accepted: $($a -join ' ')"
  }
}
if ($SshHost) {
  $ssh = @{ SshHost = (Q $SshHost); SshUser = (Q $SshUser); SshKey = (Q $SshKey); SshPort = "$SshPort" }
  $srcs = '$Sources   = @(@{ Name = "ha-backups"; Path = ' + (Q $HaPath) + '; Filter = "*.tar"; Rotate = "Automatic_backup_*.tar"; Keep = 500; Check = "archive" }, @{ Name = "pihole-teleporter"; Path = ' + (Q $TpPath) + '; Filter = "*.zip"; Rotate = "*.zip"; Keep = 500; Check = "archive" })'
  Case "SSH: first run copies and checks, a second run copies nothing" {
    $k = NewCase "s1" (Merge $ssh @{ Sources = $srcs }); $r = Run $k
    Check ($r[0] -eq 0 -and $r[1] -match "== done: [1-9][0-9]* new") "$($r[0]) $($r[1])"
    Check ((TargetNames $k "ha-backups") -match "\.tar" -and (TargetNames $k "pihole-teleporter") -match "\.zip" -and (TargetNames $k "ha-backups") -notmatch "partial") "target: $(TargetNames $k 'ha-backups') / $(TargetNames $k 'pihole-teleporter')"
    $n = @(Get-ChildItem -LiteralPath $k.Dest -Recurse -File).Count
    $r = Run $k @("-Force"); Check ($r[0] -eq 0 -and $r[1] -match "== done: 0 new" -and @(Get-ChildItem -LiteralPath $k.Dest -Recurse -File).Count -eq $n) "second run: $($r[0]) $($r[1])"
    "      (copied: $(TargetNames $k 'ha-backups') / $(TargetNames $k 'pihole-teleporter'))"
  }
  Case "SSH: a host that does not answer is quiet, with a message when no pull ever worked" {
    $k = NewCase "s2" (Merge $ssh @{ Sources = $srcs; SshPort = "1" }); $r = Run $k
    Check ($r[0] -eq 0 -and $r[1] -match "host not reachable: nothing done" -and $null -eq (StateOf $k "last-attempt")) "$($r[0]) $($r[1])"
  }
  Case "SSH: a key the host does not know is a failure, and nothing is asked" {
    $bad = Join-Path $W "not-the-key"; Set-Content -LiteralPath $bad -Value "not a key" -Encoding ASCII
    $k = NewCase "s3" (Merge $ssh @{ Sources = $srcs; SshKey = (Q $bad) }); $r = Run $k
    Check ($r[0] -eq 1 -and $r[1] -match "cannot read ha-backups at the source") "$($r[0]) $($r[1])"
  }
  Case "SSH: a folder that is not there is a failure" {
    $s2 = $srcs.Replace((Q $HaPath), (Q ($HaPath.TrimEnd('/') + "/not-there-hlk")))
    $k = NewCase "s4" (Merge $ssh @{ Sources = $s2 }); $r = Run $k
    Check ($r[0] -eq 1 -and $r[1] -match "cannot read ha-backups at the source") "$($r[0]) $($r[1])"
  }
} else { "SSH: not run (no -SshHost given)" }

Remove-Item -LiteralPath $W -Recurse -Force -ErrorAction SilentlyContinue
"failures: $($script:Failures)"
exit $(if ($script:Failures) { 1 } else { 0 })
