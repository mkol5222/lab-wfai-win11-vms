#!/bin/bash
# Sync Win11 VMs to Guacamole - creates per-animal users with access to their own VM only
set -euo pipefail

GUAC_USER="${GUAC_USER:-guacadmin}"
GUAC_PASS="${GUAC_PASS:-Welcom3Hom3}"
USER_PASS="Welcom3Hom3"
MAX_WAIT=300  # Max seconds to wait for Guacamole API
WAIT_INTERVAL=5

# Get the root directory (where Makefile is)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Get VMs from root terraform state
echo "Checking for Win11 VMs..."
cd "$ROOT_DIR"
VMS_JSON=$(dotenvx run --env-file="$ROOT_DIR/.env" --quiet -- terraform output -raw vms_json 2>/dev/null || echo "{}")
if [[ -z "$VMS_JSON" || "$VMS_JSON" == "{}" ]]; then
  echo "Error: No VMs found in terraform output."
  echo "       Deploy VMs first: make up"
  exit 1
fi
VM_COUNT=$(echo "$VMS_JSON" | jq -r 'keys | length')
echo "Found $VM_COUNT VM(s)"

# Get Guacamole URL from terraform state
echo ""
echo "Checking Guacamole deployment..."
cd "$ROOT_DIR/modules/guacamole"
dotenvx run --env-file="$ROOT_DIR/.env" --quiet -- terraform init -input=false >/dev/null 2>&1 || true
GUAC_URL=$(dotenvx run --env-file="$ROOT_DIR/.env" --quiet -- terraform output -raw dashboard_url 2>/dev/null | sed 's|/guacamole/$||')
if [[ -z "$GUAC_URL" ]]; then
  echo "Error: Could not get Guacamole URL from terraform output."
  echo "       Deploy Guacamole first: make rdp-up"
  exit 1
fi
GUAC_API="$GUAC_URL/guacamole/api"
echo "Guacamole URL: $GUAC_URL"

# Wait for Guacamole API to be ready
echo ""
echo "Waiting for Guacamole API to be ready..."
ELAPSED=0
while [[ $ELAPSED -lt $MAX_WAIT ]]; do
  # Try to reach the API (tokens endpoint returns 403 without credentials, which means it's up)
  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 5 "$GUAC_API/tokens" 2>/dev/null || echo "000")

  if [[ "$HTTP_CODE" == "200" || "$HTTP_CODE" == "403" || "$HTTP_CODE" == "405" ]]; then
    echo "Guacamole API is ready (HTTP $HTTP_CODE)"
    break
  fi

  echo "  Waiting... ($ELAPSED/${MAX_WAIT}s) - HTTP $HTTP_CODE"
  sleep $WAIT_INTERVAL
  ELAPSED=$((ELAPSED + WAIT_INTERVAL))
done

if [[ $ELAPSED -ge $MAX_WAIT ]]; then
  echo "Error: Guacamole API not ready after ${MAX_WAIT}s"
  echo "       Check if Guacamole is still starting: ssh to the VM and check 'docker ps'"
  exit 1
fi

# Authenticate to Guacamole
echo ""
echo "Authenticating to Guacamole..."
TOKEN=$(curl -sf -X POST "$GUAC_API/tokens" \
  -d "username=$GUAC_USER&password=$GUAC_PASS" | jq -r '.authToken // empty')

if [[ -z "$TOKEN" ]]; then
  echo "Error: Failed to authenticate to Guacamole"
  echo "       Check credentials: GUAC_USER=$GUAC_USER"
  exit 1
fi
echo "Authenticated successfully"

# Get existing connections and users
EXISTING_CONNS=$(curl -sf "$GUAC_API/session/data/postgresql/connections?token=$TOKEN")
EXISTING_USERS=$(curl -sf "$GUAC_API/session/data/postgresql/users?token=$TOKEN")

echo ""
echo "Syncing $VM_COUNT VM(s) to Guacamole..."
echo ""

# Create/update connections and users for each VM
echo "$VMS_JSON" | jq -r 'to_entries[] | @base64' | while read -r vm_b64; do
  vm=$(echo "$vm_b64" | base64 -d)
  name=$(echo "$vm" | jq -r '.key')
  hostname=$(echo "$vm" | jq -r '.value.hostname // .value.ip')
  rdp_username=$(echo "$vm" | jq -r '.value.username')
  rdp_password=$(echo "$vm" | jq -r '.value.password')

  # Extract animal name from VM name (e.g., "cat" from "win11-19b1c1c5-cat")
  animal=$(echo "$name" | rev | cut -d'-' -f1 | rev)

  # Check if connection exists
  conn_id=$(echo "$EXISTING_CONNS" | jq -r --arg name "$name" '.[] | select(.name == $name) | .identifier // empty')

  # Create/update connection
  conn_payload=$(jq -n \
    --arg name "$name" \
    --arg hostname "$hostname" \
    --arg username "$rdp_username" \
    --arg password "$rdp_password" \
    '{
      parentIdentifier: "ROOT",
      name: $name,
      protocol: "rdp",
      parameters: {
        hostname: $hostname,
        port: "3389",
        username: $username,
        password: $password,
        security: "any",
        "ignore-cert": "true",
        "resize-method": "display-update"
      },
      attributes: {}
    }')

  if [[ -n "$conn_id" ]]; then
    echo "Updating connection: $name"
    curl -sf -X PUT "$GUAC_API/session/data/postgresql/connections/$conn_id?token=$TOKEN" \
      -H "Content-Type: application/json" \
      -d "$conn_payload" >/dev/null
  else
    echo "Creating connection: $name"
    response=$(curl -sf -X POST "$GUAC_API/session/data/postgresql/connections?token=$TOKEN" \
      -H "Content-Type: application/json" \
      -d "$conn_payload")
    conn_id=$(echo "$response" | jq -r '.identifier // empty')
  fi

  # Create user for this animal if not exists
  user_exists=$(echo "$EXISTING_USERS" | jq -r --arg user "$animal" '.[$user] // empty')

  if [[ -z "$user_exists" ]]; then
    echo "Creating user: $animal"
    user_payload=$(jq -n \
      --arg username "$animal" \
      --arg password "$USER_PASS" \
      '{
        username: $username,
        password: $password,
        attributes: {}
      }')
    curl -sf -X POST "$GUAC_API/session/data/postgresql/users?token=$TOKEN" \
      -H "Content-Type: application/json" \
      -d "$user_payload" >/dev/null
  else
    echo "User exists: $animal"
  fi

  # Grant user permission to their connection only
  if [[ -n "$conn_id" ]]; then
    echo "Granting $animal access to $name"
    perm_payload=$(jq -n --arg conn_id "$conn_id" \
      '[{"op":"add","path":"/connectionPermissions/\($conn_id)","value":"READ"}]')
    curl -sf -X PATCH "$GUAC_API/session/data/postgresql/users/$animal/permissions?token=$TOKEN" \
      -H "Content-Type: application/json" \
      -d "$perm_payload" >/dev/null 2>&1 || true
  fi

  echo "---"
done

echo ""
echo "Done! Users can login at: $GUAC_URL/guacamole/"
echo "Each animal user (e.g., 'cat') has password: $USER_PASS"
