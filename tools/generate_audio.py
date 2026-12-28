#!/usr/bin/env python3
"""Builds every sound of APEX 24 into assets/audio/ (16-bit mono WAV, deterministic).

All loops are synthesised and filtered in the frequency domain over a whole number of
engine cycles, so they are exactly periodic: the last sample leads into the first.

Usage: python tools/generate_audio.py   (needs numpy)
"""
import os
import wave

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
BANDS = [3500, 6000, 8500, 11000, 13500, 15500]


def rng_for(name):
    return np.random.default_rng(sum((i + 1) * ord(c) for i, c in enumerate(name)) + 24)


# ---------------------------------------------------------------- filters (circular)

def freqs(n):
    return np.fft.rfftfreq(n, 1.0 / SR)


def peak(f, centre, q):
    """Second-order band-pass response with unity gain at the centre."""
    x = np.where(f > 0.0, f, 1e-6) / centre
    return 1.0 / (1.0 + 1j * q * (x - 1.0 / x))


def lowpass(f, cutoff, order=2):
    return 1.0 / (1.0 + 1j * f / cutoff) ** order


def highpass(f, cutoff, order=2):
    x = 1j * f / cutoff
    return (x / (1.0 + x)) ** order


def shape(signal, response):
    return np.fft.irfft(np.fft.rfft(signal) * response, len(signal))


def noise(rng, n, low, high):
    x = rng.standard_normal(n)
    f = freqs(n)
    y = shape(x, highpass(f, low) * lowpass(f, high))
    return y / (np.max(np.abs(y)) + 1e-9)


def tone(n, frequency, phase=0.0):
    """Sine whose frequency is snapped so a whole number of periods fits the loop."""
    k = max(int(round(frequency * n / SR)), 1)
    return np.sin(2.0 * np.pi * k * np.arange(n) / n + phase)


def finish(signal, rms, ceiling=0.93):
    signal = signal - np.mean(signal)
    signal = signal * (rms / (np.sqrt(np.mean(signal ** 2)) + 1e-12))
    top = np.max(np.abs(signal))
    if top > ceiling:
        # Soft knee keeps the loudness without ever touching full scale.
        knee = ceiling * 0.7
        over = np.abs(signal) > knee
        signal[over] = np.sign(signal[over]) * (knee + (ceiling - knee) * np.tanh((np.abs(signal[over]) - knee) / (ceiling - knee)))
    return signal


def save(name, signal):
    os.makedirs(OUT, exist_ok=True)
    data = np.clip(signal * 32767.0, -32767, 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(data.tobytes())


# ---------------------------------------------------------------- engine

def pulse_train(times, gains, n, response):
    """Band-limited firing pulses at fractional times, summed directly in the spectrum."""
    f = freqs(n)
    limit = np.searchsorted(f, 14000.0)
    spectrum = np.zeros(len(f), dtype=complex)
    for start in range(0, len(times), 128):
        t = times[start:start + 128]
        g = gains[start:start + 128]
        spectrum[:limit] += np.exp(-2j * np.pi * np.outer(f[:limit], t)) @ g
    return np.fft.irfft(spectrum * response, n)


def engine_loop(rpm, on_load):
    """Ten-cylinder flavoured firing order (five pulses a revolution) through exhaust
    header formants, with per-cylinder imbalance, timing jitter and saturation."""
    rng = rng_for("engine%d%d" % (rpm, on_load))
    cycle = 120.0 / rpm                              # two revolutions
    cycles = max(int(round(1.6 / cycle)), 8)
    n = int(round(cycles * cycle * SR))
    cycle = n / SR / cycles
    firing = 10.0 / cycle
    pulses = cycles * 10
    cylinders = 1.0 + rng.normal(0.0, 0.10 if on_load else 0.22, 10)
    offsets = rng.normal(0.0, 0.012, 10)
    times = (np.arange(pulses) + offsets[np.arange(pulses) % 10] + rng.normal(0.0, 0.006 if on_load else 0.03, pulses)) / firing
    gains = cylinders[np.arange(pulses) % 10] * (1.0 + rng.normal(0.0, 0.035 if on_load else 0.2, pulses))
    f = freqs(n)
    source = pulse_train(times % (n / SR), gains, n, lowpass(f, 2600.0 if on_load else 1100.0, 2))
    source /= np.max(np.abs(source)) + 1e-9
    top = rpm / 15500.0

    # Exhaust headers: fixed resonances that the harmonics sweep through.
    voiced = (source * 0.55
              + shape(source, peak(f, 520.0, 3.5)) * 1.0
              + shape(source, peak(f, 1350.0, 4.5)) * (1.5 if on_load else 0.6)
              + shape(source, peak(f, 2900.0, 4.0)) * (1.25 if on_load else 0.35)
              + shape(source, peak(f, 5200.0, 3.0)) * (0.55 * top if on_load else 0.08))
    voiced /= np.max(np.abs(voiced)) + 1e-9

    # Order content below and above the firing frequency: body and scream.
    harmonics = np.zeros(n)
    for order, weight in ((0.5, 0.20), (1.0, 0.34), (2.0, 0.22 * top + 0.05), (3.0, 0.14 * top)):
        if firing * order < 9000.0:
            harmonics += tone(n, firing * order, rng.uniform(0, 6.28)) * weight
    flutter = 1.0 + 0.10 * tone(n, rpm / 60.0) + 0.05 * tone(n, rpm / 24.0, 1.3)
    mix = voiced * 1.0 + harmonics * (0.42 if on_load else 0.16) * flutter

    # Intake roar and combustion hiss, pulsed by the firing order.
    pulsing = 0.65 + 0.35 * np.maximum(tone(n, firing), 0.0)
    mix += noise(rng, n, 700.0, 6500.0 if on_load else 2600.0) * pulsing * (0.10 if on_load else 0.17)

    # Tube-style saturation: the asymmetry adds warmth.
    drive = 2.6 if on_load else 1.5
    mix = np.tanh(mix * drive + 0.18) - np.tanh(0.18)
    mix = shape(mix, highpass(f, 70.0) * lowpass(f, 9500.0 if on_load else 4200.0, 1))
    return finish(mix, 0.23 if on_load else 0.15)


def whine_loop():
    """Straight-cut gear whine; the game pitches it with road speed."""
    n = SR
    base = 2100.0
    x = tone(n, base) + 0.45 * tone(n, base * 2.0, 0.7) + 0.2 * tone(n, base * 3.0, 2.1)
    x *= 1.0 + 0.18 * tone(n, 46.0) + 0.1 * tone(n, 131.0)
    x += noise(rng_for("whine"), n, 3000.0, 7000.0) * 0.12
    return finish(x, 0.16)


def turbo_loop():
    n = SR
    rng = rng_for("turbo")
    x = tone(n, 3100.0) * 0.6 + tone(n, 3145.0, 1.0) * 0.4 + tone(n, 6210.0) * 0.15
    air = shape(rng.standard_normal(n), peak(freqs(n), 3200.0, 6.0))
    x += air / np.max(np.abs(air)) * 0.9
    return finish(x, 0.13)


def burst(rng, seconds, attack, decay, low, high):
    n = int(SR * seconds)
    t = np.arange(n) / SR
    env = np.minimum(t / max(attack, 1e-4), 1.0) * np.exp(-t / decay)
    return noise(rng, n, low, high) * env


def fade_out(x, seconds=0.02):
    n = min(int(SR * seconds), len(x))
    x[-n:] *= np.linspace(1.0, 0.0, n)
    x[:32] *= np.linspace(0.0, 1.0, 32)
    return x


def shift_up():
    rng = rng_for("shiftup")
    n = int(SR * 0.2)
    t = np.arange(n) / SR
    thump = np.sin(2 * np.pi * (95.0 * t - 120.0 * t * t)) * np.exp(-t / 0.035)
    crack = burst(rng, 0.2, 0.001, 0.018, 600.0, 7000.0)
    return finish(fade_out(thump * 1.0 + crack * 0.8), 0.17)


def shift_down():
    """Rev-match blip: a short rising firing tone followed by overrun crackle."""
    rng = rng_for("shiftdown")
    n = int(SR * 0.45)
    t = np.arange(n) / SR
    sweep = 620.0 + 520.0 * np.clip(t / 0.09, 0.0, 1.0) - 260.0 * np.clip((t - 0.12) / 0.3, 0.0, 1.0)
    phase = 2 * np.pi * np.cumsum(sweep) / SR
    blip = np.tanh(2.5 * (np.sin(phase) + 0.5 * np.sin(2 * phase) + 0.25 * np.sin(3 * phase)))
    env = np.minimum(t / 0.012, 1.0) * np.exp(-np.maximum(t - 0.1, 0.0) / 0.07)
    out = blip * env * 0.7
    for when in (0.14, 0.19, 0.235, 0.31):
        pop = burst(rng, 0.08, 0.0006, 0.012, 250.0, 4200.0)
        start = int((when + rng.uniform(-0.01, 0.01)) * SR)
        out[start:start + len(pop)] += pop[: n - start] * rng.uniform(0.6, 1.1)
    return finish(fade_out(out), 0.17)


def crackle(index):
    rng = rng_for("crackle%d" % index)
    out = np.zeros(int(SR * 0.16))
    for k in range(1 + index):
        pop = burst(rng, 0.08, 0.0005, 0.010 + 0.003 * index, 180.0, 3800.0)
        start = int((0.002 + k * 0.032 + rng.uniform(0, 0.006)) * SR)
        out[start:start + len(pop)] += pop[: len(out) - start] * (1.0 - 0.22 * k)
    return finish(fade_out(out), 0.13)


def wastegate():
    """Compressor flutter on lift-off: air chopped at a falling rate."""
    rng = rng_for("wastegate")
    n = int(SR * 0.6)
    t = np.arange(n) / SR
    rate = 34.0 - 34.0 * t
    gate = np.maximum(np.sin(2 * np.pi * np.cumsum(np.maximum(rate, 9.0)) / SR), 0.0) ** 3
    air = noise(rng, n, 1500.0, 7500.0)
    return finish(fade_out(air * gate * np.exp(-t / 0.22)), 0.11)


def squeal_loop():
    n = SR
    rng = rng_for("squeal")
    f = freqs(n)
    grain = shape(rng.standard_normal(n), peak(f, 1050.0, 22.0) + peak(f, 1580.0, 26.0) * 0.6 + peak(f, 2250.0, 14.0) * 0.3)
    grain /= np.max(np.abs(grain))
    x = grain * (1.0 + 0.3 * tone(n, 13.0) + 0.2 * tone(n, 7.0, 2.0)) + tone(n, 1040.0) * 0.12
    return finish(x, 0.15)


def scrub_loop():
    n = SR
    rng = rng_for("scrub")
    x = noise(rng, n, 180.0, 1400.0) * (1.0 + 0.4 * tone(n, 23.0))
    return finish(x, 0.13)


def kerb_loop():
    """Sawtooth kerb teeth at 30 Hz; the game pitches it with road speed."""
    n = SR
    rng = rng_for("kerb")
    x = np.zeros(n)
    for k in range(30):
        start = k * n // 30
        t = np.arange(int(SR * 0.03)) / SR
        hit = np.sin(2 * np.pi * 88.0 * t) * np.exp(-t / 0.008) + rng.standard_normal(len(t)) * np.exp(-t / 0.003) * 0.3
        x[(start + np.arange(len(t))) % n] += hit * rng.uniform(0.85, 1.15)
    x = shape(x, lowpass(freqs(n), 900.0))
    return finish(x, 0.18)


def wind_loop():
    n = SR * 3
    rng = rng_for("wind")
    x = noise(rng, n, 60.0, 900.0) * (1.0 + 0.25 * tone(n, 0.67) + 0.15 * tone(n, 2.3, 1.0))
    x += noise(rng, n, 1500.0, 6000.0) * 0.18
    return finish(x, 0.16)


def rain_loop():
    """Steady hiss plus thousands of individual drops on bodywork and visor."""
    n = SR * 3
    rng = rng_for("rain")
    x = noise(rng, n, 900.0, 9000.0) * 0.55
    drop = np.sin(2 * np.pi * 2400.0 * np.arange(220) / SR) * np.exp(-np.arange(220) / 40.0)
    drops = np.zeros(n)
    for _ in range(2200):
        start = rng.integers(0, n)
        drops[(start + np.arange(220)) % n] += drop * rng.uniform(0.1, 1.0) ** 2
    x += drops / np.max(np.abs(drops)) * 1.3
    x = shape(x, highpass(freqs(n), 350.0) * lowpass(freqs(n), 8500.0))
    return finish(x, 0.13)


def scrape_loop():
    n = SR
    rng = rng_for("scrape")
    f = freqs(n)
    grit = rng.standard_normal(n) * (rng.random(n) > 0.6)
    x = shape(grit, peak(f, 1900.0, 2.0) + peak(f, 4300.0, 5.0) * 0.7 + peak(f, 320.0, 2.0) * 0.5)
    return finish(x * (1.0 + 0.5 * tone(n, 31.0)), 0.15)


def crash(heavy):
    rng = rng_for("crash%d" % heavy)
    seconds = 1.1 if heavy else 0.45
    n = int(SR * seconds)
    t = np.arange(n) / SR
    out = np.sin(2 * np.pi * (78.0 * t - 25.0 * t * t)) * np.exp(-t / (0.12 if heavy else 0.05))
    out += burst(rng, seconds, 0.001, 0.09 if heavy else 0.035, 120.0, 5200.0) * 1.2
    # Carbon fibre shards: short, bright, decaying clicks.
    for _ in range(38 if heavy else 9):
        start = int(rng.uniform(0.02, seconds * 0.75) * SR)
        length = int(SR * 0.012)
        ping = np.sin(2 * np.pi * rng.uniform(2500, 7800) * np.arange(length) / SR) * np.exp(-np.arange(length) / (SR * 0.0022))
        end = min(start + length, n)
        out[start:end] += ping[: end - start] * rng.uniform(0.15, 0.55) * np.exp(-start / SR / 0.35)
    return finish(fade_out(out, 0.06), 0.2 if heavy else 0.15)


def wheelgun():
    """Pneumatic wheel gun: hammer impacts at 52 Hz with a whining air motor."""
    rng = rng_for("wheelgun")
    n = int(SR * 0.72)
    t = np.arange(n) / SR
    hammer = (np.sin(2 * np.pi * 52.0 * t) > 0.55).astype(float)
    spin = 420.0 + 900.0 * np.clip(t / 0.25, 0.0, 1.0)
    motor = np.tanh(3.0 * np.sin(2 * np.pi * np.cumsum(spin) / SR))
    x = noise(rng, n, 900.0, 8000.0) * hammer * 0.9 + motor * 0.35 + np.sin(2 * np.pi * 175.0 * t) * hammer * 0.4
    env = np.minimum(t / 0.02, 1.0) * np.minimum((t[-1] - t) / 0.09, 1.0)
    return finish(fade_out(x * env), 0.18)


def jack():
    rng = rng_for("jack")
    n = int(SR * 0.3)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 140.0 * t) * np.exp(-t / 0.04) + np.sin(2 * np.pi * 870.0 * t) * np.exp(-t / 0.06) * 0.35
    x += burst(rng, 0.3, 0.001, 0.02, 500.0, 5000.0) * 0.6
    return finish(fade_out(x), 0.14)


def beep(frequency, seconds, double=False):
    n = int(SR * seconds)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * frequency * t) + 0.25 * np.sin(4 * np.pi * frequency * t)
    env = np.minimum(t / 0.004, 1.0) * np.minimum((t[-1] - t) / 0.02, 1.0)
    if double:
        env *= np.where((t > seconds * 0.42) & (t < seconds * 0.58), 0.0, 1.0)
    return finish(x * env, 0.2)


def radio():
    """Team radio chirp that introduces the BOX BOX call."""
    rng = rng_for("radio")
    a = beep(1450.0, 0.09)
    b = beep(1900.0, 0.12)
    hiss = noise(rng, int(SR * 0.08), 900.0, 3800.0) * 0.12
    return fade_out(np.concatenate([hiss, a, b, hiss]))


def build():
    for rpm in BANDS:
        save("engine_on_%d" % rpm, engine_loop(rpm, True))
        save("engine_off_%d" % rpm, engine_loop(rpm, False))
    files = {
        "gear_whine": whine_loop(), "turbo_whistle": turbo_loop(), "shift_up": shift_up(), "shift_down": shift_down(),
        "crackle_1": crackle(0), "crackle_2": crackle(1), "crackle_3": crackle(2), "wastegate": wastegate(),
        "tyre_squeal": squeal_loop(), "tyre_scrub": scrub_loop(), "kerb": kerb_loop(), "wind": wind_loop(),
        "rain": rain_loop(), "scrape": scrape_loop(), "crash_heavy": crash(True), "crash_light": crash(False),
        "wheel_gun": wheelgun(), "car_jack": jack(), "start_light": beep(520.0, 0.18), "start_go": beep(1040.0, 0.45),
        "radio_box": radio(), "pit_release": beep(1320.0, 0.3, True),
    }
    for name, signal in files.items():
        save(name, signal)
    print("wrote %d files to %s" % (len(files) + len(BANDS) * 2, OUT))


if __name__ == "__main__":
    build()
