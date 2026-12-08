#!/bin/sh
# Mod+Shift+R: start / stop a screen recording (wf-recorder) with desktop sound.
# Start: click a monitor to record all of it, or drag a box; Esc cancels.
# Stop: Mod+Shift+R again, or click the red dot in the bar.
# Recordings go to Recordings in your videos folder (XDG), as H.264 + AAC mp4 (plays everywhere: chats, browsers, phones).
f="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"; [ -r "$f" ] && . "$f"
dir="${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings"

if pgrep -xu "$USER" wf-recorder >/dev/null; then
    # SIGINT lets wf-recorder finish writing the file
    pkill -INT -xu "$USER" wf-recorder
    exit 0
fi

geom=$(slurp -o -d -b '#00000077' -c '#e06c75ff' -s '#e06c7522' -w 2) || exit 0
mkdir -p "$dir"
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).mp4"
(
    qs ipc call recorder started >/dev/null 2>&1
    # @DEFAULT_MONITOR@ follows whatever the default output is (speakers, Bluetooth, ...), even if it changes mid-recording
    # colours: convert to BT.709 limited range and tag the file so: left untagged (BT.601, full range) players
    # decoded it as HD BT.709 and everything came out warm and washed out
    wf-recorder -g "$geom" -c libx264 -p preset=veryfast -p crf=23 \
        -F "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" \
        -p color_range=tv -p colorspace=bt709 -p color_primaries=bt709 -p color_trc=bt709 \
        -C aac --audio="@DEFAULT_MONITOR@" -f "$file" -y >/dev/null 2>&1
    qs ipc call recorder stopped >/dev/null 2>&1
    if [ -s "$file" ]; then
        notify-send -a Recorder -t 4000 "Recording saved" "$(echo "$file" | sed "s|^$HOME|~|")"
    else
        rm -f "$file"
        notify-send -a Recorder -u critical "Recording failed" "wf-recorder couldn't record"
    fi
) &
