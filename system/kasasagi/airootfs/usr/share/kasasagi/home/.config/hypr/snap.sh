#!/usr/bin/env bash
# Run when a Super/Alt drag ends: a floating window dropped against a screen edge goes back into the tiling layout on that side.
win=$(hyprctl -j activewindow) || exit 0
[ "$(echo "$win" | jq -r '.floating')" = "true" ] || exit 0
read -r x y < <(hyprctl -j cursorpos | jq -r '"\(.x|floor) \(.y|floor)"') || exit 0
read -r w h < <(hyprctl -j monitors | jq -r '.[]|select(.focused)|"\((.width/.scale)|floor) \((.height/.scale)|floor)"')
edge=24
dir=""
[ "$x" -le "$edge" ] && dir=left
[ "$x" -ge $((w - edge)) ] && dir=right
[ -z "$dir" ] && [ "$y" -ge $((h - edge)) ] && dir=down
[ -z "$dir" ] && exit 0
hyprctl dispatch 'hl.dsp.window.float({ action = "disable" })' >/dev/null
hyprctl dispatch "hl.dsp.window.move({ direction = \"$dir\" })" >/dev/null
