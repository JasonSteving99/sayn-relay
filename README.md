# sayn-relay

Hear Claude Code out loud ("Video Gen Editor: Claude finished.") when it finishes or needs
you, even when Claude runs inside a [Docker Sandbox](https://www.docker.com/products/docker-sandboxes)
that has no speakers.

It uses [`sayn`](https://crates.io/crates/sayn) (local Kokoro TTS) on the Mac.

## How it works

```
 sandbox (Claude Code + sayn-notify plugin)           Mac
 ──────────────────────────────────────────           ───────────────────────────────
 Stop / Notification hook                             sayn-relay (launchd agent)
   └─ writes $CLAUDE_PROJECT_DIR/.sayn-queue/N.txt      ├─ sbx ls --format json → running workspaces
                       │  (workspace is bind-mounted    ├─ polls <workspace>/.sayn-queue/ every 1s
                       └── at the same path on both) ──►└─ sayn -t "<message>"; rm file
```

* No network, no audio passthrough, no per-project setup on the Mac: running sandboxes and
  their workspace paths come from `sbx ls`.
* If `sayn` is installed where Claude runs (Claude directly on the Mac), the hook just speaks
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

## What gets announced

| Event | Spoken |
|---|---|
| `Stop` (Claude finished its turn) | "&lt;project&gt;: Claude finished." |
| `Notification` `permission_prompt` | "&lt;project&gt;: Claude needs your permission." |
| `Notification` `elicitation_dialog`, `agent_needs_input` | "&lt;project&gt;: Claude needs your input." |

`<project>` is the workspace folder name with `-`/`_` read as spaces.

## Tuning (env vars for the daemon)

`SAYN_RELAY_POLL_SECS` (default 1), `SAYN_RELAY_REFRESH_SECS` (sbx re-scan, default 10),
`SAYN_RELAY_EXTRA_DIRS` (colon-separated extra workspaces to watch).
