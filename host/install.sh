#!/bin/bash
# Install sayn-relay on the Mac as a launchd agent that starts at login.
# Usage: host/install.sh        (re-run safely to update)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
LABEL="dev.sayn.relay"
BIN_DIR="$HOME/.local/bin"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/sayn-relay.log"

command -v sayn >/dev/null || [ -x "$HOME/.cargo/bin/sayn" ] || {
  echo "sayn not found: run 'cargo install sayn' first" >&2; exit 1; }
command -v sbx >/dev/null || [ -x /opt/homebrew/bin/sbx ] || {
  echo "sbx (Docker Sandboxes) not found" >&2; exit 1; }

mkdir -p "$BIN_DIR" "$(dirname "$PLIST")" "$(dirname "$LOG")"
install -m 755 "$HERE/sayn-relay" "$BIN_DIR/sayn-relay"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$BIN_DIR/sayn-relay</string></array>
  <key>EnvironmentVariables</key><dict>
    <key>PATH</key><string>$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin</string>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Interactive</string>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "sayn-relay installed and running. Log: $LOG"
