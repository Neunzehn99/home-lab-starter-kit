# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: copies new backup files into $Dest and removes the oldest ones there that match a source's
#     Rotate pattern, beyond its Keep. Its own state, log and PULL-FAILED.txt. After a complete run, one web
#     request to Home Assistant if $HA is set.
#   Never: write, change or delete anything at the source; overwrite a file in $Dest; delete a file that
#     does not match Rotate; count a file that was not checked; accept an unknown host key; print the
#     webhook ID; put a password, a key or the ID into this file or a command.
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
# Start it with register-task.ps1 (next to this file): every day at a set time and after each sign-in.
# Off this computer too: a second copy of this file with another $Name, $SshHost = "" and the first copy's
#   folders under $Dest as its sources copies on into a synced folder, with a Keep of its own.
# Alert: examples/home-assistant/pihole-export-heartbeat.yaml with a helper and a webhook ID of its own, and as
#   many hours as this computer may stay off before it should warn. The ID is a secret. It lies encrypted for
#   your Windows account in the file ha-webhook-id in the state folder, and it also belongs in the password
#   manager. To create the file without the ID on the screen or in the history, run the next line with your
#   $Name in it, paste the ID and press Enter:
#     $d = "$env:LOCALAPPDATA\<Name>"; New-Item -ItemType Directory -Force $d | Out-Null; Read-Host -AsSecureString "Webhook ID" | ConvertFrom-SecureString | Set-Content -Encoding ASCII "$d\ha-webhook-id"
#   Without the file, or with $HA = "", no heartbeat is sent.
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
# Rotate: only files matching it are ever removed in $Dest, the newest Keep stay. Of the files matching it at the
# source, only the newest Keep are copied, so a source that keeps more is fine. Files that do not match Rotate
# (backups made by hand) are always copied and never removed. Check: "kit" = $Check, "archive" = a full read with tar.exe.
$Sources   = @(
  @{ Name = "ha-backups";        Path = "<folder with the HA backups>";      Filter = "*.tar"; Rotate = "Automatic_backup_*.tar"; Keep = 7;  Check = "kit" },
  @{ Name = "pihole-teleporter"; Path = "<folder with the Pi-hole exports>"; Filter = "*.zip"; Rotate = "*.zip";                  Keep = 14; Check = "kit" }
)
$StaleDays = 7                                        # away from home: stay quiet until the last success is older than this
$HA        = ""                                       # "http://<Home Assistant address>:8123" = report each complete run; "" = no heartbeat
$Sftp      = "$env:SystemRoot\System32\OpenSSH\sftp.exe"
$Tar       = "$env:SystemRoot\System32\tar.exe"
# ---- to here ----

$all = "$SshHost$SshUser$SshKey$Dest$HA" + (($Sources | ForEach-Object { $_.Path }) -join "")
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

function Notify([string]$m) {   # a message on the desktop; Windows shows it only with notifications switched on.
  # The log and PULL-FAILED.txt hold it either way, and the heartbeat alert does not depend on it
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
function SourceNames($s) {   # file names at the source that match the filter, newest first; $null = the folder could not be read
  if ($SshHost) {
    $r = RunSftp @("ls -1t `"$($s.Path)`"")   # -t: by date, because a name does not have to sort like its date
    if ($r[0] -ne 0) { return $null }
    $names = @($r[1] | Where-Object { $_ -notmatch '^sftp> ' -and $_.Trim() } | ForEach-Object { ($_.Trim().TrimEnd('/') -split '/')[-1] })
  } else {
    $names = @(Get-ChildItem -LiteralPath $s.Path -File -Force | Sort-Object LastWriteTimeUtc -Descending | ForEach-Object { $_.Name })
  }
  return ,@($names | Where-Object { $_ -like $s.Filter })
}
function Heartbeat {   # one web request after a complete run; a heartbeat that fails never fails the pull
  if (-not $HA) { return }
  $f = Join-Path $State "ha-webhook-id"
  if (-not (Test-Path -LiteralPath $f)) { Say "no heartbeat: $f is missing"; return }
  $sent = $false
  try {
    $sec = (Get-Content -LiteralPath $f -TotalCount 1).Trim() | ConvertTo-SecureString
    $id = (New-Object System.Net.NetworkCredential("", $sec)).Password
    if ($id -match '^[A-Za-z0-9_-]+$') {
      Invoke-WebRequest -UseBasicParsing -Method Post -Uri "$($HA.TrimEnd('/'))/api/webhook/$id" -TimeoutSec 10 | Out-Null
      $sent = $true
    }
  } catch { $sent = $false }   # the error text can hold the address with the ID: never log it
  if ($sent) { Say "heartbeat sent" } else { Say "heartbeat not sent (Home Assistant not reachable, or the ID file cannot be read by this account)" }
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
  # Of the files that rotate, only the newest Keep are wanted: an older one would be removed again right away
  $old = @($names | Where-Object { $_ -like $s.Rotate } | Select-Object -Skip ([int]$s.Keep))
  $left = 0
  foreach ($n in ($names | Sort-Object)) {
    if (-not (SafeName $n)) { Say "unusual file name, not copied: $n"; $Bad = $true; continue }
    $dst = Join-Path $dir $n
    if (Test-Path -LiteralPath $dst) { continue }
    if ($old -contains $n) { $left++; continue }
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
  if ($left) { Say "$($s.Name): $left older than the newest $($s.Keep) at the source, not copied" }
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
Heartbeat
exit 0
