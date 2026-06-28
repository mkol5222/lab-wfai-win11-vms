# addmcps.ps1 - adds Claude Desktop configuration
# Configures MCP servers for Claude Desktop
#
# Run it once after logging in:
#   right-click -> "Run with PowerShell", or from a terminal:
#   powershell -ExecutionPolicy Bypass -File "$HOME\Desktop\addmcps.ps1"

$configPath = "$env:APPDATA\Claude\claude_desktop_config.json"
$configDir = Split-Path -Parent $configPath

if (-not (Test-Path -LiteralPath $configDir)) {
    New-Item -ItemType Directory -Path $configDir -Force | Out-Null
}

$config = if (Test-Path -LiteralPath $configPath) {
    Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
} else {
    [PSCustomObject]@{ mcpServers = @{} }
}

# delete MCP servers section if they already exist
if ($config.mcpServers) {
    $config.PSObject.Properties.Remove("mcpServers")
}

if (-not $config.mcpServers) {
    $config | Add-Member -NotePropertyName mcpServers -NotePropertyValue @{}
}

$config.mcpServers."everything" = @{
    command = "npx"
    args    = @("-y", "@modelcontextprotocol/server-everything")
}

$managementHost = "${management_host}"
$config.mcpServers."quantum-management" = @{
    command = "npx"
    args    = @("-y", "@chkp/quantum-management-mcp")
    env = @{
        MANAGEMENT_HOST = $managementHost
        USERNAME = "${mgmt_username}"
        PASSWORD = "${mgmt_password}"
    }
}

$config.mcpServers."management-logs" = @{
    command = "npx"
    args    = @("-y", "@chkp/management-logs-mcp")
    env = @{
        MANAGEMENT_HOST = $managementHost
        USERNAME = "${mgmt_username}"
        PASSWORD = "${mgmt_password}"
    }
}

$json = $config | ConvertTo-Json -Depth 10
[System.IO.File]::WriteAllText($configPath, $json, [System.Text.UTF8Encoding]::new($false))
Write-Host "Added MCP servers to $configPath"
Write-Host "Restart Claude Desktop for changes to take effect."

# wait for user input before closing the script
Write-Host "Press any key to exit..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

# open the config file in Notepad
Start-Process -FilePath notepad -ArgumentList $configPath
