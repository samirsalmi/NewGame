#!/usr/bin/env python3
"""Makes every sound in the game from scratch (no samples, so no licences):
the relaxing market-cafe music loop and the short effects.

    python3 tools/make_sounds.py        # writes assets/audio/*.wav and music.ogg

Needs numpy and ffmpeg (for the music's .ogg)."""
import os, subprocess, sys, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(7)


def t_of(seconds):
    return np.arange(int(SR * seconds)) / SR


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12.0)


def env(n, attack=0.004, decay=1.0):
    t = np.arange(n) / SR
    a = np.clip(t / attack, 0, 1)
    return a * np.exp(-t / decay)


def lowpass(x, cutoff):
    """One-pole low-pass, done as an FFT filter so it stays fast."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    spec = np.fft.rfft(x) / np.sqrt(1 + (f / cutoff) ** 2)
    return np.fft.irfft(spec, len(x))


def kalimba(midi, seconds=1.6, vel=1.0):
    f = hz(midi)
    t = t_of(seconds)
    n = len(t)
    tone = (np.sin(2 * np.pi * f * t) * env(n, 0.002, 0.55)
            + 0.22 * np.sin(2 * np.pi * f * 5.95 * t) * env(n, 0.001, 0.07)
            + 0.10 * np.sin(2 * np.pi * f * 2.01 * t) * env(n, 0.002, 0.3))
    return tone * vel


def marimba(midi, seconds=1.0, vel=1.0):
    f = hz(midi)
    t = t_of(seconds)
    n = len(t)
    tone = (np.sin(2 * np.pi * f * t) * env(n, 0.003, 0.35)
            + 0.30 * np.sin(2 * np.pi * f * 3.99 * t) * env(n, 0.001, 0.05))
    return tone * vel


def bell(midi, seconds=1.4, vel=1.0):
    f = hz(midi)
    t = t_of(seconds)
    n = len(t)
    return vel * (np.sin(2 * np.pi * f * t) * env(n, 0.002, 0.6)
                  + 0.45 * np.sin(2 * np.pi * f * 2.76 * t) * env(n, 0.001, 0.25)
                  + 0.2 * np.sin(2 * np.pi * f * 5.4 * t) * env(n, 0.001, 0.1))


def pad(midis, seconds):
    t = t_of(seconds)
    out = np.zeros(len(t))
    for m in midis:
        for detune in (-0.12, 0.0, 0.12):
            f = hz(m + detune)
            out += np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) + 0.18 * np.sin(4 * np.pi * f * t)
    swell = np.minimum(1, t / 1.2) * np.minimum(1, (seconds - t) / 1.2)
    return lowpass(out, 1400) * swell / (len(midis) * 3)


def reverb(x, seconds=2.2, wet=0.28):
    n = int(SR * seconds)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / SR / (seconds / 5))
    ir = lowpass(ir, 3500)
    ir /= np.sqrt(np.sum(ir ** 2))
    size = 1 << int(np.ceil(np.log2(len(x) + n)))
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:len(x) + n]
    out = np.concatenate([x, np.zeros(n)])
    return out * (1 - wet) + y * wet


def add(buf, sound, at):
    i = int(at * SR)
    end = min(len(buf), i + len(sound))
    buf[i:end] += sound[:end - i]


def save_wav(name, x, peak=0.8, fade_out=True):
    x = x / max(1e-9, np.max(np.abs(x))) * peak
    if fade_out:
        fade = min(len(x), int(0.01 * SR))
        x[-fade:] *= np.linspace(1, 0, fade)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    return path


# --- Effects -----------------------------------------------------------------

def effects():
    # Stall tap: a soft wooden pop (a falling knock plus a little click)
    t = t_of(0.18)
    pitch = 520 * np.exp(-t * 18) + 240
    knock = np.sin(2 * np.pi * np.cumsum(pitch) / SR) * env(len(t), 0.001, 0.05)
    click = lowpass(rng.standard_normal(len(t)), 2500) * env(len(t), 0.0005, 0.008) * 0.6
    save_wav("pop", knock + click, 0.7)

    # Merge: a bright two-note chime (the game raises its pitch for higher tiers)
    buf = np.zeros(int(SR * 1.2))
    add(buf, kalimba(76, 1.1), 0.0)
    add(buf, kalimba(83, 1.1, 0.8), 0.07)
    save_wav("merge", reverb(buf, 1.0, 0.2), 0.7)

    # Drop into a station: a soft wooden clack
    t = t_of(0.14)
    thud = np.sin(2 * np.pi * 180 * t) * env(len(t), 0.001, 0.035)
    tap = lowpass(rng.standard_normal(len(t)), 1800) * env(len(t), 0.0005, 0.012) * 0.5
    save_wav("drop", thud + tap, 0.6)

    # Station start: a light rising pluck
    buf = np.zeros(int(SR * 0.6))
    add(buf, marimba(67, 0.5), 0)
    add(buf, marimba(74, 0.5, 0.8), 0.06)
    save_wav("start", buf, 0.55)

    # Station done: a clear ding
    save_wav("ding", reverb(bell(84, 1.5), 1.2, 0.2), 0.6)

    # Collect from a station: a quick sweet pluck
    save_wav("collect", kalimba(79, 0.7) + kalimba(86, 0.7, 0.5), 0.6)

    # Serve: coins jingling, a few bright metallic pings
    buf = np.zeros(int(SR * 0.9))
    for k in range(7):
        f = rng.uniform(2600, 4200)
        t = t_of(0.35)
        ping = (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 1.51 * t)) * env(len(t), 0.0005, 0.07)
        add(buf, ping * rng.uniform(0.5, 1.0), k * 0.045 + rng.uniform(0, 0.02))
    add(buf, kalimba(84, 0.6, 0.6), 0.0)
    save_wav("coins", reverb(buf, 0.8, 0.18), 0.6)

    # Half a double order handed over: one happy note
    save_wav("half", kalimba(81, 0.8), 0.55)

    # Level up: a little rising tune with a sparkle
    buf = np.zeros(int(SR * 2.2))
    for k, m in enumerate([72, 76, 79, 84]):
        add(buf, kalimba(m, 1.3), k * 0.12)
    add(buf, bell(91, 1.2, 0.5), 0.5)
    add(buf, marimba(60, 1.2, 0.6), 0.0)
    add(buf, marimba(67, 1.2, 0.5), 0.48)
    save_wav("level_up", reverb(buf, 1.6, 0.25), 0.75)

    # Wheel: a tick for each slice going by, and a happy jingle for the prize
    t = t_of(0.05)
    save_wav("tick", np.sin(2 * np.pi * 1500 * t) * env(len(t), 0.0003, 0.008)
             + lowpass(rng.standard_normal(len(t)), 4000) * env(len(t), 0.0003, 0.004) * 0.4, 0.45)
    buf = np.zeros(int(SR * 1.8))
    for k, m in enumerate([79, 84, 88, 91, 96]):
        add(buf, kalimba(m, 1.0, 0.9), k * 0.08)
    for k in range(10):
        add(buf, bell(int(rng.integers(93, 101)), 0.5, 0.25), 0.4 + k * 0.06)
    save_wav("win", reverb(buf, 1.4, 0.25), 0.7)

    # Buttons: a soft light tap
    t = t_of(0.08)
    save_wav("button", np.sin(2 * np.pi * 900 * t) * env(len(t), 0.001, 0.018)
             + 0.3 * np.sin(2 * np.pi * 1800 * t) * env(len(t), 0.001, 0.01), 0.45)

    # A panel opening: a soft airy swish
    t = t_of(0.3)
    noise = rng.standard_normal(len(t))
    sweep = lowpass(noise, 1800) * np.sin(np.pi * t / t[-1]) ** 2
    save_wav("swish", sweep, 0.3)

    # Composting: a soft low plop
    t = t_of(0.25)
    pitch = 300 * np.exp(-t * 14) + 90
    save_wav("plop", np.sin(2 * np.pi * np.cumsum(pitch) / SR) * env(len(t), 0.002, 0.08), 0.6)


# --- Stations and the newer effects ---------------------------------------------
# These use their own random numbers, so adding one never changes the music.

def band(x, low, high):
    """Keeps the sound between two frequencies, with soft edges."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    gain = 1 / np.sqrt(1 + (f / high) ** 6) / np.sqrt(1 + (low / np.maximum(f, 1e-6)) ** 6)
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


def tone(f, seconds, decay, attack=0.002):
    t = t_of(seconds)
    return np.sin(2 * np.pi * f * t) * env(len(t), attack, decay)


def glide(f_from, f_to, seconds):
    """A sine that slides from one pitch to another."""
    n = int(SR * seconds)
    return np.sin(2 * np.pi * np.cumsum(np.geomspace(f_from, f_to, n)) / SR)


def shape(seconds, attack, release):
    t = t_of(seconds)
    return np.clip(t / attack, 0, 1) * np.clip((seconds - t) / release, 0, 1)


def level(x, loud, peak=0.8):
    """Sets how loud the loudest 50 ms is, so every effect sits at one level."""
    w = int(SR * 0.05)
    power = np.convolve(x ** 2, np.ones(w) / w, "same")
    x = x * loud / np.sqrt(np.max(power))
    top = np.max(np.abs(x))
    return x * min(1.0, peak / top), min(top * min(1.0, peak / top), peak)


def new_effects():
    r = np.random.default_rng(21)
    hiss = lambda seconds, low, high: band(r.standard_normal(int(SR * seconds)), low, high)

    def save(name, x, loud=0.13):
        x, peak = level(x, loud * 1.75)
        save_wav(name, x, peak)

    def specks(seconds, count, low, high, decay, start=0.0):
        """Many tiny clicks: crackles, bubbles, crunches."""
        buf = np.zeros(int(SR * seconds))
        for _ in range(count):
            at = start + (seconds - start - 0.05) * r.random() ** 1.3
            add(buf, tone(r.uniform(low, high), 0.05, decay, 0.0004) * r.uniform(0.2, 1.0), at)
        return buf

    def knock(f, bright=0.5):
        return tone(f, 0.16, 0.03, 0.0008) + 0.5 * tone(f * 2.7, 0.16, 0.012, 0.0005) \
            + bright * hiss(0.16, 900, 3800) * env(int(SR * 0.16), 0.0004, 0.007)

    # Cutting board: four quick chops on wood
    buf = np.zeros(int(SR * 0.75))
    for k, at in enumerate([0.0, 0.13, 0.26, 0.42]):
        add(buf, knock(230 + 14 * (k % 2), 0.9) * (0.8 if k < 3 else 1.0), at)
    save("cook_cutting_board", buf)

    # Salad bowl: leaves tossed, with a wooden spoon on the bowl
    buf = np.zeros(int(SR * 0.95))
    for k, at in enumerate([0.0, 0.27, 0.54]):
        add(buf, hiss(0.24, 1800, 5200) * shape(0.24, 0.07, 0.14) * 0.6, at)
        add(buf, knock(330 + 40 * k, 0.1) * 0.55, at + 0.16)
    save("cook_salad_bowl", buf, 0.11)

    # Stove: click, click, whoomp, then a simmer
    buf = np.zeros(int(SR * 1.3))
    add(buf, knock(900, 0.8) * 0.5, 0.0)
    add(buf, knock(900, 0.8) * 0.5, 0.13)
    add(buf, hiss(0.5, 90, 700) * shape(0.5, 0.05, 0.4) * 1.6, 0.24)
    for k in range(9):
        f = r.uniform(300, 520)
        add(buf, glide(f, f * 1.7, 0.06) * shape(0.06, 0.01, 0.04) * 0.4, 0.5 + k * 0.075 + r.uniform(0, 0.03))
    save("cook_stove", buf)

    # Grill: food laid down, a warm sizzle dying away
    n = int(SR * 1.3)
    buf = hiss(1.3, 2200, 7000) * env(n, 0.012, 0.42) * (0.75 + 0.25 * lowpass(r.standard_normal(n), 30) * 8)
    save("cook_grill", buf + specks(1.3, 45, 1500, 4000, 0.004) * 0.9, 0.09)

    # Juicer: a small motor spinning up and down
    n = int(SR * 1.0)
    t = t_of(1.0)
    f = 95 + 105 * np.sin(np.pi * np.clip(t / 0.95, 0, 1)) ** 0.6
    phase = 2 * np.pi * np.cumsum(f) / SR
    motor = sum(np.sin(phase * h) / h for h in range(1, 9))
    buf = lowpass(motor, 900) * shape(1.0, 0.08, 0.3) + hiss(1.0, 700, 2600) * shape(1.0, 0.1, 0.35) * 0.35
    save("cook_juicer", buf, 0.11)

    # Mixing bowl: a whisk going round
    buf = np.zeros(int(SR * 1.05))
    for k in range(7):
        add(buf, hiss(0.13, 1500, 5000) * shape(0.13, 0.04, 0.08) * 0.5, k * 0.13)
        add(buf, tone(1180 + 60 * (k % 2), 0.2, 0.05) * 0.35, k * 0.13 + 0.05)
    save("cook_mixing_bowl", buf, 0.10)

    # Fryer: a splash into the oil and busy bubbles
    n = int(SR * 1.2)
    buf = hiss(1.2, 1100, 5200) * env(n, 0.03, 0.35) * 0.8
    for _ in range(38):
        f = r.uniform(420, 1100)
        add(buf, glide(f, f * 1.6, 0.035) * shape(0.035, 0.006, 0.02) * r.uniform(0.2, 0.7), 0.05 + r.random() * 1.05)
    save("cook_fryer", buf, 0.10)

    # Oven: the door closing, then three ticks of the timer
    buf = np.zeros(int(SR * 1.0))
    add(buf, tone(95, 0.35, 0.09) * 1.2 + np.pad(knock(170, 0.5), (0, int(SR * 0.35) - int(SR * 0.16))), 0.0)
    for k in range(3):
        add(buf, knock(1250 if k % 2 else 1050, 0.3) * 0.4, 0.38 + k * 0.17)
    save("cook_oven", buf)

    # Coffee machine: a puff of steam, then drips into the cup
    buf = np.zeros(int(SR * 1.25))
    add(buf, hiss(0.6, 2000, 6500) * shape(0.6, 0.08, 0.4), 0.0)
    for k, f in enumerate([700, 860, 780, 980]):
        add(buf, glide(f, f * 1.8, 0.07) * shape(0.07, 0.006, 0.055) * 0.9, 0.58 + k * 0.14)
    save("cook_coffee_machine", buf, 0.10)

    # Ice cream maker: a slow churn with ice tinkling
    buf = np.zeros(int(SR * 1.2))
    for k in range(3):
        add(buf, hiss(0.3, 350, 1500) * shape(0.3, 0.1, 0.18), k * 0.33)
    for k in range(7):
        add(buf, tone(r.uniform(2100, 3300), 0.3, 0.06) * r.uniform(0.25, 0.5), 0.05 + k * 0.14 + r.uniform(0, 0.04))
    save("cook_ice_cream_maker", buf, 0.10)

    # Wok: the pan rings, and a quick toss over a high flame
    n = int(SR * 1.15)
    buf = np.zeros(n)
    for f, v in ((620, 0.8), (1040, 0.5), (1730, 0.25)):
        add(buf, tone(f, 0.6, 0.13) * v, 0.0)
    for at in (0.1, 0.52):
        add(buf, hiss(0.5, 1500, 6000) * shape(0.5, 0.1, 0.38) * 0.7, at)
    save("cook_wok", buf, 0.11)

    # Pasta maker: a hand crank clicking round
    buf = np.zeros(int(SR * 1.0))
    at = 0.0
    for k in range(9):
        add(buf, knock(520 if k % 3 else 400, 0.4) * (0.6 if k % 3 else 0.9), at)
        at += 0.115 - 0.004 * k
    save("cook_pasta_maker", buf, 0.11)

    # Smoker: a deep soft breath and wood crackling
    buf = hiss(1.4, 90, 520) * shape(1.4, 0.35, 0.8) * 2.0 + specks(1.4, 26, 700, 2200, 0.006, 0.15) * 1.1
    save("cook_smoker", buf, 0.11)

    # Steamer: a bamboo lid set down and a long soft puff
    buf = np.zeros(int(SR * 1.2))
    add(buf, knock(480, 0.2), 0.0)
    add(buf, knock(610, 0.2) * 0.6, 0.09)
    add(buf, hiss(0.95, 2500, 7500) * shape(0.95, 0.3, 0.6) * 0.55, 0.2)
    save("cook_steamer", buf, 0.10)

    # Flipping to another stall or row of stations: a soft card-like flick
    n = int(SR * 0.2)
    flick = hiss(0.2, 700, 3200) * shape(0.2, 0.05, 0.13)
    add(flick, knock(420, 0.1) * 0.35 * np.max(np.abs(flick)), 0.1)
    save("flip", flick, 0.07)

    # Energy: a quick bright run upwards
    buf = np.zeros(int(SR * 0.95))
    for k, m in enumerate([72, 79, 84, 91]):
        add(buf, bell(m, 0.6, 0.5) + kalimba(m, 0.6, 0.5), k * 0.055)
    add(buf, glide(500, 1900, 0.24) * shape(0.24, 0.05, 0.15) * 0.25, 0.0)
    save("energy", buf, 0.13)

    # Bolts: two small metal tinks
    buf = np.zeros(int(SR * 0.6))
    for at, f in ((0.0, 1500), (0.1, 2000)):
        add(buf, tone(f, 0.4, 0.07) + 0.6 * tone(f * 1.48, 0.4, 0.05) + 0.3 * tone(f * 2.3, 0.4, 0.03), at)
    save("bolts", buf, 0.10)

    # Paying: one coin set down on the counter
    buf = np.zeros(int(SR * 0.4))
    add(buf, tone(2500, 0.25, 0.05) * 0.8 + tone(3750, 0.25, 0.03) * 0.4, 0.0)
    add(buf, knock(300, 0.2) * 0.9, 0.06)
    save("spend", buf, 0.10)

    # Can't do that: two low soft notes, never harsh
    buf = np.zeros(int(SR * 0.45))
    add(buf, marimba(55, 0.3), 0.0)
    add(buf, marimba(51, 0.35), 0.12)
    save("no", buf, 0.12)

    # Setting an item on a cell: the lightest tap
    save("place", tone(360, 0.09, 0.018) + 0.25 * hiss(0.09, 600, 2200) * env(int(SR * 0.09), 0.0005, 0.006), 0.06)

    # Organize: a ripple of little taps
    buf = np.zeros(int(SR * 0.55))
    for k, m in enumerate([67, 69, 72, 74, 76, 79]):
        add(buf, marimba(m, 0.25, 0.6), k * 0.05)
    save("shuffle", buf, 0.10)

    # A bag of compost is full: a soft sack thump and two warm notes
    buf = np.zeros(int(SR * 1.0))
    add(buf, tone(85, 0.25, 0.07) * 1.3 + hiss(0.25, 300, 1800) * env(int(SR * 0.25), 0.004, 0.05), 0.0)
    add(buf, marimba(67, 0.7), 0.16)
    add(buf, marimba(72, 0.7), 0.27)
    save("compost_bag", buf, 0.14)

    # A crate opening: a wooden creak and a knock
    n = int(SR * 0.22)
    creak = lowpass(np.sign(np.sin(2 * np.pi * np.cumsum(np.linspace(38, 75, n)) / SR)) * 0.6, 1500) * shape(0.22, 0.03, 0.08)
    buf = np.zeros(int(SR * 0.45))
    add(buf, band(creak, 350, 1500), 0.0)
    add(buf, knock(260, 0.5), 0.2)
    save("crate", buf, 0.12)

    # Catch the fruit and sort the basket: a round little plip
    save("catch", glide(520, 900, 0.09) * shape(0.09, 0.006, 0.07) , 0.10)


# --- Music -------------------------------------------------------------------

def music():
    bpm = 80
    beat = 60.0 / bpm
    # Cmaj7, Am7, Fmaj7, G6 (sus), two bars each, played through four times
    # with the melody changing every time round: 32 bars, about 96 seconds.
    chords = [
        (48, [60, 64, 67, 71]),   # Cmaj7
        (45, [57, 60, 64, 67]),   # Am7
        (41, [57, 60, 64, 65]),   # Fmaj7
        (43, [59, 62, 64, 67]),   # G6
    ]
    bars = 32
    length = bars * 4 * beat
    buf = np.zeros(int(SR * (length + 3)))
    scale = [67, 69, 72, 74, 76, 79, 81, 84, 86, 88]   # C major pentatonic, from G4
    note = 5
    for bar in range(bars):
        root, tones = chords[(bar // 2) % 4]
        start = bar * 4 * beat
        if bar % 2 == 0:
            add(buf, pad(tones, 8 * beat + 1.0) * 0.55, start)
            add(buf, marimba(root, 3.0, 0.8), start)
            add(buf, marimba(root + 12, 2.0, 0.18), start)
        else:
            add(buf, marimba(root + 7, 2.0, 0.35), start + 2 * beat)
        # A gentle broken chord on the marimba, on the off-beats
        for k in range(8):
            if k % 2 == 1 or rng.random() < 0.25:
                m = tones[(k * 2 + bar) % 4] + (12 if tones[(k * 2 + bar) % 4] < 62 else 0)
                add(buf, marimba(m, 0.8, 0.16 + 0.05 * rng.random()), start + k * beat / 2)
        # The kalimba melody, resting now and then (lighter in the first round)
        phrase_rest = (bar % 8) in (3, 7)
        for k in range(8):
            if phrase_rest and k > 3:
                break
            if rng.random() < (0.35 if bar < 8 else 0.55):
                note = int(np.clip(note + rng.choice([-2, -1, -1, 1, 1, 2]), 0, len(scale) - 1))
                m = scale[note]
                swing = beat / 2 * (0.08 if k % 2 else 0.0)
                add(buf, kalimba(m, 1.6, 0.5 + 0.2 * rng.random()), start + k * beat / 2 + swing)
        # A whisper of shaker on the off-beats
        for k in range(4):
            t = t_of(0.08)
            shake = lowpass(rng.standard_normal(len(t)), 7000) * env(len(t), 0.01, 0.02) * 0.05
            add(buf, shake, start + k * beat + beat / 2)
    wet = reverb(buf, 2.6, 0.3)
    # Wrap the tail round to the start, so the loop joins without a gap
    n = int(SR * length)
    loop = wet[:n].copy()
    tail = wet[n:]
    loop[:len(tail)] += tail[:n]
    loop /= np.max(np.abs(loop))
    loop *= 0.85
    wav = save_wav("music_src", loop, 0.85, fade_out=False)   # a fade would click at the loop point
    ogg = os.path.join(OUT, "music.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", ogg], check=True)
    os.remove(wav)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    if "--new" not in sys.argv:   # --new: only the stations and newer effects
        effects()
        music()
    new_effects()
    print("sounds written to", os.path.normpath(OUT))
