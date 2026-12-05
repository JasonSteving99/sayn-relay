#!/bin/sh
# Speak a short message out loud on the user's computer.
#   - If `sayn` is installed here (Claude running directly on the Mac), speak now.
#   - Otherwise (e.g. inside a Docker Sandbox) queue it in <workspace>/.sayn-queue/
#     for the host's sayn-relay daemon, which speaks it within a second or two.
#
# Usage: say.sh [--voice NAME] "message"   (or the message on stdin)
#   --voice / -v NAME   a sayn voice (e.g. am_onyx; `sayn --list-voices` on the Mac), or
#                       default  (default) the host's configured voice and speed
#                                (~/.config/sayn/config.toml; Bella at 1.2 out of the box)
#                       auto     a fixed voice per workspace, so different sandboxes sound
#                                different
#   SAYN_VOICE          same values; the flag wins
# Prints where the message went. Exits non-zero only if it could not be delivered.

# Voices `auto` picks from (all English). The order is part of the workspace → voice mapping.
AUTO_VOICES="af_heart af_bella af_nicole am_michael am_onyx bf_emma bm_george bm_daniel"

voice="${SAYN_VOICE:-default}"
while [ $# -gt 0 ]; do
  case "$1" in
    (-v|--voice) voice="${2:-default}"; shift 2 ;;
    (--voice=*)  voice="${1#--voice=}"; shift ;;
    (--) shift; break ;;
    (*) break ;;
  esac
done

text="$*"
[ -n "$text" ] || text=$(cat 2>/dev/null)
text=$(printf '%s' "$text" | tr '\n' ' ' | tr -s ' ' | sed 's/^ //; s/ $//' | head -c 600)
[ -n "$text" ] || { echo "say.sh: no message given" >&2; exit 2; }

# The workspace root, which is what the host daemon watches:
#   1. $CLAUDE_PROJECT_DIR (set in hooks)
#   2. the host-shared mount containing $PWD (Docker Sandboxes mount workspaces via virtiofs)
#   3. the git top level, else $PWD
workspace_root() {
  if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then printf '%s' "$CLAUDE_PROJECT_DIR"; return; fi
  if [ -r /proc/mounts ]; then
    m=$(awk '$3 == "virtiofs" { print $2 }' /proc/mounts | sed 's/\\040/ /g' |
        while IFS= read -r mp; do
          case "$PWD/" in ("$mp"/*) printf '%s\t%s\n' "${#mp}" "$mp" ;; esac
        done | sort -rn | head -n 1 | cut -f2-)
    if [ -n "$m" ]; then printf '%s' "$m"; return; fi
  fi
  git rev-parse --show-toplevel 2>/dev/null || printf '%s' "$PWD"
}

root=$(workspace_root)

case "$voice" in
  (auto)
    n=$(printf '%s' "$root" | cksum | cut -d' ' -f1)
    set -- $AUTO_VOICES
    shift $(( n % $# ))
    voice="$1" ;;
  (default|"") voice="" ;;
esac
if [ -n "$voice" ] && ! printf '%s' "$voice" | grep -Eq '^[a-z]{2}_[a-z]+$'; then
  echo "say.sh: '$voice' is not a voice name (like af_bella); using the default voice" >&2
  voice=""
fi

if command -v sayn >/dev/null 2>&1; then
  if [ -n "$voice" ] && sayn --no-progress -v "$voice" -t "$text" >/dev/null 2>&1; then
    echo "spoke ($voice): $text"; exit 0
  fi
  sayn --no-progress -t "$text" >/dev/null 2>&1 && { echo "spoke: $text"; exit 0; }
  echo "say.sh: sayn failed" >&2; exit 1
fi

queue="$root/.sayn-queue"
mkdir -p "$queue" 2>/dev/null || { echo "say.sh: cannot create $queue" >&2; exit 1; }
# Keep the queue out of git without touching the repo's .gitignore.
[ -f "$queue/.gitignore" ] || printf '*\n' > "$queue/.gitignore" 2>/dev/null
pending=$(ls "$queue" 2>/dev/null | grep -c '\.txt$')
if [ "$pending" -ge 20 ]; then
  echo "say.sh: $pending messages already queued in $queue; is sayn-relay running on the host?" >&2
  exit 1
fi
name="$(date +%s)-$$-$(od -An -N2 -tu2 /dev/urandom 2>/dev/null | tr -d ' ')"
{ [ -n "$voice" ] && printf '#voice=%s\n' "$voice"; printf '%s' "$text"; } > "$queue/.$name.tmp" &&
  mv "$queue/.$name.tmp" "$queue/$name.txt" ||
  { echo "say.sh: could not write to $queue" >&2; exit 1; }
echo "queued for the host to speak${voice:+ ($voice)}: $text"
