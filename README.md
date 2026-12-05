# sayn-relay

Tell Claude Code "ping me when the tests pass" and hear it out loud
("Tests pass, ready for review."), in a voice that tells you which session is talking, even when Claude runs inside a
[Docker Sandbox](https://www.docker.com/products/docker-sandboxes) that has no speakers.

It uses [`sayn`](https://crates.io/crates/sayn) (local Kokoro TTS) on the Mac.

## How it works

```
 sandbox (Claude Code + sayn-notify plugin)           Mac
 ──────────────────────────────────────────           ───────────────────────────────
 get-attention skill → say.sh "msg"                  sayn-relay (launchd agent)
   └─ writes <workspace>/.sayn-queue/N.txt              ├─ sbx ls --format json → running workspaces
                       │  (workspace is bind-mounted    ├─ polls <workspace>/.sayn-queue/ every 1s
                       └── at the same path on both) ──►└─ sayn -t "<message>"; rm file
```

* No network, no audio passthrough, no per-project setup on the Mac: running sandboxes and
  their workspace paths come from `sbx ls`.
* If `sayn` is installed where Claude runs (Claude directly on the Mac), `say.sh` just speaks
  directly instead of queueing.
* `.sayn-queue/` contains its own `.gitignore`, so it never shows up in git.

## Setup

### 1. On the Mac (once)

```sh
cargo install sayn                 # TTS; configure voice/speed in ~/.config/sayn/config.toml
git clone https://github.com/JasonSteving99/sayn-relay
sayn-relay/host/install.sh         # installs ~/.local/bin/sayn-relay + launchd agent
```

Logs: `~/Library/Logs/sayn-relay.log`. Remove with `host/uninstall.sh`.

### 2. In each sandbox's Claude Code session (once per sandbox)

```
/plugin install sayn-notify --marketplace JasonSteving99/sayn-relay
```

(or the classic two steps: `/plugin marketplace add JasonSteving99/sayn-relay` then
`/plugin install sayn-notify@sayn-relay`). Run `/reload-plugins` if prompted.

## Using it

Invoke the skill with what you want, any time in a session:

```
/sayn-notify:get-attention run the full test suite and ping me when it's done
/sayn-notify:get-attention get my attention if you need a decision from me; use Onyx
```

Claude does the work and, when your condition is met, runs the skill's bundled `say.sh`
with a short spoken-style message. It keeps honouring the request for the rest of the
session.

The skill is user-invoked only (`disable-model-invocation: true`): it isn't listed to
Claude and costs no context until you type the command.

`say.sh` finds the workspace root even when Claude is in a subfolder (from the sandbox's
host-shared mount, else the git root).

## Voices: tell sessions apart by ear

Each message can carry its own voice, so you know which session is talking:

* **Default (`auto`)**: each workspace always gets the same voice from a pool of 8 English
  voices (`af_heart af_bella af_nicole am_michael am_onyx bf_emma bm_george bm_daniel`),
  so different sandboxes sound different with no setup.
* **Ask for one**: "use Onyx for this session" and Claude passes `--voice am_onyx` on every
  ping. Any voice from `sayn --list-voices` works.
* **Pin per sandbox**: set `SAYN_VOICE=am_onyx` in its environment, or `SAYN_VOICE=default`
  for your Mac's configured voice.

Queue format: a message file is plain text, optionally starting with a `#voice=<name>` line.
An unknown voice falls back to your default voice.

## Optional: automatic announcements

Off by default. Set `SAYN_NOTIFY_AUTO=1` (in the sandbox's environment, or under `env` in
Claude Code settings) to also speak on every turn end and permission prompt:

| Event | Spoken |
|---|---|
| `Stop` | a one-sentence summary of Claude's final reply |
| `Notification` (`permission_prompt`, `elicitation_dialog`, `agent_needs_input`) | Claude's notification text, e.g. "Claude needs your permission to use Bash" |

Stop summaries, via `SAYN_NOTIFY_SUMMARY`:

| Value | Behaviour |
|---|---|
| `llm` (default) | A background `claude -p --model haiku` call (hooks disabled for it, so it cannot loop) writes a ≤15-word summary; falls back to `text`. Model: `SAYN_NOTIFY_MODEL`. |
| `text` | No LLM: the reply's `result:` line, else its closing question, else its first real sentence. |
| `off` | "Claude finished." |

## Updating

In a sandbox's Claude Code session: `/plugin marketplace update sayn-relay`, then
`/plugin update sayn-notify@sayn-relay` and `/reload-plugins`.

## Tuning (env vars for the daemon)

`SAYN_RELAY_POLL_SECS` (default 1), `SAYN_RELAY_REFRESH_SECS` (sbx re-scan, default 10),
`SAYN_RELAY_EXTRA_DIRS` (colon-separated extra workspaces to watch).
