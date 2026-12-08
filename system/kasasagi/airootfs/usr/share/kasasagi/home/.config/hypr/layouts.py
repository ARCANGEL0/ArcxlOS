#!/usr/bin/env python3
"""Display layouts kept per set of connected monitors, so home and work each remember theirs.

The display organizer (Super+Shift+D, Displays.qml) keeps every layout as a profile in ~/.local/state/hypr/layouts.json,
keyed by the sorted list of connected monitors (make, model, serial; a port name if a monitor has no description):

  {"version": 1, "profiles": {"<key>": {"monitors": [{id, name, off, mode, x, y, scale, transform}],
                                        "workspaces": {"<id>": [workspace numbers]}}}}

monitors.lua and workspaces.json stay what hyprland.lua and monitors.py read at startup: the projection of the
profile in use. A profile is also what is applied when the connected set changes (monitors.py calls sync()).

  layouts.py keep '<json>'   from the organizer: {"mons": [{name, desc, off, mode, x, y, scale, transform}],
                             "plan": {"<id>": [workspace numbers]}}; stores the profile, rewrites both files
  layouts.py sync            applies the stored profile for the monitors connected now, if there is one
"""
import json
import os
import re
import subprocess
import sys

STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "hypr")
LAYOUTS = os.path.join(STATE, "layouts.json")
MONITORS_LUA = os.path.join(STATE, "monitors.lua")
PLAN = os.path.join(STATE, "workspaces.json")
HEADER = "-- written by the display organizer (Quickshell, Displays.qml); hyprland.lua loads it\n"


def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True).stdout


def ident(desc, name):
    return "desc:" + desc if desc else name


def key_of(ids):
    return "|".join(sorted(ids))


def num(v):
    """1.0 -> 1, so a scale reads `scale = 1` like the organizer writes it."""
    v = float(v)
    return str(int(v)) if v == int(v) else repr(v)


def lua_str(t):
    return '"' + t.replace("\\", "\\\\").replace('"', '\\"') + '"'


def lua_rule(m, output):
    if m["off"]:
        return f"hl.monitor({{ output = {lua_str(output)}, disabled = true }})"
    return (f'hl.monitor({{ output = {lua_str(output)}, mode = "{m["mode"]}", position = "{num(m["x"])}x{num(m["y"])}", '
            f'scale = {num(m["scale"])}, transform = {int(m["transform"])} }})')


def lua_body(profile):
    return HEADER + "\n".join(lua_rule(m, m["id"]) for m in profile["monitors"]) + "\n"


def plan_body(profile):
    return json.dumps({"version": 1, "monitors": profile["workspaces"]}, indent=1) + "\n"


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return None


def load():
    try:
        d = json.loads(read(LAYOUTS) or "")
        if isinstance(d.get("profiles"), dict):
            return d
    except ValueError:
        pass
    return {"version": 1, "profiles": {}}


def store(d):
    write(LAYOUTS, json.dumps(d, indent=1, ensure_ascii=False) + "\n")


def project(profile):
    """The profile as the two files hyprland.lua / monitors.py read."""
    write(MONITORS_LUA, lua_body(profile))
    write(PLAN, plan_body(profile))
    for ext in (".keep", ".none"):
        try:
            os.remove(MONITORS_LUA + ext)
        except OSError:
            pass


def keep(payload):
    mons = [{"id": ident(m.get("desc"), m["name"]), "name": m["name"], "off": bool(m.get("off")), "mode": m.get("mode"),
             "x": m.get("x", 0), "y": m.get("y", 0), "scale": m.get("scale", 1), "transform": m.get("transform", 0)}
            for m in payload["mons"]]
    profile = {"monitors": [{k: m[k] for k in ("id", "name", "off", "mode", "x", "y", "scale", "transform")} for m in mons],
               "workspaces": payload.get("plan") or {}}
    d = load()
    d["profiles"][key_of(m["id"] for m in mons)] = profile
    store(d)
    project(profile)


# monitors.lua as the organizer wrote it, for seeding a profile from the layout kept before profiles existed
RULE = re.compile(r'hl\.monitor\(\{ output = "((?:[^"\\]|\\.)*)"(?:, disabled = true|, mode = "([^"]*)", position = "(-?\d+)x(-?\d+)", '
                  r'scale = ([\d.]+), transform = (\d+)) \}\)')


def seed(live_ids):
    """The layout in monitors.lua + workspaces.json as a profile, if it covers exactly the monitors connected now."""
    text, plan = read(MONITORS_LUA), read(PLAN)
    if not text or plan is None:
        return None
    mons = []
    for line in text.splitlines():
        m = RULE.search(line)
        if not m:
            continue
        out = m.group(1).replace('\\"', '"').replace("\\\\", "\\")
        off = m.group(2) is None
        mons.append({"id": out, "off": off, "mode": m.group(2), "x": int(m.group(3) or 0), "y": int(m.group(4) or 0),
                     "scale": float(m.group(5) or 1), "transform": int(m.group(6) or 0)})
    if not mons or key_of(m["id"] for m in mons) != key_of(live_ids):
        return None
    try:
        ws = json.loads(plan).get("monitors", {})
    except ValueError:
        return None
    return {"monitors": mons, "workspaces": ws}


def sync():
    """Make the stored profile for the monitors connected now the live one. True if it changed anything."""
    try:
        live = json.loads(hypr("-j", "monitors", "all"))
    except ValueError:
        return False
    if not live:
        return False
    by_id = {ident(m.get("description") or m.get("model"), m["name"]): m for m in live}
    key = key_of(by_id)
    d = load()
    profile = d["profiles"].get(key)
    if profile is None:
        profile = seed(list(by_id))
        if profile is None:
            return False
        d["profiles"][key] = profile
        store(d)
    # profiles written by keep() carry the port names of the day; the live ones are what hyprctl wants
    if read(MONITORS_LUA) == lua_body(profile) and json.loads(read(PLAN) or "{}").get("monitors") == profile["workspaces"]:
        return False
    project(profile)
    wake = False
    rules = []
    for m in profile["monitors"]:
        now = by_id.get(m["id"])
        if now is None:
            continue
        wake = wake or (not m["off"] and bool(now.get("disabled")))
        rules.append((m["off"], lua_rule(m, now["name"])))
    if wake:
        # a disabled monitor can't be brought back by eval, only a reload can (the files are in place for it)
        hypr("reload")
    else:
        # on ones first, so the last one is never turned off from under the rest
        for _, rule in sorted(rules, key=lambda r: r[0]):
            hypr("eval", rule)
    return True


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["keep"] and len(a) == 2:
        keep(json.loads(a[1]))
    elif a[:1] == ["sync"] and len(a) == 1:
        print("changed" if sync() else "unchanged")
    else:
        sys.exit(__doc__)
