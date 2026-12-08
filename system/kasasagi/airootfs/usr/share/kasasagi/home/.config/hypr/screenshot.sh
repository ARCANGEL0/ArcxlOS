#!/bin/sh
# Screenshots with grimblast (grim + slurp with Hyprland's window list) and satty to annotate. Works across monitors.
#   screenshot.sh area    drag a box or click a window: copy to clipboard + save   (Mod+Shift+S)
#   screenshot.sh edit    drag a box or click a window: open in satty to annotate  (Mod+Shift+A)
#   screenshot.sh output  whole focused monitor: copy + save                      (Print)
# The screen is frozen while picking. Files go to Screenshots in your pictures folder (XDG). Esc while selecting cancels.
f="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"; [ -r "$f" ] && . "$f"
dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$dir"
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"

# selection colors: dimmed screen, accent-colored outline
# the selection fades out (hyprland.lua): --wait lets it finish first or the capture catches it. The screen is
# frozen, so the wait changes nothing in the picture
export SLURP_ARGS="-d -b #00000077 -c #7f9cc0ff -s #7f9cc022 -w 2"

case "${1:-area}" in
    area)
        grimblast --freeze --wait 0.5 copysave area "$file" >/dev/null || exit 0
        ;;
    edit)
        # grimblast's own `edit` opens satty under its frozen screen until a click; so grimblast only captures, then
        # satty opens
        tmp="${XDG_RUNTIME_DIR:-/tmp}/screenshot-edit.png"
        grimblast --freeze --wait 0.5 save area "$tmp" >/dev/null || exit 0
        # empty XDG_DATA_DIRS: GTK otherwise loads every icon theme (~2 s before the window shows); satty's icons are built in
        XDG_DATA_DIRS=/nonexistent satty --filename "$tmp" --output-filename "$dir/%Y-%m-%d_%H-%M-%S.png"
        rm -f "$tmp"
        exit 0
        ;;
    output)
        grimblast copysave output "$file" >/dev/null || exit 1
        ;;
    *)
        echo "usage: $0 area|edit|output" >&2
        exit 2
        ;;
esac

notify-send -a Screenshot -i "$file" -t 2500 "Screenshot copied" "Saved to $(echo "$dir" | sed "s|^$HOME|~|")"
