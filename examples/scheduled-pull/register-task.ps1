# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: creates or replaces one scheduled task of the signed-in user, named by -TaskName.
#   Never: run elevated or create a task for another account or for SYSTEM; store a password; start the
#     script itself (the first run is done by hand, so its output is seen).
# register-task.ps1: starts the scheduled backup pull every day (Patterns, "Scheduled backup pull").
# EXAMPLE to adapt. Run it once as the normal user, not as administrator:
#   powershell -NoProfile -ExecutionPolicy Bypass -File register-task.ps1 -Script "<full path of scheduled-pull.ps1>"
# The task runs only while this user is signed in, so it needs no stored password. A start that was missed
# (computer off or asleep) is made up at the next chance, and the script itself makes at most one attempt a day.
# To remove it: Unregister-ScheduledTask -TaskName "<name>"
param(
  [Parameter(Mandatory = $true)][string]$Script,
  [string]$Time = "06:30",
  [string]$TaskName = "Home Lab - scheduled pull"
)
$ErrorActionPreference = "Stop"
if ($Script.Contains("<")) { throw "give the full path of your copy of scheduled-pull.ps1" }
if (-not (Test-Path -LiteralPath $Script -PathType Leaf)) { throw "not found: $Script" }
if ($Time -notmatch '^([01][0-9]|2[0-3]):[0-5][0-9]$') { throw "-Time is not like 06:30" }
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
if ((New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  throw "run this as the normal user, not elevated: the task belongs to the account that is signed in every day"
}
$full = (Resolve-Path -LiteralPath $Script).Path
$act = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$full`""
$trg = New-ScheduledTaskTrigger -Daily -At $Time
$set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
Register-ScheduledTask -TaskName $TaskName -Trigger $trg -Action $act -Settings $set -Force | Out-Null
$t = Get-ScheduledTask -TaskName $TaskName
"task: $($t.TaskName)"
"runs as: $($t.Principal.UserId), elevated: $($t.Principal.RunLevel -ne 'Limited')"
"starts: daily at $Time, a missed start is made up"
"action: $($t.Actions[0].Execute) $($t.Actions[0].Arguments)"
