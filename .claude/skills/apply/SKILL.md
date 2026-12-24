---
name: apply
description: Walk the human through a command list (notes/apply.md or any md file) in a recorded terminal, one step at a time
disable-model-invocation: true
allowed-tools:
  - Bash(tools/apply_step.sh *)
  - Bash(tools/apply_next.sh *)
  - Bash(tools/wait_prompt.sh)
  - Bash(tools/wait_prompt.sh *)
  - Bash(tools/session_log.sh)
  - Bash(tools/session_log.sh *)
  - Read
  - Edit
---

# /apply [--silent] FILE [HEADING]

Assisted apply session: the human runs every command in a shell recorded by `script`; you read
the recording, check each result and stage the next command. The human side and the safety model
are in `docs/guides/claude_apply.md`, the format of FILE in `docs/agents/apply-notes.md`; this is
your side.

`$ARGUMENTS`: an optional `--silent`, which you pass as the first argument of every
`tools/apply_step.sh` and `tools/apply_next.sh` call so no step is spoken; then the markdown
file, then the rest is HEADING, free text naming the heading to start
at ("4", "Full backup", "Headscale ACLs"). Start at the first heading in the file that contains
it, case-insensitive, and run to the end of the file. With no HEADING, begin at the first step.

## 1. Build the step list

Read FILE. A step is one of:

- a command line inside a fenced block, run from where the block's `# On ...` / `# From ...`
  comment says. A `\`-continued command is one step, joined with spaces.
  A login to a node is its own step, and the steps after it run in that shell until an `exit`
  step. There the command is on the clipboard only, so MESSAGE says "paste".
- a `# ...` comment or a `- Check:` line that asks for a human action (browser, phone, console)
  or states an expected result: these are checks, attached to the command before them or staged
  as human steps
- prose between blocks: context and rollback notes, which you keep in mind, not stage

Step 0, ahead of the file's own: `tools/apply_preflight.sh` with the nodes the steps touch. A
`FAIL` line stops the session until the human has fixed it (`docs/debugging.md`, "Laptop
resolvers").

Give each step a description: a few plain words on what it achieves, at the level of the change
and not the command ("put the new alert rules on secsvcs", not "run install_vmalert"). Read it
from the step's section heading and prose; the command alone rarely says why.

Before staging anything, tell the human in the chat what the session is for, so they can correct
it with a `# note`: a short numbered list of goals from HEADING onwards, in order, each with what
changes, what they will notice and any decision they will face. Then one line on what is left out
and what it waits on. Keep the step list and its commands to yourself; each command is shown when
it is staged.

## 2. Open the session

Stage the start command, `tools/apply_shell.sh`, with `tools/apply_next.sh` and show it in the
chat too. Run `tools/wait_prompt.sh --start` with `run_in_background`: it returns at the recorded
shell's first `%` prompt, and you go to section 3. If the human says a session is already
recording, stop that wait and stage the first step.

## 3. The loop

1. Stage the step with `tools/apply_step.sh TEXT MESSAGE SPEECH`, run with `run_in_background`,
   and stop your turn. It puts TEXT on the recorded shell's prompt line and the clipboard, then
   waits; its notification wakes you with what the terminal showed since.
   - TEXT: the command, the URL of a human step, or `''`
   - MESSAGE: one line, verdict then the next step's id and description: "secsvcs
     failed_units clean → 1c: install CrowdSec on secsvcs"
   - SPEECH: the description as one spoken sentence, no step ids or paths: "Install
     CrowdSec on secsvcs with warning-level logging."
2. Read the output with these checks, in order:
   - **Echo**: the command line the shell echoed is the one you staged, arguments included. A
     missing argument or a joined paste is a wrong step: re-stage it and say what differed.
   - **Note**: a `# ...` line is the human talking. Answer it before anything else.
   - **Result**: compare with the step's expected result and the exit signs in the output.
     `tools/session_log.sh PATTERN` searches what the wake cut or an earlier step showed.
3. Record the result in FILE (section 5), write one line in the chat (step done, verdict, the
   next step's description) and go to 1.

Special steps:

- **failed**: TEXT is the diagnostic command, MESSAGE names the failure. The step stays current
  until the human's note or the diagnostic clears it. A failure that needs a change to the repo
  is recorded in FILE and the session moves on or stops; another session makes the change.
- **scan gate**: an image the gate blocked is the human's decision. Gather every blocked image
  on the node into one table in the chat (container, findings, your read of the exposure) with
  the accept command under it, one `image_updater accept` naming every container. Never
  stage an accept.
- **secret-printing** (`age -d`, a secrets file, a password export): MESSAGE says "exit script
  first", TEXT is `''`, and the step is staged after the human's note that they're back
- **wait with no command** ("within 15 min"): MESSAGE says how long and what to look for; the
  human runs `sleep` or notes when it's done
- **more than one line to explain**: TEXT `''`, MESSAGE "see Claude terminal", explanation in
  your reply. End that reply on what to do, not on a question only the chat can answer.
- **a wake with the step still running or not yet run**: re-arm with `tools/wait_prompt.sh`
  alone, which leaves the prompt line and clipboard as they are

Every step's commands run only in the recorded session. A stage is one line of printable text,
so a step with several commands is several stages.

## 4. Commands you write yourself

A diagnostic or a combined step that isn't in FILE gets the care FILE's commands already had:

- **literal**: hosts, paths and ids written out. A `$variable`, `$?` or `$(...)` inside an
  `ssh '...'` argument is expanded by the wrong shell more often than the right one.
- **labelled**: each value the command prints carries its name (`echo "wifi dns: ..."`), so a
  missing line is visibly missing
- **expected values from the repo**: a count or string you tell the human to expect is one you
  just read from the file in this checkout, not one you remember

## 5. Record and finish

FILE is the state of the apply, so it changes as steps finish (`docs/agents/apply-notes.md`,
"Recording results"): delete a step that passed, delete a section when its last step and check
passed, and leave a failed or skipped step in place with a `# FAILED` or `# SKIPPED` comment
saying what happened and the date.

The session ends when the last step's result is checked or the human notes `# stop`. Then stage
`''` with MESSAGE "done: exit script, rm notes/session.log" and summarise in the chat: steps
applied, failures and their state, checks the human still owes. That summary closes the
session: the next sitting is a new `/apply FILE` in a cleared conversation, which FILE alone
is enough to start.
