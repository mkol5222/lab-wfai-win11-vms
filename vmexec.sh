#!/bin/bash
# vmexec.sh - Execute PowerShell script on VMs and collect output
# Usage: ./vmexec.sh <script-path> [vm-name-filter]
# Examples:
#   ./vmexec.sh script.ps1              # Execute on all VMs
#   ./vmexec.sh script.ps1 cat          # Execute on VM with 'cat' in name
#   ./vmexec.sh script.ps1 19b1c1c5-cat # Execute on specific VM

set -e

SCRIPT_PATH="${1}"
VM_FILTER="${2:-*}"

# Validate inputs
if [ -z "$SCRIPT_PATH" ]; then
  echo "Usage: ./vmexec.sh <script-path> [vm-name-filter]"
  echo ""
  echo "Examples:"
  echo "  ./vmexec.sh script.ps1              # Execute on all VMs"
  echo "  ./vmexec.sh script.ps1 cat          # Execute on VM with 'cat' in name"
  echo "  ./vmexec.sh script.ps1 19b1c1c5-cat # Execute on specific VM"
  exit 1
fi

if [ ! -f "$SCRIPT_PATH" ]; then
  echo "Error: Script not found: $SCRIPT_PATH"
  exit 1
fi

SCRIPT_NAME=$(basename "$SCRIPT_PATH")

# Get resource group and all VMs
RG=$(terraform output -raw resource_group_name 2>/dev/null)
if [ -z "$RG" ]; then
  echo "Error: Could not determine resource group. Run 'make up' first to create VMs."
  exit 1
fi

# Get all VM names from Azure CLI
VM_NAMES=$(az vm list --resource-group "$RG" --query "[].name" -o tsv 2>/dev/null)

if [ -z "$VM_NAMES" ]; then
  echo "Error: No VMs found in resource group: $RG"
  echo "Run 'make up' first to create VMs."
  exit 1
fi

# Filter VMs based on pattern
MATCHED_VMS=""
for vm in $VM_NAMES; do
  if [ "$VM_FILTER" = "*" ] || [[ "$vm" == *"$VM_FILTER"* ]]; then
    MATCHED_VMS="$MATCHED_VMS $vm"
  fi
done

if [ -z "$MATCHED_VMS" ]; then
  echo "Error: No VMs matching pattern: $VM_FILTER"
  echo "Available VMs: $VM_NAMES"
  exit 1
fi

echo "Script: $SCRIPT_NAME"
echo "Target VMs: $MATCHED_VMS"
echo "=========================================="
echo ""

# Read script content
SCRIPT_CONTENT=$(cat "$SCRIPT_PATH")

# Execute on each matched VM
EXECUTED_COUNT=0
FAILED_COUNT=0

for VM_NAME in $MATCHED_VMS; do
  echo ">>> Executing on $VM_NAME..."
  echo ""
  
  # Create wrapper PowerShell script that captures output
  cat > /tmp/exec_wrapper.ps1 <<'EOF'
# Execution wrapper with output capture
$ErrorActionPreference = "Continue"
$WarningPreference = "Continue"

try {
    # Change to user home directory
    $HomeDir = [Environment]::GetFolderPath('UserProfile')
    Set-Location $HomeDir
    
    Write-Host "Working directory: $(Get-Location)"
    Write-Host "User: $env:USERNAME"
    Write-Host "=========================================="
    Write-Host ""
    
    # Execute the script
    & {
EOF
  
  # Append the user's script
  echo "$SCRIPT_CONTENT" >> /tmp/exec_wrapper.ps1
  
  # Close the wrapper
  cat >> /tmp/exec_wrapper.ps1 <<'EOF'
    }
    
    Write-Host ""
    Write-Host "=========================================="
    Write-Host "Execution completed successfully"
    exit 0
}
catch {
    Write-Host ""
    Write-Host "=========================================="
    Write-Host "ERROR: $_" -ForegroundColor Red
    Write-Host "Exception: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
EOF
  
  # Execute on VM using Azure CLI run-command
  OUTPUT=$(az vm run-command invoke \
    --resource-group "$RG" \
    --name "$VM_NAME" \
    --command-id RunPowerShellScript \
    --scripts @/tmp/exec_wrapper.ps1 \
    --query 'value[0].message' \
    --output tsv 2>&1)
  
  EXIT_CODE=$?
  
  if [ $EXIT_CODE -eq 0 ]; then
    echo "$OUTPUT"
    EXECUTED_COUNT=$((EXECUTED_COUNT + 1))
  else
    echo "ERROR: Execution failed"
    echo "$OUTPUT"
    FAILED_COUNT=$((FAILED_COUNT + 1))
  fi
  
  echo ""
  echo ""
done

# Cleanup
rm -f /tmp/exec_wrapper.ps1

echo "=========================================="
echo "Summary:"
echo "  Total VMs: $((EXECUTED_COUNT + FAILED_COUNT))"
echo "  Successful: $EXECUTED_COUNT"
echo "  Failed: $FAILED_COUNT"

if [ $FAILED_COUNT -eq 0 ]; then
  exit 0
else
  exit 1
fi
