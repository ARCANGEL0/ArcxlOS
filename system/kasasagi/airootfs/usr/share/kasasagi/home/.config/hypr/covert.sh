#!/bin/sh
# Applies a mode's look outside Quickshell: `covert.sh covert|replika|bartmoss`, run by Covert.qml on every mode
# change (and after a Hyprland reload).
#   covert    Hyprland: 1 px grey focus border, shadows, narrow gaps, stronger blur, eased animations; kitty, KDE apps
#             (kdeglobals, Kvantum, Colloid icons), the cursor, yazi and tmux in covert's colours
#   replika   back to hyprland.lua's values (mirrored below) and Replika's colours
#   bartmoss  the same minus borders and kitty, which blackice.sh paints
# One `hyprctl eval` per setting (eval runs one expression).
ev() { hyprctl eval "$1" >/dev/null; }

# running kitties recoloured over their sockets (kitty.conf listen_on); new ones include the cache file
kdir="$HOME/.config/kitty"
kcache="${XDG_CACHE_HOME:-$HOME/.cache}/kitty-covert.conf"
kitties() { for sock in /tmp/kitty-*; do [ -S "$sock" ] && kitty @ --to "unix:$sock" "$@" 2>/dev/null; done; }

# Dolphin and the other KDE apps: covert's colours, Montserrat and Colloid icons in kdeglobals, and the Covert Kvantum
# theme. Entering covert keeps the Replika kdeglobals aside (normalised to Replika's colours
# if Black ICE had painted it) and leaving restores it, so what KDE apps saved in it survives. While covert is on,
# blackice.sh leaves KDE alone; when Black ICE takes over from covert, this restores Replika and has it paint bartmoss.
# ~/.config on NixOS; the rice installer's session-only folder elsewhere (KASASAGI_CONFIG, from the release's session.lua)
kconf="${KASASAGI_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}}"
kglob="$kconf/kdeglobals"
kbak="${XDG_CACHE_HOME:-$HOME/.cache}/kdeglobals-replika"
kvconf="$kconf/Kvantum/kvantum.kvconfig"
kvantum() {
    [ -L "$kvconf" ] && rm -f "$kvconf"
    mkdir -p "${kvconf%/*}"
    printf '[General]\ntheme=%s\n' "$1" > "$kvconf"
}
kde_notify() { # palette and fonts, for the KDE windows already open
    busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 0 0 2>/dev/null
    busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 1 0 2>/dev/null
}
kde_switched() { # after kdeglobals really changed: also the style and the icons, and a fresh file-dialog service
    kde_notify
    busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 2 0 2>/dev/null
    busctl --user emit /KIconLoader org.kde.KIconLoader iconChanged i 0 2>/dev/null
    # the KDE portal keeps the icons and fonts it started with; it's D-Bus activated, so stopping it reloads it on
    # the next dialog. Not while a dialog is open
    hyprctl clients -j 2>/dev/null | grep -q '"class": "org.freedesktop.impl.portal.desktop.kde"' ||
        pkill -f 'libexec/xdg-desktop-portal-kde$' 2>/dev/null
    return 0
}
kde_is_covert() { grep -q '^Name=Covert$' "$kglob" 2>/dev/null; }
kde_covert() {
    # not before the rebuild that installs the Covert theme and the Colloid icons (KDE would fall back to defaults)
    [ -f "$kglob" ] && [ -d "$HOME/.config/Kvantum/Covert" ] || return 0
    if ! kde_is_covert; then
        mkdir -p "${kbak%/*}"
        cp "$kglob" "$kbak"
        "$HOME/.config/hypr/blackice.sh" kde off "$kbak"
        python3 - "$kbak" "$kglob" <<'PYEOF'
import re, sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src).read()
# Replika's colours -> covert's
tmap = {
    "255,255,255": "230,232,234", "2,185,236": "154,161,167", "126,127,124": "138,146,152", "70,200,240": "41,182,216",
    "232,161,90": "240,138,44", "212,25,0": "216,67,47", "200,200,200": "63,209,138", "22,22,22": "23,29,35",
    "33,33,32": "31,38,44", "29,29,28": "26,32,38", "16,16,16": "19,24,29", "74,74,74": "84,92,99",
    "38,38,37": "35,42,48", "24,24,24": "22,28,34", "200,225,235": "185,191,196", "0,85,110": "78,88,98",
    "0,110,140": "90,100,110",
}
t = re.sub(r"(?m)(?<==)(\d{1,3},\d{1,3},\d{1,3})\s*$", lambda m: tmap.get(m.group(1), m.group(1)), t)
# Montserrat for the interface (the fixed-width font stays)
for key, size in (("font", 10), ("menuFont", 10), ("toolBarFont", 10), ("smallestReadableFont", 8)):
    t = re.sub(rf"(?m)^{key}=.*$", f"{key}=Montserrat,{size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1", t)
# Colloid icons, grey on the dark scheme
# (line by line: a dot that crosses lines would eat every group after [Icons], [KDE] widgetStyle=kvantum with them)
t = re.sub(r"(?m)(^\[Icons\][^\n]*\n(?:(?!\[)[^\n]*\n)*?)^Theme=[^\n]*$", r"\1Theme=Colloid-Grey-Dark", t)
t = re.sub(r"(?m)^ColorScheme=.*$", "ColorScheme=Covert", t)
t = re.sub(r"(?m)^Name=.*$", "Name=Covert", t)
open(dst, "w").write(t)
PYEOF
        kvantum Covert
        kde_switched
        return 0
    fi
    kvantum Covert
    kde_notify
}
kde_leave() { # $1: replika | bartmoss
    kde_is_covert && [ -f "$kbak" ] || return 0
    cp "$kbak" "$kglob"
    kvantum Replika
    [ "$1" = bartmoss ] && "$HOME/.config/hypr/blackice.sh" kde on
    kde_switched
}

case "$1" in
kde)
    # KDE only: Home Manager reinstalls Replika's kdeglobals on every rebuild, so its activation calls this while
    # covert is on
    [ "$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/covert" 2>/dev/null)" = on ] && kde_covert
    exit 0
    ;;
covert)
    ev 'hl.curve("covertEase", { type = "bezier", points = { { 0.22, 1 }, { 0.36, 1 } } })'
    ev 'hl.config({ general = { border_size = 1, gaps_in = 6, gaps_out = { top = 8, right = 7, bottom = 7, left = 7 }, col = { active_border = "rgba(d8dde1ff)", inactive_border = "rgba(00000000)" } } })'
    ev 'hl.config({ decoration = { rounding = 0, rounding_power = 2, dim_inactive = false, dim_strength = 0.15, shadow = { enabled = true, range = 12, render_power = 3, color = "rgba(00000078)", color_inactive = "rgba(00000078)" }, blur = { size = 10, passes = 4, vibrancy = 0.3, brightness = 0.85, noise = 0.012 } } })'
    ev 'hl.config({ group = { col = { border_active = "rgba(d8dde1ff)", border_inactive = "rgba(00000000)", border_locked_active = "rgba(d8432fff)", border_locked_inactive = "rgba(d8432f44)" } } })'
    ev 'hl.config({ group = { groupbar = { font_family = "Montserrat", font_size = 12, rounding = 0, gradient_rounding = 0, col = { active = "rgba(b9bfc4e6)", inactive = "rgba(11161acc)", locked_active = "rgba(d8432fe6)", locked_inactive = "rgba(2a1410cc)" }, text_color = "rgb(0a0d10)", text_color_inactive = "rgb(8a9298)" } } })'
    ev 'hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.5, bezier = "covertEase", style = "popin 94%" })'
    ev 'hl.animation({ leaf = "windowsOut", enabled = true, speed = 2, bezier = "covertEase", style = "popin 94%" })'
    ev 'hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.5, bezier = "covertEase" })'
    ev 'hl.animation({ leaf = "fade", enabled = true, speed = 2.5, bezier = "covertEase" })'
    ev 'hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "covertEase" })'
    ev 'hl.animation({ leaf = "borderangle", enabled = false })'
    ev 'hl.animation({ leaf = "layers", enabled = true, speed = 1.8, bezier = "covertEase", style = "popin 97%" })'
    ev 'hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "covertEase", style = "slidefade 10%" })'
    # Bibata's sharp Original cut (apps with their own cursor keep theirs)
    hyprctl setcursor Bibata-Original-Ice 24 >/dev/null
    { cat "$kdir/covert.conf"; echo "background_opacity 0.88"; } > "$kcache"
    kitties set-colors --all --configured "$kdir/covert.conf"
    kitties set-background-opacity --all 0.88
    kde_covert
    # yazi reads its theme once and ~/.config/yazi is read-only: a recoloured theme.toml copy in the cache (zsh's
    # yazi function points YAZI_CONFIG_HOME at it), the rest linked
    ydir="$HOME/.config/yazi"
    ycache="${XDG_CACHE_HOME:-$HOME/.cache}/yazi-covert"
    if [ -f "$ydir/theme.toml" ]; then
        mkdir -p "$ycache"
        for f in "$ydir"/*; do
            [ "${f##*/}" = theme.toml ] || ln -sfn "$f" "$ycache/${f##*/}"
        done
        sed -e '/^hovered/s/#D41900/#e9eaea/; /^hovered/s/#ffffff/#0a0d10/' \
            -e '/marker_selected\|count_selected/s/#D41900/#e8b63a/g; /count_selected/s/#ffffff/#0a0d10/' \
            -e '/find_keyword/s/#ff2a0d/#e8b63a/' \
            -e '/border/s/#D41900/#3a4148/' \
            -e '/^cwd/s/#02b9ec/#e8b63a/' \
            -e '/perm_exec/s/#D41900/#4fd1a5/' \
            -e '/btn_yes/s/#D41900/#4fd1a5/; /btn_yes/s/#ffffff/#0a0d10/' \
            -e '/{audio,video}/s/#ffffff/#29b6d8/' \
            -e '/application\/{zip/s/#ff2a0d/#8a8478/' \
            -e '/is = "exec"/s/#ff2a0d/#4fd1a5/' \
            -e '/url = "\*\/"/s/#7e7f7c/#e8b63a/; /url = "\*", fg/s/#d8d8d0/#e6dcc6/' \
            -e '/progress_normal/s/#D41900/#9aa1a7/' \
            -e '/active\|normal_main/s/#D41900/#e9eaea/g; /active\|normal_main/s/#ffffff/#0a0d10/g' \
            -e 's/#D41900/#9aa1a7/g; s/#ff2a0d/#d8432f/g; s/#02b9ec/#29b6d8/g' \
            -e 's/#161616/#0b0e12/g; s/#101010/#11161a/g; s/#242424/#1a2026/g; s/#4a4a4a/#4a535b/g' \
            -e 's/#7e7f7c/#8a9298/g; s/#8a0f00/#8a2a1c/g; s/#d8d8d0/#e6e8ea/g' \
            "$ydir/theme.toml" > "$ycache/theme.toml"
        [ -f "$ydir/covert-icons.toml" ] && cat "$ydir/covert-icons.toml" >> "$ycache/theme.toml"
    fi
    ;;
replika | bartmoss)
    ev 'hl.config({ general = { border_size = 2, gaps_in = 0, gaps_out = 0 } })'
    [ "$1" = replika ] && ev 'hl.config({ general = { col = { active_border = "rgb(D41900)", inactive_border = "rgb(2a2a2a)" } } })'
    ev 'hl.config({ decoration = { rounding = 0, rounding_power = 2, dim_inactive = false, dim_strength = 0.15, shadow = { enabled = false, range = 18, render_power = 3, color = "rgba(00000099)", color_inactive = "rgba(00000099)" }, blur = { size = 8, passes = 3, vibrancy = 0.1696, brightness = 0.9, noise = 0.02 } } })'
    ev 'hl.config({ group = { col = { border_active = "rgb(f0d22a)", border_inactive = "rgb(4d430d)", border_locked_active = "rgb(D41900)", border_locked_inactive = "rgb(4a1208)" } } })'
    ev 'hl.config({ group = { groupbar = { font_family = "monoMMM_5", font_size = 14, rounding = 0, gradient_rounding = 0, col = { active = "rgb(f0d22a)", inactive = "rgb(242424)", locked_active = "rgb(D41900)", locked_inactive = "rgb(2a1410)" }, text_color = "rgb(141414)", text_color_inactive = "rgb(8a8a86)" } } })'
    ev 'hl.animation({ leaf = "windowsIn", enabled = true, speed = 4, bezier = "out", style = "slide" })'
    ev 'hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.5, bezier = "snap", style = "popin 90%" })'
    ev 'hl.animation({ leaf = "windowsMove", enabled = true, speed = 4, bezier = "out" })'
    ev 'hl.animation({ leaf = "fade", enabled = true, speed = 4, bezier = "snap" })'
    ev 'hl.animation({ leaf = "border", enabled = true, speed = 8, bezier = "out" })'
    ev 'hl.animation({ leaf = "borderangle", enabled = false })'
    ev 'hl.animation({ leaf = "layers", enabled = true, speed = 4, bezier = "out", style = "slide" })'
    ev 'hl.animation({ leaf = "workspaces", enabled = true, speed = 5, bezier = "out", style = "slidefade 8%" })'
    hyprctl setcursor Bibata-Modern-Ice 24 >/dev/null   # hyprland.lua's cursor
    : > "$kcache"
    kitties set-background-opacity --all 1
    # Replika's colours; bartmoss' are blackice.sh's to paint
    [ "$1" = replika ] && kitties set-colors --all --configured "$kdir/replika.conf"
    kde_leave "$1"
    ;;
*) echo "usage: $0 covert|replika|bartmoss" >&2; exit 2 ;;
esac
# tmux in the mode's colours (tmux-theme.sh)
"$HOME/.config/hypr/tmux-theme.sh" "$1"
# helix: config.toml's theme "mode" inherits the mode's built-in theme (written here, gitignored); SIGUSR1 has running
# editors reload it
case "$1" in
covert)   hxtheme=ayu_dark ;;
bartmoss) hxtheme=material_deep_ocean ;;
*)        hxtheme=ashen ;;
esac
mkdir -p "$HOME/.config/helix/themes"
printf 'inherits = "%s"\n' "$hxtheme" > "$HOME/.config/helix/themes/mode.toml"
pkill -USR1 -x .hx-wrapped 2>/dev/null
exit 0
