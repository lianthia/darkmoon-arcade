"""Sounds of the New Year window (media/newyear): a rocket's whistle and its burst.

    python tools/gen_newyear.py
"""
import pathlib
import subprocess
import tempfile
import wave

import numpy as np

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "DarkmoonArcade" / "media" / "newyear"
RATE = 44100
RNG = np.random.default_rng(1)


def write_ogg(sig, name, gain):
    sig = sig / (np.abs(sig).max() + 1e-9) * gain
    pcm = (sig * 32767).astype(np.int16)
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        path = pathlib.Path(tmp) / "x.wav"
        with wave.open(str(path), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(path), "-c:a", "libvorbis", "-q:a", "5",
                        str(OUT / f"{name}.ogg")], check=True)


def lowpass(x, k):
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += k * (x[i] - acc)
        y[i] = acc
    return y


def main():
    # Launch: a soft rising whistle with a little hiss.
    n = int(RATE * 0.6)
    t = np.arange(n) / RATE
    f = 900 + 1400 * (t / t[-1])
    whistle = np.sin(2 * np.pi * np.cumsum(f) / RATE) * 0.25
    hiss = lowpass(RNG.standard_normal(n), 0.15) * 0.6
    env = np.minimum(1, t / 0.05) * np.exp(-t / 0.35)
    write_ogg((whistle + hiss) * env, "launch", 0.25)
    # Burst: a dull boom and a short crackle.
    n = int(RATE * 1.1)
    t = np.arange(n) / RATE
    boom = lowpass(RNG.standard_normal(n), 0.03) * np.exp(-t / 0.18) * 3
    crackle = np.zeros(n)
    for _ in range(40):
        start = int(RNG.uniform(0.08, 0.8) * RATE)
        length = int(RATE * 0.006)
        crackle[start:start + length] += RNG.standard_normal(length) * RNG.uniform(0.3, 1.0)
    crackle *= np.exp(-t / 0.5)
    write_ogg(boom + crackle * 0.5, "burst", 0.45)
    print("ok")


if __name__ == "__main__":
    main()
