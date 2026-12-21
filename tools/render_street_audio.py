#!/usr/bin/env python3
"""Render the street's original loop stems offline (NumPy, SciPy, ffmpeg with libvorbis)."""

import subprocess
from pathlib import Path

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

OUT = Path(__file__).resolve().parents[1] / "assets/audio"
RATE = 44100
TAU = np.pi * 2
rng = np.random.default_rng(2084)


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def noise(length, low, high):
    band = butter(2, [low, high], btype="bandpass", fs=RATE, output="sos")
    samples = sosfilt(band, rng.standard_normal(length))
    return samples / samples.std()


def add(track, start, samples):
    """Wrap tails around the loop boundary, including echoes and reverb."""
    start = round(start * RATE) % len(track)
    split = min(len(track) - start, len(samples))
    track[start:start + split] += samples[:split]
    track[:len(samples) - split] += samples[split:]


def reflections(dry, decay):
    t = clock(6 * decay)
    impulse = noise(len(t), 180, 4500) * np.exp(-t / decay)
    impulse *= 0.32 / np.linalg.norm(impulse)
    wet = fftconvolve(dry, impulse)
    return dry + wet[:len(dry)] + np.pad(wet[len(dry):], (0, 2 * len(dry) - len(wet)))


def save(name, mix, peak):
    mix = np.asarray(mix).T
    mix *= peak / np.max(np.abs(mix))
    channels = 1 if mix.ndim == 1 else mix.shape[1]
    subprocess.run([
        "ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac",
        str(channels), "-i", "-", "-c:a", "libvorbis", "-q:a", "5", str(OUT / (name + ".ogg")),
    ], input=mix.astype("<f4").tobytes(), check=True)
    print(name, "RMS dB", round(10 * np.log10(np.mean(mix ** 2)), 1))


def rain(covered):
    seconds = 13 if covered else 17
    t = clock(seconds)
    wind = 1 + 0.09 * np.sin(TAU * t * 3 / seconds) + 0.05 * np.sin(TAU * t * 7 / seconds)
    stereo = np.zeros((2, len(t)))
    for channel in stereo:
        channel += wind * (noise(len(t), 180, 1150) * 0.44
                           + noise(len(t), 720, 3300 if covered else 11500) * (0.2 if covered else 0.6))
        # Near impacts: scattered spray on asphalt vs. flexing metal overhead.
        for _ in range(seconds * (82 if covered else 320)):
            u = clock(0.09)
            hit = rng.standard_normal(len(u)) * np.exp(-u / rng.uniform(0.001, 0.005))
            if covered:
                f = rng.uniform(0.96, 1.04)
                hit *= 0.62
                for mode in (237, 443, 749, 1238):
                    hit += rng.uniform(-1, 1) * np.sin(TAU * mode * f * u) * np.exp(-u / 0.013)
            else:
                hit += np.sin(TAU * rng.uniform(1400, 7800) * u) * np.exp(-u / 0.0018)
            add(channel, rng.uniform(0, seconds), hit * rng.uniform(0.1, 1) ** 2 * 3.2)
    # A bubble rings upward as a drop lands. Share these transients across ears.
    for _ in range(seconds * 2):
        u = clock(0.08)
        f = rng.uniform(600, 2600)
        drip = np.sin(TAU * f * u * (1 + 14 * u)) * np.exp(-u / 0.007)
        at, pan = rng.uniform(0, seconds), rng.uniform(-0.9, 0.9)
        for side, channel in zip((-1, 1), stereo):
            add(channel, at + side * pan * 0.0003, drip * (1 - side * pan) * 0.56)
    save("canopy" if covered else "pavement", np.tanh(stereo * 0.24), 0.48)


def bay():
    t = clock(41)
    stereo = np.zeros((2, len(t)))
    rumble = noise(len(t), 42, 180)
    for side, channel in zip((-1, 1), stereo):
        channel += rumble * 0.6 + noise(len(t), 100, 390) * 0.34
        for at, direction in [(5, 1), (14, -1), (17, -1), (32, 1)]:
            # Distant wet tires crossing the street.
            u = clock(9) - 4.5
            rush = noise(len(u), 230, 2400) + noise(len(u), 85, 400) * 1.5
            pan = 1 + side * direction * 0.65 * np.tanh(u)
            add(channel, at, rush * pan * np.cos(u * np.pi / 9) ** 2 / (1 + 0.85 * u ** 2))
        for at, f in [(24, 112), (27, 95)]:
            u = clock(2.8)
            horn = sum(np.sin(TAU * u * f * i + side * 0.25) / i for i in range(1, 6))
            add(channel, at, horn * np.sin(np.pi * u / 2.8) ** 2 * 1.45)
    save("bay", stereo, 0.51)


def bell():
    track = np.zeros_like(clock(37))
    t = clock(3.4)
    modes = [(422, 0.26, 0.48), (828, 0.78, 0.55), (1037, 0.31, 0.42), (1539, 0.56, 0.36),
             (1850, 0.44, 0.24), (2465, 0.23, 0.21), (3298, 0.18, 0.09), (4830, 0.21, 0.045)]
    for at, strength in [(1.2, 1), (1.59, 0.78), (12, 0.85), (22, 0.73), (22.33, 1), (23.01, 0.84)]:
        hit = noise(len(t), 700, 9300) * np.exp(-t / 0.012) * 0.58
        for f, level, decay in modes:
            # Each slightly split mode beats against itself as the brass rings out.
            pair = np.sin(TAU * t * f) + 0.46 * np.sin(TAU * t * (f + rng.uniform(2, 6)))
            hit += level * pair * np.exp(-t / decay)
        hit *= strength * (1 - np.exp(-t / 0.0008))
        for delay, gain in [(0, 1), (0.067, 0.22), (0.124, 0.16), (0.237, 0.12), (0.395, 0.06)]:
            add(track, at + delay, hit * gain)
    save("grip_bell", reflections(track, 0.43), 0.83)


def rooftop():
    # 16 bars of original house music at 120 BPM. Keep the bass audible on small speakers.
    mix = np.zeros_like(clock(32))
    synth = np.zeros_like(mix)
    t = clock(0.48)
    kick = np.sin(TAU * (49 * t - 2.6 * np.exp(-t / 0.026))) * np.exp(-t / 0.118)
    kick *= 1 - np.exp(-t / 0.001)
    for beat in range(64):
        at = beat / 2
        add(mix, at, kick * 1.4)
        if beat % 2:
            clap = noise(len(t), 930, 5500) * np.exp(-t / 0.052)
            for delay in (0, 0.011, 0.018):
                add(mix, at + delay, clap * 0.116)
        for off, level in [(0.132, 0.038), (0.25, 0.15), (0.385, 0.05)]:
            hat = noise(len(t), 5800, 14000) * np.exp(-t / (level * 0.25))
            add(mix, at + off, hat * level)
    chords = [(38, (5, 9, 12, 16)), (34, (7, 11, 14, 16)),
              (41, (4, 11, 14, 19)), (36, (7, 10, 14, 17))]
    for bar in range(16):
        root, chord = chords[(bar // 2) % 4]
        hz = 440 * 2 ** ((root - 69) / 12)
        for step, semis in [(2, 0), (5, 12), (6, 0), (10, 0), (13, 7 if bar % 2 else 0), (15, 12)]:
            phase = TAU * hz * 2 ** (semis / 12) * t
            bass = np.sin(phase) + 0.42 * np.sin(2 * phase) + 0.17 * np.sin(3 * phase)
            env = (1 - np.exp(-t / 0.008)) * np.exp(-t / (0.085 if semis else 0.145))
            add(mix, bar * 2 + step / 8, bass * env * 0.78)
        for step in (3, 9, 14) if bar % 2 else (0, 6, 11):
            u = clock(1.6)
            pad = sum(np.sin(TAU * u * hz * detune * 2 ** (note / 12))
                      for note in chord for detune in (3.99, 4.01))
            pad *= (1 - np.exp(-u / 0.016)) * np.exp(-u / 0.245)
            add(synth, bar * 2 + step / 8, pad * 0.066)
        if bar >= 8:
            for step in (2, 7, 10):
                freq = hz * 8 * 2 ** (rng.choice(chord) / 12)
                pluck = np.sin(TAU * freq * t + np.exp(-24 * t) * 2 * np.sin(TAU * freq * 2 * t))
                add(synth, bar * 2 + step / 8, pluck * np.exp(-t / 0.083) * 0.165)
    synth += np.roll(synth, round(0.375 * RATE)) * 0.29
    save("rooftop", np.tanh(mix + reflections(synth, 0.32)), 0.71)


if __name__ == "__main__":
    rain(False)
    rain(True)
    bay()
    bell()
    rooftop()
