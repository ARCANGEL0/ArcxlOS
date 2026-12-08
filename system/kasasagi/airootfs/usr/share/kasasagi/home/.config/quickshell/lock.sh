#!/bin/sh
# Lock the session with the Quickshell lock screen; fall back to hyprlock only if Quickshell isn't running.
# hypridle runs this as its lock_cmd (Mod+Escape, `loginctl lock-session`, idle and before sleep).
# Closing the lid fires it twice at once and the system can suspend mid-run, so:
#  - runs are serialized, and a run right after a successful one stops there (no second IPC call to fail
#    while the shell is busy waking up);
#  - a running hyprlock never counts as "locked": one that lost the race to Quickshell lingers without
#    holding the lock, and trusting it would silently skip every later lock;
#  - while the Quickshell process exists it's retried (it can be slow just after waking), never replaced.
# Each run logs to the journal: journalctl --user -t lock.sh
exec 8>"${XDG_RUNTIME_DIR:-/tmp}/quickshell-lock.lock"
flock -w 10 8
stamp="${XDG_RUNTIME_DIR:-/tmp}/quickshell-lock.last"
log() { logger -t lock.sh "$*"; }

# the run just before this one locked a moment ago (the lid's duplicate request): one more call is harmless
# (Lock.qml ignores it while the first is fresh, and still locks if the screen was unlocked in between),
# but a failure here must not start hyprlock over the lock Quickshell already holds
if [ -e "$stamp" ] && [ $(( $(date +%s) - $(stat -c %Y "$stamp") )) -lt 10 ]; then
    qs ipc call lock lock >/dev/null 2>&1
    log "duplicate request right after a lock, no fallback"
    exit 0
fi

tries=0
# the process name: .quickshell-wra (NixOS's wrapper), qs (started as qs, as run.sh does elsewhere) or quickshell
while pgrep -x '(\.quickshell-wra|qs|quickshell)' >/dev/null; do
    if qs ipc call lock lock >/dev/null 2>&1; then
        touch "$stamp"
        log "locked with Quickshell (retries: $tries)"
        exit 0
    fi
    tries=$((tries + 1))
    # about 20 s of retrying; past that the shell is hung rather than busy
    [ "$tries" -ge 40 ] && break
    sleep 0.5
done

log "Quickshell unreachable after $tries tries, falling back to hyprlock"
touch "$stamp"
# hyprlock mustn't inherit the serializing lock, or every later run would wait on it
exec hyprlock 8>&-
