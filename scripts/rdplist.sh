#!/bin/bash
# rdplist.sh - List Win11 VMs with Guacamole credentials and links
set -euo pipefail

USER_PASS="Welcom3Hom3"

# Get the root directory (where Makefile is)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Get Guacamole URL from terraform state, use example if not deployed
cd "$ROOT_DIR/modules/guacamole"
dotenvx run --env-file="$ROOT_DIR/.env" --quiet -- terraform init -input=false >/dev/null 2>&1 || true
GUAC_URL=$(dotenvx run --env-file="$ROOT_DIR/.env" --quiet -- terraform output -raw dashboard_url 2>/dev/null | sed 's|/$||' || true)
if [[ -z "$GUAC_URL" ]]; then
  GUAC_URL="https://guacamole.example.com/guacamole"
fi

# Get VMs from root terraform state
cd "$ROOT_DIR"
VMS_JSON=$(dotenvx run --env-file="$ROOT_DIR/.env" --quiet -- terraform output -raw vms_json 2>/dev/null || echo "{}")
if [[ -z "$VMS_JSON" || "$VMS_JSON" == "{}" ]]; then
  echo "Error: No VMs found. Deploy some first: make up"
  exit 1
fi

# Print header
echo "USERNAME        PASSWORD        IP              LINK"
echo "====================================================================================================="

# List each VM with Guacamole credentials
echo "$VMS_JSON" | jq -r 'to_entries[] | @base64' | while read -r vm_b64; do
  vm=$(echo "$vm_b64" | base64 -d)
  name=$(echo "$vm" | jq -r '.key')
  ip=$(echo "$vm" | jq -r '.value.ip // "N/A"')

  # Extract animal name from VM name (e.g., "cat" from "win11-19b1c1c5-cat")
  animal=$(echo "$name" | rev | cut -d'-' -f1 | rev)

  printf "%-15s %-15s %-15s %s\n" "$animal" "$USER_PASS" "$ip" "$GUAC_URL"
done
