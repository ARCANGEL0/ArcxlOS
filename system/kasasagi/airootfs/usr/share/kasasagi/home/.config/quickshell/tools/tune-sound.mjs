// The tuning sound every station plays when it's tuned in: SIGNAL's seek static and the station's ident motif
// (audio/sfx.js playSeekStatic, playStaticBurst, playIdent), as a wav. A station is { static, ident, identTempo }:
// the static's centre frequency (Hz), the motif's notes (Hz, triangle wave) and its tempo (1 = SIGNAL's pace).
// Used by sync-signal.mjs (stations from the fork) and tune-motifs.mjs (stations defined here).
const RATE = 44100;
function bandpass(x, freq, q) {
  const w = (2 * Math.PI * freq) / RATE, alpha = Math.sin(w) / (2 * q), a0 = 1 + alpha;
  const a1 = (-2 * Math.cos(w)) / a0, a2 = (1 - alpha) / a0, b0 = alpha / a0, b2 = -alpha / a0;
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  return x.map(v => {
    const y = b0 * v + b2 * x2 - a1 * y1 - a2 * y2;
    x2 = x1; x1 = v; y2 = y1; y1 = y;
    return y;
  });
}
const noise = n => Array.from({ length: n }, () => Math.random() * 2 - 1);
export function tuneSound(st) {
  const out = new Float32Array(Math.ceil(RATE * 4));
  const add = (t0, samples) => samples.forEach((v, i) => { if (t0 + i < out.length) out[t0 + i] += v; });
  const centre = st.static ?? 1200;
  // the static the dial sweeps through, then three seek hits
  const burstN = Math.floor(RATE * 0.35);
  add(0, bandpass(noise(burstN), centre, 0.7).map((v, i) => v * 0.14 * Math.min(i / (burstN * 0.3), (burstN - i) / (burstN * 0.7))));
  for (let k = 0; k < 3; k++) {
    const n = Math.floor(RATE * 0.09);
    add(Math.floor(RATE * (0.05 + k * 0.11)), bandpass(noise(n), centre + 200, 0.5).map((v, i) => v * 0.22 * Math.pow(0.001 / 0.22, i / n)));
  }
  // the ident motif: triangle notes at the station's tempo, or a plain 880Hz lock tone
  const tempo = st.identTempo || 1;
  const notes = st.ident?.length ? st.ident : [880];
  let t = 0.4, end = 0;
  for (const f of notes) {
    const dur = st.ident?.length ? 0.18 * tempo : 0.26;
    const n = Math.floor(RATE * dur), a = 0.02 * tempo, d = st.ident?.length ? 0.16 * tempo : 0.25;
    const note = Array.from({ length: n }, (_, i) => {
      const s = i / RATE, ph = (s * f) % 1;
      const env = s < a ? 0.001 * Math.pow(0.22 / 0.001, s / a) : 0.22 * Math.pow(0.001 / 0.22, Math.min(1, (s - a) / (d - a)));
      return (4 * Math.abs(ph - 0.5) - 1) * env;
    });
    add(Math.floor(RATE * t), note);
    end = Math.max(end, t + dur);
    t += 0.11 * tempo;
  }
  const samples = out.subarray(0, Math.ceil(RATE * (end + 0.1)));
  const peak = samples.reduce((m, v) => Math.max(m, Math.abs(v)), 0.001);
  const pcm = Buffer.alloc(44 + samples.length * 2);
  pcm.write("RIFF", 0); pcm.writeUInt32LE(36 + samples.length * 2, 4); pcm.write("WAVEfmt ", 8);
  pcm.writeUInt32LE(16, 16); pcm.writeUInt16LE(1, 20); pcm.writeUInt16LE(1, 22); pcm.writeUInt32LE(RATE, 24);
  pcm.writeUInt32LE(RATE * 2, 28); pcm.writeUInt16LE(2, 32); pcm.writeUInt16LE(16, 34); pcm.write("data", 36);
  pcm.writeUInt32LE(samples.length * 2, 40);
  samples.forEach((v, i) => pcm.writeInt16LE(Math.round(Math.max(-1, Math.min(1, (v / peak) * 0.8)) * 32767), 44 + i * 2));
  return pcm;
}

