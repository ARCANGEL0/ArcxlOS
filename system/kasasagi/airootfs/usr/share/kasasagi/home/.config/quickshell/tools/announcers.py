#!/usr/bin/env python3
"""The announcers of the stations made for this radio, rendered with ElevenLabs (lines and voices: announcers.json).

  announcers.py voices <station>[:caller] [n]
                                          search the voice library with the station's terms; downloads the
                                          previews to ~/.cache/signal-voices/<station>/ for auditioning
  announcers.py pick <station>[:caller] <voice_id> <public_owner_id>
                                          adds that library voice to the account and writes its id to the sheet
  announcers.py generate <station> [id|liners|new]
                                          renders the ID and liners (or only one of them; or "new": only the
                                          clips not rendered yet) into ../sounds/radio, processed (the station's
                                          filter chain, an optional sound bed) and levelled to -18 LUFS (or its "loudness")
  announcers.py promote-id <station> <n>
                                          copies the station's current ID clip to liner <n> (an old ID kept as
                                          a liner, before a new ID is rendered), without rendering anything

A line is text (the station's voice), {"say": text, "words": text} (spoken as "say", shown in the panel as "words":
"Y two K" read out, "Y2K" written), {"caller": text} (its second voice), {"sfx": prompt, "seconds": n},
{"tone": Hz, "seconds": n}, or a list of those played one after another (a voicemail: greeting, beep, message).
A station's "settings" are ElevenLabs voice_settings (stability, style, ...) for all its lines; its "language" an ISO
code the model is told to read in ("fr").
{"lavfi": source} is a sound made by ffmpeg itself (aevalsrc, anoisesrc, sine...: noise, tones, synthetic signals).
Any piece can carry "fx": an ffmpeg filter for that piece alone (e.g. "areverse": a whisper played backwards).
A station with "engine": "sam" is spoken by S.A.M. (1982) instead, rendered locally by sam-render.cjs with the
sam-js package (npm, github.com/discordier/sam): SAM_JS=<dir holding node_modules/sam-js>.

The API key is read from ~/.config/elevenlabs/key (or $ELEVENLABS_API_KEY); it never goes in the repo.
"""
import json
import shutil
import os
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
SHEET = HERE / "announcers.json"
CLIPS = HERE.parent / "sounds" / "radio"
CACHE = Path.home() / ".cache" / "signal-voices"
API = "https://api.elevenlabs.io"
LOUDNESS = "loudnorm=I={}:TP=-2:LRA=11"  # LUFS: -18, or the station's "loudness" (a bed under the voice eats into it)


def key():
    k = os.environ.get("ELEVENLABS_API_KEY")
    if not k:
        try:
            k = (Path.home() / ".config/elevenlabs/key").read_text().strip()
        except OSError:
            sys.exit("no API key: put it in ~/.config/elevenlabs/key (chmod 600) or $ELEVENLABS_API_KEY")
    return k


def call(method, path, body=None, query=None, raw=False):
    url = API + path + ("?" + urllib.parse.urlencode(query) if query else "")
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "xi-api-key": key(), "Content-Type": "application/json", "Accept": "*/*"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            out = r.read()
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {path}: HTTP {e.code}: {e.read().decode(errors='replace')[:400]}")
    return out if raw else json.loads(out)


def load():
    return json.loads(SHEET.read_text())


def save(sheet):
    SHEET.write_text(json.dumps(sheet, indent=2, ensure_ascii=False) + "\n")


def role(target):
    """"zion" -> the station's voice, "wiretap:caller" -> its second voice."""
    sid, _, who = target.partition(":")
    st = load()[sid]
    return sid, who, (st[who] if who else st)


def voices(target, n=4):
    """Runs each of the station's library searches (short terms: the library matches those, not long phrases),
    merges what they find and downloads the previews."""
    sid, who, st = role(target)
    sid = sid + (f"-{who}" if who else "")
    found, seen = [], set()
    for q in st.get("search", []):
        for v in call("GET", "/v1/shared-voices", query={"page_size": n, **q}).get("voices", []):
            if v.get("voice_id") not in seen:
                seen.add(v.get("voice_id"))
                found.append(v)
    out = CACHE / sid
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("*.mp3"):
        old.unlink()
    for i, v in enumerate(found, 1):
        name = "".join(c if c.isalnum() else "-" for c in v.get("name", "voice"))[:40]
        if v.get("preview_url"):
            try:
                with urllib.request.urlopen(v["preview_url"], timeout=60) as r:
                    (out / f"{i:02d}-{name}.mp3").write_bytes(r.read())
            except OSError:
                pass
        print(f"{i:2d}. {v.get('name')}  [{v.get('gender')}, {v.get('age')}, {v.get('accent')}, {v.get('use_case')}]")
        print(f"    {(v.get('description') or '').strip()[:140]}")
        print(f"    pick: {sid} {v.get('voice_id')} {v.get('public_owner_id')}")
    print(f"\npreviews: {out}")


def pick(target, voice_id, owner):
    sid, who, _ = role(target)
    sheet = load()
    added = call("POST", f"/v1/voices/add/{owner}/{voice_id}", {"new_name": f"SIGNAL {target}"})
    (sheet[sid][who] if who else sheet[sid])["voice_id"] = added.get("voice_id", voice_id)
    save(sheet)
    print(target, "->", added.get("voice_id", voice_id))


def speak(st, text):
    if st.get("engine") == "sam":
        return sam(st, text)
    if not st.get("voice_id"):
        sys.exit("no voice picked yet for: " + text[:40])
    body = {"text": text, "model_id": st.get("model", "eleven_multilingual_v2")}
    # a station can fix the language the model reads in (ISO code), e.g. "fr"; else it decides from the text
    if st.get("language"):
        body["language_code"] = st["language"]
    if st.get("settings"):
        body["voice_settings"] = st["settings"]
    return call("POST", f"/v1/text-to-speech/{st['voice_id']}", body,
                query={"output_format": "mp3_44100_128"}, raw=True)


def sam(st, text):
    pkg = os.environ.get("SAM_JS")
    if not pkg:
        sys.exit("S.A.M. needs SAM_JS=<dir holding node_modules/sam-js> (npm install --prefix <dir> sam-js@0.3.1)")
    v = st.get("sam", {})
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "sam.wav"
        subprocess.run(["node", str(HERE / "sam-render.cjs"), pkg, str(out), str(v.get("speed", 72)), str(v.get("pitch", 64)),
                        str(v.get("throat", 128)), str(v.get("mouth", 128)), text], check=True, stdout=subprocess.DEVNULL)
        return out.read_bytes()


def tone(hz, seconds):
    r = subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", f"sine=f={hz}:d={seconds}",
                        "-af", "afade=t=in:d=0.01,afade=t=out:st=" + str(max(0, seconds - 0.02)) + ":d=0.02,volume=0.5",
                        "-f", "wav", "-"], capture_output=True, check=True)
    return r.stdout


def effect(audio, fx):
    r = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "-", "-af", fx, "-f", "wav", "-"],
                       input=audio, capture_output=True, check=True)
    return r.stdout


def render(st, line):
    """One line as audio: text, a caller, a sound effect, a tone, or a list of those one after another."""
    if isinstance(line, str):
        return speak(st, line)
    if isinstance(line, dict):
        if "caller" in line:
            audio = speak(st["caller"], line["caller"])
        elif "sfx" in line:
            audio = sfx(line["sfx"], line.get("seconds", 5))
        elif "tone" in line:
            audio = tone(line["tone"], line.get("seconds", 0.4))
        elif "lavfi" in line:
            audio = subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", line["lavfi"], "-ac", "1", "-f", "wav", "-"],
                                   capture_output=True, check=True).stdout
        else:
            audio = speak(st, line["say"])
        return effect(audio, line["fx"]) if line.get("fx") else audio
    parts = [render(st, x) for x in line]
    with tempfile.TemporaryDirectory() as tmp:
        ins = []
        for i, a in enumerate(parts):
            f = Path(tmp) / f"{i}.audio"
            f.write_bytes(a)
            ins += ["-i", str(f)]
        # every piece to one format, a short gap after each, then end to end
        chain = "".join(f"[{i}:a]aresample=44100,aformat=channel_layouts=mono,apad=pad_dur=0.25[p{i}];" for i in range(len(parts)))
        chain += "".join(f"[p{i}]" for i in range(len(parts))) + f"concat=n={len(parts)}:v=0:a=1"
        r = subprocess.run(["ffmpeg", "-loglevel", "error", *ins, "-filter_complex", chain, "-f", "wav", "-"],
                           capture_output=True, check=True)
        return r.stdout


def sfx(prompt, seconds):
    return call("POST", "/v1/sound-generation", {"text": prompt, "duration_seconds": seconds, "prompt_influence": 0.5},
                query={"output_format": "mp3_44100_128"}, raw=True)


def finish(audio, dest, chain, bed=None, lufs=-18):
    """The station's filter chain (voice only), the bed mixed under it, levelled; written as dest."""
    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp) / "in.mp3"
        src.write_bytes(audio)
        if bed:
            b = Path(tmp) / "bed.mp3"
            b.write_bytes(bed[0])
            graph = (f"[0:a]{chain or 'anull'}[v];[1:a]volume={bed[1]}[b];"
                     f"[v][b]amix=inputs=2:duration=first:dropout_transition=0,{LOUDNESS.format(lufs)}")
            args = ["-i", str(src), "-i", str(b), "-filter_complex", graph]
        else:
            args = ["-i", str(src), "-af", ",".join(x for x in (chain, LOUDNESS.format(lufs)) if x)]
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *args, "-ar", "44100", "-ac", "1", "-b:a", "128k", str(dest)], check=True)


def generate(sid, which=None):
    st = load()[sid]
    only_new = which == "new"
    # the bed is rendered (an API call) only once something needs it
    bed_cache = []

    def bed():
        if not st.get("bed"):
            return None
        if not bed_cache:
            bed_cache.append((sfx(st["bed"]["sfx"], st["bed"]["seconds"]), st["bed"].get("level", 0.3)))
        return bed_cache[0]

    id_dest = CLIPS / f"station-id-{sid}.mp3"
    if which in (None, "id") or (only_new and not id_dest.exists()):
        finish(render(st, st["id"]), id_dest, st.get("post"), bed(), st.get("loudness", -18))
        print(id_dest.name)
    if which == "id":
        return
    for n, line in enumerate(st["liners"], 1):
        dest = CLIPS / f"liner-{sid}-{n:02d}.mp3"
        if only_new and dest.exists():
            continue
        # a sound effect on its own is left as it is; anything with a voice gets the station's sound
        lone_sfx = isinstance(line, dict) and "sfx" in line
        finish(render(st, line), dest, None if lone_sfx else st.get("post"), None if lone_sfx else bed(), st.get("loudness", -18))
        print(dest.name)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["voices"] and len(a) >= 2:
        voices(a[1], int(a[2]) if len(a) > 2 else 4)
    elif a[:1] == ["pick"] and len(a) == 4:
        pick(*a[1:])
    elif a[:1] == ["generate"] and len(a) in (2, 3) and (len(a) == 2 or a[2] in ("id", "liners", "new")):
        generate(a[1], a[2] if len(a) == 3 else None)
    elif a[:1] == ["promote-id"] and len(a) == 3:
        src, dest = CLIPS / f"station-id-{a[1]}.mp3", CLIPS / f"liner-{a[1]}-{int(a[2]):02d}.mp3"
        if dest.exists():
            sys.exit(f"{dest.name} is already there")
        shutil.copy2(src, dest)
        print(f"{src.name} -> {dest.name}")
    else:
        sys.exit(__doc__)
