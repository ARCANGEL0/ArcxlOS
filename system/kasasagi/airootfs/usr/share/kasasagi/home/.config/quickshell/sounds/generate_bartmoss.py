#!/usr/bin/env python3
"""Synthesizes bartmoss's sounds (bartmoss-*.wav) into this directory. No samples are used.

Short bit-crushed digital chirps: up-sweeps for connecting / opening, down for dropping, a two-tone sting for alarms.
Sound.qml uses one wherever bartmoss has its own (`bartmossSounds`).
Run: python3 generate_bartmoss.py
"""
import math
import os
import struct
import wave

RATE = 44100
HERE = os.path.dirname(os.path.abspath(__file__))


def chirp(f0, f1, dur, amp=0.5, attack=0.001, decay=8.0, harmonics=(1, 3, 5)):
    """A square-ish tone (a few odd harmonics) sweeping f0 -> f1, a hard attack and a quick fall."""
    out, ph = [], 0.0
    for i in range(int(RATE * dur)):
        t = i / RATE
        f = f0 + (f1 - f0) * t / dur
        ph += f / RATE
        v = sum(math.sin(2 * math.pi * ph * h) / h for h in harmonics)
        e = t / attack if t < attack else math.exp(-decay * (t - attack) / dur)
        out.append(v * amp * e * 0.6)
    return out


def gap(dur):
    return [0.0] * int(RATE * dur)


def crush(s, bits=6):
    """Quantize to a few bits: the digital grit."""
    q = 2 ** (bits - 1)
    return [round(v * q) / q for v in s]


def write(name, s, bits=6):
    s = crush(s, bits)
    peak = max(1e-6, max(abs(v) for v in s))
    s = [v / peak * 0.8 for v in s]
    with wave.open(os.path.join(HERE, "bartmoss-" + name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v)) * 32767)) for v in s))


# (moving around and pressing keep the keyboard samples: no tick, click or knob here)
# switching on / off, a tape going in / out, a cable in / out
write("tape-on", chirp(900, 2400, 0.06) + gap(0.01) + chirp(2400, 2600, 0.02))
write("tape-off", chirp(2400, 800, 0.07))
write("plug", chirp(700, 1900, 0.05) + gap(0.008) + chirp(1900, 2000, 0.015))
write("unplug", chirp(1900, 600, 0.06))
write("full", chirp(1600, 1600, 0.03) + gap(0.03) + chirp(2400, 2400, 0.04))
# arming the power dial
write("latch", chirp(1200, 1250, 0.02) + gap(0.015) + chirp(1800, 1850, 0.02))
# locking (down), unlocking (up): three-note digital runs
write("lock", chirp(2400, 2400, 0.03) + gap(0.01) + chirp(1800, 1800, 0.03) + gap(0.01) + chirp(1200, 1100, 0.05))
write("unlock", chirp(1200, 1200, 0.03) + gap(0.01) + chirp(1800, 1800, 0.03) + gap(0.01) + chirp(2400, 2600, 0.05))
# refused: a low double buzz
write("error", chirp(300, 280, 0.06, harmonics=(1, 3, 5, 7, 9)) + gap(0.03) + chirp(300, 260, 0.08, harmonics=(1, 3, 5, 7, 9)))
# something wants attention: a hard two-tone sting, repeated
sting = chirp(2900, 2900, 0.05, decay=3) + chirp(2200, 2200, 0.05, decay=3)
write("alert", sting + gap(0.04) + sting)
write("lowbat", chirp(1400, 900, 0.12, decay=4) + gap(0.06) + chirp(1400, 900, 0.12, decay=4))
print("ok")
