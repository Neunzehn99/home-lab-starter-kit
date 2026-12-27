# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: creates or replaces one scheduled task of the signed-in user, named by -TaskName.
#   Never: run elevated or create a task for another account or for SYSTEM; store a password; start the
#     script itself (the first run is done by hand, so its output is seen).
# register-task.ps1: starts the scheduled backup pull every day and after each sign-in (Patterns, "Scheduled backup pull").
# EXAMPLE to adapt. Run it once as the normal user, not as administrator:
#   powershell -NoProfile -ExecutionPolicy Bypass -File register-task.ps1 -Script "<full path of scheduled-pull.ps1>"
# The task runs only while this user is signed in, so it needs no stored password. Two starts: every day at
# -Time, for a computer that is on or wakes from sleep, and -SignInDelayMinutes after each sign-in, for one
# that was off at that time. The script itself makes at most one attempt a day, so the two never add up.
# -SignInDelayMinutes 0 leaves the sign-in start out.
# To remove it: Unregister-ScheduledTask -TaskName "<name>"
param(
  [Parameter(Mandatory = $true)][string]$Script,
  [string]$Time = "06:30",
  [int]$SignInDelayMinutes = 3,
  [string]$TaskName = "Home Lab - scheduled pull"
)
$ErrorActionPreference = "Stop"
if ($Script.Contains("<")) { throw "give the full path of your copy of scheduled-pull.ps1" }
if (-not (Test-Path -LiteralPath $Script -PathType Leaf)) { throw "not found: $Script" }
if ($Time -notmatch '^([01][0-9]|2[0-3]):[0-5][0-9]$') { throw "-Time is not like 06:30" }
if ($SignInDelayMinutes -lt 0 -or $SignInDelayMinutes -gt 120) { throw "-SignInDelayMinutes is not between 0 and 120" }
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
if ((New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  throw "run this as the normal user, not elevated: the task belongs to the account that is signed in every day"
}
$full = (Resolve-Path -LiteralPath $Script).Path
$act = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$full`""
$trg = @(New-ScheduledTaskTrigger -Daily -At $Time)
if ($SignInDelayMinutes -gt 0) {   # a sign-in start for this account only: one for every account would need an administrator
  $t2 = New-ScheduledTaskTrigger -AtLogOn -User $id.Name
  $t2.Delay = "PT${SignInDelayMinutes}M"
  $trg += $t2
}
$set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
Register-ScheduledTask -TaskName $TaskName -Trigger $trg -Action $act -Settings $set -Force | Out-Null
$t = Get-ScheduledTask -TaskName $TaskName
"task: $($t.TaskName)"
"runs as: $($t.Principal.UserId), elevated: $($t.Principal.RunLevel -ne 'Limited')"
"starts: " + (@($t.Triggers | ForEach-Object { if ($_.CimClass.CimClassName -eq "MSFT_TaskLogonTrigger") { "at sign-in of $($_.UserId), delay $($_.Delay)" } else { "daily at $Time" } }) -join "; ") + "; a missed start is made up"
"action: $($t.Actions[0].Execute) $($t.Actions[0].Arguments)"
