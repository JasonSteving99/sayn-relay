#!/bin/bash
# Stop and remove the sayn-relay launchd agent.
set -euo pipefail
LABEL="dev.sayn.relay"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist" "$HOME/.local/bin/sayn-relay"
echo "sayn-relay removed."
