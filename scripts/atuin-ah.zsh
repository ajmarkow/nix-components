# Every atuin history row, newest first, in fzf. Ctrl-R dedupes repeated
# commands with no setting to turn that off; this view does not.
# --print0/--read0 keep multi-line commands as one row.
_ah_pick() {
  local sel
  sel=$(@atuin@ history list --reverse false --print0 \
      --format $'{time}\t{exit}\t{duration}\t{directory}\t{command}' 2>/dev/null \
    | @fzf@ --read0 --no-sort --delimiter=$'\t' --tabstop=2 \
        --layout=reverse --height=80% --prompt='history> ' "$@") || return 1
  # Drop the four metadata fields; the command itself may contain tabs.
  print -r -- "${${${${sel#*$'\t'}#*$'\t'}#*$'\t'}#*$'\t'}"
}

ah() {
  local cmd
  cmd=$(_ah_pick "$@") && print -z -- "$cmd"
}

_ah_widget() {
  local cmd
  cmd=$(_ah_pick --query="$LBUFFER" </dev/tty) && BUFFER=$cmd && CURSOR=$#BUFFER
  zle reset-prompt
}
zle -N _ah_widget
