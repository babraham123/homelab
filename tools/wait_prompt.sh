#!/bin/bash
# Blocks until a recorded shell session (docs/guides/claude_apply.md) has new output and is
# back at a prompt, then prints that output with terminal escapes stripped. Claude runs it in
# the background, so it's woken once per finished command instead of polling the log.
# A prompt is a last line ending in "$ ", "# " or "% " (remote bash, root, local zsh), pfSense's
# tcsh prompt ("[2.9.2-RELEASE][admin@router.example.com]/root: "), or a recording that ends as
# a line editor opens (ESC[?2004h, which zsh sends after any prompt, the nodes' powerlevel10k
# one included), after 2 s without output. A pause while typing, a long sleep, sudo's password
# prompt or a progress line like "45%" doesn't match, so the wait lasts as long as the command
# does.
# The output is cut for reading: podman's container create/init/start journal lines and
# systemctl's process tree are dropped, lines end at 400 characters and only the last 200
# lines print. tools/session_log.sh reads the rest.
# Usage:
#   tools/wait_prompt.sh [--from BYTES] [LOG]    # default notes/session.log
#   tools/wait_prompt.sh --start [LOG]
# --from counts output from that log size instead of the size at launch, for a caller that
# changed the terminal first (tools/apply_step.sh).
# --start first waits for the human to start the recorded shell, then for its first prompt.

# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

cd "$(dirname "${BASH_SOURCE[0]}")/.."
from=
wait_start=
if [[ ${1:-} == --start ]]; then wait_start=1; shift; fi
if [[ ${1:-} == --from ]]; then
  from=${2:?usage: $0 [--from BYTES] [LOG]}
  shift 2
fi
log=${1:-notes/session.log}
start_cmd="tools/apply_shell.sh"
if [[ -n $wait_start ]]; then
  from=0
  if [[ -f $log ]]; then from=$(stat -f %z "$log"); fi
  until [[ -f $log ]] && recording "$log"; do sleep 0.5; done
fi
[[ -f $log ]] || die "no ${log}: start the session with ${start_cmd}"
recording "$log" || die "no recorded session on ${log}: start one with ${start_cmd}"

readable() {
  awk '
    /podman\[[0-9]+\]: .*container (create|init|start)/ || /^ +(│|├|└)/ { next }
    { print (length($0) > 400 ? substr($0, 1, 400) "…" : $0) }
  '
}

# "[VERSION][USER@HOST]CWD: ", anchored at both ends so pfSense's menu ("Enter an option: ")
# and a password prompt don't count
pfsense_prompt='^\[[^]]+\]\[[^]@]+@[^]]+\][^ ]*: $'
size_of() { stat -f %z "$log"; }
start=${from:-$(size_of)}
last=$(size_of)
quiet=0
while sleep 0.5; do
  recording "$log" || die "the recorded session on ${log} ended: start another with ${start_cmd}"
  size=$(size_of)
  if (( size < start )); then start=0; fi    # the log was truncated
  if (( size != last )); then last=$size quiet=0; continue; fi
  if (( size == start || ++quiet < 4 )); then continue; fi
  line=$(tail -c 400 "$log" | clean_terminal | awk 'NF { l = $0 } END { printf "%s", l }')
  if [[ $line =~ [\$#%]\ $ || $line =~ $pfsense_prompt ||
        $(tail -c 8 "$log") == $'\e[?2004h' ]]; then
    output=$(tail -c "+$((start + 1))" "$log" | clean_terminal | readable)
    lines=$(printf '%s\n' "$output" | wc -l | tr -d ' ')
    if (( lines > 200 )); then
      echo "(first $((lines - 200)) of ${lines} lines dropped; tools/session_log.sh PATTERN searches them)"
    fi
    printf '%s\n' "$output" | tail -n 200
    exit 0
  fi
done
