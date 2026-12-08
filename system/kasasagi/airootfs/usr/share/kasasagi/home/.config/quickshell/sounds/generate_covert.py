#!/usr/bin/env python3
"""Synthesizes covert mode's sounds (covert-*.wav) into this directory. No samples are used.

Few, soft, glassy sounds (Deus Ex AR menus) for events only: panels, switches, confirm, message, refusal, alarm,
cloak in / out. Sound.qml plays them quieter, and nothing where covert has no sound.
Run: python3 generate_covert.py
"""
import math
import os
import random
import struct
import wave

RATE = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
random.seed(11)


def n_of(dur):
    return int(RATE * dur)


def env(t, attack, dur):
    """A soft envelope: a short rise, then an exponential fall to silence at dur."""
    if t < attack:
        return t / attack
    return math.exp(-5.0 * (t - attack) / max(1e-6, dur - attack))


def tone(freq, dur, amp, attack=0.004, glide=None):
    """A sine (optionally gliding to `glide` Hz), with a quiet octave above for a glassy edge."""
    out, ph = [], 0.0
    for i in range(n_of(dur)):
        t = i / RATE
        f = freq if glide is None else freq * (glide / freq) ** (t / dur)
        ph += f / RATE
        v = math.sin(2 * math.pi * ph) + 0.18 * math.sin(4 * math.pi * ph)
        out.append(v * amp * env(t, attack, dur))
    return out


def breath(dur, f0, f1, amp, rise):
    """Air: noise through a lowpass whose cutoff glides f0 -> f1, swelling in over `rise` and fading out."""
    out, y = [], 0.0
    for i in range(n_of(dur)):
        t = i / RATE
        f = f0 * (f1 / f0) ** (t / dur)
        a = 1 - math.exp(-2 * math.pi * f / RATE)
        y += a * ((random.random() * 2 - 1) - y)
        g = (t / rise) if t < rise else (1 - (t - rise) / max(1e-6, dur - rise)) ** 2
        out.append(y * amp * g)
    return out


def over(*parts):
    """Layer clips, each given as (offset_seconds, samples)."""
    total = max(n_of(o) + len(p) for o, p in parts)
    out = [0.0] * total
    for o, p in parts:
        k = n_of(o)
        for i, v in enumerate(p):
            out[k + i] += v
    return out


def echo(samples, delay, feedback, mix, tail=0.5):
    """A short glassy room: one feedback delay, mixed under the dry sound."""
    d = n_of(delay)
    out = samples + [0.0] * n_of(tail)
    wet = [0.0] * len(out)
    for i in range(len(out)):
        wet[i] = (out[i] if i < len(samples) else 0.0) + (wet[i - d] * feedback if i >= d else 0.0)
    return [out[i] + wet[i] * mix for i in range(len(out))]


def fade_edges(samples, ms=4):
    n = min(len(samples) // 2, n_of(ms / 1000))
    for i in range(n):
        k = i / n
        samples[i] *= k
        samples[-1 - i] *= k
    return samples


def save(name, samples, level=0.5):
    samples = fade_edges(list(samples))
    peak = max(abs(s) for s in samples) or 1.0
    k = level / peak
    path = os.path.join(HERE, "covert-" + name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * k)) * 32767)) for s in samples))
    print(path)


# a panel projecting in: a breath of air opening up, a faint glass ping as it settles
air_in = breath(0.16, 900, 3200, 0.5, 0.05)
save("open", echo(over((0, air_in), (0.045, tone(2637, 0.22, 0.12)), (0.05, tone(3951, 0.16, 0.05))), 0.045, 0.3, 0.25, 0.2), 0.42)
# and out: the breath turned round and shorter, a lower ping
air_out = list(reversed(breath(0.11, 900, 2600, 0.5, 0.03)))
save("close", over((0, air_out), (0.0, tone(1976, 0.12, 0.08))), 0.34)

# a switch: two soft notes, rising for on, falling for off
save("on", over((0, tone(880, 0.07, 0.3)), (0.06, tone(1319, 0.11, 0.3))), 0.4)
save("off", over((0, tone(1319, 0.07, 0.3)), (0.06, tone(880, 0.11, 0.3))), 0.36)

# confirm: one low, clean blip
save("confirm", tone(659, 0.09, 0.35, 0.003), 0.36)

# a message arriving: the Infolink's quick double chirp, a touch of air under it
chirp = lambda: tone(1400, 0.05, 0.25, 0.003, glide=2600)
save("chirp", echo(over((0, chirp()), (0.075, chirp()), (0, breath(0.09, 2000, 4000, 0.06, 0.01))), 0.05, 0.25, 0.2, 0.15), 0.4)

# refused (a wrong password, a failed action): two soft low thumps
thump = lambda: over((0, tone(120, 0.11, 0.6, 0.002, glide=70)), (0, breath(0.03, 400, 300, 0.25, 0.002)))
save("deny", over((0, thump()), (0.13, thump())), 0.5)

# an alarm: sharper than the rest, still restrained: three bright, short tones, a little room
beep = lambda: tone(1568, 0.12, 0.4, 0.002)
save("alarm", echo(over((0, beep()), (0.17, beep()), (0.34, tone(1568, 0.2, 0.4, 0.002))), 0.06, 0.3, 0.3, 0.3), 0.55)

# the mode itself: a low cloak swoosh as covert engages (air opening up over a soft sub swell), reversed as it drops
swoosh = over((0, breath(0.75, 250, 2800, 0.6, 0.45)), (0, tone(55, 0.75, 0.35, 0.4, glide=110)), (0.42, tone(1760, 0.3, 0.05)))
save("cloak-in", swoosh, 0.5)
save("cloak-out", list(reversed(over((0, breath(0.6, 250, 2400, 0.6, 0.36)), (0, tone(55, 0.6, 0.35, 0.3, glide=100))))), 0.45)
