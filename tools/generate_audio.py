#!/usr/bin/env python3
"""Builds every sound of APEX 24 into assets/audio/ (48 kHz 16-bit mono WAV, deterministic).

Nothing here can crackle: every waveform is a sum of band-limited cosines or zero-phase
filtered noise, and nothing is ever clipped or saturated.

Loops are built from cosines whose periods divide the loop length, sampled half a sample
off zero.  That makes them exactly periodic and mirror-symmetric at the seam, so the last
sample equals the first.  The engine loops of all rev bands share one phase per harmonic
order, so the game can crossfade them without beating or phasing.

Usage: python tools/generate_audio.py   (needs numpy)
"""
import os
import wave

import numpy as np

SR = 48000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
BANDS = [3000, 4500, 6500, 8500, 11000, 13500, 15500]
# Engine cycles (two revolutions) per loop: the smallest count near two seconds for which
# a whole number of samples holds a whole number of cycles.
CYCLES = {3000: 50, 4500: 75, 6500: 104, 8500: 136, 11000: 187, 13500: 225, 15500: 248}
GUARD = 4           # copies of the first samples after the loop, for the resampler
CEILING = 0.70      # -3.1 dBFS: no file is ever louder than this
TOP = 7500.0        # nothing in the engine is synthesised above this
ORDERS = 320


def rng_for(name):
    return np.random.default_rng(sum((i + 1) * ord(c) for i, c in enumerate(name)) + 24)


def lp(f, cutoff, order=2):
    return 1.0 / np.sqrt(1.0 + (f / cutoff) ** (2 * order))


def hp(f, cutoff, order=2):
    x = (f / cutoff) ** order
    return x / np.sqrt(1.0 + x ** 2)


def bell(f, centre, octaves):
    return np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / centre) / octaves) ** 2)


def rms(x):
    return float(np.sqrt(np.mean(x ** 2)))


def finish(x, level, ceiling=CEILING):
    """Scales to the wanted RMS, backing off if the peak would pass the ceiling."""
    x = x - np.mean(x)
    scale = level / (rms(x) + 1e-12)
    return x * min(scale, ceiling / (np.max(np.abs(x)) + 1e-12))


# ---------------------------------------------------------------- seamless building blocks

def phase_grid(n):
    return (np.arange(n) + 0.5) / n


def wave_of(n, bins, amplitudes):
    """Sum of amplitude * cos(2 pi bin (i + 0.5) / n); negative amplitudes flip the phase."""
    spectrum = np.zeros(n // 2 + 1, dtype=complex)
    np.add.at(spectrum, bins, amplitudes * np.exp(1j * np.pi * bins / n) * n / 2.0)
    return np.fft.irfft(spectrum, n)


def tone(n, frequency):
    k = max(int(round(frequency * n / SR)), 1)
    return np.cos(2.0 * np.pi * k * phase_grid(n))


def noise(rng, n, low, high, shape=None):
    """Band-limited noise that is as seamless as the tones."""
    bins = np.arange(1, n // 2)
    f = bins * SR / n
    amp = hp(f, low, 3) * lp(f, high, 4) * rng.rayleigh(1.0, len(bins))
    if shape is not None:
        amp *= shape(f)
    amp[f > 9000.0] = 0.0
    x = wave_of(n, bins, amp * rng.choice([-1.0, 1.0], len(bins)))
    return x / (rms(x) + 1e-12)


# ---------------------------------------------------------------- engine

def order_weights():
    """A ten-cylinder flavour: the firing order (10th) leads, half of it follows, and the
    uneven orders between give the rasp.  The same for every band."""
    k = np.arange(1, ORDERS + 1)
    jitter = rng_for("orders").random(ORDERS)
    weight = 0.05 + 0.11 * jitter
    weight[k % 5 == 0] = 0.40
    weight[k % 10 == 0] = 1.0
    weight[k % 20 == 0] = 0.85
    return weight


def engine_amplitudes(rpm, on_load):
    cycle_hz = rpm / 120.0
    f = np.arange(1, ORDERS + 1) * cycle_hz
    top = rpm / 15500.0
    growl = 1.1 * bell(f, 290.0, 0.55)
    scream = 1.0 * bell(f, 1150.0, 0.50) + 0.75 * bell(f, 1950.0, 0.35)
    if on_load:
        voice = 0.20 + growl + scream * (0.7 + 0.6 * top)
        roll = lp(f, 3300.0, 3)
    else:
        voice = 0.20 + growl * 1.2 + scream * 0.35
        roll = lp(f, 1500.0, 3)
    amp = order_weights() * voice * roll * hp(f, 70.0, 2)
    amp *= np.clip((TOP - f) / 1500.0, 0.0, 1.0)
    return amp


def pick_signs():
    """One phase per harmonic order, chosen to keep the peaks low in every band."""
    rng = rng_for("phases")
    best, best_crest = None, 1e9
    tables = [engine_amplitudes(rpm, True) for rpm in BANDS]
    for _ in range(250):
        signs = rng.choice([-1.0, 1.0], ORDERS)
        crest = 0.0
        for amp in tables:
            x = wave_of(4096, np.arange(1, ORDERS + 1), amp * signs)
            crest = max(crest, np.max(np.abs(x)) / rms(x))
        if crest < best_crest:
            best, best_crest = signs, crest
    return best


SIGNS = None


def engine_loop(rpm, on_load):
    global SIGNS
    if SIGNS is None:
        SIGNS = pick_signs()
    cycles = CYCLES[rpm]
    n = cycles * 5760000 // rpm
    assert cycles * 5760000 % rpm == 0
    orders = np.arange(1, ORDERS + 1)
    amp = engine_amplitudes(rpm, on_load)
    keep = amp > 0.0
    x = wave_of(n, orders[keep] * cycles, (amp * SIGNS)[keep])
    x /= rms(x)
    # Combustion breath, pulsed at the firing rate.
    firing = np.cos(2.0 * np.pi * 10 * cycles * phase_grid(n))
    breath = noise(rng_for("breath%d%d" % (rpm, on_load)), n, 450.0, 3200.0 if on_load else 1800.0)
    x += breath * (1.0 + 0.6 * firing) * (0.07 if on_load else 0.12)
    # A slow, shallow flutter keeps it from sounding like an organ.
    x *= 1.0 + (0.035 if on_load else 0.08) * tone(n, 7.0) + (0.025 if on_load else 0.05) * tone(n, 19.0)
    return finish(x, 0.25 if on_load else 0.14)


# ---------------------------------------------------------------- other loops

def whine_loop():
    """Straight-cut gear whine; the game pitches it with road speed."""
    n = SR
    x = tone(n, 1300.0) + 0.28 * tone(n, 2600.0)
    x *= 1.0 + 0.12 * tone(n, 46.0)
    x += noise(rng_for("whine"), n, 900.0, 3000.0) * 0.05
    return finish(x, 0.10)


def turbo_loop():
    n = SR * 2
    x = tone(n, 3100.0) * 0.55 + tone(n, 3131.0) * 0.35
    x += noise(rng_for("turbo"), n, 2200.0, 4200.0) * 0.22
    return finish(x, 0.09)


def squeal_loop():
    n = SR * 2
    voice = lambda f: bell(f, 1050.0, 0.06) + 0.55 * bell(f, 1580.0, 0.05) + 0.2 * bell(f, 2250.0, 0.08) + 0.01
    x = noise(rng_for("squeal"), n, 500.0, 3500.0, voice)
    x *= 1.0 + 0.2 * tone(n, 13.0) + 0.15 * tone(n, 7.0)
    return finish(x, 0.13)


def scrub_loop():
    n = SR * 2
    x = noise(rng_for("scrub"), n, 180.0, 1200.0) * (1.0 + 0.3 * tone(n, 23.0))
    return finish(x, 0.12)


def kerb_loop():
    """Rounded kerb teeth at 30 Hz; the game pitches it with road speed."""
    n = SR
    teeth = (0.5 + 0.5 * np.cos(2.0 * np.pi * 30 * phase_grid(n))) ** 4
    x = (tone(n, 90.0) + noise(rng_for("kerb"), n, 50.0, 600.0) * 0.45) * teeth
    return finish(x, 0.16)


def wind_loop():
    n = SR * 3
    rng = rng_for("wind")
    x = noise(rng, n, 60.0, 800.0) * (1.0 + 0.2 * tone(n, 0.67) + 0.12 * tone(n, 2.3))
    x += noise(rng, n, 1200.0, 3800.0) * 0.12
    return finish(x, 0.15)


def rain_loop():
    """Soft hiss with a patter of rounded drops."""
    n = SR * 3
    rng = rng_for("rain")
    x = noise(rng, n, 600.0, 4800.0)
    patter = noise(rng, n, 1200.0, 3200.0)
    swell = noise(rng, n, 8.0, 28.0)
    x += patter * np.clip(swell, 0.0, None) * 0.5
    return finish(x, 0.11)


def scrape_loop():
    """Metal and carbon dragging: resonant grind, no isolated clicks."""
    n = SR * 2
    voice = lambda f: 0.15 + bell(f, 320.0, 0.3) + bell(f, 1900.0, 0.2) + 0.45 * bell(f, 4000.0, 0.12)
    x = noise(rng_for("scrape"), n, 150.0, 5500.0, voice)
    return finish(x * (1.0 + 0.3 * tone(n, 31.0)), 0.13)


# ---------------------------------------------------------------- one-shots

def times(seconds):
    return np.arange(int(SR * seconds)) / SR


def soft(x, low, high):
    """Zero-phase band-pass of a one-shot, padded so nothing wraps around."""
    pad = 4096
    y = np.concatenate([np.zeros(pad), x, np.zeros(pad)])
    f = np.fft.rfftfreq(len(y), 1.0 / SR)
    response = hp(f, low, 2) * lp(f, high, 4)
    response[f > 9000.0] = 0.0
    return np.fft.irfft(np.fft.rfft(y) * response, len(y))[pad:pad + len(x)]


def fade(x, attack=0.003, release=0.025):
    """Raised-cosine edges, so a sound starts and ends exactly at zero."""
    x = x.copy()
    a = max(int(SR * attack), 2)
    r = max(int(SR * release), 2)
    x[:a] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    x[-r:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(r) / (r - 1))
    return x


def burst(rng, seconds, attack, decay, low, high):
    t = times(seconds)
    x = soft(rng.standard_normal(len(t)), low, high)
    x /= np.max(np.abs(x)) + 1e-9
    return x * np.minimum(t / attack, 1.0) * np.exp(-t / decay)


def one_shot(x, level, low=40.0, high=7500.0, attack=0.003, release=0.025):
    return fade(finish(fade(soft(x, low, high), attack, release), level), attack, release)


def shift_up():
    """A round, punchy thump of the next gear going in."""
    t = times(0.18)
    thump = np.sin(2 * np.pi * (112.0 * t - 170.0 * t * t)) * np.exp(-t / 0.045)
    knock = np.sin(2 * np.pi * 430.0 * t) * np.exp(-t / 0.012)
    air = burst(rng_for("shiftup"), 0.18, 0.003, 0.016, 300.0, 2600.0)
    return one_shot(thump + 0.25 * knock + 0.3 * air, 0.14, attack=0.004)


def shift_down():
    """A short, warm rev-match blip."""
    t = times(0.26)
    sweep = 240.0 + 230.0 * np.sin(0.5 * np.pi * np.clip(t / 0.09, 0.0, 1.0)) - 90.0 * np.clip((t - 0.1) / 0.16, 0.0, 1.0)
    phase = 2 * np.pi * np.cumsum(sweep) / SR
    blip = np.sin(phase) + 0.5 * np.sin(2 * phase) + 0.28 * np.sin(3 * phase) + 0.12 * np.sin(4 * phase)
    env = np.minimum(t / 0.03, 1.0) * np.exp(-np.maximum(t - 0.09, 0.0) / 0.06)
    return one_shot(blip * env, 0.12, high=3000.0, attack=0.01, release=0.05)


def crash(heavy):
    rng = rng_for("crash%d" % heavy)
    seconds = 1.1 if heavy else 0.45
    t = times(seconds)
    n = len(t)
    out = np.sin(2 * np.pi * (78.0 * t - 25.0 * t * t)) * np.exp(-t / (0.12 if heavy else 0.05))
    out += burst(rng, seconds, 0.002, 0.09 if heavy else 0.035, 120.0, 3800.0) * 1.1
    # Carbon fibre giving way: short decaying pings.
    for _ in range(26 if heavy else 7):
        start = int(rng.uniform(0.02, seconds * 0.7) * SR)
        s = times(0.016)
        ping = np.sin(2 * np.pi * rng.uniform(1800, 5200) * s) * np.exp(-s / 0.003) * np.minimum(s / 0.0008, 1.0)
        end = min(start + len(s), n)
        out[start:end] += ping[: end - start] * rng.uniform(0.12, 0.4) * np.exp(-start / SR / 0.35)
    return one_shot(out, 0.17 if heavy else 0.13, release=0.08)


def wheelgun():
    """Pneumatic wheel gun: rounded hammer blows at 46 Hz over a rising air motor."""
    rng = rng_for("wheelgun")
    t = times(0.72)
    hammer = np.clip(np.sin(2 * np.pi * 46.0 * t), 0.0, None) ** 3
    spin = 420.0 + 800.0 * np.clip(t / 0.25, 0.0, 1.0)
    phase = 2 * np.pi * np.cumsum(spin) / SR
    motor = np.sin(phase) + 0.3 * np.sin(2 * phase)
    air = soft(rng.standard_normal(len(t)), 900.0, 5000.0)
    air /= np.max(np.abs(air))
    x = air * hammer + motor * 0.28 + np.sin(2 * np.pi * 175.0 * t) * hammer * 0.4
    return one_shot(x, 0.15, attack=0.02, release=0.09)


def jack():
    t = times(0.3)
    x = np.sin(2 * np.pi * 140.0 * t) * np.exp(-t / 0.04) + np.sin(2 * np.pi * 870.0 * t) * np.exp(-t / 0.06) * 0.35
    x += burst(rng_for("jack"), 0.3, 0.003, 0.02, 500.0, 3500.0) * 0.4
    return one_shot(x, 0.12)


def beep(frequency, seconds, double=False):
    t = times(seconds)
    x = np.sin(2 * np.pi * frequency * t) + 0.18 * np.sin(4 * np.pi * frequency * t)
    env = np.ones(len(t))
    if double:
        gap = np.clip((np.abs(t - seconds * 0.5) - seconds * 0.07) / 0.008, 0.0, 1.0)
        env = gap
    return fade(finish(fade(x * env, 0.008, 0.03), 0.17), 0.008, 0.03)


def radio():
    """Clean two-tone team radio chime before the engineer speaks."""
    a = beep(1175.0, 0.09)
    b = beep(1568.0, 0.14)
    gap = np.zeros(int(SR * 0.025))
    return np.concatenate([a, gap, b, gap])


def save(name, signal, loop=False):
    os.makedirs(OUT, exist_ok=True)
    if loop:
        signal = np.concatenate([signal, signal[:GUARD]])
    data = np.round(signal * 32767.0).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(data.tobytes())


def build():
    loops = {
        "gear_whine": whine_loop(), "turbo_whistle": turbo_loop(), "tyre_squeal": squeal_loop(), "tyre_scrub": scrub_loop(),
        "kerb": kerb_loop(), "wind": wind_loop(), "rain": rain_loop(), "scrape": scrape_loop(),
    }
    for rpm in BANDS:
        loops["engine_on_%d" % rpm] = engine_loop(rpm, True)
        loops["engine_off_%d" % rpm] = engine_loop(rpm, False)
    shots = {
        "shift_up": shift_up(), "shift_down": shift_down(), "crash_heavy": crash(True), "crash_light": crash(False),
        "wheel_gun": wheelgun(), "car_jack": jack(), "start_light": beep(520.0, 0.18), "start_go": beep(1040.0, 0.45),
        "radio_box": radio(), "pit_release": beep(1320.0, 0.3, True),
    }
    for name, signal in loops.items():
        save(name, signal, True)
    for name, signal in shots.items():
        save(name, signal)
    print("wrote %d files to %s" % (len(loops) + len(shots), OUT))


if __name__ == "__main__":
    build()
