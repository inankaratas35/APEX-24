#!/usr/bin/env python3
"""Integrity checks for every file in assets/audio.  Exit code 0 means all passed.

Usage: python tools/validate_audio.py   (needs numpy)
"""
import glob
import os
import sys
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BANDS = [3500, 6000, 8500, 11000, 13500, 15500]
LOOPS = ["gear_whine", "turbo_whistle", "tyre_squeal", "tyre_scrub", "kerb", "wind", "rain", "scrape"]
LOOPS += ["engine_%s_%d" % (load, rpm) for load in ("on", "off") for rpm in BANDS]
ONE_SHOTS = ["shift_up", "shift_down", "crackle_1", "crackle_2", "crackle_3", "wastegate", "crash_heavy",
             "crash_light", "wheel_gun", "car_jack", "start_light", "start_go", "radio_box", "pit_release"]


def load(path):
    with wave.open(path, "rb") as handle:
        assert handle.getsampwidth() == 2 and handle.getnchannels() == 1 and handle.getframerate() == 44100, "format"
        data = np.frombuffer(handle.readframes(handle.getnframes()), dtype="<i2")
    return data.astype(np.float64) / 32767.0


def main():
    errors = []
    for name in LOOPS + ONE_SHOTS:
        path = os.path.join(ROOT, "assets", "audio", name + ".wav")
        if not os.path.exists(path):
            errors.append(name + ": missing")
            continue
        x = load(path)
        rms = float(np.sqrt(np.mean(x ** 2)))
        top = float(np.max(np.abs(x)))
        if not np.all(np.isfinite(x)):
            errors.append(name + ": NaN or infinity")
        if top >= 0.99:
            errors.append("%s: clipping (peak %.3f)" % (name, top))
        if not 0.04 <= rms <= 0.35:
            errors.append("%s: RMS %.3f out of range" % (name, rms))
        if abs(float(np.mean(x))) > 0.01:
            errors.append(name + ": DC offset")
        if name in LOOPS:
            steps = np.abs(np.diff(x))
            seam = abs(x[0] - x[-1])
            limit = max(float(np.percentile(steps, 99.5)) * 1.5, 0.02)
            if seam > limit:
                errors.append("%s: loop seam jumps %.3f (limit %.3f)" % (name, seam, limit))
            # No dropouts: every 50 ms window keeps a good share of the loudness.
            window = 2205
            quiet = [i for i in range(0, len(x) - window, window) if np.sqrt(np.mean(x[i:i + window] ** 2)) < rms * 0.35]
            if quiet:
                errors.append("%s: %d silent gaps" % (name, len(quiet)))
        elif np.sqrt(np.mean(x[-200:] ** 2)) > 0.08:
            errors.append(name + ": does not fade out")
        print("%-18s %.2fs  peak %.2f  rms %.3f" % (name, len(x) / 44100.0, top, rms))
    extra = {os.path.basename(p)[:-4] for p in glob.glob(os.path.join(ROOT, "assets", "audio", "*.wav"))} - set(LOOPS + ONE_SHOTS)
    if extra:
        errors.append("unlisted files: %s" % ", ".join(sorted(extra)))
    for error in errors:
        print("ERROR:", error)
    print("AUDIO TEST: %d failure(s), %d files" % (len(errors), len(LOOPS + ONE_SHOTS)))
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
