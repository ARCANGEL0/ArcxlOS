#!/usr/bin/env node
// Writes the tuning sound (../sounds/radio/tune-<id>.wav) for every station in ../signal-stations.json that defines
// its own motif ("static", "ident", "identTempo"): the stations made for this radio rather than synced from the fork.
// Only missing ones are written (the static is random, so a rewrite changes the file); --all rewrites every one.
//   node tools/tune-motifs.mjs [--all]
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { tuneSound } from "./tune-sound.mjs";

const here = dirname(fileURLToPath(import.meta.url));
for (const s of JSON.parse(readFileSync(join(here, "../signal-stations.json"), "utf8"))) {
  const out = join(here, "../sounds/radio", `tune-${s.id}.wav`);
  if (!s.ident || (existsSync(out) && !process.argv.includes("--all"))) continue;
  writeFileSync(out, tuneSound(s));
  console.log("tune-" + s.id + ".wav");
}
