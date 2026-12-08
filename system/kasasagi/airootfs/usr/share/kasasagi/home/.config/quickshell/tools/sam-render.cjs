// Renders text with S.A.M. (sam-js) to an 8-bit 22050 Hz mono wav.
//   node render.cjs <dir holding node_modules/sam-js> <out.wav> <speed> <pitch> <throat> <mouth> <text...>
// S.A.M.'s own defaults are speed 72, pitch 64, throat 128, mouth 128 (higher pitch number = lower voice).
const [pkg, out, speed, pitch, throat, mouth, ...words] = process.argv.slice(2);
const SamJs = require(pkg + "/node_modules/sam-js/dist/samjs.common.js");
const sam = new SamJs({ speed: +speed, pitch: +pitch, throat: +throat, mouth: +mouth });
const pcm = sam.buf8(words.join(" "));
if (!pcm) {
  console.error("render failed");
  process.exit(1);
}
const h = Buffer.alloc(44);
h.write("RIFF", 0); h.writeUInt32LE(36 + pcm.length, 4); h.write("WAVEfmt ", 8); h.writeUInt32LE(16, 16);
h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22); h.writeUInt32LE(22050, 24); h.writeUInt32LE(22050, 28);
h.writeUInt16LE(1, 32); h.writeUInt16LE(8, 34); h.write("data", 36); h.writeUInt32LE(pcm.length, 40);
require("fs").writeFileSync(out, Buffer.concat([h, Buffer.from(pcm)]));
console.log(out);
