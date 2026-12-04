#!/bin/sh
# Claude Code hook: announce an event out loud.
#   - If `sayn` is installed here (e.g. Claude running directly on the Mac), speak now.
#   - Otherwise (e.g. inside a Docker Sandbox) drop the message into
#     $CLAUDE_PROJECT_DIR/.sayn-queue/ for the host's sayn-relay daemon to speak.
#
# Usage: enqueue.sh stop|notify   (hook JSON arrives on stdin)
#
# Stop events are summarised from `last_assistant_message`:
#   SAYN_NOTIFY_SUMMARY=llm   (default) one-sentence summary by a quick headless Claude
#                             call (SAYN_NOTIFY_MODEL, default haiku), falling back to text
#   SAYN_NOTIFY_SUMMARY=text  no LLM: the reply's "result:" line, else its first sentence
#   SAYN_NOTIFY_SUMMARY=off   just "<project>: Claude finished."
#
# Never fails or blocks the hook: slow work runs detached, every error path exits 0.

# The summariser runs `claude -p`; never let its own hooks re-enter this script.
[ -n "${SAYN_NOTIFY_INNER:-}" ] && exit 0

kind="${1:-stop}"
input=$(cat 2>/dev/null || true)

project_dir="${CLAUDE_PROJECT_DIR:-$PWD}"
project=$(basename "$project_dir" | tr '_-' '  ')
mode="${SAYN_NOTIFY_SUMMARY:-llm}"
model="${SAYN_NOTIFY_MODEL:-haiku}"
max_words=30

json_field() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }

# Speak or queue one message.
emit() {
  text="$1"
  [ -n "$text" ] || return 0
  if command -v sayn >/dev/null 2>&1; then
    sayn --no-progress -t "$text" >/dev/null 2>&1
    return 0
  fi
  queue="$project_dir/.sayn-queue"
  mkdir -p "$queue" 2>/dev/null || return 0
  # Keep the queue out of git without touching the repo's .gitignore.
  [ -f "$queue/.gitignore" ] || printf '*\n' > "$queue/.gitignore" 2>/dev/null
  # If nothing is draining the queue, don't let it grow without bound.
  [ "$(ls "$queue" 2>/dev/null | grep -c '\.txt$')" -lt 20 ] || return 0
  name="$(date +%s)-$$-$(od -An -N2 -tu2 /dev/urandom 2>/dev/null | tr -d ' ')"
  printf '%s' "$text" > "$queue/.$name.tmp" 2>/dev/null &&
    mv "$queue/.$name.tmp" "$queue/$name.txt" 2>/dev/null
}

# Strip markdown noise and cap the length so it reads well aloud.
speakable() {
  sed -e 's/`//g' -e 's/\*\*//g' -e 's/^[#>*-] *//' -e 's/\[\([^]]*\)\]([^)]*)/\1/g' |
    tr '\n' ' ' | tr -s ' ' |
    awk -v n="$max_words" '{ out=""; for (i=1; i<=NF && i<=n; i++) out = out (i>1?" ":"") $i;
                              if (NF>n) out = out "…"; print out }'
}

# No-LLM summary, first match wins:
#   1. a "result:" line   2. the closing question (Claude is waiting on you)
#   3. the first sentence of 5+ words (skips "Good question." style openers)
text_summary() {
  r=$(printf '%s\n' "$1" | grep -i -m1 '^result:' | sed 's/^[Rr]esult: *//')
  [ -n "$r" ] || r=$(printf '%s\n' "$1" | grep -v '^```' | tr '\n' ' ' |
    awk '{ sub(/ +$/, ""); n = split($0, s, /[.!?] +/); if (s[n] ~ /\?$/) print s[n] }')
  [ -n "$r" ] || r=$(printf '%s\n' "$1" | grep -v '^```' | grep -v '^[[:space:]]*[0-9]*\.' | tr '\n' ' ' |
    awk '{ n = split($0, s, /[.!?] +/)
           for (i = 1; i <= n; i++) if (split(s[i], w, " ") >= 5) { print s[i] "."; exit } }')
  printf '%s' "$r" | speakable
}

llm_summary() {
  command -v claude >/dev/null 2>&1 || return 1
  prompt="Below is the final message an AI coding assistant just sent a developer. Write ONE short sentence (at most 15 words) to be read aloud to the developer, saying what was done or what is needed from them. Plain words only: no markdown, no quotes, no preamble."
  to=""; command -v timeout >/dev/null 2>&1 && to="timeout 45"
  printf '%s' "$1" | head -c 8000 |
    SAYN_NOTIFY_INNER=1 $to claude -p --model "$model" \
      --settings '{"disableAllHooks":true}' "$prompt" 2>/dev/null |
    head -n 3 | speakable
}

case "$kind" in
  notify)
    msg=$(json_field '.message')
    [ -n "$msg" ] || msg="Claude needs your input."
    emit "$project: $(printf '%s' "$msg" | speakable)"
    ;;
  stop)
    last=$(json_field '.last_assistant_message')
    if [ "$mode" = off ] || [ -z "$last" ]; then
      emit "$project: Claude finished."
      exit 0
    fi
    # Summarise detached so the hook returns immediately.
    (
      s=""
      [ "$mode" = llm ] && s=$(llm_summary "$last")
      [ -n "$s" ] || s=$(text_summary "$last")
      [ -n "$s" ] || s="Claude finished."
      emit "$project: $s"
    ) </dev/null >/dev/null 2>&1 &
    ;;
  *) emit "$project: $kind" ;;
esac
exit 0
