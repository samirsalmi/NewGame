#!/usr/bin/env python3
"""Makes every sound in the game from scratch (no samples, so no licences):
the relaxing market-cafe music loop and the short effects.

    python3 tools/make_sounds.py        # writes assets/audio/*.wav and music.ogg

Needs numpy and ffmpeg (for the music's .ogg)."""
import os, subprocess, wave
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
    effects()
    music()
    print("sounds written to", os.path.normpath(OUT))
