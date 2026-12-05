#!/bin/bash
# Choose sayn's default voice and speed on this Mac (~/.config/sayn/config.toml).
# Messages from Claude use this voice unless they ask for another one.
#
# Usage: setup.sh             interactive picker with audio previews
#        setup.sh --defaults  no questions: Bella at 1.2, only if there is no config yet
#
# Only the top-level `voice` and `speed` lines are touched; everything else in the config
# (model, [pronounce], [[rules]], …) is kept.
set -euo pipefail

DEF_VOICE="af_bella"
DEF_SPEED="1.2"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/sayn/config.toml"
SAYN="$(command -v sayn || echo "$HOME/.cargo/bin/sayn")"

# id|description, shown as a numbered menu
VOICES=(
  "af_bella|Bella: American, female, warm (default)"
  "af_heart|Heart: American, female, bright"
  "af_nicole|Nicole: American, female, soft"
  "af_sky|Sky: American, female, light"
  "am_michael|Michael: American, male, steady"
  "am_onyx|Onyx: American, male, deep"
  "am_puck|Puck: American, male, playful"
  "bf_emma|Emma: British, female, clear"
  "bf_lily|Lily: British, female, gentle"
  "bm_george|George: British, male, classic"
  "bm_daniel|Daniel: British, male, calm"
  "bm_fable|Fable: British, male, storyteller"
)

current() { # current() voice|speed → value from config, if any
  [ -f "$CONFIG" ] || return 0
  awk -v k="$1" '/^[[:space:]]*\[/ { exit }
    $0 ~ "^[[:space:]]*" k "[[:space:]]*=" { sub(/^[^=]*=[[:space:]]*/, ""); sub(/[[:space:]]*#.*/, "");
      gsub(/"/, ""); print; exit }' "$CONFIG"
}

write_config() { # write_config VOICE SPEED
  mkdir -p "$(dirname "$CONFIG")"
  [ -f "$CONFIG" ] || printf '# sayn config: command-line flags override these.\n' > "$CONFIG"
  local tmp; tmp=$(mktemp)
  awk -v voice="$1" -v speed="$2" '
    function emit_missing() {
      if (!dv) print "voice = \"" voice "\""; if (!ds) print "speed = " speed; dv = ds = 1 }
    !done && /^[[:space:]]*\[/ { emit_missing(); done = 1 }
    !done && /^[[:space:]]*voice[[:space:]]*=/ { print "voice = \"" voice "\""; dv = 1; next }
    !done && /^[[:space:]]*speed[[:space:]]*=/ { print "speed = " speed; ds = 1; next }
    { print }
    END { if (!done) emit_missing() }' "$CONFIG" > "$tmp"
  mv "$tmp" "$CONFIG"
}

preview() { # preview VOICE SPEED
  [ -n "${SAYN_SETUP_NO_PREVIEW:-}" ] && return 0
  local name; name=$(printf '%s' "$1" | sed 's/^.._//')
  "$SAYN" --no-progress -v "$1" -s "$2" \
    -t "Hi, I'm ${name}. This is how I'll sound when Claude needs you." >/dev/null 2>&1 ||
    echo "  (couldn't play a preview)"
}

if [ "${1:-}" = "--defaults" ]; then
  if [ -f "$CONFIG" ]; then
    echo "Keeping your sayn config: voice $(current voice || true), speed $(current speed || true) ($CONFIG)"
  else
    write_config "$DEF_VOICE" "$DEF_SPEED"
    echo "Default voice set: Bella ($DEF_VOICE) at speed $DEF_SPEED ($CONFIG)"
  fi
  exit 0
fi

voice="$(current voice || true)"; voice="${voice:-$DEF_VOICE}"
speed="$(current speed || true)"; speed="${speed:-$DEF_SPEED}"

echo "Pick the default voice for messages from Claude (Enter keeps the current one)."
while true; do
  echo
  for i in "${!VOICES[@]}"; do
    id="${VOICES[$i]%%|*}"; desc="${VOICES[$i]#*|}"
    mark=" "; [ "$id" = "$voice" ] && mark="*"
    printf ' %s %2d) %-11s %s\n' "$mark" $((i + 1)) "$id" "$desc"
  done
  echo "     or type any id from 'sayn --list-voices'"
  read -r -p "Voice [$voice]: " ans || ans=""
  if [ -n "$ans" ]; then
    if [[ "$ans" =~ ^[0-9]+$ ]] && [ "$ans" -ge 1 ] && [ "$ans" -le "${#VOICES[@]}" ]; then
      voice="${VOICES[$((ans - 1))]%%|*}"
    elif [[ "$ans" =~ ^[a-z]{2}_[a-z]+$ ]]; then
      voice="$ans"
    else
      echo "  Not a menu number or voice id."; continue
    fi
  fi
  echo "  Playing ${voice}…"; preview "$voice" "$speed"
  read -r -p "Keep $voice? [Y/n] " ok || ok=""
  case "$ok" in [nN]*) continue ;; *) break ;; esac
done

echo
echo "Pick the reading speed: 1.0 is normal, 1.2 is 20% faster (0.5 to 2.0)."
while true; do
  read -r -p "Speed [$speed]: " ans || ans=""
  if [ -n "$ans" ]; then
    if [[ "$ans" =~ ^[0-9]+(\.[0-9]+)?$ ]] && awk -v s="$ans" 'BEGIN { exit !(s >= 0.5 && s <= 2.0) }'; then
      speed="$ans"
    else
      echo "  Enter a number from 0.5 to 2.0."; continue
    fi
  fi
  echo "  Playing $voice at ${speed}…"; preview "$voice" "$speed"
  read -r -p "Keep speed $speed? [Y/n] " ok || ok=""
  case "$ok" in [nN]*) continue ;; *) break ;; esac
done

write_config "$voice" "$speed"
echo
echo "Saved: voice $voice, speed $speed ($CONFIG)"
