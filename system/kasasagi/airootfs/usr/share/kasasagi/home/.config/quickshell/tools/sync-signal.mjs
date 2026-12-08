#!/usr/bin/env node
// Syncs the radio's stations and announcer clips from a SIGNAL checkout (default ~/dev/signal):
//   node tools/sync-signal.mjs [path/to/signal] [id,id,...]
// Merges into ../signal-stations.json (stations not listed are left alone), copies the spoken IDs and liners into ../sounds/radio, and synthesizes
// each station's tuning sound there (tune-<id>.wav).
import { copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { tuneSound } from "./tune-sound.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(process.argv[2] ?? join(homedir(), "dev/signal"));
const wanted = (process.argv[3] ?? "cipher,cold-wave,nin,atomic,hackback,after-hours,tradewinds,neoperreo,y2k,anomaly,eyeliner").split(",");
// stations of the fork this radio doesn't carry, and ones it took over and changed (THE CRYPT's found tapes,
// DISTORTION FIELD's nu metal; NEOPERREO's, Y2K's and ANOMALY's hosts, whose lines live in announcers.json):
// never synced from the fork again, even when named
const DROPPED = new Set(["neon-stasis", "green-room", "slow-orbit", "midnight-neon", "mirrorball", "circuit-crush", "nin", "rise-up", "the-crypt", "distortion-field", "neoperreo", "y2k", "anomaly"]);
const clips = join(here, "../sounds/radio");
mkdirSync(clips, { recursive: true });

const { STATIONS, SECRET_STATIONS } = await import(pathToFileURL(join(root, "stations.js")).href);
// voice.js can't load in node (it needs an AudioContext), so read the liner counts out of its source
const voice = readFileSync(join(root, "audio/voice.js"), "utf8");
const counts = {};
for (const m of voice.slice(voice.indexOf("STATION_LINER_COUNTS")).split("}")[0].matchAll(/^\s*'?([\w-]+)'?:\s*(\d+)/gm)) counts[m[1]] = +m[2];


const all = [...STATIONS, ...SECRET_STATIONS];
const out = [];
for (const id of wanted) {
  if (DROPPED.has(id)) { console.warn("dropped or taken over by this radio, skipped:", id); continue; }
  const s = all.find(x => x.id === id);
  if (!s) { console.warn("no such station:", id); continue; }
  const idClip = `station-id-${id}.mp3`;
  const voiced = existsSync(join(root, "audio", idClip));
  // some stations' liners were rendered under an older name (MIDNIGHT NEON was SYNAPSE)
  const src = { "midnight-neon": "synapse" }[id] ?? id;
  const liners = voiced ? counts[src] ?? counts[id] ?? 0 : 0;
  if (voiced) copyFileSync(join(root, "audio", idClip), join(clips, idClip));
  for (let n = 1; n <= liners; n++) {
    const nn = String(n).padStart(2, "0");
    copyFileSync(join(root, "audio", `liner-${src}-${nn}.mp3`), join(clips, `liner-${id}-${nn}.mp3`));
  }
  writeFileSync(join(clips, `tune-${id}.wav`), tuneSound(s));
  if (id === "y2k") copyFileSync(join(root, "audio", "liner-y2k-sun.mp3"), join(clips, "liner-y2k-sun.mp3"));
  // the station only: its music is the local library, <music folder>/signal/<id>/ (radiod.py), not the fork's YouTube list
  out.push({ id, name: s.callsign, band: s.band ?? "ym", freq: s.freq, sub: String(s.freq), glyph: s.glyph, tagline: s.tagline, voiced, liners });
  console.log(id.padEnd(14), voiced ? `voiced, ${liners} liners` : "no voice");
}
// one field per line, so the file is easy to edit by hand (a stale "tracks" list is dropped)
const fmt = s => {
  const { tracks, ...head } = s;
  const fields = Object.entries(head).filter(([, v]) => v !== undefined).map(([k, v]) => `    ${JSON.stringify(k)}: ${JSON.stringify(v)}`);
  return `  {\n${fields.join(",\n")}\n  }`;
};
// merge into the existing file: stations already there keep their place, ones synced again are replaced, new ones are appended
const file = join(here, "../signal-stations.json");
const old = existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : [];
const fresh = new Map(out.map(s => [s.id, s]));
const merged = [...old.map(s => fresh.get(s.id) ?? s), ...out.filter(s => !old.some(o => o.id === s.id))];
writeFileSync(file, "[\n" + merged.map(fmt).join(",\n") + "\n]\n");
