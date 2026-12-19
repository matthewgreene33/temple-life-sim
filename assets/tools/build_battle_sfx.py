#!/usr/bin/env python3
"""Synthesizes the battle sound effects into assets/generated/sfx/*.wav (mono, 22050 Hz, 16-bit).

All made from noise, sines and inharmonic partials, so there is nothing to license:
  whoosh_in  the camera closes in: a swelling rush with a deep cinematic thump
  swing      a blade or fist cutting the air
  hit        a body blow: low thud and a slap
  clang      steel on steel (block, deflect, disarm)
  crit       a crushing hit with a ringing bronze tail
  sever      a wet cut with a high ring
  dodge      a quick airy brush
  ready      your qi is full: a small bell
  gong       the fight begins (a bronze gong swell)
Run:  python3 assets/tools/build_battle_sfx.py
"""
import os, wave
import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "generated", "sfx")
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(sec * RATE)) / RATE


def env(n, a, d, curve=4.0):
    x = np.arange(n) / RATE
    up = np.clip(x / max(a, 1e-4), 0, 1)
    down = np.exp(-np.maximum(x - a, 0) * curve / max(d, 1e-4))
    return up * down


def lowpass(x, cutoff):
    # one-pole, cutoff may be an array (sweeps)
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1.0 - np.exp(-2 * np.pi * cutoff / RATE)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def noise(sec):
    return rng.standard_normal(int(sec * RATE))


def partials(sec, freqs, decays, amps):
    tt = t(sec)
    out = np.zeros_like(tt)
    for f, d, a in zip(freqs, decays, amps):
        out += a * np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.28)) * np.exp(-tt / d)
    return out


def thump(sec, f0, f1, decay):
    tt = t(sec)
    f = f1 + (f0 - f1) * np.exp(-tt * 18)
    ph = 2 * np.pi * np.cumsum(f) / RATE
    return np.sin(ph) * np.exp(-tt / decay)


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def save(name, x, peak=0.85):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    fade = min(len(x), int(0.01 * RATE))
    x[-fade:] *= np.linspace(1, 0, fade)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())


def main():
    os.makedirs(OUT, exist_ok=True)
    # whoosh_in: rising rush, then a deep thump
    n = noise(0.9)
    sweep = np.linspace(300, 2600, len(n)) ** 1.0
    rush = lowpass(n, sweep) * np.linspace(0, 1, len(n)) ** 2.2
    rush[int(0.55 * RATE):] *= np.exp(-np.arange(len(rush) - int(0.55 * RATE)) / RATE * 14)
    boom = np.concatenate([np.zeros(int(0.5 * RATE)), thump(0.8, 120, 38, 0.35) * 1.6])
    save("whoosh_in", mix(rush * 0.6, boom))
    # swing: fast band sweep
    n = noise(0.28)
    sw = lowpass(highpass(n, 500), np.linspace(1200, 5200, len(n))) * env(len(n), 0.09, 0.12, 5)
    save("swing", sw, 0.7)
    # dodge: soft brush
    n = noise(0.22)
    save("dodge", lowpass(highpass(n, 900), 3000) * env(len(n), 0.05, 0.12, 5), 0.5)
    # hit: thud + slap
    slap = highpass(noise(0.12), 800) * env(int(0.12 * RATE), 0.002, 0.05, 6)
    save("hit", mix(thump(0.45, 180, 55, 0.12) * 1.3, slap * 0.6))
    # clang: steel partials
    cl = partials(1.1, [1180, 1712, 2390, 3105, 4210, 5470], [0.5, 0.35, 0.28, 0.2, 0.12, 0.08], [1, 0.8, 0.6, 0.5, 0.35, 0.25])
    tick = highpass(noise(0.03), 2000)
    save("clang", mix(cl * env(len(cl), 0.001, 1.0, 2.5), tick * 0.8))
    # crit: heavy thump, crack, bronze tail
    crack = highpass(noise(0.2), 1500) * env(int(0.2 * RATE), 0.001, 0.08, 6)
    bronze = partials(1.6, [220, 331, 452, 590, 873], [0.9, 0.7, 0.5, 0.4, 0.3], [1, 0.7, 0.5, 0.4, 0.3])
    save("crit", mix(thump(0.7, 160, 42, 0.22) * 1.8, crack * 0.9, bronze * 0.45))
    # sever: wet cut + high ring
    cut = lowpass(highpass(noise(0.35), 400), 2400) * env(int(0.35 * RATE), 0.004, 0.25, 4)
    ring = partials(1.2, [2630, 3940, 5210], [0.6, 0.4, 0.3], [0.6, 0.4, 0.3])
    save("sever", mix(cut, ring * 0.5, thump(0.4, 140, 60, 0.15)))
    # ready: little bell
    save("ready", partials(0.9, [1568, 3920, 4700], [0.35, 0.18, 0.12], [1, 0.4, 0.25]) * env(int(0.9 * RATE), 0.002, 0.9, 2), 0.45)
    # gong: slow bloom of inharmonic partials with a shimmer
    g = partials(3.2, [98, 147, 196, 262, 349, 471, 618], [2.6, 2.2, 1.8, 1.4, 1.1, 0.9, 0.7], [1, 0.6, 0.7, 0.5, 0.4, 0.3, 0.25])
    bloom = env(len(g), 0.25, 3.0, 2)
    save("gong", mix(g * bloom, thump(1.0, 90, 50, 0.4) * 0.8))


if __name__ == "__main__":
    main()
