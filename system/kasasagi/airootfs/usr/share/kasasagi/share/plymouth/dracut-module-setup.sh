#!/bin/bash
# dracut module from ./kasasagi install --entrench (uninstall removes it): plymouth's module links the splash
# font (/usr/share/fonts/Plymouth*.ttf in the boot image) to the system default font, ignoring the theme's Font=;
# this runs after it and links both to the Replika splash's unscii, so the first boot splash draws like later ones
check() { return 0; }
depends() { echo plymouth; }
install() {
    local f=/usr/local/share/fonts/kasasagi/unscii-16.otf
    [ -f "$f" ] || return 0
    inst "$f"
    mkdir -p "$initdir/usr/share/fonts"
    ln -sf "$f" "$initdir/usr/share/fonts/Plymouth.ttf"
    ln -sf "$f" "$initdir/usr/share/fonts/Plymouth-monospace.ttf"
}
