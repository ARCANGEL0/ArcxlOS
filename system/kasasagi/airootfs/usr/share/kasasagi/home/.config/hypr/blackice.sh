#!/bin/sh
# Black ICE colour mode for everything outside Quickshell: `blackice.sh on|off` (ice, Replika). Run by BlackIce.qml.
# Hyprland window borders are repainted live; kitty is recoloured over its remote-control sockets
# (kitty.conf: allow_remote_control / listen_on) and new kitties pick the colours up from a cache file.
# The "off" palette mirrors the border colours in hyprland.lua.
kdir="$HOME/.config/kitty"
cache="$HOME/.cache/kitty-blackice.conf"

paint() { # focused border, inactive border
    hyprctl eval "hl.config({ general = { col = { active_border = \"rgb(${1#\#})\", inactive_border = \"rgb(${2#\#})\" } } })" >/dev/null
}

# KDE (kdeglobals colours, the Kvantum theme): `kde_mode on|off [file]`; with a file, only that copy's colours (covert.sh
# normalises its backup with it). Also runnable alone as `blackice.sh kde on|off [file]`
kde_mode() {
    # kdeglobals: Replika's accent and near-black layers -> bartmoss's (new windows; running ones poked over D-Bus)
    # ~/.config on NixOS; the rice installer's session-only folder elsewhere (KASASAGI_CONFIG, from the release's session.lua)
    kconf="${KASASAGI_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}}"
    kde="${2:-$kconf/kdeglobals}"
    own="${2:-}"
    if [ -f "$kde" ]; then
        case "$1" in
        on)  from='2,185,236 0,110,140 0,85,110 70,200,240 74,74,74 6,8,10 13,17,20 11,14,17 20,25,29 28,34,39 24,29,34 126,127,124'; to='91,124,245 84,116,236 58,82,190 56,212,188 44,61,130 6,11,15 11,19,26 15,24,32 24,37,49 32,48,62 28,42,56 112,138,154'; selfg='' ;;
        off) from='91,124,245 84,116,236 58,82,190 56,212,188 44,61,130 6,11,15 11,19,26 15,24,32 24,37,49 32,48,62 28,42,56 112,138,154'; to='2,185,236 0,110,140 0,85,110 70,200,240 74,74,74 6,8,10 13,17,20 11,14,17 20,25,29 28,34,39 24,29,34 126,127,124'; selfg='' ;;
        esac
        set -- "$1" "$from" "$to" "$selfg"
        expr=""
        i=1
        for f in $2; do
            t=$(echo $3 | cut -d' ' -f$i)
            expr="$expr;/^ForegroundNegative=/!s/$f/$t/g"
            i=$((i + 1))
        done
        for p in $4; do
            expr="$expr;/^\\[Colors:Selection\\]/,/^\$/s/${p%>*}/${p#*>}/g"
        done
        case "$1" in
        on)  expr="$expr;s/^ForegroundPositive=200,200,200/ForegroundPositive=88,232,160/;s/^ForegroundNeutral=232,161,90/ForegroundNeutral=245,166,35/" ;;
        off) expr="$expr;s/^ForegroundPositive=88,232,160/ForegroundPositive=200,200,200/;s/^ForegroundNeutral=245,166,35/ForegroundNeutral=232,161,90/" ;;
        esac
        # Pixelitos-Bartmoss icons, once installed (desktop.nix, or the rice installer's ~/.local/share)
        icons=""
        for d in "${XDG_DATA_HOME:-$HOME/.local/share}" $(printf %s "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" | tr : ' '); do
            [ -d "$d/icons/Pixelitos-Bartmoss" ] && icons=1
        done
        if [ -n "$icons" ]; then
            case "$1" in
            on)  expr="$expr;/^\[Icons\]/,/^\[/s/^Theme=Pixelitos-Replika$/Theme=Pixelitos-Bartmoss/" ;;
            off) expr="$expr;/^\[Icons\]/,/^\[/s/^Theme=Pixelitos-Bartmoss$/Theme=Pixelitos-Replika/" ;;
            esac
        fi
        sed -i "${expr#;}" "$kde"
        [ -z "$own" ] && busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 0 0 2>/dev/null
        [ -z "$own" ] && busctl --user emit /KIconLoader org.kde.KIconLoader iconChanged i 0 2>/dev/null
    fi

    # Kvantum (Dolphin and other Qt widgets): the Bartmoss theme is picked for new windows
    kv="$kconf/Kvantum/kvantum.kvconfig"
    if [ -z "$own" ] && { [ -d "$HOME/.config/Kvantum/Bartmoss" ] || [ -d "$HOME/.local/share/Kvantum/Bartmoss" ]; }; then
        [ -L "$kv" ] && rm -f "$kv"
        mkdir -p "${kv%/*}"
        [ "$1" = on ] && printf '[General]\ntheme=Bartmoss\n' > "$kv" || printf '[General]\ntheme=Replika\n' > "$kv"
    fi

    # the KDE portal keeps the theme it started with; stopping it reloads it on the next dialog. Not while one is open
    if [ -z "$own" ]; then
        hyprctl clients -j 2>/dev/null | grep -q '"class": "org.freedesktop.impl.portal.desktop.kde"' ||
            pkill -f 'libexec/xdg-desktop-portal-kde$' 2>/dev/null
    fi
}
if [ "$1" = kde ]; then
    shift
    kde_mode "$@"
    exit 0
fi

case "$1" in
on)
    paint '#dcec3c' '#2c3d82'
    cp "$kdir/blackice.conf" "$cache"
    conf="$kdir/blackice.conf"
    ;;
off)
    # back to covert rather than Replika when covert mode is on: covert.sh (run by Covert.qml) paints those borders
    [ "$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/covert" 2>/dev/null)" = on ] || paint '#D41900' '#2a2a2a'
    : > "$cache"
    conf="$kdir/replika.conf"
    [ "$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/covert" 2>/dev/null)" = on ] && conf="$kdir/covert.conf"
    ;;
*) echo "usage: $0 on|off" >&2; exit 2 ;;
esac

# tmux: every running server in bartmoss's colours, or back to covert's / Replika's (tmux-theme.sh)
if [ "$1" = on ]; then
    "$HOME/.config/hypr/tmux-theme.sh" bartmoss
elif [ "$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/covert" 2>/dev/null)" = on ]; then
    "$HOME/.config/hypr/tmux-theme.sh" covert
else
    "$HOME/.config/hypr/tmux-theme.sh" replika
fi

# while covert is on, covert.sh owns the KDE look
[ "$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/covert" 2>/dev/null)" = on ] || kde_mode "$1"

# yazi: a recoloured theme.toml in the cache (see covert.sh)
ydir="$HOME/.config/yazi"
ycache="$HOME/.cache/yazi-blackice"
if [ "$1" = on ] && [ -f "$ydir/theme.toml" ]; then
    mkdir -p "$ycache"
    for f in "$ydir"/*; do
        [ "${f##*/}" = theme.toml ] || ln -sfn "$f" "$ycache/${f##*/}"
    done
    # bartmoss's prompt palette (.zshrc)
    sed -e '/is = "exec"/s/#ff2a0d/#7f9bff/' \
        -e '/application\/{zip/s/#ff2a0d/#d9a84a/' \
        -e '/^select_main/s/#ffffff/#c8d6ff/' \
        -e 's/#D41900/#5b7cf5/g; s/#ff2a0d/#ff3b5c/g; s/#02b9ec/#7fc9d6/g' \
        -e 's/#161616/#070b1a/g; s/#101010/#0c142a/g; s/#242424/#131c3d/g; s/#4a4a4a/#3a4f9a/g' \
        -e 's/#7e7f7c/#6f7fae/g; s/#8a0f00/#8a1c35/g; s/#d8d8d0/#e6f4ff/g' \
        "$ydir/theme.toml" > "$ycache/theme.toml"
    [ -f "$ydir/covert-icons.toml" ] && cat "$ydir/covert-icons.toml" >> "$ycache/theme.toml"
fi

for sock in /tmp/kitty-*; do
    [ -S "$sock" ] && kitty @ --to "unix:$sock" set-colors --all --configured "$conf" 2>/dev/null
done
exit 0
