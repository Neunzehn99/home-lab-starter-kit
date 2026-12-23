# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: copies new backup files into $Dest and removes the oldest ones there that match a source's
#     Rotate pattern, beyond its Keep. Its own state, log and PULL-FAILED.txt.
#   Never: write, change or delete anything at the source; overwrite a file in $Dest; delete a file that
#     does not match Rotate; count a file that was not checked; accept an unknown host key; put a
#     password or a key into this file or a command.
# scheduled-pull.ps1: unattended daily copy of backups to this computer, each file checked.
# EXAMPLE to adapt, not a finished kit script: Patterns, "Scheduled backup pull", says what to keep and what
# to change. As written it runs on Windows (Windows PowerShell 5.1) and pulls Home Assistant backups and
# Pi-hole exports from a Linux host over SSH (sftp). With $SshHost = "" the sources are folders on this
# computer (a USB disk, a synced folder, a mapped share).
#   powershell -NoProfile -ExecutionPolicy Bypass -File scheduled-pull.ps1            at most one attempt a day
#   powershell -NoProfile -ExecutionPolicy Bypass -File scheduled-pull.ps1 -Force     run now, whatever happened today
# Access to the host: a key of its own that can only read, without a passphrase, because nobody is there to
# approve a prompt. That is a new login on the host: decide it with the short security assessment first.
#   - On the host, a user of its own that owns nothing and can read the backup folders, and in its
#     ~/.ssh/authorized_keys the public key behind these options, on one line:
#       restrict,command="internal-sftp -R" ssh-ed25519 AAAA... <name>
#     restrict switches off forwarding and terminals, the command allows file transfer only, -R makes it read-only.
#   - Connect once by hand, so the host's key is known to this computer; the script never accepts a new one:
#       sftp -i <key file> <user>@<host>      (compare the fingerprint, answer yes, then: bye)
#   - Prove it before the first run: "ssh -i <key file> <user>@<host>" must give no shell, and in sftp
#     "put" and "rm" must be refused.
# Start it every day with register-task.ps1 (next to this file).
param([switch]$Force)
$ErrorActionPreference = "Stop"

# ---- adapt from here ----
$Name      = "home-lab-pull"                          # used for the state folder, the log and the messages
$SshHost   = "<host address>"                         # "" = the sources below are folders on this computer
$SshUser   = "<read-only user>"
$SshPort   = 22
$SshKey    = "$env:USERPROFILE\.ssh\<key file of the read-only user>"
$Dest      = "$env:USERPROFILE\Backups\scheduled"
$Check     = "$env:USERPROFILE\mcp\check-backup.ps1"  # your copy of the kit's windows/check-backup.ps1: exit code 0 = complete
# One line per kind of backup. Path: the folder at the source (on the host with forward slashes).
# Rotate: only files matching it are ever removed in $Dest, the newest Keep stay. Keep at least as many as the
# source keeps, or old ones are copied again every day. Check: "kit" = $Check, "archive" = a full read with tar.exe.
$Sources   = @(
  @{ Name = "ha-backups";        Path = "<folder with the HA backups>";      Filter = "*.tar"; Rotate = "Automatic_backup_*.tar"; Keep = 7;  Check = "kit" },
  @{ Name = "pihole-teleporter"; Path = "<folder with the Pi-hole exports>"; Filter = "*.zip"; Rotate = "*.zip";                  Keep = 14; Check = "kit" }
)
$StaleDays = 7                                        # away from home: stay quiet until the last success is older than this
$Sftp      = "$env:SystemRoot\System32\OpenSSH\sftp.exe"
$Tar       = "$env:SystemRoot\System32\tar.exe"
# ---- to here ----

$all = "$SshHost$SshUser$SshKey$Dest" + (($Sources | ForEach-Object { $_.Path }) -join "")
if ($all.Contains("<")) { [Console]::Error.WriteLine("fill in the values at the top first"); exit 2 }
if (@($Sources).Count -eq 0) { [Console]::Error.WriteLine("no source given"); exit 2 }
foreach ($s in $Sources) {
  if ($s.Name -notmatch '^[A-Za-z0-9._-]+$' -or [int]$s.Keep -lt 1 -or @("kit", "archive") -notcontains $s.Check) {
    [Console]::Error.WriteLine("source '$($s.Name)': Name, Keep or Check is not usable"); exit 2
  }
}

$State = Join-Path $env:LOCALAPPDATA $Name
$Log   = Join-Path $State "pull.log"
$Today = Get-Date -Format "yyyy-MM-dd"
New-Item -ItemType Directory -Force -Path $State | Out-Null
function Say([string]$m) { Write-Output $m; Add-Content -LiteralPath $Log -Value $m -Encoding UTF8 }
function ReadState([string]$n) { $p = Join-Path $State $n; if (Test-Path -LiteralPath $p) { (Get-Content -LiteralPath $p -TotalCount 1).Trim() } else { "never" } }
function WriteState([string]$n, [string]$v) { Set-Content -LiteralPath (Join-Path $State $n) -Value $v -Encoding ASCII }
$Last  = ReadState "last-success"
$Tried = ReadState "last-attempt"
$Flag  = Join-Path $Dest "PULL-FAILED.txt"

function Notify([string]$m) {   # a message on the desktop, if there is one; the log and PULL-FAILED.txt hold it either way
  Say "MESSAGE: $m"
  if ($env:OS -ne "Windows_NT") { return }
  try {   # built from text, so that a session without a desktop fails inside this try and nowhere else
    $show = [scriptblock]::Create('param($title, $text) Add-Type -AssemblyName System.Windows.Forms; $n = New-Object System.Windows.Forms.NotifyIcon; $n.Icon = [System.Drawing.SystemIcons]::Warning; $n.Visible = $true; $n.ShowBalloonTip(15000, $title, $text, [System.Windows.Forms.ToolTipIcon]::Warning); Start-Sleep -Seconds 6; $n.Dispose()')
    & $show $Name $m
  } catch { }
}
function Fail([string]$m) {
  Say "FAIL: $m"
  $text = "Pull failed: $m. Next try tomorrow, or run it with -Force (last success: $Last)"
  try { if (Test-Path -LiteralPath $Dest) { Set-Content -LiteralPath $Flag -Value "$Today $text" -Encoding UTF8 } } catch { }
  Notify $text
  exit 1
}
function QuietOrWarn([string]$m) {   # source not there: normal away from home, a problem after $StaleDays
  Say "${m}: nothing done"
  $old = $true
  if ($Last -ne "never") { $old = [math]::Floor(((Get-Date) - [datetime]::ParseExact($Last, "yyyy-MM-dd", $null)).TotalDays) -gt $StaleDays }
  if ($old) { Notify "No pull for more than $StaleDays days: $m (last success: $Last)" }
  exit 0
}
function SafeName([string]$n) { $n -match '^[A-Za-z0-9 ._()+,=@-]+$' -and $n -notmatch '^\.' }
function RunSftp([string[]]$lines) {   # one batch over the read-only key; returns @(exit code, output lines)
  $ErrorActionPreference = "Continue"   # a program's error output must never stop the script (Windows PowerShell 5.1)
  $b = Join-Path $State "batch.txt"
  Set-Content -LiteralPath $b -Value $lines -Encoding ASCII
  $o = & $Sftp -b $b -i $SshKey -P $SshPort -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=10 "$SshUser@$SshHost" 2>&1
  $rc = $LASTEXITCODE
  Remove-Item -LiteralPath $b -Force -ErrorAction SilentlyContinue
  return @($rc, @($o | ForEach-Object { "$_" }))
}
function SourceNames($s) {   # file names at the source that match the filter; $null = the folder could not be read
  if ($SshHost) {
    $r = RunSftp @("ls -1 `"$($s.Path)`"")
    if ($r[0] -ne 0) { return $null }
    $names = @($r[1] | Where-Object { $_ -notmatch '^sftp> ' -and $_.Trim() } | ForEach-Object { ($_.Trim().TrimEnd('/') -split '/')[-1] })
  } else {
    $names = @(Get-ChildItem -LiteralPath $s.Path -File -Force | ForEach-Object { $_.Name })
  }
  return ,@($names | Where-Object { $_ -like $s.Filter } | Sort-Object)
}
function CheckFile($s, [string]$file, [string]$out) {   # $true when the file is complete
  $ErrorActionPreference = "Continue"
  if ($s.Check -eq "kit") { & $Shell -NoProfile -ExecutionPolicy Bypass -File $Check $file > $out 2>&1 }
  else { & $Tar -tf $file > $out 2>&1 }
  return ($LASTEXITCODE -eq 0)
}

if (-not $Force -and ($Last -eq $Today -or $Tried -eq $Today)) { exit 0 }
Say "== $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') start (last success: $Last)"

if ($SshHost) {
  # One connection test to the one known address and port, never a scan
  $open = $false
  try {
    $c = New-Object System.Net.Sockets.TcpClient
    $open = $c.ConnectAsync($SshHost, $SshPort).Wait(3000) -and $c.Connected
    $c.Close()
  } catch { $open = $false }
  if (-not $open) { QuietOrWarn "host not reachable" }
  if (-not (Test-Path -LiteralPath $Sftp)) { Fail "$Sftp is missing (the OpenSSH client is a Windows feature)" }
  if (-not (Test-Path -LiteralPath $SshKey)) { Fail "the key file is missing" }
} else {
  foreach ($s in $Sources) { if (-not (Test-Path -LiteralPath $s.Path -PathType Container)) { QuietOrWarn "source folder not there: $($s.Path)" } }
}
WriteState "last-attempt" $Today   # from here on, today's one attempt is used
foreach ($s in $Sources) {
  if ($s.Check -eq "kit" -and -not (Test-Path -LiteralPath $Check)) { Fail "$Check is missing" }
  if ($s.Check -eq "archive" -and -not (Test-Path -LiteralPath $Tar)) { Fail "$Tar is missing" }
}

try { New-Item -ItemType Directory -Force -Path $Dest | Out-Null } catch { Fail "cannot write to the target" }
$Shell = (Get-Process -Id $PID).Path
$New = 0; $Bad = $false
foreach ($s in $Sources) {
  $dir = Join-Path $Dest $s.Name
  try { New-Item -ItemType Directory -Force -Path $dir | Out-Null } catch { Fail "cannot write to the target" }
  Get-ChildItem -LiteralPath $dir -File -Force -Filter ".partial-*" | Remove-Item -Force   # leftovers of an interrupted run
  $names = SourceNames $s
  if ($null -eq $names) { Fail "cannot read $($s.Name) at the source (the key, the host's key or the folder)" }
  # An empty source is a failure, not "nothing new": a folder without permission also looks empty
  if (@($names).Count -eq 0) { Fail "no $($s.Filter) file for $($s.Name) at the source" }
  foreach ($n in $names) {
    if (-not (SafeName $n)) { Say "unusual file name, not copied: $n"; $Bad = $true; continue }
    $dst = Join-Path $dir $n
    if (Test-Path -LiteralPath $dst) { continue }
    $tmp = Join-Path $dir ".partial-$n"
    $ok = $false
    if ($SshHost) {
      $r = RunSftp @("get -p `"$($s.Path.TrimEnd('/'))/$n`" `"$($tmp -replace '\\', '/')`"")
      $ok = ($r[0] -eq 0) -and (Test-Path -LiteralPath $tmp)
    } else {
      $src = Join-Path $s.Path $n
      try {
        Copy-Item -LiteralPath $src -Destination $tmp
        (Get-Item -LiteralPath $tmp -Force).LastWriteTimeUtc = (Get-Item -LiteralPath $src -Force).LastWriteTimeUtc
        $ok = (Get-FileHash -Algorithm SHA256 -LiteralPath $src).Hash -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $tmp).Hash
      } catch { $ok = $false }
    }
    if (-not $ok) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; Say "copy failed or differs: $n"; $Bad = $true; continue }
    $out = Join-Path $State "check.txt"
    if (CheckFile $s $tmp $out) {
      Move-Item -LiteralPath $tmp -Destination $dst
      $New++; Say "new: $n (RESULT: OK)"
    } else {
      Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
      $Bad = $true; Say "check failed: $n"
      Get-Content -LiteralPath $out | Where-Object { $_ -like "RESULT*" } | ForEach-Object { Say $_ }
    }
  }
}

if ($Bad) { Fail "a copy or check failed (see $Log); nothing was rotated out" }
# Rotation by file date (the copy keeps the source's date). Only files matching Rotate; the newest Keep stay
foreach ($s in $Sources) {
  Get-ChildItem -LiteralPath (Join-Path $Dest $s.Name) -File | Where-Object { $_.Name -like $s.Rotate } |
    Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip ([int]$s.Keep) |
    ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force; Say "rotated out: $($_.Name)" }
}

WriteState "last-success" $Today
Remove-Item -LiteralPath $Flag -Force -ErrorAction SilentlyContinue
$counts = ($Sources | ForEach-Object { "$(@(Get-ChildItem -LiteralPath (Join-Path $Dest $_.Name) -File).Count) $($_.Name)" }) -join ", "
Say "== done: $New new; in the target: $counts"
exit 0
