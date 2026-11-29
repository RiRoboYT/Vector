#!/usr/bin/env python3
"""VectorSports audio: original music and crowd sounds, synthesised with numpy
and encoded to Ogg Vorbis with ffmpeg. Everything here is generated, so it is
ours to use (no samples, no third-party recordings).

    python3 tools/audio/make_audio.py godot_project/assets/audio

Tracks
  menu_theme.ogg    bright, bouncy "sports plaza" tune (marimba, flute, Rhodes,
                    bass, light drums), 32 bars at 112 BPM, loops seamlessly
  alley_groove.ogg  laid-back funky lounge loop for the bowling alley
  crowd_murmur.ogg  stadium crowd bed (loop)
  park_ambience.ogg birds and a soft breeze for the table tennis park (loop)
  cheer.ogg / applause.ogg / groan.ogg   one-shot crowd reactions
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(7)


# ------------------------------------------------------------------ helpers

def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def env_adsr(n, a, d, s, r, sr=SR):
    """Attack/decay/sustain level/release (seconds) envelope of n samples."""
    e = np.full(n, s, dtype=np.float64)
    na, nd, nr = int(a * sr), int(d * sr), int(r * sr)
    na = min(na, n)
    e[:na] = np.linspace(0, 1, na, endpoint=False) if na else e[:na]
    nd2 = min(nd, max(0, n - na))
    if nd2:
        e[na:na + nd2] = np.linspace(1, s, nd2, endpoint=False)
    if nr and n > nr:
        e[n - nr:] *= np.linspace(1, 0, nr)
    return e


def place(buf, sig, start, pan=0.0, gain=1.0):
    """Mix mono `sig` into stereo `buf` at sample `start` (wraps around for loops)."""
    l = gain * np.sqrt(0.5 * (1 - pan))
    r = gain * np.sqrt(0.5 * (1 + pan))
    n = len(sig)
    end = start + n
    L = len(buf)
    if end <= L:
        buf[start:end, 0] += sig * l
        buf[start:end, 1] += sig * r
    else:
        k = L - start
        buf[start:, 0] += sig[:k] * l
        buf[start:, 1] += sig[:k] * r
        buf[:n - k, 0] += sig[k:] * l
        buf[:n - k, 1] += sig[k:] * r


def spectral_filter(x, shape):
    """Filter mono x by a magnitude function shape(freqs_hz) via FFT."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    return np.fft.irfft(X * shape(f), len(x))


def bandpass(lo, hi, soft=1.0):
    def s(f):
        return 1.0 / (1 + (lo / np.maximum(f, 1.0)) ** (4 * soft)) / (1 + (f / hi) ** (4 * soft))
    return s


def formants(peaks):
    """peaks: list of (centre Hz, bandwidth Hz, gain)."""
    def s(f):
        out = np.zeros_like(f)
        for c, bw, g in peaks:
            out += g * np.exp(-0.5 * ((f - c) / bw) ** 2)
        return out
    return s


def reverb(x, secs=1.6, wet=0.22, damp=6000.0, predelay=0.012, circular=False):
    """Stereo convolution reverb with a synthetic decaying-noise impulse."""
    n = int(secs * SR)
    t = np.arange(n) / SR
    out = np.zeros((len(x) + (0 if circular else n), 2))
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-t * 6.9 / secs)
        ir = spectral_filter(ir, lambda f: 1 / (1 + (f / damp) ** 2))
        ir[: int(predelay * SR)] = 0
        ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
        size = len(x) + n
        nfft = 1 << (size - 1).bit_length()
        y = np.fft.irfft(np.fft.rfft(x[:, ch], nfft) * np.fft.rfft(ir, nfft), nfft)[:size]
        if circular:  # tail wraps to the start so the loop is seamless
            y2 = y[:len(x)].copy()
            y2[: n] += y[len(x):len(x) + n][: len(x)]
            out[:, ch] = x[:, ch] + wet * y2
        else:
            out[:, ch] = np.pad(x[:, ch], (0, n)) + wet * y
    return out


def normalise(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x * (peak / m)


def soft_clip(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def write_ogg(path, stereo, quality=5):
    data = np.clip(stereo, -1, 1)
    pcm = (data * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        wav_path = tmp.name
    with wave.open(wav_path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis",
                    "-q:a", str(quality), path], check=True)
    os.unlink(wav_path)
    print("wrote", path, "%.1f s" % (len(stereo) / SR))


# -------------------------------------------------------------- instruments

def marimba(m, dur, vel=1.0):
    f = midi_hz(m)
    n = int((dur + 0.9) * SR)
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * f * t) * np.exp(-t * 3.2)
    over = 0.35 * np.sin(2 * np.pi * f * 3.98 * t) * np.exp(-t * 14)
    over2 = 0.12 * np.sin(2 * np.pi * f * 9.2 * t) * np.exp(-t * 30)
    click = 0.25 * rng.standard_normal(n) * np.exp(-t * 400)
    sig = (body + over + over2 + click) * vel
    a = int(0.002 * SR)
    sig[:a] *= np.linspace(0, 1, a)
    return sig


def flute(m, dur, vel=1.0):
    f = midi_hz(m)
    n = int((dur + 0.25) * SR)
    t = np.arange(n) / SR
    vib = 1 + 0.005 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.25) * 3, 0, 1)
    ph = 2 * np.pi * f * np.cumsum(vib) / SR
    tone = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    breath = spectral_filter(rng.standard_normal(n), bandpass(f * 0.8, f * 4)) * 0.08
    e = env_adsr(n, 0.05, 0.12, 0.8, 0.22)
    return (tone + breath) * e * vel * 0.8


def rhodes(m, dur, vel=1.0):
    f = midi_hz(m)
    n = int((dur + 0.6) * SR)
    t = np.arange(n) / SR
    idx = 1.6 * np.exp(-t * 5) + 0.25
    mod = np.sin(2 * np.pi * f * t)
    tone = np.sin(2 * np.pi * f * t + idx * mod) + 0.08 * np.sin(2 * np.pi * 2 * f * t)
    trem = 1 + 0.12 * np.sin(2 * np.pi * 4.5 * t)
    e = env_adsr(n, 0.004, 1.4, 0.35, 0.3) * np.exp(-t * 0.7)
    cut = int(dur * SR)
    if cut < n:
        e[cut:] *= np.exp(-np.arange(n - cut) / SR * 14)
    return tone * e * trem * vel * 0.5


def vibes(m, dur, vel=1.0):
    f = midi_hz(m)
    n = int((dur + 1.4) * SR)
    t = np.arange(n) / SR
    trem = 1 + 0.35 * np.sin(2 * np.pi * 5.5 * t)
    tone = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * f * 4 * t) * np.exp(-t * 8)
    return tone * np.exp(-t * 1.6) * trem * vel * 0.7


def bass(m, dur, vel=1.0, slap=False):
    f = midi_hz(m)
    n = int((dur + 0.12) * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * f * t) + 0.32 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t * 6)
    if slap:
        tone += 0.25 * np.sin(2 * np.pi * 3 * f * t) * np.exp(-t * 25)
    e = env_adsr(n, 0.006, 0.25, 0.7, 0.08)
    return soft_clip(tone * e * vel, 1.4) * 0.9


def glock(m, dur, vel=1.0):
    f = midi_hz(m)
    n = int(1.2 * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 9)
    return tone * np.exp(-t * 3.5) * vel * 0.5


def kick(vel=1.0):
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    f = 48 + 90 * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t * 9) * vel


def rim(vel=1.0):
    n = int(0.08 * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * 1700 * t) * np.exp(-t * 90) * 0.6
    noise = spectral_filter(rng.standard_normal(n), bandpass(1500, 5000)) * np.exp(-t * 70) * 0.5
    return (tone + noise) * vel


def snare(vel=1.0):
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30) * 0.5
    noise = spectral_filter(rng.standard_normal(n), bandpass(1200, 8000)) * np.exp(-t * 22)
    return (tone + noise * 0.7) * vel


def hat(vel=1.0, open_=False):
    n = int((0.3 if open_ else 0.06) * SR)
    t = np.arange(n) / SR
    noise = spectral_filter(rng.standard_normal(n), bandpass(7000, 16000))
    return noise * np.exp(-t * (12 if open_ else 70)) * vel * 0.5


def shaker(vel=1.0):
    n = int(0.07 * SR)
    t = np.arange(n) / SR
    noise = spectral_filter(rng.standard_normal(n), bandpass(4000, 12000))
    e = np.sin(np.pi * np.clip(t / 0.07, 0, 1)) ** 2
    return noise * e * vel * 0.35


# ------------------------------------------------------------- music: menu

CH = {  # chord tones (MIDI, around the 3rd octave) by name
    "Fmaj7": [53, 57, 60, 64], "F6": [53, 57, 60, 62], "Dm7": [50, 53, 57, 60], "Gm7": [55, 58, 62, 65],
    "C7": [48, 52, 55, 58], "Bbmaj7": [46, 50, 53, 57], "Bbm6": [46, 49, 53, 55], "Am7": [45, 48, 52, 55],
    "D7": [50, 54, 57, 60], "Dm9": [50, 53, 57, 60, 64], "G13": [43, 47, 53, 57, 64], "A7": [45, 49, 52, 55],
    "Em7b5": [52, 55, 58, 62],
}
ROOT = {k: v[0] for k, v in CH.items()}
N = {"A4": 69, "Bb4": 70, "C5": 72, "Db5": 73, "D5": 74, "E5": 76, "F5": 77, "F#5": 78, "G5": 79,
     "A5": 81, "Bb5": 82, "C6": 84, "G4": 67, "F4": 65, "E4": 64, "D4": 62}


def menu_theme():
    bpm = 112.0
    beat = 60.0 / bpm
    swing = 0.06  # offbeat eighths a little late
    # chord per half bar (2 beats)
    A = ["Fmaj7", "Fmaj7", "Dm7", "Dm7", "Gm7", "Gm7", "C7", "C7", "Fmaj7", "Fmaj7", "Dm7", "Dm7", "Gm7", "C7", "F6", "F6"]
    A_end = A[:-2] + ["Gm7", "C7"]
    B = ["Bbmaj7", "Bbmaj7", "Bbm6", "Bbm6", "Am7", "Am7", "D7", "D7", "Gm7", "Gm7", "C7", "C7", "Am7", "D7", "Gm7", "C7"]
    halves = A + A + B + A_end
    bars = len(halves) // 2
    total = bars * 4 * beat
    L = int(total * SR)
    mus = np.zeros((L, 2))

    def at(b):  # beat -> sample, with swing on offbeat eighths
        frac = b - np.floor(b)
        if abs(frac - 0.5) < 1e-6 or abs(frac - 1.5) < 1e-6:
            b += swing
        return int(b * beat * SR)

    mA = [  # (bar, beat, dur, note)
        (0, 0, .5, "C5"), (0, .5, .5, "A4"), (0, 1, .5, "C5"), (0, 1.5, 1, "F5"), (0, 2.5, .5, "E5"), (0, 3, 1, "C5"),
        (1, 0, .5, "D5"), (1, .5, .5, "F5"), (1, 1, 1, "A5"), (1, 2, .5, "G5"), (1, 2.5, .5, "F5"), (1, 3, 1, "D5"),
        (2, 0, .5, "Bb4"), (2, .5, .5, "D5"), (2, 1, .5, "F5"), (2, 1.5, 1, "G5"), (2, 2.5, .5, "F5"), (2, 3, .5, "D5"), (2, 3.5, .5, "Bb4"),
        (3, 0, 1.5, "C5"), (3, 1.5, .5, "E5"), (3, 2, 1, "G5"), (3, 3, 1, "E5"),
        (4, 0, .5, "A5"), (4, .5, .5, "G5"), (4, 1, .5, "F5"), (4, 1.5, .5, "E5"), (4, 2, 1, "F5"), (4, 3, 1, "C5"),
        (5, 0, .5, "D5"), (5, .5, .5, "E5"), (5, 1, .5, "F5"), (5, 1.5, 1, "A5"), (5, 2.5, .5, "G5"), (5, 3, 1, "F5"),
        (6, 0, .5, "G5"), (6, .5, .5, "F5"), (6, 1, 1, "D5"), (6, 2, .5, "E5"), (6, 2.5, .5, "G5"), (6, 3, 1, "C6"),
    ]
    end_rest = [(7, 0, 2, "F5"), (7, 2.5, .5, "C5"), (7, 3, .5, "D5"), (7, 3.5, .5, "E5")]
    end_turn = [(7, 0, 2, "F5"), (7, 2, .5, "E5"), (7, 2.5, .5, "D5"), (7, 3, .5, "C5"), (7, 3.5, .5, "A4")]
    mB = [
        (0, 0, 1.5, "D5"), (0, 1.5, .5, "F5"), (0, 2, 2, "A5"),
        (1, 0, 1.5, "Db5"), (1, 1.5, .5, "F5"), (1, 2, 2, "G5"),
        (2, 0, 1, "E5"), (2, 1, .5, "G5"), (2, 1.5, .5, "A5"), (2, 2, 2, "C6"),
        (3, 0, 1, "A5"), (3, 1, .5, "F#5"), (3, 1.5, .5, "A5"), (3, 2, 1, "C6"), (3, 3, 1, "A5"),
        (4, 0, 1.5, "Bb5"), (4, 1.5, .5, "A5"), (4, 2, 1, "G5"), (4, 3, 1, "D5"),
        (5, 0, 1, "E5"), (5, 1, 1, "G5"), (5, 2, 1, "Bb5"), (5, 3, 1, "A5"),
        (6, 0, 1, "C6"), (6, 1, 1, "A5"), (6, 2, 1, "F#5"), (6, 3, 1, "A5"),
        (7, 0, 1, "G5"), (7, 1, 1, "F5"), (7, 2, 1, "E5"), (7, 3, .5, "C5"), (7, 3.5, .5, "D5"),
    ]
    melody = []
    for b, bt, d, n in mA + end_rest:
        melody.append(("mar", b, bt, d, N[n]))
    for b, bt, d, n in mA + end_rest:  # A': marimba + glockenspiel sparkle an octave up
        melody.append(("mar", b + 8, bt, d, N[n]))
        if bt in (0, 2) or d >= 1:
            melody.append(("glk", b + 8, bt, d, N[n] + 12))
    for b, bt, d, n in mB:
        melody.append(("flu", b + 16, bt, d, N[n]))
    for b, bt, d, n in mA + end_turn:
        melody.append(("mar", b + 24, bt, d, N[n]))
        if (b + 24) >= 28:
            melody.append(("mar", b + 24, bt, d, N[n] - 4 if N[n] - 4 >= 64 else N[n] - 3))  # thirds below

    for inst, b, bt, d, m in melody:
        s = at(b * 4 + bt)
        if inst == "mar":
            place(mus, marimba(m, d * beat, 0.9), s, pan=-0.15, gain=0.42)
        elif inst == "glk":
            place(mus, glock(m, d * beat), s, pan=0.3, gain=0.16)
        else:
            place(mus, flute(m, d * beat, 0.9), s, pan=-0.1, gain=0.4)

    # Rhodes comping: hit on 1 (dotted quarter), the and of 2, and 4 (short)
    for h, ch in enumerate(halves):
        b0 = h * 2
        tones = CH[ch]
        hits = [(0, 1.0, 0.9), (1.5, 0.45, 0.7)] if h % 2 == 0 else [(0, 0.45, 0.6), (1, 0.9, 0.75)]
        for off, d, v in hits:
            for k, m in enumerate(tones):
                place(mus, rhodes(m + 12 if m < 52 else m, d * beat, v), at(b0 + off) + k * 40, pan=0.25, gain=0.13)

    # bass: root on 1, fifth on the and of 2, approach note into the next chord
    for h, ch in enumerate(halves):
        b0 = h * 2
        root = ROOT[ch] - 12 if ROOT[ch] >= 48 else ROOT[ch]
        nxt = ROOT[halves[(h + 1) % len(halves)]]
        nxt = nxt - 12 if nxt >= 48 else nxt
        place(mus, bass(root, 1.2 * beat), at(b0), gain=0.3)
        if nxt != root:
            place(mus, bass(nxt - 1 if nxt > root else nxt + 1, 0.4 * beat, 0.8), at(b0 + 1.5), gain=0.26)
        else:
            place(mus, bass(root + 7, 0.4 * beat, 0.8), at(b0 + 1.5), gain=0.26)

    # drums
    for bar in range(bars):
        b0 = bar * 4
        quiet = bar < 1
        place(mus, kick(0.9), at(b0), gain=0.33)
        place(mus, kick(0.6), at(b0 + 2.5), gain=0.26)
        if not quiet:
            for k in (1, 3):
                place(mus, rim(0.9), at(b0 + k), pan=0.15, gain=0.3)
        for e in range(8):
            place(mus, shaker(0.9 if e % 2 else 0.6), at(b0 + e * 0.5), pan=0.45, gain=0.5)
        for e in range(4):
            place(mus, hat(0.6), at(b0 + e + 0.5), pan=-0.35, gain=0.3)
        if bar % 8 == 7:  # little fill
            for k, off in enumerate((3, 3.25, 3.5, 3.75)):
                place(mus, snare(0.4 + 0.15 * k), at(b0 + off), pan=0.1, gain=0.22)

    out = reverb(mus, secs=1.5, wet=0.28, circular=True)
    return normalise(soft_clip(out * 1.1, 1.2), 0.85)


# ----------------------------------------------------------- music: alley

def alley_groove():
    bpm = 98.0
    beat = 60.0 / bpm
    prog = ["Dm9", "Dm9", "G13", "G13", "Dm9", "Dm9", "G13", "G13",
            "Bbmaj7", "Bbmaj7", "A7", "A7", "Dm9", "Dm9", "Em7b5", "A7"]  # chord per bar
    bars = len(prog) * 2
    L = int(bars * 4 * beat * SR)
    mus = np.zeros((L, 2))

    def at(b):
        frac = b - np.floor(b)
        if abs(frac - 0.5) < 1e-6:
            b += 0.05
        return int(b * beat * SR)

    for bar in range(bars):
        ch = prog[bar % len(prog)]
        b0 = bar * 4
        tones = CH[ch]
        # Rhodes: off-beat stabs
        for off, d in ((0.5, 0.4), (1.5, 0.3), (2.5, 0.8)):
            for k, m in enumerate(tones):
                place(mus, rhodes(m + 12 if m < 50 else m, d * beat, 0.7), at(b0 + off) + k * 30, pan=0.2, gain=0.11)
        # slap-ish bass: root, octave pops
        r = ROOT[ch] - 12 if ROOT[ch] >= 48 else ROOT[ch]
        for off, m, d, v in ((0, r, 0.7, 1), (0.75, r, 0.2, 0.6), (1.5, r + 12, 0.25, 0.8), (2, r + 7, 0.5, 0.8),
                             (3, r + 10, 0.4, 0.7), (3.5, r + 12, 0.25, 0.8)):
            place(mus, bass(m, d * beat, v, slap=True), at(b0 + off), gain=0.28)
        # drums: kick 1 + and of 2, snare 2 and 4, closed hats in eighths
        place(mus, kick(0.9), at(b0), gain=0.3)
        place(mus, kick(0.7), at(b0 + 1.5), gain=0.26)
        place(mus, kick(0.6), at(b0 + 2.75), gain=0.22)
        for k in (1, 3):
            place(mus, snare(0.8), at(b0 + k), pan=0.1, gain=0.3)
        for e in range(8):
            place(mus, hat(0.8 if e % 2 else 0.5, open_=(e == 7 and bar % 2 == 1)), at(b0 + e * 0.5), pan=-0.3, gain=0.28)
    # vibraphone hook every other 8 bars
    hook = [(0, 0, 1.5, 74), (0, 1.5, .5, 77), (0, 2, 1, 81), (0, 3, .5, 79), (0, 3.5, .5, 77),
            (1, 0, 2, 76), (1, 2.5, .5, 74), (1, 3, 1, 72),
            (2, 0, 1.5, 74), (2, 1.5, .5, 77), (2, 2, 1, 81), (2, 3, 1, 84),
            (3, 0, 3, 83)]
    for rep in (0, 4, 16, 20):
        for b, bt, d, m in hook:
            place(mus, vibes(m, d * beat), at((rep + b) * 4 + bt), pan=-0.2, gain=0.3)
    out = reverb(mus, secs=1.2, wet=0.2, circular=True)
    return normalise(soft_clip(out * 1.1, 1.2), 0.85)


# ------------------------------------------------------------------- crowd

def voice_babble(secs, voices=48, vowel_mix=True):
    """Many people talking: syllable-modulated, formant-shaped noise + buzz."""
    L = int(secs * SR)
    out = np.zeros((L, 2))
    t = np.arange(L) / SR
    for v in range(voices):
        f0 = rng.uniform(95, 260)
        # syllables: smooth random gating at 3-6 Hz with pauses
        rate = rng.uniform(3, 6)
        gate = np.zeros(L)
        pos = int(rng.uniform(0, SR))
        while pos < L:
            dur = int(SR / rate * rng.uniform(0.6, 1.3))
            if rng.random() < 0.8:
                seg = np.sin(np.linspace(0, np.pi, dur)) ** 2 * rng.uniform(0.5, 1)
                end = min(L, pos + dur)
                gate[pos:end] += seg[: end - pos]
            pos += dur + (int(rng.uniform(0.3, 1.5) * SR) if rng.random() < 0.12 else 0)
        buzz_phase = 2 * np.pi * np.cumsum(f0 * (1 + 0.05 * np.sin(2 * np.pi * 0.7 * t + v))) / SR
        buzz = np.sign(np.sin(buzz_phase)) * 0.3 + np.sin(buzz_phase)
        src = buzz * 0.5 + rng.standard_normal(L) * 0.6
        F1, F2 = rng.uniform(350, 800), rng.uniform(900, 2200)
        sig = spectral_filter(src * gate, formants([(F1, 120, 1.0), (F2, 200, 0.6), (2800, 400, 0.2)]))
        place(out, sig, 0, pan=rng.uniform(-0.9, 0.9), gain=1.0 / np.sqrt(voices))
    return out


def loopify(x, fade_secs=1.5):
    """Crossfade the end into the start so the sound loops without a seam."""
    n = int(fade_secs * SR)
    head = x[:n].copy()
    tail = x[-n:].copy()
    w = np.linspace(0, 1, n)[:, None]
    x = x[:-n].copy()
    x[:n] = head * w + tail * (1 - w)
    return x


def crowd_murmur():
    secs = 24
    babble = voice_babble(secs + 1.5, voices=60)
    # distant big-room wash: low pink-ish noise
    L = len(babble)
    wash = spectral_filter(rng.standard_normal(L), lambda f: 1 / np.sqrt(np.maximum(f, 30)) * bandpass(80, 2500)(f))
    wash2 = spectral_filter(rng.standard_normal(L), lambda f: 1 / np.sqrt(np.maximum(f, 30)) * bandpass(80, 2500)(f))
    room = np.stack([wash, wash2], 1)
    room = room / np.max(np.abs(room)) * 0.35
    out = reverb(babble * 0.9 + room, secs=2.2, wet=0.45, damp=4000)[:L]
    return normalise(loopify(out), 0.6)


def clap(n_ms=None):
    n = int((n_ms or rng.uniform(6, 14)) / 1000 * SR)
    t = np.arange(n) / SR
    c = rng.uniform(900, 2600)
    return spectral_filter(rng.standard_normal(n), bandpass(c * 0.6, c * 2.2)) * np.exp(-t * rng.uniform(180, 320))


def applause(secs=4.0, peak_rate=900, shape=None):
    L = int(secs * SR)
    out = np.zeros((L, 2))
    t = np.linspace(0, 1, L)
    dens = shape(t) if shape else np.clip(t * 6, 0, 1) * np.clip((1 - t) * 1.8, 0, 1)
    # Poisson claps following the density curve
    expected = peak_rate * secs
    times = np.sort(rng.uniform(0, 1, int(expected * 1.3)))
    keep = rng.uniform(0, 1, len(times)) < np.interp(times, t, dens)
    for tt in times[keep]:
        place(out, clap(), int(tt * (L - 2000)), pan=rng.uniform(-1, 1), gain=rng.uniform(0.25, 0.6))
    return reverb(out, secs=1.8, wet=0.4, damp=5000)


def crowd_vowel(secs, vowel, f0_curve, env_curve, voices=40):
    """Crowd shout of a vowel ('ah' cheer, 'oh' groan): pitch & level over 0..1."""
    L = int(secs * SR)
    out = np.zeros((L, 2))
    t = np.linspace(0, 1, L)
    F = {"ah": [(800, 110, 1.0), (1200, 150, 0.7), (2600, 300, 0.25)],
         "ey": [(500, 100, 1.0), (1900, 220, 0.6), (2700, 300, 0.25)],
         "oh": [(450, 90, 1.0), (800, 120, 0.6), (2500, 300, 0.12)]}[vowel]
    for v in range(voices):
        base = rng.uniform(140, 320)
        jitter = 1 + 0.03 * np.sin(2 * np.pi * rng.uniform(4, 7) * t * secs + v)
        f0 = base * f0_curve(t) * jitter
        ph = 2 * np.pi * np.cumsum(f0) / SR
        src = np.sign(np.sin(ph)) * 0.25 + np.sin(ph) + rng.standard_normal(L) * 0.35
        delay = rng.uniform(0, 0.12)
        e = env_curve(np.clip(t - delay / secs, 0, 1)) * rng.uniform(0.6, 1)
        shift = rng.uniform(0.9, 1.15)
        sig = spectral_filter(src * e, formants([(c * shift, bw, g) for c, bw, g in F]))
        place(out, sig, 0, pan=rng.uniform(-0.9, 0.9), gain=1.0 / np.sqrt(voices))
    return out


def cheer():
    secs = 4.2
    up = lambda t: 1 + 0.25 * np.clip(t * 4, 0, 1) - 0.1 * t
    env = lambda t: np.clip(t * 10, 0, 1) * np.exp(-np.maximum(t - 0.25, 0) * 2.2)
    yay = crowd_vowel(secs, "ey", up, env, voices=36) + 0.8 * crowd_vowel(secs, "ah", up, env, voices=30)
    clapping = applause(secs, peak_rate=700, shape=lambda t: np.clip((t - 0.08) * 6, 0, 1) * np.clip((1 - t) * 1.6, 0, 1))
    out = reverb(yay, secs=2.0, wet=0.4, damp=4500)[: len(clapping)] * 0.9 + clapping * 0.8
    return normalise(out, 0.8)


def groan():
    secs = 2.6
    fall = lambda t: 1.15 - 0.3 * t
    env = lambda t: np.clip(t * 6, 0, 1) * np.exp(-np.maximum(t - 0.3, 0) * 2.6)
    out = reverb(crowd_vowel(secs, "oh", fall, env, voices=34), secs=1.8, wet=0.4, damp=3500)
    return normalise(out, 0.7)


def applause_one():
    return normalise(applause(3.4, peak_rate=650), 0.75)


def park_ambience():
    secs = 26
    L = int((secs + 1.5) * SR)
    out = np.zeros((L, 2))
    t = np.arange(L) / SR
    # soft breeze: slowly swelling filtered noise
    for ch in range(2):
        b = spectral_filter(rng.standard_normal(L), bandpass(150, 1400))
        swell = 0.55 + 0.45 * np.sin(2 * np.pi * (0.05 + 0.02 * ch) * t + ch) * np.sin(2 * np.pi * 0.013 * t)
        out[:, ch] += b / np.max(np.abs(b)) * 0.12 * swell
    # birds: a few species of chirps and trills
    species = [(3200, 5200, 0.07, 2), (2400, 3600, 0.12, 1), (4200, 6800, 0.04, 6), (1800, 2600, 0.2, 1)]
    pos = 0.0
    while pos < secs:
        lo, hi, dur, reps = species[rng.integers(len(species))]
        pan = rng.uniform(-0.9, 0.9)
        g = rng.uniform(0.04, 0.12)
        for r in range(int(reps * rng.uniform(1, 3))):
            n = int(dur * SR)
            tt = np.arange(n) / SR
            f = lo + (hi - lo) * (np.sin(np.pi * tt / dur) if rng.random() < 0.5 else tt / dur)
            f = f * (1 + 0.06 * np.sin(2 * np.pi * rng.uniform(30, 70) * tt))
            s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * tt / dur) ** 2
            place(out, s, int((pos + r * dur * 1.4) * SR) % L, pan=pan, gain=g)
        pos += rng.uniform(0.4, 2.2)
    out = reverb(out, secs=1.0, wet=0.25, damp=7000)[:L]
    return normalise(loopify(out), 0.5)


def main():
    dest = sys.argv[1] if len(sys.argv) > 1 else "godot_project/assets/audio"
    os.makedirs(dest, exist_ok=True)
    only = set(sys.argv[2:])
    jobs = {
        "menu_theme": menu_theme, "alley_groove": alley_groove, "crowd_murmur": crowd_murmur,
        "cheer": cheer, "applause": applause_one, "groan": groan, "park_ambience": park_ambience,
    }
    for name, fn in jobs.items():
        if only and name not in only:
            continue
        write_ogg(os.path.join(dest, name + ".ogg"), fn(), quality=5 if name in ("menu_theme", "alley_groove") else 3)


if __name__ == "__main__":
    main()
