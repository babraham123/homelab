#!/bin/bash
# One step of a Claude-assisted session (docs/guides/claude_apply.md) in one call: stages
# it (tools/apply_next.sh), then blocks until the recorded shell is back at a prompt and
# prints what the terminal showed since the staging (tools/wait_prompt.sh), the staged
# command's echo included.
# Usage:
#   tools/apply_step.sh [--silent] TEXT MESSAGE [SPEECH]

# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

cd "$(dirname "${BASH_SOURCE[0]}")/.."
log=notes/session.log
[[ -f $log ]] || die "no ${log}: start the session with tools/apply_shell.sh"
start=$(stat -f %z "$log")
tools/apply_next.sh "$@"
exec tools/wait_prompt.sh --from "$start"
