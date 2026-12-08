#!/bin/sh
# yazi in the mode's theme (cache copies made by blackice.sh / covert.sh; bartmoss wins). Used by Super+N and
# zsh's `yazi`.
cache="${XDG_CACHE_HOME:-$HOME/.cache}"
if [ -s "$cache/kitty-blackice.conf" ] && [ -f "$cache/yazi-blackice/theme.toml" ]; then
    export YAZI_CONFIG_HOME="$cache/yazi-blackice"
elif [ -s "$cache/kitty-covert.conf" ] && [ -f "$cache/yazi-covert/theme.toml" ]; then
    export YAZI_CONFIG_HOME="$cache/yazi-covert"
fi
exec yazi "$@"
