#!/bin/sh
# Loads tmux/<mode>.conf into every running tmux server: `tmux-theme.sh [replika|bartmoss|covert]`; with no
# mode, the one in force. ~/.tmux.conf runs it bare as tmux starts.
dir="$(dirname "$(readlink -f "$0")")/tmux"
mode="$1"
if [ -z "$mode" ]; then
    if [ "$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/covert" 2>/dev/null)" = on ]; then mode=covert
    elif [ -s "${XDG_CACHE_HOME:-$HOME/.cache}/kitty-blackice.conf" ]; then mode=bartmoss
    else mode=replika; fi
fi
theme="$dir/$mode.conf"
[ -f "$theme" ] || exit 1
if [ -z "$1" ] && [ -n "$TMUX" ]; then
    exec tmux source-file "$theme"
fi
for sock in "${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)"/*; do
    [ -S "$sock" ] && tmux -S "$sock" source-file "$theme" 2>/dev/null
done
exit 0
