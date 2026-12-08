#!/bin/sh
# Screen-share picker: asks the Quickshell picker (SharePicker.qml) and prints the answer in the format
# xdg-desktop-portal-hyprland expects (custom_picker_binary in xdph.conf); nothing means cancelled.
# The picker answers "Monitor: <output>" / "Window: <handle>"; xdph wants "[SELECTION]r/screen:<output>" /
# "[SELECTION]r/window:<handle>". The windows come in $XDPH_WINDOW_SHARING_LIST as
# "<handle>[HC>]<class>[HT>]<title>[HE>]<address>[HA>]..."
# a systemd user service has a minimal PATH on NixOS
PATH="$PATH:/run/current-system/sw/bin:/etc/profiles/per-user/$USER/bin"
fifo=$(mktemp -u "${XDG_RUNTIME_DIR:-/tmp}/sharepick.XXXXXX")
mkfifo "$fifo" || exit 0
trap 'rm -f "$fifo"' EXIT
wins=""
if [ -n "$XDPH_WINDOW_SHARING_LIST" ]; then
    wins=$(python3 -c '
import json, os, re
out = []
for e in os.environ["XDPH_WINDOW_SHARING_LIST"].split("[HA>]"):
    m = re.match(r"(\w+)\[HC>\](.*?)\[HT>\](.*?)\[HE>\]", e, re.S)
    if m:
        out.append({"identifier": m[1], "app-id": m[2], "title": m[3]})
print(json.dumps({"toplevels": out}))')
fi
qs ipc call sharepicker open "$fifo" "${wins:-none}" >/dev/null 2>&1 || exit 0
ans=$(cat "$fifo")
case "$ans" in
    "Monitor: "*) echo "[SELECTION]r/screen:${ans#Monitor: }" ;;
    "Window: "*) echo "[SELECTION]r/window:${ans#Window: }" ;;
esac
