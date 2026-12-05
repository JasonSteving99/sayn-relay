#!/bin/bash
# Install sayn-relay on the Mac as a launchd agent that starts at login.
#
# Without cloning:
#   curl -fsSL https://raw.githubusercontent.com/JasonSteving99/sayn-relay/main/host/install.sh | bash
#   … | bash -s -- --setup      (or --defaults)
# From a clone:
#   host/install.sh             re-run safely to update; offers to pick a voice if interactive
#   host/install.sh --setup     always run the voice/speed picker
#   host/install.sh --defaults  never ask: Bella at 1.2 unless you already have a config
set -euo pipefail

REPO="JasonSteving99/sayn-relay"
REF="${SAYN_RELAY_REF:-main}"
LABEL="dev.sayn.relay"
BIN_DIR="$HOME/.local/bin"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/sayn-relay.log"

# Run from a clone, or (piped from curl) fetch the repo's files into a temp dir.
HERE=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "$(dirname "${BASH_SOURCE[0]}")/sayn-relay" ]; then
  HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  echo "Downloading $REPO@${REF}…"
  curl -fsSL "https://github.com/$REPO/archive/refs/heads/$REF.tar.gz" | tar -xz -C "$TMP"
  HERE="$(echo "$TMP"/*/host)"
fi

# Questions come from the terminal even when this script itself arrives on stdin.
TTY=""
if { : </dev/tty; } 2>/dev/null; then TTY=/dev/tty; fi

export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:$PATH"
command -v sbx >/dev/null || {
  echo "sbx (Docker Sandboxes) not found: install it first (https://www.docker.com/products/docker-sandboxes)" >&2
  exit 1; }
if ! command -v sayn >/dev/null; then
  command -v cargo >/dev/null || {
    echo "sayn needs Rust's cargo: install it from https://rustup.rs, then re-run" >&2; exit 1; }
  echo "Installing sayn (local text-to-speech; takes a minute or two)…"
  cargo install sayn
fi

# Default voice and speed (sayn's config). Never overwrites an existing config unless you
# choose to go through the picker.
mode="${1:-}"
if [ "$mode" != "--setup" ] && [ "$mode" != "--defaults" ] && [ -n "$TTY" ]; then
  read -r -p "Pick your default voice and speed now? (otherwise Bella at 1.2) [y/N] " ans <"$TTY" || ans=""
  case "$ans" in [yY]*) mode="--setup" ;; esac
fi
if [ "$mode" = "--setup" ] && [ -n "$TTY" ]; then
  "$HERE/setup.sh" <"$TTY"
else
  "$HERE/setup.sh" --defaults
fi
echo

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
