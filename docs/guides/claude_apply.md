# Claude Code: assisted apply sessions

Work through a list of commands, such as `notes/apply.md`, with Claude Code watching and
preparing each next step. You run every command; Claude only reads what your terminal showed.

- `script` records your terminal to `notes/session.log` (gitignored, like the rest of `notes/`)
- Claude runs `tools/apply_step.sh` in the background for each step. It puts the command on your
  prompt line and the clipboard, posts a notification and speaks one sentence on what the step
  does, then returns when the command has finished and the shell is back at a prompt, with that
  command's output.
- Claude checks the output against the expected result, records it in the list
  ([format](../agents/apply-notes.md)) and stages the next step

## Safety

- Claude can put one line of text on the recorded shell's empty prompt line, through a pipe only
  that shell reads. It can't press Enter: you read the line and run it, and that is the control.
  The line never replaces something you are typing, and a newline in it is refused, so it can't
  run itself.
- `ssh`, `tmux` and `osascript` aren't in `.claude/settings.json`'s allow list, so Claude has to
  ask before each one. Decline it.
- What the terminal shows is untrusted: a host's output could try to steer Claude. Reading each
  command before Enter covers that too.
- `notes/session.log` holds whatever your terminal displayed. Exit the shell before a step that
  prints a secret (`age -d`, `cat` of a secrets file, a password export) and start it again
  afterwards; the log is appended to.
- Keep Claude in Chrome (`/chrome`) off during a session: it would act in your logged-in tabs
- Overriding the image scan gate (`image_updater accept`) is never staged. Claude lists the
  blocked images and their findings in the chat with the command; you copy it if you agree.

## 1. Start

From the repo root:

```bash
tools/apply_shell.sh
```

It starts zsh under `script` with `tools/apply_zsh/.zshrc` in place of your own rc files: a
prompt ending in `%` and a space, which the watcher recognises (the powerlevel10k prompt ends in
`❯` and would never wake it), Emacs keys, tab completion, and your `~/.zsh_history` for Ctrl-R
and Up. Nothing from the session is written back to that history. `ssh` and `tools/*.sh` work as
usual, interactive sessions included. Then `/apply notes/apply.md Full backup` in Claude Code to
start at that heading, or `/apply notes/apply.md` for the whole file. `/apply --silent ...` keeps
the notifications and drops the speech.

Claude's first step is `tools/apply_preflight.sh`, which checks that each node's name resolves to
its address in `vars.yml` and answers a ping ([laptop resolvers](../debugging.md#laptop-resolvers)).

## 2. The loop (Claude)

`/apply [--silent] FILE [HEADING]` (`.claude/skills/apply/SKILL.md`) is Claude's side: it reads the
file into a step list with a few words on what each step achieves, stages each step, checks the
result against the step's expected output and records it in the file. Claude never runs a step's
commands itself, and says so in the notification before any step that prints a secret, so you can
exit the shell first.

The staged command appears on your prompt line by itself when the prompt is empty. Inside
another shell (`ssh admin@router`, `sudo -i` on a node) or with a line half typed it doesn't;
paste it from the clipboard.

## 3. Human steps and notes

A browser check, a test from the phone or anything else off the terminal works the same way: the
notification says what to do and what to look for, and the clipboard holds its URL. Report back
by typing a comment at the prompt, which both bash and zsh accept:

```bash
# phone: curl got 403, ClientHost is the mobile IP
# vault SSO ok from the extension; the app asks for 2FA twice
# screenshot ~/Desktop/grafana.png
```

Enter brings back the prompt, so Claude wakes with the note. Claude can read a screenshot by path.

## 4. Long waits

The wait has no timeout: a command that sleeps, pulls an image or waits on a service holds it
until the prompt returns. For a wait with no command, such as "within 15 min it's transcribed",
either run `sleep 900` in the session or ask Claude to start a background timer and notify you
when it's up.

A command whose output pauses for 2 s on a line ending in `$`, `#` or `%` and a space wakes Claude
early; it sees the command still running and re-arms.

## 5. Finish

Exit the shell (`exit` or Ctrl-D), then delete the log: `rm notes/session.log`. The list now
holds only what is left: failed and skipped steps with a dated comment, and checks still owed.
Start the next sitting with a new `/apply` in a cleared conversation.
