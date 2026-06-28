#!/bin/bash
# vmupload.sh - Upload files to VMs

set -e

FILE_PATH="${1}"
VM_FILTER="${2:-*}"

if [ -z "$FILE_PATH" ]; then
  echo "Usage: ./vmupload.sh <file-path> [vm-name-filter]"
  exit 1
fi

[ -f "$FILE_PATH" ] || { echo "Error: File not found: $FILE_PATH"; exit 1; }

FILENAME=$(basename "$FILE_PATH")
FILE_SIZE=$(stat -c%s "$FILE_PATH" 2>/dev/null)
[ "$FILE_SIZE" -le 52428800 ] || { echo "Error: File too large (>50MB)"; exit 1; }

RG=$(terraform output -raw resource_group_name 2>/dev/null) || { echo "Error: Run 'make up' first"; exit 1; }
VM_NAMES=$(az vm list --resource-group "$RG" --query "[].name" -o tsv 2>/dev/null) || { echo "Error: Could not list VMs"; exit 1; }
[ -n "$VM_NAMES" ] || { echo "Error: No VMs found"; exit 1; }

MATCHED_VMS=""
for vm in $VM_NAMES; do
  if [ "$VM_FILTER" = "*" ] || [[ "$vm" == *"$VM_FILTER"* ]]; then
    MATCHED_VMS="$MATCHED_VMS $vm"
  fi
done
[ -n "$MATCHED_VMS" ] || { echo "Error: No VMs matching pattern: $VM_FILTER"; exit 1; }

echo "Preparing file for upload..."
FILE_B64=$(base64 < "$FILE_PATH" | tr -d '\n')

UPLOADED_COUNT=0
for VM_NAME in $MATCHED_VMS; do
  echo "Uploading $FILENAME to $VM_NAME..."
  
  # Write PowerShell script directly with base64 content
  # Use hardcoded path to admin user's Desktop since script runs as SYSTEM
  cat > /tmp/upload_${VM_NAME}.ps1 << 'EOFPWSH'
$ErrorActionPreference = "Stop"
$AdminUser = "hiro"
$DesktopPath = "C:\Users\$AdminUser\Desktop"
$OutputFile = Join-Path $DesktopPath 'FILENAME_PLACEHOLDER'
$Base64String = 'BASE64_PLACEHOLDER'

try {
  # Create Desktop directory if it doesn't exist
  if (-not (Test-Path $DesktopPath)) {
    New-Item -ItemType Directory -Path $DesktopPath -Force | Out-Null
  }
  
  $DecodedBytes = [System.Convert]::FromBase64String($Base64String)
  [System.IO.File]::WriteAllBytes($OutputFile, $DecodedBytes)
  Write-Host "File uploaded to: $OutputFile"
} catch {
  Write-Host "ERROR: $_"
  exit 1
}
EOFPWSH

  # Use sed to replace placeholders - base64 might have slashes so use | as delimiter
  sed -i "s|FILENAME_PLACEHOLDER|$FILENAME|g" /tmp/upload_${VM_NAME}.ps1
  sed -i "s|BASE64_PLACEHOLDER|$FILE_B64|g" /tmp/upload_${VM_NAME}.ps1
  
  OUTPUT=$(az vm run-command invoke \
    --resource-group "$RG" \
    --name "$VM_NAME" \
    --command-id RunPowerShellScript \
    --scripts @/tmp/upload_${VM_NAME}.ps1 \
    --query 'value[0].message' \
    --output tsv 2>&1) || true
  
  if echo "$OUTPUT" | grep -qi "uploaded"; then
    echo "  ✓ $(echo "$OUTPUT" | grep -i "File uploaded" | head -1)"
    UPLOADED_COUNT=$((UPLOADED_COUNT + 1))
  else
    echo "  ✗ Failed"
    [ -n "$OUTPUT" ] && echo "    $OUTPUT"
  fi
  
  rm -f /tmp/upload_${VM_NAME}.ps1
done

echo ""
echo "=========================================="
echo "Upload complete: $UPLOADED_COUNT/$(($(echo "$MATCHED_VMS" | wc -w))) VMs"
