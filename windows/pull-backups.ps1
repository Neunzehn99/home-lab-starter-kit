# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: copies the backups to this computer and keeps the newest 12 config bundles; on the Pi only
#     its own temporary /tmp/stacks.bundle, removed again.
#   Never: change anything else on the Pi; delete Teleporter zips or Home Assistant backups; use
#     anything but ssh and scp with the kit's keys; redirect binary output with > (it re-encodes).
# Pull backups from {{PI_HOST}} to this PC. Run by hand in PowerShell, monthly and before updates:
#   powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\mcp\pull-backups.ps1"
# Copies: config repo as a git bundle, Pi-hole Teleporter zips, Home Assistant backups.
# Uses scp only. Never redirect binary output with > in PowerShell: it re-encodes and corrupts it.
param([string]$Dest = "$env:USERPROFILE\Backups\{{PI_HOST}}")
$ErrorActionPreference = "Stop"
$ssh = "C:\Windows\System32\OpenSSH\ssh.exe"
$scp = "C:\Windows\System32\OpenSSH\scp.exe"
$stamp = Get-Date -Format "yyyy-MM-dd"
$modules = " {{MODULES}} "   # from site.conf: only the backups of the chosen modules are pulled
foreach ($d in "config-bundles", "pihole-teleporter", "ha-backups") {
  New-Item -ItemType Directory -Force -Path (Join-Path $Dest $d) | Out-Null
}
function Check($what) { if ($LASTEXITCODE -ne 0) { throw "$what failed (exit $LASTEXITCODE)" } }

Write-Host "== Config repo bundle"
& $ssh {{PI_HOST}} "git -C ~/stacks bundle create /tmp/stacks.bundle --all && git -C ~/stacks bundle verify /tmp/stacks.bundle >/dev/null 2>&1 && echo bundle ok"
Check "bundle on the Pi"
& $scp "{{PI_HOST}}:/tmp/stacks.bundle" (Join-Path $Dest "config-bundles\stacks-$stamp.bundle")
Check "bundle copy"
& $ssh {{PI_HOST}} "rm -f /tmp/stacks.bundle"

if ($modules.Contains(" pihole ")) {
  Write-Host "== Pi-hole Teleporter exports"
  & $scp "{{PI_HOST}}:backups/pihole-teleporter/*.zip" (Join-Path $Dest "pihole-teleporter")
  Check "Teleporter copy"
} else { Write-Host "== Pi-hole Teleporter exports: skipped (module pihole not chosen)" }

if ($modules.Contains(" ha ")) {
  Write-Host "== Home Assistant backups"
  & $scp "{{PI_HOST}}:stacks/homeassistant/config/backups/*.tar" (Join-Path $Dest "ha-backups")
  if ($LASTEXITCODE -ne 0) {
    Write-Warning "No HA backups copied: none created yet, or the copy failed. Check Settings > System > Backups in HA."
  }
} else { Write-Host "== Home Assistant backups: skipped (module ha not chosen)" }

# Keep the newest 12 bundles
Get-ChildItem (Join-Path $Dest "config-bundles") -Filter "stacks-*.bundle" |
  Sort-Object LastWriteTime -Descending | Select-Object -Skip 12 | Remove-Item
Write-Host "Done: $Dest"
