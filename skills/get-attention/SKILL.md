---
name: get-attention
description: Speak a short message out loud on the user's computer to get their attention (text-to-speech via sayn; works from inside Docker Sandboxes). Use when the user asks to be pinged, alerted, notified, called, or told out loud, e.g. "ping me when the tests pass", "let me know when you're done", "say something if you need me", "get my attention when the build finishes", "shout if it breaks". Keep using it for the rest of the session whenever the condition the user set is met.
---

# Get the user's attention out loud

Run the bundled script with one short, spoken-style message:

```sh
sh "<this skill's base directory>/say.sh" "Tests pass. Ready for review."
```

Use the base directory shown when this skill loaded. The script prefixes the project name
("Video Gen Editor: Tests pass. Ready for review."), speaks immediately if `sayn` is installed
locally, and otherwise queues the message for the host's `sayn-relay` daemon (Docker Sandboxes).
It prints `spoke: …` or `queued for the host to speak: …`.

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
- Don't add the project name; the script does (`SAYN_NO_PREFIX=1` turns that off).

## If it fails

`say.sh: … already queued … is sayn-relay running on the host?` means nothing on the Mac is
reading the queue: tell the user to run `host/install.sh` from the sayn-relay repo on their Mac.
Any other error: tell the user in your reply instead, and carry on.
