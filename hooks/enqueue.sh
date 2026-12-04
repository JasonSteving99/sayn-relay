#!/bin/sh
# Claude Code hook: announce an event out loud.
#   - If `sayn` is installed here (e.g. Claude running directly on the Mac), speak now.
#   - Otherwise (e.g. inside a Docker Sandbox) drop the message into
#     $CLAUDE_PROJECT_DIR/.sayn-queue/ for the host's sayn-relay daemon to speak.
# Usage: enqueue.sh stop|notify   (hook JSON arrives on stdin)
# Never fails the hook: every error path exits 0.

kind="${1:-stop}"
input=$(cat 2>/dev/null || true)

project_dir="${CLAUDE_PROJECT_DIR:-$PWD}"
project=$(basename "$project_dir" | tr '_-' '  ')

case "$kind" in
  stop) text="$project: Claude finished." ;;
  notify)
    ntype=$(printf '%s' "$input" | jq -r '.notification_type // empty' 2>/dev/null)
    case "$ntype" in
      permission_prompt) text="$project: Claude needs your permission." ;;
      *)                 text="$project: Claude needs your input." ;;
    esac
    ;;
  *) text="$project: $kind" ;;
esac

if command -v sayn >/dev/null 2>&1; then
  (sayn --no-progress -t "$text" >/dev/null 2>&1 &) 2>/dev/null
  exit 0
fi

queue="$project_dir/.sayn-queue"
mkdir -p "$queue" 2>/dev/null || exit 0
# Keep the queue out of git without touching the repo's .gitignore.
[ -f "$queue/.gitignore" ] || printf '*\n' > "$queue/.gitignore" 2>/dev/null
# If nothing is draining the queue, don't let it grow without bound.
[ "$(ls "$queue" 2>/dev/null | grep -c '\.txt$')" -lt 20 ] || exit 0

name="$(date +%s)-$$-$(od -An -N2 -tu2 /dev/urandom 2>/dev/null | tr -d ' ')"
printf '%s' "$text" > "$queue/.$name.tmp" 2>/dev/null && mv "$queue/.$name.tmp" "$queue/$name.txt" 2>/dev/null
exit 0
