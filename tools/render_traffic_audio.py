"""Synthesize mono pass-by layers offline. Same dependencies as render_street_audio."""

import numpy as np

from render_street_audio import TAU, add, clock, noise, rng, save


def loop(name, samples):
    n = len(clock(0.25))
    mix = np.linspace(0, np.pi / 2, n)
    samples[:n] = samples[:n] * np.sin(mix) + samples[-n:] * np.cos(mix)
    save("traffic/" + name, np.tanh(samples[:-n] * 0.33), 0.56)


def road(name, body, tread):
    t = clock(7.25)
    # Broad suspension resonances, tire cavity and tread on uneven asphalt.
    tire = noise(t.size, body, body * 1.9) + 0.5 * noise(t.size, body * 3.1, body * 3.7)
    tire *= 1 + 0.12 * noise(t.size, 0.6, 5)
    tire += 0.41 * noise(t.size, 330, 830) + 0.27 * noise(t.size, tread, tread * 1.4)
    loop(name, tire)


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
    road("hatch", 77, 1020)
    road("coupe", 49, 805)
    wake()
    rail()
