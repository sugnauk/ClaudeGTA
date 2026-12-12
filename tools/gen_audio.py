#!/usr/bin/env python3
"""Generates every sound in the game procedurally (original material, no samples).
Writes OGG Vorbis files to res://audio/. Run: python3 tools/gen_audio.py
Requires numpy and ffmpeg."""
import numpy as np, subprocess, os, wave, tempfile

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

def t_(d): return np.arange(int(SR * d)) / SR
def env(n, a=0.005, r=0.1, sustain=True):
    e = np.ones(n)
    na, nr = max(1, int(a * SR)), max(1, int(r * SR))
    e[:na] = np.linspace(0, 1, na)
    if nr < n: e[-nr:] *= np.linspace(1, 0, nr)
    return e
def expdec(n, k): return np.exp(-np.arange(n) / SR * k)
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def lp(x, a):  # one-pole low-pass, a in 0..1 (smaller = darker)
    y = np.zeros_like(x); acc = 0.0
    for i in range(len(x)):
        acc += a * (x[i] - acc); y[i] = acc
    return y
def lp_fast(x, cutoff):
    # FFT brickwall-ish low pass (fast)
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / (1 + (f / cutoff) ** 4)
    return np.fft.irfft(X, len(x))
def hp_fast(x, cutoff):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 - 1 / (1 + (f / max(cutoff, 1)) ** 4)
    return np.fft.irfft(X, len(x))
def saw(f, t): return 2 * ((f * t) % 1.0) - 1
def sq(f, t, pw=0.5): return np.where((f * t) % 1.0 < pw, 1.0, -1.0)
def tri(f, t): return 2 * np.abs(saw(f, t)) - 1
def norm(x, peak=0.9):
    m = np.max(np.abs(x)) or 1.0
    return x / m * peak
def loopify(x, fade=0.05):
    n = int(fade * SR)
    head = x[:n].copy(); tail = x[-n:].copy()
    r = np.linspace(0, 1, n)
    x = x[:-n].copy(); x[:n] = head * r + tail * (1 - r)
    return x

def write(name, x, q=3, loop=False):
    x = np.clip(x, -1, 1)
    pcm = (x * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        path = tf.name
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
    out = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", str(q), out], check=True)
    os.unlink(path)
    print(name, os.path.getsize(out) // 1024, "KB")

# ------------------------------------------------------------------ SFX
def engine(base, harm, rough, d=2.0):
    t = t_(d)
    x = np.zeros_like(t)
    for i, a in enumerate(harm):
        x += a * np.sin(2 * np.pi * base * (i + 1) * t + rng.uniform(0, 6))
    fire = (np.sin(2 * np.pi * base * 0.5 * t) > 0.6) * 0.3
    x += fire * rough
    x += lp_fast(noise(d), 600) * rough * 0.6
    return loopify(norm(x, 0.8), 0.04)

write("engine_car", engine(55, [1, 0.6, 0.45, 0.3, 0.2, 0.12], 0.5), loop=True)
write("engine_sport", engine(70, [1, 0.8, 0.6, 0.5, 0.4, 0.3, 0.2], 0.7), loop=True)
write("engine_heavy", engine(32, [1, 0.8, 0.7, 0.4, 0.3], 0.9), loop=True)
write("engine_bike", engine(85, [1, 0.3, 0.6, 0.2, 0.4], 0.8), loop=True)

def siren_wail(d=4.0):
    t = t_(d); f = 700 + 500 * (0.5 - 0.5 * np.cos(2 * np.pi * t / d))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return loopify(norm(np.sin(ph) * 0.7 + 0.3 * np.sign(np.sin(ph)), 0.6), 0.02)
def siren_twotone(d=2.0):  # UK-style alternating hi-lo (original pitches)
    t = t_(d); f = np.where((t % 1.0) < 0.5, 940, 690)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return norm(np.sin(ph) * 0.6 + 0.4 * tri(1, ph / (2 * np.pi)), 0.6)
write("siren_wail", siren_wail(), loop=True)
write("siren_twotone", siren_twotone(), loop=True)

def horn(f1, f2, d=0.6):
    t = t_(d); x = sq(f1, t, 0.4) * 0.5 + sq(f2, t, 0.4) * 0.5
    return norm(lp_fast(x, 2500) * env(len(t), 0.01, 0.05), 0.7)
write("horn", horn(410, 515))
write("horn_truck", horn(180, 226, 0.9))

def crash(d=0.9):
    n = noise(d) * expdec(int(SR * d), 6)
    thump = np.sin(2 * np.pi * 60 * t_(d)) * expdec(int(SR * d), 12)
    metal = sum(np.sin(2 * np.pi * f * t_(d)) for f in [523, 811, 1307, 1789]) * expdec(int(SR * d), 9) * 0.2
    glass = hp_fast(noise(d), 4000) * expdec(int(SR * d), 15) * (rng.uniform(0, 1, int(SR * d)) > 0.7)
    return norm(lp_fast(n, 3500) + thump * 1.2 + metal + glass * 0.5)
write("crash", crash())
def splash(d=1.2):
    n = lp_fast(noise(d), 1800) * expdec(int(SR * d), 3.5)
    return norm(n * env(int(SR * d), 0.02, 0.3))
write("splash", splash())
def punch(d=0.25):
    return norm(lp_fast(noise(d), 900) * expdec(int(SR * d), 30) + np.sin(2 * np.pi * 90 * t_(d)) * expdec(int(SR * d), 25))
write("punch", punch())
def gun(d, decay, cut, boom):
    n = noise(d) * expdec(int(SR * d), decay)
    return norm(lp_fast(n, cut) + np.sin(2 * np.pi * boom * t_(d)) * expdec(int(SR * d), decay * 1.5) * 0.8)
write("gun_pistol", gun(0.45, 16, 5000, 120))
write("gun_smg", gun(0.18, 30, 6000, 140))
write("gun_shotgun", gun(0.8, 8, 3000, 70))
write("gun_empty", norm(hp_fast(noise(0.05), 3000) * expdec(int(SR * 0.05), 100), 0.4))
write("bullet_hit", norm(hp_fast(noise(0.12), 1500) * expdec(int(SR * 0.12), 40), 0.5))
def step(d=0.12):
    return norm(lp_fast(noise(d), 1200) * expdec(int(SR * d), 45), 0.5)
write("footstep", step())
def door(d=0.5):
    clunk = lp_fast(noise(d), 500) * expdec(int(SR * d), 22)
    return norm(clunk + np.sin(2 * np.pi * 110 * t_(d)) * expdec(int(SR * d), 20))
write("door", door())
def tone_seq(notes, dur, wave_fn=np.sin, dec=8, gap=0.0):
    parts = []
    for f in notes:
        t = t_(dur); parts.append(wave_fn(2 * np.pi * f * t) * expdec(len(t), dec) * env(len(t), 0.005, 0.03))
        if gap: parts.append(np.zeros(int(gap * SR)))
    return norm(np.concatenate(parts), 0.6)
write("cash", tone_seq([1318, 1760, 2637], 0.09, dec=14))
write("phone_notify", tone_seq([880, 1174], 0.12, dec=10))
write("ui_click", tone_seq([1500], 0.04, dec=60))
write("ui_back", tone_seq([900, 600], 0.05, dec=40))
write("mission_pass", tone_seq([523, 659, 784, 1046, 784, 1046], 0.16, dec=4))
write("mission_fail", tone_seq([392, 370, 349, 262], 0.25, dec=3))
write("wasted", tone_seq([220, 207, 196, 147], 0.4, dec=2))
write("busted", tone_seq([330, 330, 262], 0.25, wave_fn=lambda p: np.sign(np.sin(p)) * 0.5, dec=3))
write("level_up", tone_seq([659, 784, 988, 1318], 0.12, dec=6))
write("lockpick", norm(np.concatenate([hp_fast(noise(0.03), 2500) * expdec(int(SR * 0.03), 80), np.zeros(int(SR * 0.08))] * 4), 0.4))
def car_alarm(d=2.0):
    t = t_(d); f = np.where((t % 0.5) < 0.25, 1500, 1100)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return norm(np.sign(np.sin(ph)) * 0.5, 0.45)
write("car_alarm", car_alarm(), loop=True)
write("shop_alarm", norm(np.sign(np.sin(2 * np.pi * 1900 * t_(1.0))) * (np.sin(2 * np.pi * 4 * t_(1.0)) > 0), 0.4), loop=True)
def rain_loop(d=6.0):
    n = lp_fast(noise(d), 5000) * 0.4 + hp_fast(noise(d), 2000) * (rng.uniform(0, 1, int(SR * d)) > 0.995) * 0.6
    return loopify(norm(n, 0.5), 0.2)
write("rain", rain_loop(), loop=True)
def city_amb(d=10.0):
    x = lp_fast(noise(d), 300) * 0.6
    t = t_(d)
    for k in range(3):  # distant passing cars
        c = rng.uniform(1, d - 2); x += lp_fast(noise(d), 500) * np.exp(-((t - c) ** 2) / 0.8) * 0.6
    return loopify(norm(x, 0.4), 0.5)
write("city_ambience", city_amb(), loop=True)
def wind(d=6.0):
    n = lp_fast(noise(d), 400) * (0.6 + 0.4 * np.sin(2 * np.pi * t_(d) / d))
    return loopify(norm(n, 0.4), 0.3)
write("wind", wind(), loop=True)
def thunder(d=3.0):
    n = lp_fast(noise(d), 250) * expdec(int(SR * d), 1.4) * (1 + 0.5 * np.sin(2 * np.pi * 3 * t_(d)))
    crack = hp_fast(noise(d), 1000) * expdec(int(SR * d), 15) * 0.4
    return norm(n + crack)
write("thunder", thunder())
def heli(d=1.0):
    t = t_(d); chop = (np.sin(2 * np.pi * 11 * t) > 0.3).astype(float)
    x = lp_fast(noise(d), 700) * (0.3 + chop) + np.sin(2 * np.pi * 45 * t) * 0.3
    return norm(x, 0.6)
write("helicopter", heli(), loop=True)
write("skid", loopify(norm(hp_fast(noise(1.5), 1200) * 0.5 + np.sin(2 * np.pi * 900 * t_(1.5) + np.sin(2 * np.pi * 7 * t_(1.5))) * 0.3, 0.5), 0.05), loop=True)
def chime(d=6.0):  # original 4-note clock quarter chime (not Westminster)
    notes = [392, 494, 440, 330]; parts = []
    for f in notes:
        t = t_(1.2); s = sum(a * np.sin(2 * np.pi * f * m * t) for a, m in [(1, 1), (0.5, 2.0), (0.3, 2.76), (0.2, 5.4)])
        parts.append(s * expdec(len(t), 2.2))
    x = np.concatenate(parts)
    return norm(x, 0.6)
write("clock_chime", chime())
def bong(d=4.0):
    t = t_(d); s = sum(a * np.sin(2 * np.pi * 110 * m * t) for a, m in [(1, 1), (0.6, 2.0), (0.4, 2.76), (0.25, 5.4), (0.1, 8.9)])
    return norm(s * expdec(len(t), 1.0))
write("clock_bong", bong())
write("train", loopify(norm(lp_fast(noise(4.0), 400) * (1 + 0.6 * (np.sin(2 * np.pi * 2.2 * t_(4.0)) > 0.8)), 0.5), 0.2), loop=True)
write("crowd", loopify(norm(lp_fast(noise(5.0), 1500) * (0.7 + 0.3 * np.sin(2 * np.pi * 0.4 * t_(5.0))), 0.4), 0.3), loop=True)
write("cell_door", norm(lp_fast(noise(1.0), 900) * expdec(int(SR * 1.0), 5) + sum(np.sin(2 * np.pi * f * t_(1.0)) for f in [180, 271, 433]) * expdec(int(SR * 1.0), 4) * 0.3))
write("drill", loopify(norm(sq(160, t_(1.0)) * 0.4 + lp_fast(noise(1.0), 2000) * 0.4, 0.5), 0.02), loop=True)
write("pickup", tone_seq([988, 1318], 0.07, dec=20))

# ------------------------------------------------------------------ music
NOTE = lambda n: 440.0 * 2 ** ((n - 69) / 12)
def kick(n):
    t = np.arange(n) / SR; f = 50 + 120 * np.exp(-t * 30)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9)
def snare(n): t = np.arange(n) / SR; return (noise(n / SR) * 0.7 + np.sin(2 * np.pi * 190 * t) * 0.4) * np.exp(-t * 18)
def hat(n): return hp_fast(noise(n / SR), 6000) * np.exp(-np.arange(n) / SR * 60) * 0.35
def clap(n):
    t = np.arange(n) / SR
    return hp_fast(noise(n / SR), 900) * (np.exp(-t * 25) + 0.5 * np.exp(-np.maximum(t - 0.012, 0) * 25) * (t > 0.012)) * 0.6

def place(buf, s, start):
    end = min(len(buf), start + len(s)); buf[start:end] += s[:end - start]

def synth_note(freq, dur, kind="saw", dec=3.0, cut=3000):
    n = int(dur * SR); t = np.arange(n) / SR
    if kind == "saw": x = saw(freq, t) * 0.6 + saw(freq * 1.005, t) * 0.4
    elif kind == "sq": x = sq(freq, t, 0.3)
    elif kind == "sine": x = np.sin(2 * np.pi * freq * t)
    elif kind == "pluck": x = saw(freq, t) * np.exp(-t * 8)
    elif kind == "bell": x = sum(a * np.sin(2 * np.pi * freq * m * t) for a, m in [(1, 1), (0.4, 3.0), (0.2, 4.1)])
    elif kind == "reese": x = saw(freq, t) * 0.5 + saw(freq * 1.012, t) * 0.5
    elif kind == "string": x = saw(freq, t) * 0.5 + saw(freq * 0.997, t) * 0.5
    else: x = tri(freq, t)
    x = x * np.exp(-t * dec) * env(n, 0.005 if kind != "string" else 0.15, 0.05)
    return lp_fast(x, cut) if cut else x

def song(bpm, bars, chords, drum_pat, bass_kind, lead_kind, lead_scale, swing=0.0, seed=1, extras=None, lead_density=0.5, cut=3000):
    r = np.random.default_rng(seed)
    beat = 60.0 / bpm; step = beat / 4
    total = int(bars * 4 * beat * SR)
    mix = np.zeros(total)
    for bar in range(bars):
        chord = chords[bar % len(chords)]
        for s16 in range(16):
            sw = step * swing if s16 % 2 == 1 else 0.0
            pos = int(((bar * 16 + s16) * step + sw) * SR)
            k = drum_pat.get("k", ""); sn = drum_pat.get("s", ""); h = drum_pat.get("h", "")
            if k and k[s16] == "x": place(mix, kick(int(0.4 * SR)) * 0.9, pos)
            if sn and sn[s16] == "x": place(mix, (snare(int(0.25 * SR)) if not drum_pat.get("clap") else clap(int(0.3 * SR))) * 0.55, pos)
            if h and h[s16] == "x": place(mix, hat(int(0.08 * SR)), pos)
            bp = drum_pat.get("b", "x...x...x...x...")
            if bp[s16] == "x":
                place(mix, synth_note(NOTE(chord[0] - 24), step * 3.5, bass_kind, dec=4, cut=600) * 0.5, pos)
        # pad chord
        for n_ in chord:
            place(mix, synth_note(NOTE(n_), beat * 4, "string" if lead_kind != "bell" else "sine", dec=0.4, cut=1800) * 0.09, int(bar * 4 * beat * SR))
        # lead melody (seeded, from scale)
        for s8 in range(8):
            if r.uniform() < lead_density:
                note = chord[0] + r.choice(lead_scale) + 12
                place(mix, synth_note(NOTE(note), beat * 0.45, lead_kind, dec=5, cut=cut) * 0.16, int((bar * 4 + s8 * 0.5) * beat * SR))
    if extras: mix = extras(mix)
    return norm(mix, 0.85)

# Station 1: Big Smoke FM - upbeat pop/house 122 bpm
write("radio_bigsmoke", song(122, 16, [[60, 64, 67], [57, 60, 64], [65, 69, 72], [67, 71, 74]],
      {"k": "x...x...x...x...", "s": "....x.......x...", "h": "..x...x...x...x.", "clap": True, "b": "x..x..x...x..x.."},
      "saw", "pluck", [0, 2, 4, 7, 9, 12], seed=3), q=2)
# Station 2: Garage Nation - 2-step garage, swung 132 bpm
write("radio_garage", song(132, 16, [[62, 65, 69, 72], [58, 62, 65, 69], [60, 64, 67, 70], [57, 60, 64, 67]],
      {"k": "x.....x...x.....", "s": "....x.......x...", "h": "x.xxx.x.x.xxx.x.", "b": "x.....x.x.....x."},
      "sine", "bell", [0, 3, 5, 7, 10], swing=0.33, seed=5), q=2)
# Station 3: Grime 140 - dark square-wave, sparse
write("radio_grime", song(140, 16, [[57, 60, 64], [57, 60, 64], [53, 57, 60], [55, 58, 62]],
      {"k": "x.........x.....", "s": "........x.......", "h": "x.x.x.x.x.x.x.x.", "b": "x.........x..x.."},
      "sq", "sq", [0, 1, 3, 7, 8], seed=9, lead_density=0.35, cut=2000), q=2)
# Station 4: Jungle Pirate 172 - breakbeat + reese bass
write("radio_jungle", song(172, 24, [[50, 53, 57], [48, 52, 55], [46, 50, 53], [45, 48, 52]],
      {"k": "x.........x.....", "s": "....x..x.x..x...", "h": "xxxxxxxxxxxxxxxx", "b": "x.......x.......", "clap": False},
      "reese", "pluck", [0, 3, 5, 7, 10, 12], seed=11, lead_density=0.25), q=2)
# Station 5: Thames Classical - slow strings & bells, no drums
write("radio_classical", song(72, 12, [[60, 64, 67], [65, 69, 72], [62, 65, 69], [67, 71, 74], [57, 60, 64], [65, 69, 72], [67, 71, 74], [60, 64, 67]],
      {"b": "x...............", "k": "", "s": "", "h": ""}, "sine", "bell", [0, 4, 7, 12], seed=13, lead_density=0.6), q=2)
# Menu theme / prison ambience
write("music_menu", song(90, 8, [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]],
      {"k": "x.......x.......", "s": "....x.......x...", "h": "..x...x...x...x.", "b": "x.......x......."}, "sine", "pluck", [0, 3, 7, 10], seed=17, lead_density=0.3), q=2)
write("music_tension", song(110, 8, [[52, 55, 59], [52, 55, 58], [50, 53, 57], [48, 52, 55]],
      {"k": "x...x...x...x...", "s": "", "h": "x.x.x.x.x.x.x.x.", "b": "x.x.x.x.x.x.x.x."}, "saw", "sq", [0, 1, 6, 7], seed=19, lead_density=0.2, cut=1500), q=2)
print("done")
