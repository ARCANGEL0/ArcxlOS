#!/usr/bin/env python3
"""Synthesizes the shell's sound effects into this directory. No samples are used.

The recipes are ported from the Web Audio code in audio/sfx.js of hyphen8d/signal
(https://github.com/hyphen8d/signal, MIT, Copyright (c) 2026 Matthew Arevalo), whose degauss
is in turn adapted from Cyberspace TERMINAL (Unremarkable Garden, MIT).
Run: python3 generate.py
"""
import math
import os
import random
import struct
import wave

RATE = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
random.seed(7)


def n_of(dur):
    return int(RATE * dur)


def exp_ramp(v0, v1, t, dur):
    """Web Audio's exponentialRampToValueAtTime between two levels."""
    return v0 * (v1 / v0) ** min(1.0, max(0.0, t / dur))


def noise_burst(dur):
    """White noise with a linear fade-out."""
    n = n_of(dur)
    return [(random.random() * 2 - 1) * (1 - i / n) for i in range(n)]


def biquad(samples, kind, freq, q=0.707):
    w = 2 * math.pi * freq / RATE
    alpha = math.sin(w) / (2 * q)
    c = math.cos(w)
    if kind == "lowpass":
        b0, b1, b2 = (1 - c) / 2, 1 - c, (1 - c) / 2
    elif kind == "highpass":
        b0, b1, b2 = (1 + c) / 2, -(1 + c), (1 + c) / 2
    else:  # bandpass
        b0, b1, b2 = alpha, 0.0, -alpha
    a0, a1, a2 = 1 + alpha, -2 * c, 1 - alpha
    x1 = x2 = y1 = y2 = 0.0
    out = []
    for x in samples:
        y = (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1, y2, y1 = x1, x, y1, y
        out.append(y)
    return out


def sweep(f0, f1, dur, gain_fn, kind="sine"):
    """An oscillator gliding exponentially from f0 to f1 Hz, scaled by gain_fn(t)."""
    out = []
    ph = 0.0
    for i in range(n_of(dur)):
        t = i / RATE
        ph += (f0 * (f1 / f0) ** (t / dur)) / RATE
        if kind == "sine":
            v = math.sin(2 * math.pi * ph)
        elif kind == "square":
            v = 1.0 if ph % 1.0 < 0.5 else -1.0
        elif kind == "saw":
            v = 2 * (ph % 1.0) - 1
        else:  # triangle
            v = 4 * abs(ph % 1.0 - 0.5) - 1
        out.append(v * gain_fn(t))
    return out


def scale(samples, k):
    return [s * k for s in samples]


def over(*parts):
    """Layer clips, each given as (offset_seconds, samples)."""
    total = max(n_of(o) + len(p) for o, p in parts)
    out = [0.0] * total
    for o, p in parts:
        k = n_of(o)
        for i, v in enumerate(p):
            out[k + i] += v
    return out


def key_click(amp=0.4):
    # the key under the finger: 6ms of high-passed noise
    return scale(biquad(noise_burst(0.006), "highpass", 2500), amp)


def detent(amp=0.5):
    # a stepped pot's notch: duller and lower than the key click
    n = noise_burst(0.01) + [0.0] * n_of(0.02)
    env = [exp_ramp(1.0, 0.006, i / RATE, 0.03) for i in range(len(n))]
    return scale([a * b for a, b in zip(biquad(n, "bandpass", 900, 1.2), env)], amp * 2)


def relay_thunk(engaged=True, amp=1.0):
    # relay armature landing (low sine thud) plus a lowpassed contact snap
    f0, f1 = (132, 72) if engaged else (104, 58)
    thud = sweep(f0, f1, 0.1, lambda t: exp_ramp(0.0001, 0.2, t, 0.005) if t < 0.005 else exp_ramp(0.2, 0.0001, t - 0.005, 0.085))
    snap = biquad(noise_burst(0.02) + [0.0] * n_of(0.01), "lowpass", 1600)
    snap = [s * exp_ramp(0.13, 0.001, i / RATE, 0.03) for i, s in enumerate(snap)]
    return scale(over((0, thud), (0, snap)), 2.2 * amp)


def relay_click(amp=0.5):
    return scale(noise_burst(0.012), amp)


def boot_tick(ok, progress):
    base = 760 if ok else 380
    rise = 180 if ok else 90
    f = base + rise * progress + random.uniform(-7, 7)
    peak = 0.07 if ok else 0.045
    ln = 0.05 if ok else 0.03
    return sweep(f, f, ln + 0.01, lambda t: (exp_ramp(0.0001, peak, t, 0.004) if t < 0.004 else exp_ramp(peak, 0.0001, t - 0.004, ln - 0.004)) * 3.5,
                 "triangle" if ok else "square")


def degauss(dur=1.0, amp=1.0):
    """The coil's warbling thunk: a 78->50Hz sine with a 38->19Hz tremolo."""
    beat = sweep(38, 19, dur + 0.15, lambda t: 0.7)
    body = sweep(78, 50, dur + 0.15, lambda t: 1.0)
    out = []
    for i, (b, o) in enumerate(zip(beat, body)):
        t = i / RATE
        env = exp_ramp(0.0001, 0.2, t, 0.03) if t < 0.03 else exp_ramp(0.2, 0.0001, t - 0.03, dur + 0.07)
        out.append(o * (1 + b) * env * 2.5 * amp)
    return out


def power_on():
    # relay click, a slow rising warm-up sweep, and the degauss thunk
    warm = sweep(90, 720, 0.44, lambda t: (exp_ramp(0.001, 0.2, t, 0.09) if t < 0.09 else exp_ramp(0.2, 0.001, t - 0.09, 0.35)))
    return over((0, relay_click(0.6)), (0.03, scale(warm, 1.2)), (0.05, degauss(0.9, 0.9)))


def power_off():
    # a faster collapse than the warm-up (voltage drops faster than it rises), bookended by a relay click
    fall = sweep(720, 60, 0.2, lambda t: exp_ramp(0.2, 0.001, t, 0.2))
    return over((0, scale(fall, 1.2)), (0.02, relay_thunk(False, 0.8)), (0.2, relay_click(0.6)))


def save(name, samples, level=0.9):
    peak = max(abs(s) for s in samples) or 1.0
    k = min(1.0, level / peak)
    path = os.path.join(HERE, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * k)) * 32767)) for s in samples))
    print(path)


# workspace switch: tick-1..10.wav are keyboard samples (Digit1 plus nine random letter/digit keys), not generated; Sound.qml picks one at random

# volume / brightness: one detent of a stepped pot
save("click", detent())

# lock: the set powers down
save("lock", power_off())

# unlock: the set powers up, degauss thunk and all
save("unlock", power_on())

# wrong password: two relay thunks (released, then engaged) with a hiss of static
hiss = [s * exp_ramp(1.0, 0.01, i / RATE, 0.2) * 0.25 for i, s in enumerate(biquad(noise_burst(0.2), "bandpass", 1400, 0.8))]
save("error", over((0, relay_thunk(False)), (0.11, relay_thunk(True)), (0.0, hiss)))

# boot: POST lines (dull probe ticks, brighter OK blips) climbing in pitch, then power on
ticks = []
for k in range(10):
    ok = k % 3 == 2
    ticks.append((0.08 * k, boot_tick(ok, k / 9)))
save("boot", over(*ticks, (0.95, power_on())))

# incoming ssh: three hard square-wave alert beeps over a relay thunk
beep = sweep(660, 660, 0.14, lambda t: (exp_ramp(0.0001, 0.09, t, 0.005) if t < 0.005 else exp_ramp(0.09, 0.0001, t - 0.005, 0.135)) * 3.5, "square")
save("alert", over((0, relay_thunk(True, 0.9)), (0.12, beep), (0.34, beep), (0.56, beep)))

# vpn up: an engine turning over. A stuttering starter crank, the motor catching, then a shaky idle with
# cylinder-firing vibration (irregular amplitude jitter) that settles
def drive(x, k=2.5):
    """Soft-clips for grit."""
    return [math.tanh(k * v) / math.tanh(k) for v in x]


def crank(dur):
    out = sweep(60, 95, dur, lambda t: 1.0, "square")
    return [o * (0.2 + 0.8 * max(0.0, math.sin(2 * math.pi * 9 * i / RATE))) * exp_ramp(0.0001, 0.3, i / RATE, 0.04) for i, o in enumerate(out)]


def idle(dur):
    body = sweep(62, 46, dur, lambda t: 1.0, "square")
    grit = biquad(noise_burst(dur), "lowpass", 300, 0.9)
    out = []
    for i, (b, g) in enumerate(zip(body, grit)):
        t = i / RATE
        shake = 0.5 + 0.3 * math.sin(2 * math.pi * 21 * t) + 0.2 * math.sin(2 * math.pi * 33 * t + 1.3 * math.sin(2 * math.pi * 5 * t))
        env = exp_ramp(0.0001, 0.7, t, 0.05) if t < 0.05 else exp_ramp(0.7, 0.0001, t - 0.05, dur - 0.05)
        out.append((b * 0.5 + g * 0.6) * shake * env)
    return out


save("jackin", scale(drive(over((0, crank(0.4)), (0.0, relay_thunk(True, 0.4)), (0.32, idle(0.9)))), 0.55))

# vpn down: the engine shudders and winds down
wind = sweep(70, 25, 0.45, lambda t: exp_ramp(0.4, 0.0001, t, 0.45), "square")
shudder = [w * (0.55 + 0.45 * math.sin(2 * math.pi * 19 * i / RATE)) for i, w in enumerate(wind)]
save("jackout", scale(drive(over((0, shudder), (0.0, [s * 0.35 for s in biquad(noise_burst(0.35), "lowpass", 250, 0.9)]), (0.38, relay_thunk(False, 0.5)))), 0.5))

# black ice: the HUD boots. A stuttering digital glitch (bit-gated chirps and static), a sub thump,
# then a clean rising shimmer that settles on a held fifth
def gated(samples, rate_hz, duty=0.5):
    return [s if (i / RATE * rate_hz) % 1.0 < duty else 0.0 for i, s in enumerate(samples)]


glitch = gated(sweep(900, 3200, 0.3, lambda t: 0.3 * exp_ramp(1.0, 0.1, t, 0.3), "square"), 28, 0.55)
static = [s * 0.35 * exp_ramp(1.0, 0.01, i / RATE, 0.3) for i, s in enumerate(gated(biquad(noise_burst(0.3), "highpass", 3000), 40, 0.4))]
thump = sweep(95, 38, 0.35, lambda t: 0.9 * exp_ramp(1.0, 0.0001, t, 0.35), "sine")
rise = sweep(320, 1280, 0.5, lambda t: 0.22 * (exp_ramp(0.01, 1.0, t, 0.35) if t < 0.35 else exp_ramp(1.0, 0.0001, t - 0.35, 0.15)), "triangle")
hold_a = sweep(659, 659, 0.7, lambda t: 0.16 * exp_ramp(1.0, 0.0001, t, 0.7), "sine")
hold_b = sweep(988, 988, 0.7, lambda t: 0.12 * exp_ramp(1.0, 0.0001, t, 0.7), "sine")
save("blackice", scale(over((0, glitch), (0, static), (0.28, thump), (0.34, rise), (0.7, hold_a), (0.7, hold_b)), 0.8))

# battery: charger in (relay engages, two rising blips), charger out (relay drops, two falling blips)
def blip(freq, dur=0.07, amp=0.18):
    return sweep(freq, freq, dur, lambda t: amp * (exp_ramp(0.0001, 1.0, t, 0.006) if t < 0.006 else exp_ramp(1.0, 0.0001, t - 0.006, dur - 0.006)), "triangle")


save("plug", over((0, relay_thunk(True, 0.7)), (0.07, blip(523)), (0.15, blip(784))))
save("unplug", over((0, relay_thunk(False, 0.7)), (0.07, blip(784)), (0.15, blip(392))))

# battery full: a soft two-note chime
chime_a = sweep(784, 784, 0.5, lambda t: 0.2 * exp_ramp(1.0, 0.0001, t, 0.5))
chime_b = sweep(1047, 1047, 0.7, lambda t: 0.16 * exp_ramp(1.0, 0.0001, t, 0.7))
save("full", over((0, chime_a), (0.14, chime_b)))

# battery critical: three slow low square beeps, duller than the ssh alert
low = sweep(330, 330, 0.22, lambda t: (exp_ramp(0.0001, 0.09, t, 0.008) if t < 0.008 else exp_ramp(0.09, 0.0001, t - 0.008, 0.212)) * 3.0, "square")
save("lowbat", over((0, low), (0.38, low), (0.76, low)))

# radio off: the squelch drops out. A burst of band-passed static, a falling heterodyne whine that
# collapses to nothing, then a soft relay click
def radio_off():
    hiss = [v * exp_ramp(1.0, 0.01, i / RATE, 0.16) * 0.35 for i, v in enumerate(biquad(noise_burst(0.16), "bandpass", 2200, 0.7))]
    whine = sweep(1400, 70, 0.3, lambda t: exp_ramp(0.18, 0.001, t, 0.3))
    return over((0, hiss), (0.01, whine), (0.28, relay_click(0.5)))


save("radio-off", radio_off())

# creepy cold-war alarms: a short reverberant wail (WHISTLER warnings), a slow rotary siren (incoming SSH),
# and a low drone with a numbers-station pip sequence (login)
def echo(samples, delay, feedback, mix, tail=0.9):
    d = n_of(delay)
    out = list(samples) + [0.0] * n_of(tail)
    for i in range(d, len(out)):
        out[i] += out[i - d] * feedback
    return [s * (1 - mix) + o * mix for s, o in zip(samples + [0.0] * n_of(tail), out)]


def rotor(freq_fn, dur, gain_fn, detune=1.012):
    """A rotary civil-defence siren: a buzzy harmonic stack (saw + square, plus a slightly detuned second
    voice that beats against it), a little motor rumble, and the pitch following freq_fn(t)."""
    out = []
    ph = ph2 = 0.0
    for i in range(n_of(dur)):
        t = i / RATE
        f = freq_fn(t)
        ph += f / RATE
        ph2 += f * detune / RATE
        saw = 2 * (ph % 1.0) - 1
        sq = 1.0 if ph2 % 1.0 < 0.5 else -1.0
        out.append((0.65 * saw + 0.35 * sq) * gain_fn(t))
    return out


def reverb(samples):
    """A cheap big-hall tail: a few feedback echoes at unrelated delays."""
    for delay, fb, mix in ((0.173, 0.5, 0.35), (0.311, 0.45, 0.3), (0.457, 0.4, 0.25)):
        samples = echo(samples, delay, fb, mix, 0.6)
    return samples


# klaxon (WHISTLER warnings): measured from the reference alarm: three steady near-sine beeps (468, 685, 877 Hz,
# about 0.6s each, a touch of 2nd/3rd harmonic) in a big humming room (86 Hz hum + harmonics, low rumble)
def beep3():
    parts = []
    t0 = 0.0
    for f, dur, attack in ((468, 0.61, 0.1), (685, 0.64, 0.01), (877, 0.68, 0.01)):
        env = lambda t, d=dur, a=attack: min(1.0, t / a) * min(1.0, (d - t) / 0.02)
        tone = [x * 1.0 for x in sweep(f, f, dur, env)]
        h2 = sweep(f * 2, f * 2, dur, lambda t, e=env: 0.08 * e(t))
        h3 = sweep(f * 3, f * 3, dur, lambda t, e=env: 0.09 * e(t))
        parts.append((t0, [a + b + c for a, b, c in zip(tone, h2, h3)]))
        t0 += dur
    return over(*parts)


def room(dur):
    hum = over(*[(0, sweep(f, f, dur, lambda t, g=g: g * min(1.0, t / 0.3) * min(1.0, (dur - t) / 0.6))) for f, g in ((86, 0.5), (129, 0.35), (173, 0.25))])
    rumble = [s * 0.12 for s in biquad(noise_burst(dur), "lowpass", 380, 0.8)]
    return over((0, hum), (0, rumble))


def alarm_round():
    motif = beep3()
    return over((0, scale(motif, 0.55)), (0, scale(room(len(motif) / RATE + 0.3), 0.12)))


def hall(samples):
    return echo(samples, 0.29, 0.45, 0.3, 0.9)


save("klaxon", hall(alarm_round()), 0.6)

# siren (incoming SSH): the same alarm looping three rounds, a second of silence between them
round_ = alarm_round()
save("siren", hall(over(*[(k * (len(round_) / RATE + 1.0), round_) for k in range(3)])), 0.6)

drone_len = 3.0
swell = lambda t: exp_ramp(0.001, 1.0, t, 1.3) if t < 1.3 else exp_ramp(1.0, 0.001, t - 1.3, drone_len - 1.3)
sub_a = sweep(55, 55, drone_len, lambda t: 0.6 * swell(t))
sub_b = sweep(56.3, 56.3, drone_len, lambda t: 0.5 * swell(t))
grind = biquad(sweep(110, 108, drone_len, lambda t: 0.25 * swell(t), "saw"), "lowpass", 280, 0.9)
whine = [s * (0.6 + 0.4 * math.sin(2 * math.pi * 0.9 * i / RATE)) for i, s in enumerate(sweep(2900, 3250, drone_len, lambda t: 0.035 * swell(t)))]
pip = lambda: sweep(1000, 1000, 0.09, lambda t: 0.2 * min(1.0, t / 0.004) * min(1.0, (0.09 - t) / 0.01))
bed = [s * 0.08 * swell(i / RATE) for i, s in enumerate(biquad(noise_burst(drone_len), "lowpass", 900, 0.7))]
save("drone", over((0, sub_a), (0, sub_b), (0, grind), (0, whine), (0, bed), (1.9, pip()), (2.15, pip()), (2.4, pip()), (0.0, relay_thunk(True, 0.5))))

# radio: retuning between stations. Hissing static in random-length chunks, a heterodyne whistle sweeping across the dial, and a fade-out
def tune_static(dur=1.1):
    out = []
    while len(out) < n_of(dur):
        chunk = random.uniform(0.02, 0.09)
        band = biquad(noise_burst(chunk), "bandpass", random.uniform(800, 5000), random.uniform(0.6, 2.5))
        amp = random.uniform(0.3, 1.0)
        out += [s * amp * 3 for s in band]
    return out[:n_of(dur)]


tune_hiss = tune_static()
tune_fade = [s * min(1.0, (1 - i / len(tune_hiss)) * 2.5) for i, s in enumerate(tune_hiss)]
tune_whistle = sweep(350, 2600, 0.7, lambda t: 0.16 * math.sin(math.pi * t / 0.7))
tune_back = sweep(2200, 700, 0.4, lambda t: 0.1 * math.sin(math.pi * t / 0.4))
save("tune", over((0, tune_fade), (0.0, tune_whistle), (0.55, tune_back)), 0.8)
