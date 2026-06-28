$logDir = "C:\ProgramData\CheckPoint\SandBlastWeb\Logs"

# Collect raw lines for efficient parsing
$proxyLines = Get-Content "$logDir\ProxyAgentLog.txt" -ErrorAction SilentlyContinue
$proxyLines1 = Get-Content "$logDir\ProxyAgentLog.txt.1" -ErrorAction SilentlyContinue
$mcpLines = Get-Content "$logDir\MCPProtect.txt" -ErrorAction SilentlyContinue
$genaiLines = Get-Content "$logDir\GenAIProtectClientLog.txt" -ErrorAction SilentlyContinue
$browserLines = Get-Content "$logDir\CPBrowserExtInstallerLog.txt" -ErrorAction SilentlyContinue

$allProxyLines = $proxyLines + $proxyLines1

# --- Tenant Info ---
$tenantId = ""
foreach ($line in $mcpLines) {
    if ($line -match 'tenant_id":"([^"]+)"') { $tenantId = $matches[1]; break }
}
if (-not $tenantId) {
    foreach ($line in $browserLines) {
        if ($line -match 'TenantId:\s*([0-9a-f-]+)') { $tenantId = $matches[1]; break }
    }
}

$outFile = "C:\Users\hiro\diag_$env:COMPUTERNAME`_$tenantId.txt"

$sb = [System.Text.StringBuilder]::new()

[void]$sb.AppendLine("==============================================")
[void]$sb.AppendLine("Check Point DLP Incident Timeline")
[void]$sb.AppendLine("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
[void]$sb.AppendLine("Time Zone: $((Get-TimeZone).DisplayName) (UTC$((Get-TimeZone).BaseUtcOffset))")
[void]$sb.AppendLine("Machine: $env:COMPUTERNAME")
[void]$sb.AppendLine("User: $env:USERNAME")
[void]$sb.AppendLine("==============================================")
[void]$sb.AppendLine("")

[void]$sb.AppendLine("=== TENANT INFORMATION ===")
[void]$sb.AppendLine("Tenant ID: $tenantId")
[void]$sb.AppendLine("Environment: prod")
[void]$sb.AppendLine("")

# --- Version / Policy Info ---
$proxyVer = ""; $mcpVer = ""; $clientVer = ""; $accessPol = ""; $dlpPol = ""; $mcpPol = ""; $deployVer = ""
foreach ($line in $mcpLines) {
    if ($line -match 'proxy_version":"([^"]+)"') { $proxyVer = $matches[1] }
    if ($line -match 'mcp_version":"([^"]+)"') { $mcpVer = $matches[1] }
    if ($line -match 'client_version":"([^"]+)"') { $clientVer = $matches[1] }
    if ($line -match 'access_policy":"([^"]+)"') { $accessPol = $matches[1] }
    if ($line -match 'chats_policy":"([^"]+)"') { $dlpPol = $matches[1] }
    if ($line -match 'mcp_policy":"([^"]+)"') { $mcpPol = $matches[1] }
    if ($line -match 'deployment_version":"([^"]+)"') { $deployVer = $matches[1] }
}
if (-not $clientVer) {
    foreach ($line in $browserLines) {
        if ($line -match 'client_version":"([^"]+)"') { $clientVer = $matches[1]; break }
    }
}

[void]$sb.AppendLine("=== VERSIONS ===")
[void]$sb.AppendLine("Browser Extension (DA) Version: $clientVer")
[void]$sb.AppendLine("Proxy Agent Version: $proxyVer")
[void]$sb.AppendLine("MCP Protect Version: $mcpVer")
[void]$sb.AppendLine("Access Policy Version: $accessPol")
[void]$sb.AppendLine("DLP (Chats) Policy Version: $dlpPol")
[void]$sb.AppendLine("MCP Policy Version: $mcpPol")
[void]$sb.AppendLine("Deployment Version: $deployVer")
[void]$sb.AppendLine("")

# --- DLP Incidents Timeline ---
[void]$sb.AppendLine("=== DLP INCIDENT TIMELINE ===")
[void]$sb.AppendLine("")

$incidents = @()
$i = 0
while ($i -lt $allProxyLines.Count) {
    $line = $allProxyLines[$i]

    if ($line -match '^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\].*\[dlp_policy\.py:444\].*Rule ''([^'']+)'' matched.*action=prevent') {
        $ts = $matches[1]
        $rule = $matches[2]

        $dataType = ""
        if ($line -match "data_type='([^']+)'") { $dataType = $matches[1] }

        $app = ""; $url = ""; $inputText = ""
        for ($j = $i + 1; $j -le $i + 10 -and $j -lt $allProxyLines.Count; $j++) {
            $next = $allProxyLines[$j]
            if ($next -match "app=([^,]+), url=([^ ]+)") { $app = $matches[1]; $url = $matches[2] }
            if ($next -match "'old_prompt': '([^']*)'") { $inputText = $matches[1] }
            if ($next -match 'old_prompt": "([^"]+)"') { $inputText = $matches[1] }
        }
        for ($j = $i - 1; $j -ge 0 -and $j -ge $i - 5; $j--) {
            $prev = $allProxyLines[$j]
            if ($prev -match "app=([^,]+), url=([^ ]+)") { $app = $matches[1]; $url = $matches[2]; break }
        }

        $incidents += [PSCustomObject]@{
            Timestamp = [datetime]::ParseExact($ts, "yyyy-MM-dd HH:mm:ss", $null)
            TsString  = $ts
            Rule      = $rule
            DataType  = $dataType
            App       = $app
            Url       = $url
            InputText = $inputText
        }
    }
    $i++
}

$incidents = $incidents | Sort-Object Timestamp -Descending

$incidentCount = $incidents.Count
$n = 0
foreach ($inc in $incidents) {
    $n++
    [void]$sb.AppendLine("--- Incident #$n ---")
    [void]$sb.AppendLine("Timestamp : $($inc.TsString)")
    [void]$sb.AppendLine("Rule      : $($inc.Rule)")
    [void]$sb.AppendLine("Data Type : $($inc.DataType)")
    [void]$sb.AppendLine("Action    : PREVENT (Blocked)")
    if ($inc.App) { [void]$sb.AppendLine("App       : $($inc.App)") }
    if ($inc.Url) { [void]$sb.AppendLine("URL       : $($inc.Url)") }
    if ($inc.InputText) { [void]$sb.AppendLine("Input     : $($inc.InputText)") }
    [void]$sb.AppendLine("")
}

if ($incidentCount -eq 0) {
    [void]$sb.AppendLine("No DLP incidents found in logs.")
}

[void]$sb.AppendLine("==============================================")
[void]$sb.AppendLine("END OF REPORT")
[void]$sb.AppendLine("==============================================")

$sb.ToString() | Out-File -FilePath $outFile -Encoding utf8
Write-Host "Diagnostic report written to $outFile ($incidentCount DLP incidents found)"