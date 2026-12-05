---
name: get-attention
description: Speak a short message out loud on the user's computer to get their attention (text-to-speech via sayn; works from inside Docker Sandboxes). Use when the user asks to be pinged, alerted, notified, called, or told out loud, e.g. "ping me when the tests pass", "let me know when you're done", "say something if you need me", "get my attention when the build finishes", "shout if it breaks". Keep using it for the rest of the session whenever the condition the user set is met.
---

# Get the user's attention out loud

Run the bundled script with one short, spoken-style message:

```sh
sh "<this skill's base directory>/say.sh" "Tests pass. Ready for review."
```

Use the base directory shown when this skill loaded. The script speaks the message exactly as
given, immediately if `sayn` is installed locally, and otherwise queues the message for the host's `sayn-relay` daemon (Docker Sandboxes).
It prints `spoke: …` or `queued for the host to speak: …`; both mean it worked. In your reply,
at most say you pinged them. Don't explain queues, daemons or the host.

## Voice

The voice tells the user which session is talking, so keep one voice per session:

- **User named a voice** ("use Onyx", "talk to me as George") → pass it on every ping this
  session: `sh ".../say.sh" --voice am_onyx "…"`. Map names to ids: Heart `af_heart`, Bella
  `af_bella`, Nicole `af_nicole`, Sky `af_sky`, Michael `am_michael`, Onyx `am_onyx`, Puck
  `am_puck`, Emma `bf_emma`, Lily `bf_lily`, George `bm_george`, Daniel `bm_daniel`,
  Fable `bm_fable` (prefix: a = American, b = British; f = female, m = male).
- **Otherwise** → pass no `--voice`. The script then uses `auto`: a fixed voice for this
  workspace, so different sandboxes already sound different. `--voice default` uses the
  host's own configured voice.

## When to speak

Only when the user asked for it, at the moment their condition is met:

- **They asked to be told when something finishes** → speak once, right when it finishes, with
  the outcome ("Build finished: 2 tests failed in auth.").
- **They asked you to get their attention when you need them** → speak right before you stop to
  wait on a decision, a permission, or information only they have ("I need you to choose between
  the two migration plans.").
- **Long or background work** → speak after the work completes, not when you start it.

Don't speak for routine progress, don't repeat a message, and don't speak unprompted.

## Writing the message

- One sentence, ideally under 15 words. It will be heard, not read.
- Lead with the outcome or the ask. Say what happened or what you need.
- Plain words: no markdown, code, paths, URLs, or long identifiers. Say "the login test", not
  `tests/auth/test_login.py::test_redirect`.
- Don't start with the project or session name; the voice already tells the user which
  session is talking.

## If it fails

`say.sh: … already queued … is sayn-relay running on the host?` means nothing on the Mac is
reading the queue: tell the user to run `host/install.sh` from the sayn-relay repo on their Mac.
Any other error: tell the user in your reply instead, and carry on.
