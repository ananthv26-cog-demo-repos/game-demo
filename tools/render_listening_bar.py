"""Original Breakwater records and bar Foley. Run separately from render_street_audio."""

import numpy as np

from render_street_audio import RATE, TAU, add, clock, noise, reflections, rng, save


def keys(note, decay, fm):
    t = clock(decay * 6)
    phase = TAU * 440 * 2 ** ((note - 69) / 12) * t
    tine = np.sin(phase * 2.003) * fm * np.exp(-t * 9)
    tone = np.sin(phase + tine) + 0.36 * np.sin(phase * 1.003)
    return tone * np.exp(-t / decay) * (1 - np.exp(-t * 170))


def record(title, bpm, chords, melody, swing):
    beat = 60 / bpm
    mix = np.zeros_like(clock(64 * beat))
    band = np.zeros_like(mix)
    t = clock(0.54)
    kick = np.sin(TAU * (52 * t - 2.5 * np.exp(-38 * t))) * np.exp(-10 * t)
    snare = np.sin(TAU * 188 * t) * np.exp(-34 * t)
    for bar in range(16):
        start = 4 * bar * beat
        root, *chord = chords[bar % 4]
        for i in range(8):
            at = start + beat * (i * 0.5 + swing * (i % 2))
            if i in ([0, 2, 4, 6] if not swing else [0, 3, 5]):
                add(mix, at, kick)
            if i in (2, 6):
                brush = noise(len(t), 780, 6900) * np.exp(-18 * t)
                add(mix, at + 0.014, snare * 0.32 + brush * 0.18)
            if bar % 8 != 7:
                hat = noise(len(t), 6500, 14200) * np.exp(-t * (30 if i % 2 else 95))
                add(mix, at, hat * rng.uniform(0.035, 0.085))
        for step, note in [(0, root), (1.75, root + 12), (2.5, root), (3.5, root + 7)]:
            add(mix, start + beat * step, keys(note, 0.2, 0.82) * 0.45)
        for step in ([0, 2.75] if swing else [0.5, 1.75, 3.25]):
            for n, note in enumerate(chord):
                add(band, start + beat * step + 0.015 * n, keys(note, 0.48, 0.9) * 0.14)
        if bar >= 2 and bar not in (7, 15):
            for i, note in enumerate(melody[bar % 2]):
                if note:
                    at = start + beat * (i / 2 + swing * (i % 2))
                    add(band, at, keys(note, 0.36, 2.2) * 0.24)
        if bar >= 8:
            for i in range(8):
                add(band, start + beat * i / 2, keys(chord[i % 3] + 12, 0.09, 1.7) * 0.08)
    band += np.roll(band, round(0.75 * beat * RATE)) * 0.28
    save(title, np.tanh(mix + reflections(band, 0.26)), 0.78)


def service():
    bed = np.zeros_like(clock(37))
    t = clock(0.9)
    for at in (0.5, 1.1, 5.1, 9, 13, 13.17, 19, 21, 25, 26.2, 33):
        ring = rng.uniform(970, 1520)
        glass = sum(np.sin(TAU * ring * h * t) * np.exp(-10 * h * t) for h in (1, 1.01, 2.4))
        thud = np.sin(TAU * 142 * t) * np.exp(-48 * t)
        add(bed, at, (glass * 0.21 + thud) * rng.uniform(0.5, 1))
    for at in (2, 14, 27):
        for i in range(16):
            ice = noise(len(t), 1600, 10400) * np.exp(-t * 27)
            add(bed, at + 0.149 * i + rng.uniform(0, 0.034), ice * (0.23 if i % 2 else 0.11))
        u = clock(2.25)
        pour = noise(len(u), 480, 6200) + 0.5 * np.sin(TAU * u * (360 + 95 * u))
        add(bed, at + 3.3, pour * np.sin(np.pi * u / 2.25) ** 0.5 * 0.067)
    save("bar_service", reflections(bed, 0.13), 0.77)


if __name__ == "__main__":
    record("fog_bank", 84,
           [(38, 53, 57, 60, 64), (31, 53, 59, 62, 64), (36, 52, 55, 59, 62), (33, 52, 55, 60, 64)],
           [(0, 76, 79, 0, 74, 0, 72, 74), (71, 0, 0, 69, 67, 0, 0, 0)], 0.095)
    record("blackout", 96,
           [(33, 55, 60, 64, 67), (29, 53, 57, 60, 64), (36, 55, 59, 62, 64), (31, 55, 59, 62, 69)],
           [(76, 0, 72, 0, 79, 81, 0, 76), (0, 72, 0, 69, 0, 0, 72, 74)], 0.033)
    record("last_bart", 128,
           [(35, 54, 57, 62, 66), (31, 54, 59, 62, 69), (28, 52, 55, 59, 62), (33, 52, 57, 61, 66)],
           [(78, 0, 78, 74, 0, 83, 0, 78), (0, 76, 73, 0, 69, 0, 73, 0)], 0)
    service()
