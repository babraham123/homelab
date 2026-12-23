# The recorded shell of a Claude-assisted session (docs/guides/claude_apply.md).
# tools/apply_shell.sh points ZDOTDIR here, so this file stands in for ~/.zshrc: a theme
# or plugin there would change the prompt and add escape noise to the recording.

# tools/wait_prompt.sh takes a last line ending in "% " for a finished command
PROMPT='%m%# '
# "# note" lines are how the human talks to Claude
setopt interactivecomments

# With EDITOR=vim zsh picks the vi keymap unless told otherwise
bindkey -e
bindkey '^[[1;3D' backward-word      # Option-Left
bindkey '^[[1;3C' forward-word       # Option-Right
bindkey '^[[H' beginning-of-line     # Home
bindkey '^[[F' end-of-line           # End
bindkey '^[[3~' delete-char          # Delete

# Earlier commands for Ctrl-R and Up. HISTFILE stays unset, so this shell's commands and
# notes are never written back.
HISTSIZE=50000
[[ -r ~/.zsh_history ]] && fc -R ~/.zsh_history

autoload -Uz compinit && compinit -i -d "${TMPDIR:-/tmp}/apply_zcompdump"

# Each command Claude stages arrives on the pipe as "EPOCH<TAB>COMMAND"
# (tools/apply_next.sh) and is put on the prompt line, unrun. A line in progress is left
# alone and the command shown under it. A command staged while something else held the
# terminal (a running command, an ssh or sudo -i shell) was meant for that shell, so a
# line that waited is dropped; the clipboard still has it.
if [[ -p ${APPLY_FIFO:-} ]]; then
  zmodload zsh/datetime zsh/system
  # Read-write, so the open doesn't wait for a writer and the pipe never reports EOF;
  # cloexec keeps it out of every command the shell runs
  sysopen -rw -o cloexec -u apply_fd "$APPLY_FIFO"
  apply_take() {
    local line step=
    while IFS= read -r -t 0 -u "$1" line; do
      if (( EPOCHSECONDS - ${line%%$'\t'*} <= 3 )); then step=${line#*$'\t'}; fi
    done
    [[ -n $step ]] || return 0
    if [[ -z $BUFFER ]]; then
      BUFFER=$step
      CURSOR=${#BUFFER}
    else
      zle -M "staged: ${step}"
    fi
    zle -R
  }
  zle -N apply_take
  zle -F -w "$apply_fd" apply_take
fi
