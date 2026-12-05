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
curl -fsSL https://raw.githubusercontent.com/JasonSteving99/sayn-relay/main/host/install.sh | bash
```

The installer is interactive: it explains each step and changes nothing unless you say yes.

1. **sayn**: if it's missing, offers to run `cargo install sayn`.
2. **Default voice and speed**: offers an arrow-key picker (↑/↓ plays each voice as you move, Enter chooses); otherwise **Bella at 1.2**.
3. **Background service**: explains what it will create (`~/.local/bin/sayn-relay` and a
   per-user launchd agent in `~/Library/LaunchAgents`) and asks before running `launchctl`.
   Say no and it tells you how to run the relay by hand instead.

Re-run it any time to update. Needs [Docker Sandboxes](https://www.docker.com/products/docker-sandboxes)
(`sbx`) and [Rust](https://rustup.rs) (for `cargo`).

* Always run the voice picker: `… | bash -s -- --setup`. Skip it: `… | bash -s -- --defaults`.
* No terminal (scripts, CI): it refuses to change anything unless you pass `--yes`.
* An existing `~/.config/sayn/config.toml` is never overwritten unless you go through the
  picker, which only changes its `voice` and `speed` lines.
* From a clone, the same thing is `host/install.sh`; `host/setup.sh` re-runs just the picker.
* Logs: `~/Library/Logs/sayn-relay.log`. Remove with `host/uninstall.sh`.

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

* **Default**: your Mac's default voice and speed (Bella at 1.2 unless you picked otherwise
  during setup).
* **Ask for one**: `/sayn-notify:get-attention … use Onyx` and Claude passes
  `--voice am_onyx` on every ping that session. Any voice from `sayn --list-voices` works.
* **Different voice per sandbox, automatically**: set `SAYN_VOICE=auto` in a sandbox's
  environment (or ask for it): each workspace always gets the same voice from a pool of 8
  English voices. Or pin one with `SAYN_VOICE=am_onyx`.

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
