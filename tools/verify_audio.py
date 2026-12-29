#!/usr/bin/env python3
"""Clipping, click and spectrum checks for every file in assets/audio.  Exit code 0 means
all passed.

Usage: python tools/verify_audio.py                 check the files
       python tools/verify_audio.py --mix mix.f32   check captured game output
(needs numpy)
"""
import glob
import os
import sys
import wave

import numpy as np

from generate_audio import BANDS, CYCLES, GUARD, OUT, SR

ENGINES = ["engine_%s_%d" % (load, rpm) for load in ("on", "off") for rpm in BANDS]
LOOPS = ["gear_whine", "turbo_whistle", "tyre_squeal", "tyre_scrub", "kerb", "wind", "rain", "scrape"] + ENGINES
SHOTS = ["shift_up", "shift_down", "crash_heavy", "crash_light", "wheel_gun", "car_jack", "start_light",
         "start_go", "radio_box", "pit_release"]

PEAK_LIMIT = -1.5          # dBFS
SEAM_LIMIT = 0.001
# Largest share of the energy allowed above 9 kHz.
HF_LIMIT = {"engine": 0.0005, "other": 0.005}


def db(x):
    return 20.0 * np.log10(max(float(x), 1e-9))


def load(name):
    with wave.open(os.path.join(OUT, name + ".wav"), "rb") as handle:
        fmt = (handle.getsampwidth(), handle.getnchannels(), handle.getframerate())
        data = np.frombuffer(handle.readframes(handle.getnframes()), dtype="<i2")
    return fmt, data.astype(np.float64) / 32767.0


def hf_share(x):
    power = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    return float(power[f > 9000.0].sum() / (power.sum() + 1e-12))


def check_mix(path):
    """The master output as the game really mixed it (see audio_runtime_test.gd)."""
    x = np.fromfile(path, dtype="<f4").astype(np.float64)
    peak, level = db(np.max(np.abs(x))), db(np.sqrt(np.mean(x ** 2)))
    share = hf_share(x)
    jump = float(np.max(np.abs(np.diff(x))))
    flat = int(np.sum((np.abs(x[1:]) > 0.82) & (x[1:] == x[:-1])))
    print("mix: %.1f s  peak %.2f dBFS  rms %.2f dBFS  >9kHz %.5f  largest step %.3f  clipped samples %d"
          % (len(x) / SR, peak, level, share, jump, flat))
    ok = np.all(np.isfinite(x)) and peak <= PEAK_LIMIT + 0.02 and share < 0.01 and jump < 0.35 and flat == 0
    print("MIX VERIFY: %s" % ("ok" if ok else "FAILED"))
    return 0 if ok else 1


def main():
    if len(sys.argv) > 2 and sys.argv[1] == "--mix":
        return check_mix(sys.argv[2])
    errors = []
    print("%-18s %6s %7s %7s %9s %9s" % ("file", "s", "peak", "rms", ">9kHz", "seam"))
    for name in LOOPS + SHOTS:
        if not os.path.exists(os.path.join(OUT, name + ".wav")):
            errors.append(name + ": missing")
            continue
        fmt, x = load(name)
        if fmt != (2, 1, SR):
            errors.append("%s: format %s, want 16-bit mono %d Hz" % (name, fmt, SR))
        loop = name in LOOPS
        body = x[:-GUARD] if loop else x
        if not np.all(np.isfinite(x)) or len(body) < 1000:
            errors.append(name + ": NaN, infinity or empty")
            continue
        peak, level = db(np.max(np.abs(x))), db(np.sqrt(np.mean(body ** 2)))
        share = hf_share(body)
        seam = max(abs(body[-1] - body[0]), np.max(np.abs(x[-GUARD:] - body[:GUARD]))) if loop else None
        if peak >= PEAK_LIMIT:
            errors.append("%s: peak %.2f dBFS" % (name, peak))
        if level > -9.0:
            errors.append("%s: RMS %.1f dBFS is hotter than -9" % (name, level))
        if level < -30.0:
            errors.append("%s: silent (%.1f dBFS)" % (name, level))
        if abs(float(np.mean(body))) > 0.002:
            errors.append(name + ": DC offset")
        limit = HF_LIMIT["engine" if name in ENGINES else "other"]
        if share > limit:
            errors.append("%s: %.4f of the energy above 9 kHz (limit %.4f)" % (name, share, limit))
        if loop:
            if seam >= SEAM_LIMIT:
                errors.append("%s: loop seam delta %.4f" % (name, seam))
            window = SR // 20
            quiet = sum(np.sqrt(np.mean(body[i:i + window] ** 2)) < np.sqrt(np.mean(body ** 2)) * 0.2
                        for i in range(0, len(body) - window, window))
            if quiet and name != "kerb":
                errors.append("%s: %d silent gaps" % (name, quiet))
        elif max(abs(x[0]), abs(x[-1])) > 0.001:
            errors.append(name + ": starts or ends away from zero (click)")
        print("%-18s %6.2f %7.2f %7.2f %9.5f %9s" % (name, len(body) / SR, peak, level, share, "-" if seam is None else "%.5f" % seam))
    errors += check_alignment()
    extra = {os.path.basename(p)[:-4] for p in glob.glob(os.path.join(OUT, "*.wav"))} - set(LOOPS + SHOTS)
    if extra:
        errors.append("unlisted files: %s" % ", ".join(sorted(extra)))
    for error in errors:
        print("ERROR:", error)
    print("AUDIO VERIFY: %d failure(s), %d files" % (len(errors), len(LOOPS + SHOTS)))
    return 1 if errors else 0


def check_alignment():
    """Every rev band must hold each strong harmonic order at the same phase, or a
    crossfade would phase and beat."""
    errors = []
    reference = {}
    for rpm in BANDS:
        x = load("engine_on_%d" % rpm)[1][:-GUARD]
        spectrum = np.fft.rfft(x)
        bins = np.arange(len(spectrum))
        real = np.real(spectrum * np.exp(-1j * np.pi * bins / len(x)))
        for order in (10, 20, 30, 40):
            k = order * CYCLES[rpm]
            if order * rpm / 120.0 > 3000.0:
                continue
            sign = np.sign(real[k])
            if reference.setdefault(order, sign) != sign:
                errors.append("engine_on_%d: order %d is out of phase with the other bands" % (rpm, order))
    return errors


if __name__ == "__main__":
    sys.exit(main())
