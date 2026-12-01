"""Makes the game's sound files (run it again after changing a source recording, or to roll new pops):

  - Cuts the source recordings in assets/sfx into one sound per file, in assets/sfx/cut:
      "Breaking Bones - Sound Effect for editing 4.mp3" -> crack_1.ogg ... (and Crack.mp3's crack)
      "Male Grunts Sound Effect.mp3"                   -> grunt_man_1.ogg ...
      "Female grunt  sound  Effects 4.mp3"             -> grunt_woman_1.ogg ...
    A sound is wherever the recording isn't silent; each is trimmed, faded at its ends and brought to
    the same peak level.
  - Synthesises joint pops and crackles into assets/sfx/made:
      pop_1.ogg ...      one cavitation pop (a knuckle): a click, a short ringing body, a soft thump
      crackle_1.ogg ...  a run of small pops and grit (a back going down the spine)

Needs numpy, scipy and ffmpeg (on the PATH). Usage: python tools/make_sounds.py [--seed N]
"""
import os
import subprocess
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

HERE = os.path.dirname(os.path.abspath(__file__))
SFX = os.path.normpath(os.path.join(HERE, "..", "assets", "sfx"))
CUT = os.path.join(SFX, "cut")
MADE = os.path.join(SFX, "made")
RATE = 44100

SOURCES = [                          # file, the name its sounds get, the quietest a sound is (dB below its peak),
    #                                    and how hard it's driven into saturation for punch (0: left as recorded)
    ("Breaking Bones - Sound Effect for editing 4.mp3", "crack", 40.0, 4.0),
    ("Crack.mp3", "crack", 40.0, 4.0),
    ("Male Grunts Sound Effect.mp3", "grunt_man", 40.0, 0.0),
    ("Female grunt  sound  Effects 4.mp3", "grunt_woman", 40.0, 0.0),
]
SILENT_GAP = 0.15                    # this long below the threshold ends a sound (seconds)
SHORTEST = 0.06                      # anything shorter is a blip, not a sound
PAD_BEFORE = 0.01                    # kept before the sound starts...
PAD_AFTER = 0.06                     # ...and after it ends (seconds)
FADE_IN = 0.003
FADE_OUT = 0.04
PEAK = 10 ** (-1.0 / 20)             # every sound's peak: -1 dB

POPS = 8
CRACKLES = 6


def read(path):
    """a recording as mono floats at RATE"""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def write(x, path):
    """a sound to .ogg (Vorbis), by way of a .wav"""
    tmp = path[:-4] + ".tmp.wav"
    wavfile.write(tmp, RATE, (np.clip(x, -1, 1) * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", "6", path], check=True)
    os.remove(tmp)


def finish(x):
    """faded at both ends, brought to PEAK"""
    x = x.copy()
    n_in, n_out = int(FADE_IN * RATE), int(FADE_OUT * RATE)
    x[:n_in] *= np.linspace(0, 1, n_in)
    x[-n_out:] *= np.linspace(1, 0, n_out)
    return x * (PEAK / max(np.abs(x).max(), 1e-9))


def sounds_in(x, below_db):
    """[start, end] (samples) of each stretch that isn't silent"""
    win = int(0.005 * RATE)
    env = np.sqrt(np.convolve(x * x, np.ones(win) / win, mode="same"))
    loud = env > env.max() * 10 ** (-below_db / 20)
    out, start, quiet = [], None, 0
    gap = int(SILENT_GAP * RATE)
    for i, on in enumerate(loud):
        if on:
            if start is None:
                start = i
            quiet = 0
        elif start is not None:
            quiet += 1
            if quiet >= gap:
                out.append([start, i - quiet])
                start = None
    if start is not None:
        out.append([start, len(x) - 1 - quiet])
    return [s for s in out if s[1] - s[0] >= SHORTEST * RATE]


def cut():
    os.makedirs(CUT, exist_ok=True)
    for f in os.listdir(CUT):
        if f.endswith(".ogg"):
            os.remove(os.path.join(CUT, f))
    counts = {}
    for name, as_name, below, drive in SOURCES:
        path = os.path.join(SFX, name)
        if not os.path.exists(path):
            print("missing:", name)
            continue
        x = read(path)
        for a, b in sounds_in(x, below):
            a = max(0, a - int(PAD_BEFORE * RATE))
            b = min(len(x), b + int(PAD_AFTER * RATE))
            counts[as_name] = counts.get(as_name, 0) + 1
            out = os.path.join(CUT, "%s_%d.ogg" % (as_name, counts[as_name]))
            write(finish(punch(x[a:b], drive) if drive > 0 else x[a:b]), out)
            print("%-22s %.2f s  from %s at %.2f s" % (os.path.basename(out), (b - a) / RATE, name, a / RATE))
    return counts


# ---------------- synthesis ----------------

def t_of(sec):
    return np.arange(int(sec * RATE)) / RATE


def band(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], btype="bandpass", fs=RATE, output="sos"), x)


def low(x, f):
    return sosfilt(butter(2, f, btype="lowpass", fs=RATE, output="sos"), x)


def high(x, f):
    return sosfilt(butter(2, f, btype="highpass", fs=RATE, output="sos"), x)


def add(into, x, at):
    i = int(at * RATE)
    n = min(len(x), len(into) - i)
    if n > 0:
        into[i:i + n] += x[:n]


def sweep(t, f_from, f_to, fall):
    """a sine whose pitch drops from f_from to f_to, most of the way within `fall` seconds"""
    f = f_to + (f_from - f_to) * np.exp(-t / fall)
    return np.sin(2 * np.pi * np.cumsum(f) / RATE)


def one_pop(rng, size=1.0, weight=1.0):
    """a single cavitation pop: a sharp click, a short ring that drops a little in pitch, and under
    them the punch: a knock, a deep thump falling in pitch (a kick drum's) and a sub-bass bloom. size
    scales how big a joint it sounds; weight, how much low end it has"""
    t = t_of(0.25)
    onset = 1 - np.exp(-t / 0.0006)
    click = high(rng.standard_normal(len(t)), 1500) * np.exp(-t / 0.0004)
    f0 = rng.uniform(900, 2300) / size
    ring = np.sin(2 * np.pi * np.cumsum(f0 * (1 - 0.18 * (1 - np.exp(-t / 0.01)))) / RATE)
    ring *= np.exp(-t / rng.uniform(0.004, 0.011))
    knock = band(rng.standard_normal(len(t)), 250, 900) * np.exp(-t / 0.004)
    thump = sweep(t, rng.uniform(190, 260) / size, rng.uniform(55, 75) / size, 0.018) * np.exp(-t / 0.05) * onset
    sub = np.sin(2 * np.pi * rng.uniform(42, 52) / size * t) * np.exp(-t / 0.08) * onset
    air = low(rng.standard_normal(len(t)), 2500) * np.exp(-t / 0.018) * 0.05
    return 0.9 * click + 0.5 * ring + weight * (0.7 * knock + 1.2 * size * thump + 0.6 * size * sub) + air


def punch(x, drive=2.2):
    """soft saturation: the peaks rounded, everything under them brought up (it hits harder)"""
    return np.tanh(drive * x / max(np.abs(x).max(), 1e-9)) / np.tanh(drive)


def pop(rng):
    """a knuckle-like pop, sometimes with a smaller second one just after"""
    out = np.zeros(int(0.32 * RATE))
    size = rng.uniform(0.85, 1.3)
    add(out, one_pop(rng, size), 0.005)
    if rng.random() < 0.45:
        add(out, 0.45 * one_pop(rng, size * rng.uniform(0.7, 0.95), 0.5), 0.005 + rng.uniform(0.018, 0.045))
    return finish(punch(out))


def grain(rng):
    """a speck of grit: a few milliseconds of bright noise"""
    t = t_of(rng.uniform(0.002, 0.006))
    return band(rng.standard_normal(len(t)), 2000, 7500) * np.exp(-t / 0.0012)


def crackle(rng):
    """a run down the spine: a deep first pop, then small ones coming quicker and easing off, over a
    bed of grit"""
    sec = rng.uniform(0.22, 0.38)
    out = np.zeros(int((sec + 0.3) * RATE))
    add(out, 1.3 * one_pop(rng, rng.uniform(1.25, 1.5), 1.3), 0.004)
    n = rng.integers(6, 14)
    at = 0.03
    for i in range(n):
        u = i / max(n - 1, 1)
        loud = 0.35 + 0.55 * np.sin(np.pi * min(1.0, u * 1.2))      # swelling, then dying away
        add(out, loud * one_pop(rng, rng.uniform(0.6, 1.0), 0.6), at)
        at += rng.uniform(0.008, 0.035) * (1.3 - 0.6 * np.sin(np.pi * u))
    for _ in range(rng.integers(25, 60)):                            # the grit between them
        add(out, rng.uniform(0.05, 0.25) * grain(rng), rng.uniform(0.01, at))
    return finish(punch(out, 1.8))


def make(seed):
    os.makedirs(MADE, exist_ok=True)
    rng = np.random.default_rng(seed)
    for i in range(POPS):
        write(pop(rng), os.path.join(MADE, "pop_%d.ogg" % (i + 1)))
    for i in range(CRACKLES):
        write(crackle(rng), os.path.join(MADE, "crackle_%d.ogg" % (i + 1)))
    print("made %d pops and %d crackles in %s" % (POPS, CRACKLES, MADE))


if __name__ == "__main__":
    seed = int(sys.argv[sys.argv.index("--seed") + 1]) if "--seed" in sys.argv else 7
    cut()
    make(seed)
