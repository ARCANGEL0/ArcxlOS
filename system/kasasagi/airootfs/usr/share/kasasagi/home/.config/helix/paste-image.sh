#!/bin/sh
# Save the clipboard image into an assets/ dir next to the current file and print a markdown link to it.
# Bound to Space i in Helix: `:insert-output sh ~/.config/helix/paste-image.sh "%{buffer_name}"`.
# $1 is the current buffer's path (Helix's %{buffer_name}); with none, or an unsaved buffer, it falls back to $PWD.
set -eu

buf="${1:-}"
case "$buf" in
    "" | *"%{"* | "[scratch]") dir="$PWD" ;;   # no path / unexpanded / scratch buffer
    */*) dir="${buf%/*}" ;;                     # the file's own directory
    *) dir="$PWD" ;;                            # a bare filename
esac

# nothing to paste if the clipboard isn't holding a PNG
if ! wl-paste --list-types 2>/dev/null | grep -q '^image/png$'; then
    printf '<!-- paste-image: no image in the clipboard -->'
    exit 0
fi

assets="$dir/assets"
name="$(date +%Y%m%d-%H%M%S).png"
mkdir -p "$assets"
wl-paste --type image/png > "$assets/$name"

# the link is relative to the file (assets/ sits beside it), so it resolves wherever the markdown is rendered
printf '![](assets/%s)' "$name"
