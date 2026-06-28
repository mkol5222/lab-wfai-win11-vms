# BGInfo setup - displays VM info on desktop wallpaper
# Terraform template variables: animal = ${animal}, vm_name = ${vm_name}
$ErrorActionPreference = 'SilentlyContinue'

$animal = "${animal}"
$vmName = "${vm_name}"

$bginfoDir = "C:\BGInfo"
$bginfoExe = "$bginfoDir\Bginfo64.exe"

# Create directory
New-Item -ItemType Directory -Path $bginfoDir -Force | Out-Null

# Download BGInfo from Sysinternals
$url = "https://live.sysinternals.com/Bginfo64.exe"
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $url -OutFile $bginfoExe -UseBasicParsing -TimeoutSec 30
} catch {
    Write-Host "Failed to download BGInfo: $_"
}

# Accept EULA in registry
$eulaPath = "HKCU:\Software\Sysinternals\BGInfo"
New-Item -Path $eulaPath -Force | Out-Null
Set-ItemProperty -Path $eulaPath -Name "EulaAccepted" -Value 1 -Type DWord

# Set for LocalSystem (used by extensions)
$eulaSysPath = "HKLM:\SOFTWARE\Sysinternals\BGInfo"
New-Item -Path $eulaSysPath -Force | Out-Null
Set-ItemProperty -Path $eulaSysPath -Name "EulaAccepted" -Value 1 -Type DWord

# Also set for default user profile (new users)
$defaultUserReg = "C:\Users\Default\NTUSER.DAT"
if (Test-Path $defaultUserReg) {
    reg load "HKU\DefaultUser" $defaultUserReg 2>$null
    reg add "HKU\DefaultUser\Software\Sysinternals\BGInfo" /v EulaAccepted /t REG_DWORD /d 1 /f 2>$null
    reg unload "HKU\DefaultUser" 2>$null
}

# Create registry key for auto-start at logon
$regPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
if (Test-Path $bginfoExe) {
    Set-ItemProperty -Path $regPath -Name "BGInfo" -Value "`"$bginfoExe`" /NOLICPROMPT /TIMER:0" -Type String
}

# Create VM info text file on Public Desktop for easy reference
$desk = Join-Path $env:PUBLIC "Desktop"
$ip = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.InterfaceAlias -notlike "*Loopback*" -and $_.IPAddress -notlike "169.*" } | Select-Object -First 1).IPAddress
$hostname = $env:COMPUTERNAME
$publicIp = try { (Invoke-WebRequest -Uri "https://api.ipify.org" -UseBasicParsing -TimeoutSec 5).Content } catch { "N/A" }

$infoContent = @"
========================================
  VM: $vmName
  Animal: $($animal.ToUpper())
========================================

Hostname:   $hostname
Private IP: $ip
Public IP:  $publicIp
Username:   hiro
Password:   Welcom3Hom3!

========================================
"@
$infoContent | Out-File -FilePath "$desk\VM-INFO-$animal.txt" -Encoding UTF8

# Run BGInfo now if available (uses default config showing hostname, IP, OS, etc.)
if (Test-Path $bginfoExe) {
    Start-Process -FilePath $bginfoExe -ArgumentList "/NOLICPROMPT", "/TIMER:0" -WindowStyle Hidden -Wait
    Write-Host "BGInfo installed and configured for $vmName ($animal)"
} else {
    Write-Host "BGInfo download failed, but VM info file created on Desktop"
}
