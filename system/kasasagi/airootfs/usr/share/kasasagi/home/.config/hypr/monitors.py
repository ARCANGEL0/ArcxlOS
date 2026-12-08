#!/usr/bin/env python3
"""Keeps workspaces 1-10 on their monitors: the plan kept in the display organizer (Super+Shift+D, Displays.qml), else
1-5 on the laptop panel and 6-10 on the external monitor (whatever it is called).

The organizer keeps its plan in ~/.local/state/hypr/workspaces.json: {"version": 1, "monitors": {"desc:<make model
serial>" (or a port name): [workspace numbers]}}. A workspace whose monitor isn't connected falls back to the default
(1-5 laptop, 6-10 external, the one there is if there's only one).

Hyprland workspace rules can only name one monitor, and the external one's name isn't known in advance, so this
registers the rules live (hl.workspace_rule through hyprctl eval) once it sees the monitors: a fresh workspace is then
created straight on its monitor. Before, focusing an empty 7 created it on the focused laptop panel first and moving it
over afterwards left the laptop showing some other workspace instead of the one you were on.
The rules are re-registered after a config reload (that clears them) and when the plan file changes; workspaces that
already sit on the wrong monitor are still moved over as a fallback."""
import json, os, socket, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import layouts  # the layouts kept per set of connected monitors (layouts.py)

sig = os.environ["HYPRLAND_INSTANCE_SIGNATURE"]
path = f"{os.environ['XDG_RUNTIME_DIR']}/hypr/{sig}/.socket2.sock"
LAPTOP = "eDP-1"
PLAN = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "hypr", "workspaces.json")

def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True).stdout

def monitors():
    try:
        return [m for m in json.loads(hypr("-j", "monitors")) if not m.get("disabled")]
    except Exception:
        return []

def plan(mons):
    """{workspace number: monitor name} for 1-10, for the monitors connected now."""
    names = [m["name"] for m in mons]
    if not names:
        return {}
    laptop = LAPTOP if LAPTOP in names else None
    ext = next((n for n in names if n != LAPTOP), None)
    want = {n: (laptop or ext) if n <= 5 else (ext or laptop) for n in range(1, 11)}
    try:
        with open(PLAN) as f:
            kept = json.load(f).get("monitors", {})
    except (OSError, ValueError, AttributeError):
        kept = {}
    for key, nums in kept.items():
        m = next((m for m in mons if key in (m["name"], "desc:" + (m.get("description") or ""))), None)
        if m is None or not isinstance(nums, list):
            continue
        for n in nums:
            if isinstance(n, int) and 1 <= n <= 10:
                want[n] = m["name"]
    return want

def rules(want):
    # each monitor's lowest workspace is its default
    first = {}
    for n in sorted(want):
        first.setdefault(want[n], n)
    for n, mon in sorted(want.items()):
        default = ", default = true" if first[mon] == n else ""
        hypr("eval", f'hl.workspace_rule({{ workspace = "{n}", monitor = "{mon}"{default} }})')

def place(want):
    try:
        where = {w["id"]: w["monitor"] for w in json.loads(hypr("-j", "workspaces"))}
    except Exception:
        where = {}
    for n, mon in want.items():
        if n in where and where[n] != mon:
            hypr("dispatch", f'hl.dsp.workspace.move({{ workspace = "{n}", monitor = "{mon}" }})')

def mtime():
    try:
        return os.stat(PLAN).st_mtime
    except OSError:
        return 0

def setup():
    # the layout kept for the monitors connected now (home, work...) goes live first; its plan is read just below
    try:
        layouts.sync()
    except Exception:
        pass
    want = plan(monitors())
    if want:
        rules(want)
        place(want)

setup()
seen = mtime()
while True:
    try:
        s = socket.socket(socket.AF_UNIX)
        s.connect(path)
        s.settimeout(5)
        buf = b""
        while True:
            try:
                data = s.recv(4096)
            except socket.timeout:
                data = None
            # the plan changed (kept in the organizer): its rules from now on
            if mtime() != seen:
                seen = mtime()
                setup()
            if data is None:
                continue
            if not data:
                break
            buf += data
            *lines, buf = buf.split(b"\n")
            if any(l.startswith((b"monitoradded", b"configreloaded")) for l in lines):
                time.sleep(0.5)
                setup()
            # a workspace that still landed on the wrong monitor (window sent before the rules were in) is moved over
            elif any(l.startswith((b"createworkspace", b"movewindow")) for l in lines):
                time.sleep(0.05)
                place(plan(monitors()))
    except OSError:
        pass
    time.sleep(1)
