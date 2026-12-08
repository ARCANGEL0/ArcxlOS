#!/bin/sh
# One snapshot from the webcam, for a failed unlock in paranoid mode (Intruder.qml): the first capture-capable
# /dev/video*, 1280x720, the 16th frame (the first ones are dark while auto-exposure settles), into
# Intruders in your pictures folder (XDG; mode 700). $1 is the failed try's number. Prints the file it wrote; exits non-zero without one.
set -u
f="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"; [ -r "$f" ] && . "$f"
dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Intruders"
mkdir -p "$dir" && chmod 700 "$dir" || exit 1
dev=""
for d in /dev/video*; do
    [ -c "$d" ] || continue
    if udevadm info -q property -n "$d" 2>/dev/null | grep -q '^ID_V4L_CAPABILITIES=.*:capture:'; then
        dev="$d"
        break
    fi
done
[ -n "$dev" ] || exit 1
out="$dir/$(date +%Y-%m-%d_%H-%M-%S)_try${1:-0}.jpg"
timeout 6 ffmpeg -loglevel error -nostdin -f v4l2 -video_size 1280x720 -i "$dev" \
    -vf 'select=gte(n\,15)' -frames:v 1 -q:v 3 -y "$out" || { rm -f "$out"; exit 1; }
[ -s "$out" ] || exit 1
echo "$out"
