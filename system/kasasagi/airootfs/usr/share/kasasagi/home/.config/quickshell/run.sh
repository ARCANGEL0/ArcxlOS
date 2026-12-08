#!/bin/sh
# Keeps Quickshell running (started by hyprland.lua): restarts it on exit or crash, and re-locks at once if it
# died while locked (Lock.qml's marker), instead of Hyprland's "lock client died" screen. Makes the state folder.
# Stop it for good: touch $state/no-respawn; qs kill
state="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell"
marker="$state/locked"
mkdir -p "$state"

# one watchdog per session; qs and hyprlock get 9>&- so launched apps don't inherit the lock
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/quickshell-watchdog.lock"
flock -n 9 || exit 0

# a fresh session starts unlocked
rm -f "$marker" "$state/no-respawn"

relock() {
    # a few seconds for the new instance to lock (isLocked), then hyprlock (misc.allow_session_lock_restore
    # lets a new client take over)
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        sleep 0.5
        qs ipc call lock lock >/dev/null 2>&1
        if [ "$(qs ipc call lock isLocked 2>/dev/null)" = true ]; then
            logger -t quickshell-run "re-locked with the Quickshell lock screen"
            return
        fi
    done
    # one hyprlock at most (crashes must not stack them)
    if pgrep -x hyprlock >/dev/null; then
        logger -t quickshell-run "Quickshell did not re-lock, hyprlock already up"
        return
    fi
    logger -t quickshell-run "Quickshell did not re-lock, starting hyprlock"
    hyprlock 9>&- &
}

crashes=0
window_start=$(date +%s)
while :; do
    # Quickshell's crash handler off: it restarts in-process behind this loop (no re-lock; in 0.3.2 the first
    # restart aborts with "Tried to reinitialize QuickshellTracked")
    QS_DISABLE_CRASH_HANDLER=1 qs 9>&-
    code=$?
    [ -e "$state/no-respawn" ] && exit 0
    logger -t quickshell-run "qs exited with code $code, restarting"

    # give up after more than 5 crashes in a minute
    now=$(date +%s)
    if [ $((now - window_start)) -gt 60 ]; then
        crashes=0
        window_start=$now
    fi
    crashes=$((crashes + 1))
    if [ "$crashes" -gt 5 ]; then
        logger -t quickshell-run "qs crashed $crashes times in a minute, giving up"
        # only hyprlock goes to the background: backgrounding the whole test forked a subshell holding the lock until
        # unlock, blocking any new watchdog
        if [ -e "$marker" ] && ! pgrep -x hyprlock >/dev/null; then
            hyprlock 9>&- &
        fi
        exit 1
    fi

    sleep 1
    if [ -e "$marker" ]; then
        logger -t quickshell-run "it was locked, re-locking"
        relock &
    else
        logger -t quickshell-run "it was not locked"
    fi
done
