# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: copies new files to the second folder.
#   Never: delete or overwrite anything in the second folder; write into the source.
# Copy the pulled Pi backups to a second, synced folder (for example iCloud Drive or OneDrive).
# Add-only: new files are copied, nothing is ever deleted or overwritten there, so a deletion or
# damage on this PC can't reach the copy. Old copies are removed by hand (yearly reminder in HA).
# Started at login by the scheduled task "Home Lab: copy backups" (Setup note 10). Log: %USERPROFILE%\mcp\logs
param([Parameter(Mandatory = $true)][string]$Target)
$ErrorActionPreference = "Stop"
$src = Join-Path $env:USERPROFILE "Backups\{{PI_HOST}}"
$log = Join-Path $env:USERPROFILE "mcp\logs\offpc-copy-backups.log"
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null
if (-not (Test-Path $src)) { throw "Backup folder not found: $src (run pull-backups.ps1 first)" }
New-Item -ItemType Directory -Force $Target | Out-Null
robocopy $src $Target /E /XC /XN /XO /R:1 /W:5 /NP /FFT "/LOG+:$log" | Out-Null
$rc = $LASTEXITCODE
Add-Content -Path $log -Value "$(Get-Date -Format s) robocopy exit code $rc"
if ($rc -ge 8) { throw "robocopy failed with exit code $rc (see $log)" }
