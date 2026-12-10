#!/usr/bin/env python3
"""Generate the game's original procedural sound effects as 16-bit mono WAVs.

Everything is synthesised from oscillators, filtered noise and envelopes; no
recordings or third-party samples are used. Output: assets/audio/*.wav.
Run: python3 tools/gen_audio.py
"""
import os
import wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(1950)


def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def noise(n):
    return rng.uniform(-1, 1, n)


def lowpass(x, cutoff):
    """One-pole low-pass; cutoff may be a scalar or per-sample array."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1.0 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def bandpass(x, lo, hi):
    return highpass(lowpass(x, hi), lo)


def env_adsr(n, a=0.01, d=0.1, s=0.7, r=0.2):
    e = np.ones(n) * s
    na, nd, nr = int(a * SR), int(d * SR), int(r * SR)
    e[:na] = np.linspace(0, 1, na, endpoint=False) if na else e[:na]
    e[na:na + nd] = np.linspace(1, s, nd, endpoint=False)[: max(0, min(nd, n - na))]
    if nr:
        e[-nr:] *= np.linspace(1, 0, nr)
    return e


def saw(freq, t):
    ph = np.cumsum(np.broadcast_to(freq, t.shape) / SR)
    return 2 * (ph % 1.0) - 1


def sine(freq, t):
    ph = np.cumsum(np.broadcast_to(freq, t.shape) / SR)
    return np.sin(2 * np.pi * ph)


def square(freq, t, duty=0.5):
    ph = np.cumsum(np.broadcast_to(freq, t.shape) / SR)
    return np.where((ph % 1.0) < duty, 1.0, -1.0)


def loopify(x, fade=0.08):
    """Crossfade the tail into the head so the sound loops without a click."""
    nf = int(fade * SR)
    head = x[:nf].copy()
    tail = x[-nf:].copy()
    ramp = np.linspace(0, 1, nf)
    out = x[: len(x) - nf].copy()
    out[:nf] = head * ramp + tail * (1 - ramp)
    return out


def norm(x, peak=0.8):
    m = np.max(np.abs(x)) or 1.0
    return x / m * peak


def write(name, x, peak=0.8):
    x = norm(x, peak)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(data)
    print(f"{name}.wav {len(x) / SR:.2f}s")


# --- Vehicle loops -------------------------------------------------------------
def diesel_loop():
    t = t_axis(2.08)
    f0 = 38.0
    fire = saw(f0, t) * 0.6 + square(f0 * 0.5, t, 0.3) * 0.3
    rumble = lowpass(noise(len(t)), 160) * 2.5
    puls = 0.75 + 0.25 * sine(f0 / 4, t)
    x = lowpass(fire, 420) * puls + rumble * 0.5
    x += bandpass(noise(len(t)), 900, 2200) * 0.05 * puls
    return loopify(x)


def steam_loop():
    # Four chuffs per wheel turn: bursts of band-passed noise.
    beat = 0.36
    t = t_axis(beat * 6 + 0.08)
    x = np.zeros(len(t))
    for k in range(6):
        st = int(k * beat * SR)
        n = int(0.22 * SR)
        burst = bandpass(noise(n), 300, 2500) * np.exp(-np.linspace(0, 6, n))
        burst *= 1.0 if k % 2 == 0 else 0.7
        x[st:st + n] += burst[: len(x) - st]
    x += lowpass(noise(len(t)), 120) * 0.6
    x += bandpass(noise(len(t)), 3000, 6000) * 0.03
    return loopify(x)


def road_engine_loop(f0, rough):
    t = t_axis(1.56)
    wob = 1 + 0.02 * sine(3.1, t)
    x = lowpass(saw(f0 * wob, t), 600) * 0.7
    x += lowpass(square(f0 * 2 * wob, t), 900) * 0.2
    x += lowpass(noise(len(t)), 250) * rough
    x *= 0.85 + 0.15 * sine(f0 / 6, t)
    return loopify(x)


def rail_loop():
    # Wheel-on-rail hiss plus rail-joint clicks in pairs.
    t = t_axis(2.4)
    x = bandpass(noise(len(t)), 400, 1800) * 0.15 + lowpass(noise(len(t)), 90) * 0.5
    for st_s in (0.1, 0.28, 1.3, 1.48):
        st = int(st_s * SR)
        n = int(0.05 * SR)
        click = bandpass(noise(n), 200, 3000) * np.exp(-np.linspace(0, 9, n)) * 1.6
        x[st:st + n] += click
    return loopify(x)


# --- One shots ------------------------------------------------------------------
def diesel_horn():
    t = t_axis(1.1)
    f = np.array([311.0, 370.0, 466.0])
    x = sum(lowpass(saw(fi * (1 + 0.003 * sine(5, t)), t), 1800) for fi in f)
    return x * env_adsr(len(t), 0.05, 0.1, 0.85, 0.25)


def steam_whistle():
    t = t_axis(1.2)
    f = 740 * (1 + 0.01 * sine(6, t))
    x = sine(f, t) + 0.4 * sine(f * 1.5, t) + bandpass(noise(len(t)), 600, 3000) * 0.5
    return x * env_adsr(len(t), 0.08, 0.1, 0.8, 0.35)


def bus_horn():
    t = t_axis(0.42)
    x = lowpass(square(420, t, 0.4) + square(530, t, 0.4), 2200)
    return x * env_adsr(len(t), 0.01, 0.05, 0.8, 0.08)


def brake():
    t = t_axis(0.9)
    f = 2600 + 400 * sine(7, t)
    x = sine(f, t) * 0.25 + bandpass(noise(len(t)), 2000, 6000) * 0.4
    return x * env_adsr(len(t), 0.05, 0.2, 0.6, 0.4)


def clank():
    t = t_axis(0.5)
    x = np.zeros(len(t))
    for st_s, g in ((0.0, 1.0), (0.12, 0.6)):
        st = int(st_s * SR)
        n = len(t) - st
        tt = t[:n]
        hit = (sine(210, tt) * 0.6 + sine(523, tt) * 0.3 + bandpass(noise(n), 300, 3000) * 0.5) * np.exp(-tt * 18)
        x[st:] += hit * g
    return x


def build_thud():
    t = t_axis(0.55)
    x = sine(90 * np.exp(-t * 3), t) * np.exp(-t * 9)
    x += bandpass(noise(len(t)), 150, 1200) * np.exp(-t * 14) * 0.8
    st = int(0.16 * SR)
    tt = t[: len(t) - st]
    x[st:] += (sine(140, tt) * 0.5 + bandpass(noise(len(tt)), 300, 2500) * 0.4) * np.exp(-tt * 16)
    return x


def demolish():
    t = t_axis(0.9)
    x = lowpass(noise(len(t)), 700) * np.exp(-t * 4) * 1.4
    for k in range(7):
        st = int(rng.uniform(0.02, 0.6) * SR)
        n = int(0.08 * SR)
        x[st:st + n] += bandpass(noise(n), 800, 4000)[: len(x) - st] * np.exp(-np.linspace(0, 8, n))[: len(x) - st] * 0.6
    return x


def ui_click():
    t = t_axis(0.06)
    return sine(1400, t) * np.exp(-t * 90) + bandpass(noise(len(t)), 2000, 6000) * np.exp(-t * 160) * 0.4


def ui_open():
    t = t_axis(0.16)
    f = 700 + 500 * t / 0.16
    return sine(f, t) * env_adsr(len(t), 0.005, 0.05, 0.5, 0.08) * 0.6


def ui_error():
    t = t_axis(0.3)
    return lowpass(square(180, t, 0.5), 1200) * env_adsr(len(t), 0.005, 0.05, 0.8, 0.1) * (0.8 + 0.2 * square(18, t))


def chime(notes, dur=0.5, gap=0.09):
    total = dur + gap * (len(notes) - 1)
    t = t_axis(total)
    x = np.zeros(len(t))
    for i, f in enumerate(notes):
        st = int(i * gap * SR)
        tt = t[: len(t) - st]
        x[st:] += (sine(f, tt) + 0.3 * sine(f * 2.01, tt) + 0.1 * sine(f * 3.0, tt)) * np.exp(-tt * 7)
    return x


# --- Ambience and machinery ---------------------------------------------------------
def industry_loop():
    t = t_axis(3.0)
    x = lowpass(saw(55, t), 300) * 0.5 + lowpass(noise(len(t)), 200) * 1.5
    for k in range(6):
        st = int(k * 0.5 * SR)
        n = int(0.09 * SR)
        x[st:st + n] += bandpass(noise(n), 400, 2200) * np.exp(-np.linspace(0, 7, n)) * 0.9
    return loopify(x)


def ambience_day():
    t = t_axis(8.0)
    wind = lowpass(noise(len(t)), 300 + 200 * (0.5 + 0.5 * sine(0.13, t))) * (0.6 + 0.4 * sine(0.21, t))
    x = wind * 2.0
    for k in range(9):
        st = int(rng.uniform(0.2, 7.0) * SR)
        n = int(rng.uniform(0.08, 0.2) * SR)
        tt = np.arange(n) / SR
        f0 = rng.uniform(2600, 4200)
        tweet = sine(f0 + 900 * np.sin(2 * np.pi * rng.uniform(15, 30) * tt), tt) * np.sin(np.pi * tt / tt[-1]) * 0.12
        x[st:st + n] += tweet[: len(x) - st]
    return loopify(x, 0.5)


def ambience_night():
    t = t_axis(6.0)
    x = lowpass(noise(len(t)), 200) * 1.2
    chirp = sine(4300, t) * (square(28, t, 0.35) * 0.5 + 0.5) * (0.5 + 0.5 * square(0.9, t, 0.6))
    x += chirp * 0.05
    chirp2 = sine(3900, t) * (square(24, t, 0.3) * 0.5 + 0.5) * (0.5 + 0.5 * square(0.7, t + 0.4, 0.5))
    x += chirp2 * 0.035
    return loopify(x, 0.4)


def crossing_bell():
    t = t_axis(0.8)
    x = np.zeros(len(t))
    for st_s in (0.0, 0.4):
        st = int(st_s * SR)
        tt = t[: len(t) - st]
        x[st:] += (sine(1180, tt) + 0.5 * sine(2950, tt)) * np.exp(-tt * 12)
    return loopify(x, 0.02)


def main():
    os.makedirs(OUT, exist_ok=True)
    write("engine_diesel", diesel_loop())
    write("engine_steam", steam_loop())
    write("engine_bus", road_engine_loop(46, 0.6))
    write("engine_truck", road_engine_loop(34, 0.9))
    write("rail_run", rail_loop(), 0.7)
    write("horn_diesel", diesel_horn())
    write("horn_steam", steam_whistle())
    write("horn_bus", bus_horn())
    write("brake", brake(), 0.5)
    write("load", clank(), 0.6)
    write("build", build_thud())
    write("demolish", demolish())
    write("ui_click", ui_click(), 0.5)
    write("ui_open", ui_open(), 0.4)
    write("ui_error", ui_error(), 0.5)
    write("ui_good", chime([523.25, 659.25, 783.99]), 0.5)
    write("ui_note", chime([659.25, 880.0], 0.35), 0.4)
    write("cash", chime([1318.5, 1760.0], 0.3, 0.06), 0.45)
    write("industry", industry_loop(), 0.7)
    write("amb_day", ambience_day(), 0.6)
    write("amb_night", ambience_night(), 0.6)
    write("crossing_bell", crossing_bell(), 0.6)


if __name__ == "__main__":
    main()
