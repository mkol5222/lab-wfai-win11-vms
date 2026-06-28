#!/bin/bash
# Update macOS Windows App bookmarks for Win11 VMs
set -euo pipefail

WINAPP="/Applications/Windows App.app/Contents/MacOS/Windows App"

if [[ ! -x "$WINAPP" ]]; then
  echo "Error: Windows App not found at $WINAPP"
  exit 1
fi

# Get the root directory (where Makefile is)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Get VMs from terraform state
cd "$ROOT_DIR"
VMS_JSON=$(dotenvx run --env-file="$ROOT_DIR/.env" --quiet -- terraform output -raw vms_json 2>/dev/null || echo "{}")
if [[ -z "$VMS_JSON" || "$VMS_JSON" == "{}" ]]; then
  echo "Error: No VMs found. Deploy some first: make up"
  exit 1
fi

echo "Updating Windows App bookmarks..."
echo "VMs found: $(echo "$VMS_JSON" | jq -r 'keys | length')"
echo ""

# Get existing bookmarks once
EXISTING_BOOKMARKS=$("$WINAPP" --script bookmark list 2>/dev/null || true)

# Delete existing bookmarks by friendly name
delete_bookmarks_by_name() {
  local fname="$1"
  # Format: "friendlyname", UUID
  { echo "$EXISTING_BOOKMARKS" | grep "\"$fname\"" || true; } | while read -r line; do
    local old_uuid=$(echo "$line" | sed 's/.*", //')
    if [[ -n "$old_uuid" ]]; then
      echo "  Deleting old bookmark: $old_uuid"
      "$WINAPP" --script bookmark delete "$old_uuid" 2>/dev/null || true
    fi
  done
}

# Generate deterministic UUID from VM name (consistent across runs)
generate_uuid() {
  local name="$1"
  # Use md5 hash of name to create a deterministic UUID v4-like string
  local hash=$(echo -n "winapp-bookmark-$name" | md5 | head -c 32)
  echo "${hash:0:8}-${hash:8:4}-${hash:12:4}-${hash:16:4}-${hash:20:12}" | tr '[:lower:]' '[:upper:]'
}

# Process each VM
echo "$VMS_JSON" | jq -r 'to_entries[] | @base64' | while read -r vm_b64; do
  vm=$(echo "$vm_b64" | base64 -d)
  name=$(echo "$vm" | jq -r '.key')
  hostname=$(echo "$vm" | jq -r '.value.hostname')
  username=$(echo "$vm" | jq -r '.value.username')
  password=$(echo "$vm" | jq -r '.value.password')

  # Generate deterministic UUID for this VM
  uuid=$(generate_uuid "$name")

  # Extract friendly name (e.g., "cat-19b1c1c5" from "win11-19b1c1c5-cat")
  # Format: take animal and envid parts
  envid=$(echo "$name" | cut -d'-' -f2)
  animal=$(echo "$name" | rev | cut -d'-' -f1 | rev)
  friendlyname="${animal}-${envid}"

  echo "Bookmark: $friendlyname"

  # Delete any existing bookmarks with same friendly name
  delete_bookmarks_by_name "$friendlyname"

  echo "  Creating: $uuid"
  echo "  Host: $hostname"
  echo "  User: $username"

  "$WINAPP" --script bookmark write "$uuid" \
    --hostname "$hostname" \
    --username "$username" \
    --password "$password" \
    --friendlyname "$friendlyname"

  echo "  Done!"
  echo ""
done

echo "All bookmarks updated."
echo ""

# Ask to restart Windows App (only if interactive terminal available)
if [ -c /dev/tty ]; then
  read -p "Restart Windows App to apply changes? [y/N] " -n 1 -r < /dev/tty
  echo ""
  if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "Restarting Windows App..."
    osascript -e 'quit app "Windows App"' 2>/dev/null || true
    sleep 1
    open -a 'Windows App'
    echo "Done!"
  else
    echo "Skipped. Open Windows App manually to see changes."
  fi
else
  echo "Open Windows App manually to see changes."
fi
