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
SPEEDS=(0.8 0.9 1.0 1.1 1.2 1.3 1.4 1.5 1.6)

# ── Arrow-key menu (real terminal) ───────────────────────────────────────────────
# Plain bash 3.2 (macOS /bin/bash): no fractional read timeouts, no associative arrays.

PREVIEW_PID=""
stop_preview() {
  if [ -n "$PREVIEW_PID" ]; then kill "$PREVIEW_PID" 2>/dev/null || true; PREVIEW_PID=""; fi
}
start_preview() { # start_preview VOICE SPEED TEXT: play in the background, cutting off the last one
  stop_preview
  [ -n "${SAYN_SETUP_NO_PREVIEW:-}" ] && return 0
  "$SAYN" --no-progress -v "$1" -s "$2" -t "$3" >/dev/null 2>&1 &
  PREVIEW_PID=$!
  disown "$PREVIEW_PID" 2>/dev/null || true
}
restore_terminal() { stop_preview; printf '\033[?25h'; stty echo icanon 2>/dev/null || true; }

# menu SELECTED_INDEX PREVIEW_CMD LABEL...  → sets MENU_INDEX.
# PREVIEW_CMD is called with the highlighted index whenever the highlight lands somewhere.
menu() {
  local sel="$1" pcmd="$2"; shift 2
  local labels=("$@") n=$# i key rest
  printf '\033[?25l'                       # hide cursor
  for ((i = 0; i < n; i++)); do echo; done # reserve lines
  while true; do
    printf '\033[%dA' "$n"                 # back to the top of the menu
    for ((i = 0; i < n; i++)); do
      if [ "$i" -eq "$sel" ]; then
        printf '\033[2K  \033[1;36m❯ %s\033[0m\n' "${labels[$i]}"
      else
        printf '\033[2K    %s\n' "${labels[$i]}"
      fi
    done
    "$pcmd" "$sel"
    IFS= read -rsn1 key || key=""
    if [ "$key" = $'\033' ]; then IFS= read -rsn2 rest || rest=""; key="$key$rest"; fi
    case "$key" in
      $'\033[A'|$'\033OA'|k) sel=$(( (sel - 1 + n) % n )) ;;
      $'\033[B'|$'\033OB'|j) sel=$(( (sel + 1) % n )) ;;
      "") break ;;                         # Enter
      q) restore_terminal; echo; echo "Cancelled; nothing was changed."; exit 1 ;;
    esac
  done
  stop_preview
  printf '\033[?25h'
  MENU_INDEX=$sel
}

voice_preview() {
  local i="$1"
  [ "$i" -lt "${#VOICES[@]}" ] || { stop_preview; return 0; }
  local id="${VOICES[$i]%%|*}" desc="${VOICES[$i]#*|}"
  start_preview "$id" "$speed" "Hi, I'm ${desc%%:*}. This is how I'll sound when Claude needs you."
}
speed_preview() {
  local i="$1"
  [ "$i" -lt "${#SPEEDS[@]}" ] || { stop_preview; return 0; }
  start_preview "$voice" "${SPEEDS[$i]}" "This is how fast I'll read to you."
}

ask_other_voice() {
  local ans
  while true; do
    read -r -p "  Voice id (see 'sayn --list-voices'): " ans || ans=""
    if [[ "$ans" =~ ^[a-z]{2}_[a-z]+$ ]]; then voice="$ans"; return; fi
    echo "  That doesn't look like a voice id (e.g. af_bella)."
  done
}
ask_other_speed() {
  local ans
  while true; do
    read -r -p "  Speed (0.5 to 2.0): " ans || ans=""
    if [[ "$ans" =~ ^[0-9]+(\.[0-9]+)?$ ]] && awk -v s="$ans" 'BEGIN { exit !(s >= 0.5 && s <= 2.0) }'; then
      speed="$ans"; return
    fi
    echo "  Enter a number from 0.5 to 2.0."
  done
}

if [ -t 0 ] && [ -t 1 ]; then
  trap restore_terminal EXIT
  trap 'restore_terminal; echo; echo "Cancelled; nothing was changed."; exit 1' INT

  # Voices
  labels=(); sel=0
  for i in "${!VOICES[@]}"; do
    id="${VOICES[$i]%%|*}"; desc="${VOICES[$i]#*|}"
    [ "$id" = "$voice" ] && sel=$i
    labels+=("$(printf '%-8s %s' "${desc%%:*}" "${desc#*: }")")
  done
  labels+=("Other… (type a voice id)")
  if ! printf '%s\n' "${VOICES[@]}" | grep -q "^$voice|"; then sel=${#VOICES[@]}; fi
  printf '\033[1mChoose a voice\033[0m   ↑/↓ to move (each plays a preview), Enter to choose, q to quit\n'
  menu "$sel" voice_preview "${labels[@]}"
  if [ "$MENU_INDEX" -lt "${#VOICES[@]}" ]; then voice="${VOICES[$MENU_INDEX]%%|*}"; else ask_other_voice; fi
  echo "  Voice: $voice"
  echo

  # Speed
  labels=(); sel=${#SPEEDS[@]}
  for i in "${!SPEEDS[@]}"; do
    s="${SPEEDS[$i]}"; note=""
    [ "$s" = "1.0" ] && note="normal"
    [ "$s" = "1.2" ] && note="20% faster"
    awk -v a="$s" -v b="$speed" 'BEGIN { exit !(a == b) }' && sel=$i
    labels+=("$(printf '%-4s %s' "$s" "$note")")
  done
  labels+=("Other… (type a speed)")
  printf '\033[1mChoose a reading speed\033[0m   ↑/↓ to move (each plays a preview), Enter to choose\n'
  menu "$sel" speed_preview "${labels[@]}"
  if [ "$MENU_INDEX" -lt "${#SPEEDS[@]}" ]; then speed="${SPEEDS[$MENU_INDEX]}"; else ask_other_speed; fi
  echo "  Speed: $speed"
else
  # ── Typed fallback (no terminal) ───────────────────────────────────────────────
  echo "Voices:"
  for i in "${!VOICES[@]}"; do printf ' %2d) %-11s %s\n' $((i + 1)) "${VOICES[$i]%%|*}" "${VOICES[$i]#*|}"; done
  read -r -p "Voice: number or id [$voice]: " ans || ans=""
  if [[ "$ans" =~ ^[0-9]+$ ]] && [ "$ans" -ge 1 ] && [ "$ans" -le "${#VOICES[@]}" ]; then
    voice="${VOICES[$((ans - 1))]%%|*}"
  elif [[ "$ans" =~ ^[a-z]{2}_[a-z]+$ ]]; then voice="$ans"; fi
  read -r -p "Speed, 0.5 to 2.0 [$speed]: " ans || ans=""
  if [[ "$ans" =~ ^[0-9]+(\.[0-9]+)?$ ]] && awk -v s="$ans" 'BEGIN { exit !(s >= 0.5 && s <= 2.0) }'; then speed="$ans"; fi
fi

write_config "$voice" "$speed"
echo
echo "Saved: voice $voice, speed $speed ($CONFIG)"
