# setup.ps1 - installs developer tooling on this Windows 11 VM.
#
# Run it once after logging in (winget needs an interactive user context):
#   right-click -> "Run with PowerShell", or from a terminal:
#   powershell -ExecutionPolicy Bypass -File "$HOME\Desktop\setup.ps1"

$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'

# Log everything next to the script so installs can be troubleshooted.
$logPath = Join-Path $PSScriptRoot 'setup.log'
Start-Transcript -Path $logPath -Append

# Ensure the Windows Package Manager (winget) is registered for the current user.
Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction SilentlyContinue

# Accept source agreements up front.
winget list --accept-source-agreements | Out-Null

$packages = @(
  'Anthropic.Claude',            # Claude Desktop
  'OpenJS.NodeJS.LTS',           # Node.js LTS
  'Anthropic.ClaudeCode',        # Claude Code
  'astral-sh.uv',                # uv (Python)
  'GitHub.Copilot',              # GitHub Copilot
  'Microsoft.VisualStudioCode',  # VS Code
  'Google.Chrome'                # Chrome
)

foreach ($id in $packages) {
  Write-Host "Installing $id ..."
  winget install -e --id $id --silent --accept-package-agreements --accept-source-agreements
}

Write-Host "Setup complete."
Stop-Transcript
