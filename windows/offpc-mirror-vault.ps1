# Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
#   Changes: makes the second folder an exact copy of the vault (deletions included).
#   Never: write into the vault; mirror in the other direction; target any folder but the configured
#     one.
# Mirror the whole Obsidian vault (Home Lab and any other folders in it) to a second, synced folder (for example iCloud Drive or OneDrive).
# One-way mirror: the target becomes an exact copy; files deleted here are deleted there too.
# Started at login by the scheduled task "Home Lab: mirror vault" (Setup note 10). Log: %USERPROFILE%\mcp\logs
param([Parameter(Mandatory = $true)][string]$Target)
$ErrorActionPreference = "Stop"
$src = [IO.Path]::GetFullPath("{{VAULT_PATH}}")
$log = Join-Path $env:USERPROFILE "mcp\logs\offpc-mirror-vault.log"
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null
if (-not (Test-Path $src)) { throw "Vault not found: $src" }
if ($Target -like "$src*") { throw "Target must not be inside the vault" }
New-Item -ItemType Directory -Force $Target | Out-Null
robocopy $src $Target /MIR /XD ".trash" /R:1 /W:5 /NP /FFT "/LOG+:$log" | Out-Null
$rc = $LASTEXITCODE
Add-Content -Path $log -Value "$(Get-Date -Format s) robocopy exit code $rc"
if ($rc -ge 8) { throw "robocopy failed with exit code $rc (see $log)" }
