# Test of examples/scheduled-pull/register-task.ps1 with a real scheduled task (maintainer tool, not in the zip).
# Windows only, as the normal user, not as administrator:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\examples\win-task.ps1            register, check, start once, remove
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\examples\win-task.ps1 -Stay      the same, but the task stays for the sign-in test
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\examples\win-task.ps1 -After     after signing out and in again: show its starts, remove it
#                                                                                         (without a start after the sign-in the task stays; -After -Remove removes it anyway)
# The task it registers is named "HLK test - scheduled pull" and starts a script that only writes one line with the
# time into a file under the temp folder. It never starts scheduled-pull.ps1 and touches no backup.
# -Stay and -After belong together: run -Stay, sign out, sign in, wait two minutes, run -After.
param([string]$Kit = "", [switch]$Stay, [switch]$After, [switch]$Remove)
$ErrorActionPreference = "Stop"
if ($env:OS -ne "Windows_NT") { "win-task.ps1: Windows only, nothing done"; exit 0 }
if (-not $Kit) { $Kit = Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }
$Reg  = Join-Path $Kit "examples/scheduled-pull/register-task.ps1"
$Name = "HLK test - scheduled pull"
$W    = Join-Path ([IO.Path]::GetTempPath()) "hlk-tasktest"
$Mark = Join-Path $W "starts.txt"
$Job  = Join-Path $W "mark.ps1"
$Shell = (Get-Process -Id $PID).Path
$script:Failures = 0
function Check([bool]$ok, [string]$what) { if ($ok) { "PASS  $what" } else { $script:Failures++; "FAIL  $what" } }
function Starts { if (Test-Path -LiteralPath $Mark) { @(Get-Content -LiteralPath $Mark) } else { @() } }
function RemoveTask { Unregister-ScheduledTask -TaskName $Name -Confirm:$false -ErrorAction SilentlyContinue }

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
"account: standard user = $(-not $admin), Windows PowerShell $($PSVersionTable.PSVersion)"

if ($After) {
  $t = Get-ScheduledTask -TaskName $Name -ErrorAction SilentlyContinue
  Check ($null -ne $t) "the task from -Stay is still there"
  $s = @(Starts)
  "now: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
  "starts so far ($(@($s).Count)):"; $s | ForEach-Object { "  $_" }
  try {   # for comparing by eye; a standard user may not be allowed to read it
    $boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    $logon = @(Get-CimInstance Win32_LogonSession -Filter "LogonType = 2 OR LogonType = 11" | Sort-Object StartTime | Select-Object -Last 1)
    if (@($logon).Count) { "newest interactive sign-in: $($logon[0].StartTime.ToString('yyyy-MM-dd HH:mm:ss')) (last boot $($boot.ToString('yyyy-MM-dd HH:mm:ss')))" }
  } catch { "sign-in time: not readable for this account" }
  $manual = @($s | Where-Object { $_ -like "*first start by hand*" })
  $came = @($s).Count -gt @($manual).Count
  Check $came "at least one start came after the one by hand, so the sign-in start works"
  if ($t) { $i = $t | Get-ScheduledTaskInfo; "last run: $($i.LastRunTime), result $($i.LastTaskResult), next run: $($i.NextRunTime)" }
  if (-not $came -and -not $Remove) {   # too early, or really not started: the task stays, so that it can be looked at
    "The task stays. Compare 'now' with the sign-in time: the start comes a minute after it. Run -After again later, or -After -Remove to give up."
    "failures: $($script:Failures)"; exit 1
  }
  RemoveTask
  Check ($null -eq (Get-ScheduledTask -TaskName $Name -ErrorAction SilentlyContinue)) "the test task is removed"
  "The folder $W can go to the Recycle Bin."
  "failures: $($script:Failures)"; exit $(if ($script:Failures) { 1 } else { 0 })
}

RemoveTask
New-Item -ItemType Directory -Force -Path $W | Out-Null
Remove-Item -LiteralPath $Mark -Force -ErrorAction SilentlyContinue
Set-Content -LiteralPath $Job -Encoding ASCII -Value ('Add-Content -LiteralPath "' + $Mark + '" -Value ((Get-Date -Format "yyyy-MM-dd HH:mm:ss") + " start") -Encoding ASCII')

$ErrorActionPreference = "Continue"
$o = & $Shell -NoProfile -ExecutionPolicy Bypass -File $Reg -Script $Job -TaskName $Name -Time "03:17" -SignInDelayMinutes 1 2>&1; $rc = $LASTEXITCODE
$ErrorActionPreference = "Stop"
"--- register-task.ps1 says:"; $o | ForEach-Object { "  $_" }
if ($admin) {
  Check ($rc -ne 0 -and "$o" -match "not elevated") "elevated: the script refuses"
  "Run this test as the normal user to test the task itself."
  "failures: $($script:Failures)"; exit $(if ($script:Failures) { 1 } else { 0 })
}
Check ($rc -eq 0) "register-task.ps1 ends with 0 for a standard user"
$t = Get-ScheduledTask -TaskName $Name -ErrorAction SilentlyContinue
Check ($null -ne $t) "the task exists"
if ($t) {
  $me = $id.Name
  Check ($t.Principal.RunLevel -eq "Limited") "it does not run elevated (RunLevel $($t.Principal.RunLevel))"
  Check ($t.Principal.LogonType -eq "Interactive") "it runs only while the user is signed in, no stored password (LogonType $($t.Principal.LogonType))"
  Check (($me -split '\\')[-1] -eq ($t.Principal.UserId -split '\\')[-1]) "it runs as the account that registered it"
  $trg = @($t.Triggers)
  $daily = @($trg | Where-Object { $_.CimClass.CimClassName -eq "MSFT_TaskDailyTrigger" })
  $logon = @($trg | Where-Object { $_.CimClass.CimClassName -eq "MSFT_TaskLogonTrigger" })
  Check (@($trg).Count -eq 2 -and @($daily).Count -eq 1 -and @($logon).Count -eq 1) "two triggers: one daily, one at sign-in (found: $(@($trg | ForEach-Object { $_.CimClass.CimClassName }) -join ', '))"
  if (@($daily).Count) { Check ("$($daily[0].StartBoundary)" -match "T03:17:00") "the daily trigger is at 03:17 ($($daily[0].StartBoundary))" }
  if (@($logon).Count) {
    Check ($logon[0].Delay -eq "PT1M") "the sign-in trigger waits one minute (Delay $($logon[0].Delay))"
    Check ($logon[0].UserId -and (($logon[0].UserId -split '\\')[-1] -eq ($me -split '\\')[-1])) "the sign-in trigger is for this account only (UserId $($logon[0].UserId))"
  }
  Check ($t.Settings.StartWhenAvailable) "a missed start is made up (StartWhenAvailable)"
  Check ("$($t.Actions[0].Arguments)" -match "-WindowStyle Hidden" -and "$($t.Actions[0].Arguments)" -match [regex]::Escape($Job)) "the action starts the script hidden"
  Check ("$o" -match "at sign-in of" -and "$o" -match "daily at 03:17") "the script's own summary names both starts"

  Start-ScheduledTask -TaskName $Name
  foreach ($i in 1..40) { if (@(Starts).Count -ge 1) { break }; Start-Sleep -Milliseconds 500 }
  Check (@(Starts).Count -eq 1) "started by hand, the task ran the script as this user"
  if (Test-Path -LiteralPath $Mark) { (Get-Content -LiteralPath $Mark -TotalCount 1) + ", first start by hand" | Set-Content -LiteralPath $Mark -Encoding ASCII }
  Start-Sleep -Seconds 2
  $info = $t | Get-ScheduledTaskInfo
  Check ($info.LastTaskResult -eq 0) "the task's last result is 0 ($($info.LastTaskResult))"

  $ErrorActionPreference = "Continue"
  $o2 = & $Shell -NoProfile -ExecutionPolicy Bypass -File $Reg -Script $Job -TaskName $Name -Time "03:17" -SignInDelayMinutes 0 2>&1; $rc2 = $LASTEXITCODE
  $ErrorActionPreference = "Stop"
  $t2 = Get-ScheduledTask -TaskName $Name
  Check ($rc2 -eq 0 -and @($t2.Triggers).Count -eq 1 -and "$o2" -notmatch "at sign-in") "-SignInDelayMinutes 0: registering again replaces the task, one daily trigger only"
}
if ($Stay) {
  $ErrorActionPreference = "Continue"
  & $Shell -NoProfile -ExecutionPolicy Bypass -File $Reg -Script $Job -TaskName $Name -Time "03:17" -SignInDelayMinutes 1 2>&1 | Out-Null
  $ErrorActionPreference = "Stop"
  Check (@((Get-ScheduledTask -TaskName $Name).Triggers).Count -eq 2) "the task stays, with both triggers, for the sign-in test"
  "Now: sign out of Windows, sign in again, wait two minutes, then run this script with -After."
} else {
  RemoveTask
  Check ($null -eq (Get-ScheduledTask -TaskName $Name -ErrorAction SilentlyContinue)) "the test task is removed"
  "The folder $W can go to the Recycle Bin."
}
"failures: $($script:Failures)"
exit $(if ($script:Failures) { 1 } else { 0 })
