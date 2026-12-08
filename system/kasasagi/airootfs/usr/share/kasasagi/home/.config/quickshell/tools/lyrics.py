#!/usr/bin/env python3
"""lyrics: fetch the library's lyrics once, as .lrc files next to the songs, so the radio never asks anyone while it plays.

SIGNAL's transcript (L on the radio panel) reads only what's on disk: a song's .lrc beside it (song.flac -> song.lrc),
else lyrics in its tags. This fills in the .lrc files from LRCLIB (lrclib.net: open source, no account, no key). It
runs when you run it, never on its own: the server sees one batch of (title, artist, album, length) from your IP, not
what you listen to or when. Nothing else is sent; the User-Agent names no one.

  .lrc with [mm:ss.xx] stamps   timed lyrics (the transcript follows the song line by line)
  .lrc without stamps           plain lyrics (the transcript scrolls them at a steady pace)
  [00:00.00]♪ instrumental ♪    LRCLIB knows it has no words

Songs LRCLIB has nothing for are noted in the library's .signal-lyrics.json and not asked again for MISS_DAYS days.
A song that already has an .lrc is never touched; delete an .lrc to have it fetched again. A song with lyrics in its
tags gets them copied out to an .lrc, asking no one (the phone reads only .lrc files).

  tools/lyrics.py [station ...]       every station, or the ones named
  tools/lyrics.py --dry-run ...       say what would be fetched, ask nothing
  tools/lyrics.py --retry ...         ask again for the misses too
  tools/lyrics.py --limit N ...       stop after N songs asked about (for a test)
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import radiod  # noqa: E402  the library's index and where it lives

API = "https://lrclib.net/api"
AGENT = "signal-radio/1"  # what LRCLIB asks for: the app, nothing about the person
MISSES = radiod.LIBRARY / ".signal-lyrics.json"
MISS_DAYS = 60
SLACK = 3.0  # seconds a match's length may be off by
PAUSE = 0.4  # between requests: one at a time, gently
INSTRUMENTAL = "[00:00.00]♪ instrumental ♪\n"
# what a title often carries that LRCLIB's doesn't: "(feat. X)", "[Remastered 2011]", "- 2011 Remaster", "(Live)"...
NOISE = re.compile(r"\s*([(\[][^)\]]*(feat|ft\.|remaster|version|edit|mix|live|mono|stereo|bonus|explicit|deluxe)[^)\]]*[)\]]"
                   r"|\s-\s.*(remaster|version|edit|mix|live|mono|stereo).*$)", re.I)


def tags(path):
    """(title, artist, album, seconds, the lyrics in its tags or "") from ffprobe."""
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration:format_tags", "-of", "json", str(path)],
                         capture_output=True, text=True).stdout
    fmt = json.loads(out or "{}").get("format", {})
    t = {k.lower(): v for k, v in (fmt.get("tags") or {}).items()}
    has = next((v.strip() for k, v in t.items() if k.startswith(("lyrics", "unsyncedlyrics", "syncedlyrics", "uslt")) and v.strip()), "")
    try:
        dur = float(fmt.get("duration"))
    except (TypeError, ValueError):
        dur = None
    return t.get("title", ""), t.get("artist", "") or t.get("album_artist", ""), t.get("album", ""), dur, has


def credit(rel, title, artist):
    """Title and artist as the radio shows them: the tags, else an "Artist - Title" filename."""
    if title and artist:
        return title, artist
    stem = radiod.TRACK_NO.sub("", Path(rel).stem)
    if " - " in stem:
        a, t = stem.split(" - ", 1)
        return title or t.strip(), artist or a.strip()
    return title or stem, artist


def ask(endpoint, **q):
    url = f"{API}/{endpoint}?" + urllib.parse.urlencode({k: v for k, v in q.items() if v not in (None, "")})
    req = urllib.request.Request(url, headers={"User-Agent": AGENT})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.loads(r.read().decode())
        except urllib.error.HTTPError as e:
            if e.code in (400, 404):
                return None
            if e.code == 429 or e.code >= 500:
                time.sleep(5 * (attempt + 1))
                continue
            raise
        except (urllib.error.URLError, TimeoutError):
            time.sleep(5 * (attempt + 1))
    raise RuntimeError("LRCLIB isn't answering")


def best(found, dur):
    """The closest in length of what's usable, timed lyrics first."""
    ok = [f for f in found or [] if f.get("syncedLyrics") or f.get("plainLyrics") or f.get("instrumental")]
    if dur:
        ok = [f for f in ok if f.get("duration") is None or abs(f["duration"] - dur) <= SLACK]
    if not ok:
        return None
    return min(ok, key=lambda f: (not f.get("syncedLyrics"), abs((f.get("duration") or dur or 0) - (dur or 0))))


def lookup(title, artist, album, dur):
    if artist and album and dur:
        hit = ask("get", track_name=title, artist_name=artist, album_name=album, duration=round(dur))
        if hit and (hit.get("syncedLyrics") or hit.get("plainLyrics") or hit.get("instrumental")):
            return hit
        time.sleep(PAUSE)
    hit = best(ask("search", track_name=title, artist_name=artist), dur)
    bare = NOISE.sub("", title).strip()
    if not hit and bare and bare != title:
        time.sleep(PAUSE)
        hit = best(ask("search", track_name=bare, artist_name=artist), dur)
    return hit


def text(hit):
    if hit.get("syncedLyrics"):
        return hit["syncedLyrics"].strip() + "\n"
    if hit.get("plainLyrics"):
        return hit["plainLyrics"].strip() + "\n"
    return INSTRUMENTAL


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("stations", nargs="*")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--retry", action="store_true")
    ap.add_argument("--limit", type=int, default=0)
    a = ap.parse_args()

    index = radiod.Library().index
    stations = a.stations or sorted(index)
    try:
        misses = json.loads(MISSES.read_text())
    except (OSError, ValueError):
        misses = {}
    now = time.time()
    asked = got = synced = copied = 0

    def save():
        if not a.dry_run:
            tmp = MISSES.with_suffix(".tmp")
            tmp.write_text(json.dumps(misses, indent=0, sort_keys=True))
            os.replace(tmp, MISSES)

    try:
        for sid in stations:
            for rel in sorted(index.get(sid, {})):
                path = Path(os.path.normpath(radiod.LIBRARY / sid / rel))
                lrc = path.with_suffix(".lrc")
                key = f"{sid}/{rel}"
                if lrc.exists() or not path.exists():
                    continue
                title, artist, album, dur, has = tags(path)
                if has:
                    # already in its tags: out to an .lrc, no one asked
                    if a.dry_run:
                        print(f"  would copy from the tags: {rel}")
                    else:
                        lrc.write_text(has + "\n", encoding="utf-8")
                        misses.pop(key, None)
                        copied += 1
                    continue
                if not a.retry and now - misses.get(key, 0) < MISS_DAYS * 86400:
                    continue
                title, artist = credit(rel, title, artist)
                if a.limit and asked >= a.limit:
                    raise StopIteration
                asked += 1
                if a.dry_run:
                    print(f"  would ask: {artist} - {title}  [{album}]  {dur and round(dur)}s")
                    continue
                hit = lookup(title, artist, album, dur)
                time.sleep(PAUSE)
                if not hit:
                    misses[key] = int(now)
                    print(f"  --    {sid}: {artist} - {title}")
                    continue
                misses.pop(key, None)
                body = text(hit)
                lrc.write_text(body, encoding="utf-8")
                got += 1
                kind = "timed" if hit.get("syncedLyrics") else "plain" if hit.get("plainLyrics") else "instr"
                synced += kind == "timed"
                print(f"  {kind:5} {sid}: {artist} - {title}")
                if asked % 25 == 0:
                    save()
    except (StopIteration, KeyboardInterrupt):
        pass
    finally:
        save()
    print(f"copied {copied} from tags; asked about {asked}, found {got} ({synced} timed)")


if __name__ == "__main__":
    main()
