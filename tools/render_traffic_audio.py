"""Synthesize mono pass-by layers offline. Same dependencies as render_street_audio."""

import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.signal import butter, sosfilt

from render_street_audio import RATE, TAU, add, clock, noise, save


def loop(name, samples, peak=0.56):
    n = len(clock(0.25))
    mix = np.linspace(0, np.pi / 2, n)
    samples[:n] = samples[:n] * np.sin(mix) + samples[-n:] * np.cos(mix)
    save("traffic/" + name, np.tanh(samples[:-n] * 0.33), peak)


def road(name, body, tread):
    t = clock(7.25)
    # Airborne tread noise at the curb, not suspension transmitted into the cabin.
    tire = 0.35 * noise(t.size, body, body * 1.8) + 0.58 * noise(t.size, 410, 1050)
    tire += 0.48 * noise(t.size, tread, tread * 2.4) + 0.21 * noise(t.size, 2300, 5600)
    # Smooth short pressure bursts without flattening the slower road texture.
    power = gaussian_filter1d(tire ** 2, RATE * 0.021, radius=round(RATE * 0.05))
    tire /= np.sqrt(0.12 + power)
    tire *= 1 + 0.045 * noise(t.size, 0.4, 2)
    tire = sosfilt(butter(4, 255, "highpass", fs=RATE, output="sos"), tire)
    loop(name, tire, peak=0.31)


def wake():
    t = clock(5.25)
    air = noise(t.size, 540, 1200) + 0.58 * noise(t.size, 1700, 4900)
    air += 0.28 * noise(t.size, 5500, 9200)
    loop("wake", air * (1 + 0.14 * noise(t.size, 2, 12)))


def rail():
    t = clock(9.25)
    steel = noise(t.size, 57, 168) + 0.35 * noise(t.size, 385, 465)
    u = clock(0.42)
    for at in np.arange(0.42, 9, 2.25):
        for delay in (0, 0.35, 1.42, 1.77):
            ring = sum(np.sin(TAU * hz * u) for hz in (257, 685, 1021))
            joint = 0.72 * ring * np.exp(-u * 13) + 3 * noise(u.size, 110, 1300) * np.exp(-u * 42)
            add(steel, at + delay, joint)
    loop("rail", steel)


if __name__ == "__main__":
    road("hatch", 340, 1120)
    road("coupe", 255, 840)
    wake()
    rail()
