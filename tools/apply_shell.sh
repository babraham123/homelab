#!/bin/bash
# Starts the recorded shell of a Claude-assisted session (docs/guides/claude_apply.md): zsh
# under script(1), which appends everything the terminal shows to LOG. The shell reads
# tools/apply_zsh/.zshrc in place of your own rc files and takes each staged command from
# a pipe beside the log (tools/apply_next.sh writes it).
# Usage:
#   tools/apply_shell.sh [LOG]    # default notes/session.log

# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

cd "$(dirname "${BASH_SOURCE[0]}")/.."
log=${1:-notes/session.log}
fifo=${log%.log}.fifo
! pgrep -qf "script .*${log}" || die "a session is already recording to ${log}"

mkdir -p "$(dirname "$log")"
rm -f "$fifo"
mkfifo -m 600 "$fifo"
trap 'rm -f "$fifo"' EXIT
# -d skips /etc/zshrc, whose prompt the watcher wouldn't recognise
APPLY_FIFO="${PWD}/${fifo}" ZDOTDIR="${PWD}/tools/apply_zsh" script -q -a -F "$log" zsh -d || true
echo "Session ended. Delete ${log} once Claude has summarised it."
