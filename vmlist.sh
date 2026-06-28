#!/bin/bash
# vmlist.sh - List all VMs with IP addresses, FQDNs and names

set -e

# Get resource group
RG=$(terraform output -raw resource_group_name 2>/dev/null)
if [ -z "$RG" ]; then
  echo "Error: Could not determine resource group. Run 'make up' first to create VMs."
  exit 1
fi

# Get all VMs with their public IPs
echo "VMs in resource group: $RG"
echo "=========================================="

VMSINFO=$(az vm list-ip-addresses --resource-group "$RG" --output json 2>/dev/null)

if [ -z "$VMSINFO" ] || [ "$VMSINFO" = "[]" ]; then
  echo "No VMs found in resource group: $RG"
  exit 0
fi

# Get public IPs with FQDNs
PUBIPS=$(az network public-ip list --resource-group "$RG" --query "[].{ipAddress:ipAddress, fqdn:dnsSettings.fqdn, name:name}" -o json 2>/dev/null)

# Parse and display VM information
echo ""
echo "NAME                        ANIMAL          PUBLIC IP       FQDN"
echo "========================================================================================================"

echo "$VMSINFO" | jq -r '.[] | "\(.virtualMachine.name)|\(.virtualMachine.network.publicIpAddresses[0].ipAddress // "N/A")"' | \
while IFS='|' read -r name public; do
  # Get FQDN from public IP info
  fqdn=$(echo "$PUBIPS" | jq -r ".[] | select(.ipAddress==\"$public\") | .fqdn // \"N/A\"")
  # Extract animal from VM name (e.g., "cat" from "win11-19b1c1c5-cat")
  animal=$(echo "$name" | rev | cut -d'-' -f1 | rev)

  # Format output with fixed width columns
  printf "%-28s %-15s %-15s %-40s\n" "$name" "$animal" "$public" "$fqdn"
done

echo ""
TOTAL=$(echo "$VMSINFO" | jq 'length')
echo "Total VMs: $TOTAL"
