#!/bin/bash
# Delete all Windows App bookmarks
set -euo pipefail

WINAPP="/Applications/Windows App.app/Contents/MacOS/Windows App"

if [[ ! -x "$WINAPP" ]]; then
  echo "Error: Windows App not found at $WINAPP"
  exit 1
fi

# Get all bookmarks
BOOKMARKS=$("$WINAPP" --script bookmark list 2>/dev/null || true)

if [[ -z "$BOOKMARKS" ]]; then
  echo "No bookmarks found."
  exit 0
fi

echo "Deleting all Windows App bookmarks..."
echo ""

# Delete each bookmark
echo "$BOOKMARKS" | while read -r line; do
  # Format: "friendlyname", UUID
  uuid=$(echo "$line" | sed 's/.*", //')
  name=$(echo "$line" | sed 's/", .*//' | tr -d '"')
  if [[ -n "$uuid" ]]; then
    echo "Deleting: $name ($uuid)"
    "$WINAPP" --script bookmark delete "$uuid" 2>/dev/null || true
  fi
done

echo ""
echo "All bookmarks deleted."
