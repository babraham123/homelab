#!/bin/bash
# Prints lines of a recorded shell session (docs/guides/claude_apply.md) with terminal
# escapes stripped, for what tools/wait_prompt.sh cut or an earlier step showed.
# Usage:
#   tools/session_log.sh [-n LINES] [PATTERN]    # the last LINES (default 100) lines
# PATTERN is a case-insensitive extended regex; without it every line counts. Lines end
# at 400 characters.

# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

cd "$(dirname "${BASH_SOURCE[0]}")/.."
lines=100
if [[ ${1:-} == -n ]]; then
  lines=${2:?usage: $0 [-n LINES] [PATTERN]}
  shift 2
fi
log=notes/session.log
[[ -f $log ]] || die "no ${log}"

# awk rather than grep, which exits 1 and fails the pipeline when nothing matches
clean_terminal < "$log" |
  PATTERN=${1:-} awk 'BEGIN { pattern = tolower(ENVIRON["PATTERN"]) }
    pattern == "" || tolower($0) ~ pattern { print substr($0, 1, 400) }' |
  tail -n "$lines"
