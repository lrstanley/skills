---
name: tui-testing
description: >-
  Drives, observes, and verifies terminal programs with the reel CLI (`reel session`) and
  steep. Use when running a TUI or interactive CLI to check a change, reproduce a bug,
  read or screenshot its screen, or before driving one with tmux, expect, or sleep loops.
license: MIT
metadata:
  author: https://github.com/lrstanley
  domain: quality
  triggers: TUI testing, terminal testing, reel, reel session, reel s, steep, drive a TUI, run the TUI, screenshot terminal, terminal screenshot, capture screen, tmux send-keys, tmux capture-pane, expect, interactive CLI
  role: specialist
  scope: testing
  output-format: analysis
  related-skills: golang-tui
---

# TUI Testing with reel and steep

Every terminal program gets driven through a **reel session**: a detached, recorded
terminal that takes one command at a time and reads the screen back as text, color
(ANSI), JSON, or an image. It works for any program in any language (ours, third-party,
Go or not) and needs no code. tmux, `expect`, `script`, and sleep loops are what a reel
session replaces.

reel is pre-1.0. This file is a map; the docs are the source of truth for commands and
flags.

## Docs

Read the index for the task, then only the pages you need. Any page is markdown at its
path plus `.md`.

- reel CLI index: <https://getsteep.dev/cli/llms.txt>
- Sessions (read before the first session): <https://getsteep.dev/cli/sessions.md>
- Session command reference: <https://getsteep.dev/cli/commands/session.md>
- steep (Go tests): <https://getsteep.dev/steep/llms.txt>
- Overview and which tool to use: <https://getsteep.dev/llms.txt>

`reel s <command> --help` is the quickest lookup for flags. If `reel` is missing,
install it with `go install github.com/lrstanley/steep/cmd/reel@latest`.

## Pick the tool

| Situation | Tool |
| --- | --- |
| Look at, drive, or reproduce a bug in any terminal program | `reel session` |
| A lasting test for our own Go / Bubble Tea code | steep test (load the `golang-tui` skill) |
| A lasting black-box test without Go | `reel test` with a tape |
| A demo GIF or video | `reel run` with a tape |

A reproduction found with a reel session on our own Go code becomes a steep test.

## The loop

```console
reel s start --name app --size 100x30 -- go run ./cmd/app
reel s wait --text "Ready"
reel s key down down enter
reel s type "query"
reel s wait --idle 500ms --print
reel s screen -f json                 # exact colors and the cursor
reel s screen -f ansi                 # the screen in color, for a person
reel s still -o /tmp/app-1.png
reel s stop -o /tmp/app.cast
```

## Rules

- Pace every step with `reel s wait` (`--text`, `--regexp`, `--gone`, `--idle`); the
  program takes as long as it takes. Spinners and clocks need `--ignore` or `--only`.
- Read the screen with `reel s screen` first (cheap text), `-f json` to check colors or
  the cursor, and `reel s still` only when layout or color needs eyes. To show someone
  the screen as it looks, use `-f ansi` (colors, styles, and links only, safe to print in
  their terminal or `less -R`) rather than capturing and converting escape codes yourself.
- Set `--size` whenever layout matters, and `reel s resize` to check other sizes.
- Batch several steps in one call with `reel s do` and a tape; use `--json` and the
  stable exit codes (3: wait timed out, 4: no such session) when scripting.
- Write stills and recordings to a temp directory, never the working tree, unless they
  are deliverables.
- Stop every session you start. Stopping with `-o` keeps the recording as evidence.
  A session also stops on its own after `--timeout` (30m by default) with no command
  driving it, after which commands fail with exit code 4 (no such session); raise
  `--timeout` on `start` for long investigations.
