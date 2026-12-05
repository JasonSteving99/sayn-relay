#!/bin/bash
# Install sayn-relay on the Mac. Explains each step and asks before changing anything.
#
# Without cloning:
#   curl -fsSL https://raw.githubusercontent.com/JasonSteving99/sayn-relay/main/host/install.sh | bash
#   … | bash -s -- [options]
# From a clone:
#   host/install.sh [options]
#
# Options:
#   --setup     always run the voice/speed picker
#   --defaults  don't offer the picker: Bella at 1.2 unless you already have a sayn config
#   --yes, -y   answer yes to the install steps (needed when there is no terminal to ask)
set -euo pipefail

REPO="JasonSteving99/sayn-relay"
REF="${SAYN_RELAY_REF:-main}"
LABEL="dev.sayn.relay"
BIN_DIR="$HOME/.local/bin"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/sayn-relay.log"

voice_mode=""; yes=""
for arg in "$@"; do
  case "$arg" in
    --setup|--defaults) voice_mode="$arg" ;;
    --yes|-y) yes=1 ;;
    -h|--help) sed -n '2,13p' "${BASH_SOURCE[0]:-/dev/null}" 2>/dev/null | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg (try --help)" >&2; exit 2 ;;
  esac
done

# Questions come from the terminal even when this script itself arrives on stdin.
TTY=""
if { : </dev/tty; } 2>/dev/null; then TTY=/dev/tty; fi

bold() { printf '\033[1m%s\033[0m\n' "$*"; }

# confirm "question" → 0 on yes. --yes answers yes; no terminal and no --yes answers no.
confirm() {
  if [ -n "$yes" ]; then echo "$1 [y/N] y (--yes)"; return 0; fi
  [ -n "$TTY" ] || return 1
  local ans; read -r -p "$1 [y/N] " ans <"$TTY" || ans=""
  case "$ans" in [yY]*) return 0 ;; *) return 1 ;; esac
}

if [ -z "$TTY" ] && [ -z "$yes" ]; then
  cat >&2 <<EOF
sayn-relay's installer asks before each change, but there's no terminal to ask in.
Run it from a terminal, or pass --yes to accept the install steps:
  curl -fsSL https://raw.githubusercontent.com/$REPO/main/host/install.sh | bash -s -- --yes
Nothing was changed.
EOF
  exit 1
fi

bold "sayn-relay installer"
cat <<EOF
Lets Claude Code running in Docker Sandboxes speak to you out loud on this Mac:
the sayn-notify plugin in a sandbox drops short messages in the project folder, and a
small background service here reads them aloud with sayn (local text-to-speech).
Each step below is explained first, and nothing is installed unless you say yes.

EOF

# ── Prerequisites ────────────────────────────────────────────────────────────────
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:$PATH"
command -v sbx >/dev/null || {
  echo "sbx (Docker Sandboxes) not found: install it first (https://www.docker.com/products/docker-sandboxes)" >&2
  exit 1; }

# Run from a clone, or (piped from curl) fetch the repo's files into a temp dir.
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "$(dirname "${BASH_SOURCE[0]}")/sayn-relay" ]; then
  HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  echo "Downloading $REPO@${REF} to a temporary folder…"
  curl -fsSL "https://github.com/$REPO/archive/refs/heads/$REF.tar.gz" | tar -xz -C "$TMP"
  HERE="$(echo "$TMP"/*/host)"
  echo
fi

# ── Step 1: sayn ─────────────────────────────────────────────────────────────────
bold "1. Text-to-speech (sayn)"
if command -v sayn >/dev/null; then
  echo "Already installed: $(command -v sayn)"
else
  command -v cargo >/dev/null || {
    echo "sayn isn't installed and needs Rust's cargo to build: install Rust from https://rustup.rs, then re-run." >&2
    exit 1; }
  cat <<EOF
sayn isn't installed. This runs 'cargo install sayn', which builds it from crates.io into
~/.cargo/bin (a minute or two). Its voice model (~90 MB) downloads on first use into
~/Library/Caches/sayn.
EOF
  if confirm "Install sayn now?"; then
    cargo install sayn
  else
    echo "Skipped. sayn-relay needs sayn, so stopping here. Nothing else was changed."; exit 1
  fi
fi
echo

# ── Step 2: default voice ────────────────────────────────────────────────────────
bold "2. Default voice and speed"
echo "Messages use this voice unless Claude is asked for another one."
if [ -z "$voice_mode" ] && [ -n "$TTY" ]; then
  read -r -p "Pick your default voice and speed now, with previews? (otherwise Bella at 1.2) [y/N] " ans <"$TTY" || ans=""
  case "$ans" in [yY]*) voice_mode="--setup" ;; esac
fi
if [ "$voice_mode" = "--setup" ] && [ -n "$TTY" ]; then
  "$HERE/setup.sh" <"$TTY"
else
  "$HERE/setup.sh" --defaults
fi
echo

# ── Step 3: background service ───────────────────────────────────────────────────
bold "3. Background service (launchd)"
already=""; [ -f "$PLIST" ] && already=1
cat <<EOF
To speak messages from your sandboxes, a small script needs to run in the background.
${already:+It is already installed; saying yes updates it to this version. }This will:
  • copy the script to         $BIN_DIR/sayn-relay
  • create a login item at     $PLIST
    (a per-user launchd agent: starts when you log in, restarts if it stops)
  • start it now with launchctl
While running, it checks 'sbx ls' every 10s for running sandboxes and looks for new
messages in their project folders' .sayn-queue/ every second. It never connects to the
network. Log: $LOG
Undo any time with host/uninstall.sh (stops it and removes both files).
EOF
if ! confirm "Install and start the background service?"; then
  cat <<EOF
Skipped: nothing was installed for the background service.
You can instead run it by hand while you work:  bash "$HERE/sayn-relay"
${TMP:+(that copy is temporary: clone https://github.com/$REPO to keep one)}
EOF
  exit 0
fi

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
echo
bold "Done: sayn-relay is running."
cat <<EOF
Next, in each sandbox's Claude Code session:
  /plugin install sayn-notify --marketplace $REPO
then ask for pings with:  /sayn-notify:get-attention <what to ping you about>
EOF
