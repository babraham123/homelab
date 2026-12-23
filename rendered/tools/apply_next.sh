#!/bin/bash
# Hands the human the next step of a Claude-assisted session (docs/guides/claude_apply.md):
# copies TEXT (a command or a URL) to the clipboard, sends a command to the recorded shell's
# prompt line, shows MESSAGE as a notification and speaks SPEECH, one sentence on what the
# next step does. Claude is allowed this script rather than osascript, which can drive any
# app.
# Usage:
#   tools/apply_next.sh [--silent] TEXT MESSAGE [SPEECH]  # SPEECH defaults to "next step"
#   tools/apply_next.sh '' MESSAGE               # nothing to paste; the clipboard is left alone
# --silent skips the speech; the notification still shows.

# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

cd "$(dirname "${BASH_SOURCE[0]}")/.."
silent=
if [[ $1 == --silent ]]; then silent=1; shift; fi
text=$1
msg=${2:?usage: $0 [--silent] TEXT MESSAGE [SPEECH]}
speech=${3:-next step}
# A pasted newline or carriage return would run the command before the human has read it
[[ $text != *[[:cntrl:]]* ]] || die "TEXT must be one line of printable text"

if [[ -n $text ]]; then printf '%s' "$text" | pbcopy; fi
# The recorded shell (tools/apply_zsh/.zshrc) reads this pipe and puts the line on its
# prompt, unrun. A URL is for the browser, so it stays on the clipboard. The open fails,
# and nothing is sent, when no shell holds the pipe; the time lets the shell drop a line
# that waited behind a running command.
fifo=notes/session.fifo
if [[ -n $text && ! $text =~ ^https?:// && -p $fifo ]]; then
  perl -e 'use Fcntl; sysopen(my $pipe, $ARGV[0], O_WRONLY | O_NONBLOCK) or exit 0;
    syswrite($pipe, time . "\t" . $ARGV[1] . "\n")' "$fifo" "$text"
fi
# The message goes in as an argument, never spliced into the script, so quotes in it are inert
osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title "homelab"' \
  -e 'end run' "$msg"
[[ -n $silent ]] || say "$speech"
