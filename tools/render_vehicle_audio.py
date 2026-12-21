"""Render the EV's original mono loops offline with NumPy and SciPy."""

from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

OUT = Path(__file__).resolve().parents[1] / "assets/audio/vehicle"
RATE = 44100
TAU = 2 * np.pi
rng = np.random.default_rng(2084)


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def noise(t, low, high):
    band = butter(2, [low, high], btype="bandpass", fs=RATE, output="sos")
    samples = sosfilt(band, rng.standard_normal(t.size))
    return samples / samples.std()


def save(name, samples, crossfade=True, transient=False):
    # Keep the tail through the seam. Equal-power fade into the uncorrelated head.
    if crossfade:
        n = round(0.25 * RATE)
        angle = np.linspace(0, np.pi / 2, n)
        samples[:n] = samples[:n] * np.sin(angle) + samples[-n:] * np.cos(angle)
        samples = samples[:-n]
    samples *= 0.94 / np.abs(samples).max() if transient else 0.17 / samples.std()
    assert np.abs(samples).max() < 0.98
    wavfile.write(OUT / f"{name}.wav", RATE, np.rint(samples * 32767).astype("<i2"))


def motor():
    # Rotor, pole pairs and gear mesh. Integral cycles over the loop, no rev cuts.
    t = clock(3)
    phase = TAU * t * 92 + 0.04 * np.sin(TAU * t * 7)
    body = np.sin(phase) + 0.42 * np.sin(2 * phase + 0.6)
    body += 0.21 * np.sin(3 * phase) + 0.16 * np.sin(4 * phase)
    body += 0.3 * np.sin(phase * 0.5 + np.sin(phase) * 0.28)
    save("rotor", np.tanh(body), crossfade=False)
    mesh = np.sin(phase * 4 + 0.37 * np.sin(phase))
    mesh += 0.44 * np.sin(phase * 8) + 0.21 * np.sin(phase * 13)
    mesh += 0.31 * np.sin(phase * 6 + 0.83 * np.sin(TAU * t * 3))
    save("inverter", mesh, crossfade=False)


def rubber():
    t = clock(7.25)
    # Asphalt rumble, cavity resonance, tread blocks and high-speed air.
    road = noise(t, 42, 135) + 0.42 * noise(t, 197, 226)
    road += 0.63 * noise(t, 320, 930) + 0.39 * noise(t, 1450, 8300)
    road *= 1 + 0.09 * noise(t, 2, 17)
    save("rolling", np.tanh(0.39 * road))

    # The rough scrape starts before the higher pitched stick-slip modes sing.
    scrub = noise(t, 260, 640) + 0.74 * noise(t, 690, 1900) + 0.46 * noise(t, 2600, 6700)
    save("scrub", np.tanh(scrub * (0.43 + 0.11 * noise(t, 12, 66))))
    slide = 0.21 * noise(t, 540, 3500)
    for hz, gain in [(808, 1), (983, 0.65), (1252, 0.33)]:
        pitch = hz * (1 + 0.026 * noise(t, 1, 8) + 0.013 * noise(t, 20, 110))
        phase = TAU * np.cumsum(pitch) / RATE
        partials = np.sin(phase) + 0.35 * np.sin(2 * phase) + 0.16 * np.sin(3 * phase)
        slide += gain * partials * (1 + 0.38 * noise(t, 2, 25))
    save("slide", np.tanh(0.58 * slide))


def spray():
    t = clock(5.25)
    spray = noise(t, 130, 440) + 0.82 * noise(t, 1000, 3600) + noise(t, 3500, 12800)
    spray *= 0.74 + 0.12 * noise(t, 4, 37)
    # Droplets hitting the wheel arch and tiny collapsing bubbles in the sheet.
    u = clock(0.048)
    for start in rng.integers(0, len(t) - len(u), 3700):
        ring = np.sin(TAU * rng.uniform(470, 5100) * u * (1 + 8 * u))
        hit = (rng.standard_normal(len(u)) + ring) * np.exp(-u / rng.uniform(0.001, 0.007))
        spray[start:start + len(u)] += rng.uniform(0.15, 1.35) * hit
    save("spray", np.tanh(0.29 * spray))

    # A displaced bow wave slaps the arch, then breaks into a trail of drops.
    t = clock(0.55)
    burst = 1.3 * noise(t, 68, 280) * np.exp(-t / 0.085)
    burst += noise(t, 380, 1700) * np.exp(-t / 0.135)
    burst += noise(t, 2700, 10400) * np.exp(-t / 0.112)
    for start in rng.integers(0, len(t) - len(u), 240):
        bubble = np.sin(TAU * rng.uniform(310, 2100) * u * (1 + 10 * u))
        drop = (0.6 * rng.standard_normal(len(u)) + bubble) * np.exp(-u / 0.006)
        burst[start:start + len(u)] += drop * np.exp(-t[start] / 0.16)
    envelope = np.minimum(1, t * 16) * np.minimum(1, (0.55 - t) * 20)
    save("splash", np.tanh(burst * 0.48) * envelope, crossfade=False, transient=True)


def alarm():
    # A latch strike and two short, detuned horn pulses.
    t = clock(1.1)
    sound = noise(t, 500, 5200) * np.exp(-t / 0.011) * 0.2
    for start in (0.11, 0.52):
        u = np.maximum(0, t - start)
        envelope = (1 - np.exp(-u / 0.008)) * np.exp(-np.maximum(0, u - 0.19) / 0.046)
        for hz in (418, 524):
            phase = TAU * hz * (u - 0.0012 * (1 - np.exp(-u / 0.03)))
            sound += envelope * (np.sin(phase) + 0.36 * np.sin(3 * phase)) * 0.31
    save("alarm", sound, crossfade=False, transient=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    alarm()
    rng = np.random.default_rng(2084)
    motor()
    rubber()
    spray()
