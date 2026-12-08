#!/bin/sh
# dpms.sh enable|disable: screens on / off (used by hypridle.conf)
exec hyprctl dispatch "hl.dsp.dpms({ action = \"$1\" })"
