#!/bin/sh
# Drop-down terminal: shows/hides the "scratchterm" window, starting it on first use.
# The Hyprland window rules float it, centre it and park it on the special workspace.
if hyprctl clients -j | jq -e 'any(.[]; .class == "scratchterm")' >/dev/null; then
    exec hyprctl dispatch 'hl.dsp.workspace.toggle_special("scratchterm")' >/dev/null
fi
exec kitty --class scratchterm
