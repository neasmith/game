"""Генератор всех звуков и музыки игры.

Всё синтезируется кодом из синусов, прямоугольных волн и шума — без чужих
сэмплов, поэтому никаких лицензий. Результат: assets/sounds/*.ogg.

Запуск из папки проекта:  python3 tools/gen_audio.py
Нужны numpy, scipy и ffmpeg с libvorbis.
"""

import os
import subprocess
import tempfile
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
rng = np.random.default_rng(42)


# ---------------------------------------------------------------- основа

def t_axis(duration):
    return np.arange(int(duration * SR)) / SR


def osc(freq, duration, shape="sine", duty=0.5):
    """Генератор с плавающей частотой: freq — число или массив по сэмплам."""
    n = int(duration * SR)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,)) if np.ndim(freq) == 0 else np.asarray(freq)[:n]
    phase = np.cumsum(f) / SR
    if shape == "sine":
        return np.sin(2 * np.pi * phase)
    if shape == "square":
        return np.where((phase % 1.0) < duty, 1.0, -1.0)
    if shape == "triangle":
        return 2.0 * np.abs(2.0 * (phase % 1.0) - 1.0) - 1.0
    if shape == "saw":
        return 2.0 * (phase % 1.0) - 1.0
    raise ValueError(shape)


def sweep(f0, f1, duration, curve="exp"):
    n = int(duration * SR)
    if curve == "exp":
        return f0 * (f1 / f0) ** np.linspace(0, 1, n)
    return np.linspace(f0, f1, n)


def noise(duration):
    return rng.uniform(-1, 1, int(duration * SR))


def env(duration, attack=0.002, decay=None, release=0.01, sustain=1.0):
    """Огибающая: короткая атака, затем экспоненциальное затухание или ровно."""
    n = int(duration * SR)
    e = np.ones(n) * sustain
    a = max(1, int(attack * SR))
    e[:a] = np.linspace(0, 1, a)
    if decay is not None:
        e[a:] = np.exp(-np.arange(n - a) / (decay * SR))
    r = max(1, int(release * SR))
    e[-r:] *= np.linspace(1, 0, r)
    return e


def lowpass(x, cutoff, order=2):
    sos = signal.butter(order, cutoff, "low", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def highpass(x, cutoff, order=2):
    sos = signal.butter(order, cutoff, "high", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def bandpass(x, low, high, order=2):
    sos = signal.butter(order, [low, high], "band", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def place(buffer, sound, at_seconds):
    start = int(at_seconds * SR)
    end = min(len(buffer), start + len(sound))
    buffer[start:end] += sound[: end - start]


def echo(x, delay=0.11, feedback=0.35, taps=4):
    out = np.concatenate([x, np.zeros(int(delay * SR * taps))])
    d = int(delay * SR)
    for k in range(1, taps + 1):
        out[k * d: k * d + len(x)] += x * (feedback ** k)
    return out


def finish(x, peak=0.9):
    x = np.tanh(x * 1.2)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    fade = min(len(x), int(0.004 * SR))
    x[:fade] *= np.linspace(0, 1, fade)
    x[-fade:] *= np.linspace(1, 0, fade)
    return x


def midi(note):
    return 440.0 * 2 ** ((note - 69) / 12)


def save(name, x, quality=5):
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        path = tmp.name
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    target = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", str(quality), target], check=True)
    os.remove(path)
    print(f"{name:12s} {len(x) / SR:5.2f} с  {os.path.getsize(target) // 1024} КБ")


# ---------------------------------------------------------------- эффекты

def sfx_shot():
    d = 0.06
    tone = osc(sweep(1900, 700, d), d, "triangle") * env(d, decay=0.018)
    click = highpass(noise(d), 3000) * env(d, decay=0.006) * 0.5
    return finish(mix(tone, click), 0.7)


def sfx_squish():
    d = 0.2
    wobble = 1 + 0.08 * np.sin(2 * np.pi * 30 * t_axis(d))
    blop = osc(sweep(620, 110, d) * wobble, d) * env(d, decay=0.07)
    wet = lowpass(noise(d), 1400) * env(d, decay=0.03) * 0.8
    return finish(mix(blop, wet))


def sfx_pump():
    d = 0.09
    return finish(osc(980, d, "triangle") * env(d, decay=0.03) + osc(1960, d) * env(d, decay=0.015) * 0.3, 0.75)


def arpeggio(notes, step, shape="square", duty=0.3, length=0.16, decay=0.08):
    out = np.zeros(int((step * len(notes) + length) * SR))
    for i, n in enumerate(notes):
        tone = osc(midi(n), length, shape, duty) * env(length, decay=decay) * 0.6
        tone += osc(midi(n), length, "triangle") * env(length, decay=decay * 1.5) * 0.5
        place(out, tone, i * step)
    return out


def sfx_gate_good():
    return finish(echo(arpeggio([72, 76, 79, 84], 0.055), 0.09, 0.3, 3))


def sfx_gate_bad():
    d = 0.42
    f = sweep(330, 140, d)
    tone = osc(f, d, "square", 0.5) * 0.5 + osc(f * 1.01, d, "square", 0.5) * 0.5
    return finish(lowpass(tone, 1800) * env(d, decay=0.18), 0.8)


def sfx_crate_hit():
    d = 0.07
    knock = bandpass(noise(d), 500, 1600) * env(d, decay=0.012)
    body = osc(sweep(260, 180, d), d) * env(d, decay=0.02) * 0.7
    return finish(mix(knock, body), 0.7)


def sfx_crate_break():
    d = 0.35
    out = np.zeros(int(d * SR))
    for i, at in enumerate([0.0, 0.03, 0.07, 0.12, 0.18]):
        part = bandpass(noise(0.08), 300 + i * 150, 2200) * env(0.08, decay=0.02)
        place(out, part * (1 - i * 0.12), at)
    thud = osc(sweep(140, 60, 0.25), 0.25) * env(0.25, decay=0.07)
    return finish(mix(out, thud))


def sfx_token():
    d = 0.32
    rise = osc(sweep(420, 1700, d), d, "triangle") * env(d, decay=0.16)
    sparkle = np.zeros(int(0.5 * SR))
    for i, n in enumerate([88, 91, 96]):
        place(sparkle, osc(midi(n), 0.12) * env(0.12, decay=0.04) * 0.35, 0.12 + i * 0.06)
    return finish(echo(mix(rise, sparkle), 0.08, 0.25, 3))


def sfx_loss():
    d = 0.3
    thud = osc(sweep(160, 50, d), d) * env(d, decay=0.08)
    grit = lowpass(noise(d), 600) * env(d, decay=0.04) * 0.7
    return finish(mix(thud, grit))


def sfx_boss_warn():
    d = 1.3
    t = t_axis(d)
    f = np.where((t * 3.0) % 1.0 < 0.5, 440.0, 330.0)
    tone = osc(f, d, "square", 0.5) * 0.5 + osc(f * 0.5, d, "triangle") * 0.5
    tremolo = 0.75 + 0.25 * np.sin(2 * np.pi * 9 * t)
    return finish(lowpass(tone, 2400) * tremolo * env(d, attack=0.02, release=0.2), 0.85)


def explosion(d, boom=55.0):
    n = noise(d)
    cutoff = np.linspace(3500, 180, len(n))
    rumble = np.zeros_like(n)
    # Фильтр с убывающей частотой среза — по кускам.
    chunk = 512
    for i in range(0, len(n), chunk):
        rumble[i: i + chunk] = lowpass(n[i: i + chunk + 64], cutoff[i])[: len(n[i: i + chunk])]
    rumble *= env(d, attack=0.003, decay=d * 0.3)
    low = osc(sweep(boom * 2, boom * 0.5, d), d) * env(d, decay=d * 0.35)
    return mix(rumble * 0.9, low)


def sfx_bomb():
    return finish(explosion(0.9))


def sfx_boss_die():
    base = explosion(1.4, 45.0)
    chord = np.zeros(int(2.0 * SR))
    for i, n in enumerate([72, 76, 79, 84]):
        place(chord, osc(midi(n), 1.0, "triangle") * env(1.0, attack=0.01, decay=0.4) * 0.35, 0.35 + i * 0.07)
    return finish(mix(base, chord))


def sfx_tap():
    d = 0.05
    return finish(osc(1250, d, "sine") * env(d, decay=0.012) + highpass(noise(d), 4000) * env(d, decay=0.003) * 0.3, 0.6)


def sfx_game_over():
    out = np.zeros(int(1.5 * SR))
    for i, n in enumerate([64, 60, 57]):
        tone = osc(midi(n), 0.6, "triangle") * env(0.6, attack=0.01, decay=0.25)
        tone += osc(midi(n), 0.6, "square", 0.25) * env(0.6, decay=0.12) * 0.25
        place(out, tone, i * 0.22)
    return finish(echo(out, 0.14, 0.3, 3), 0.8)


def sfx_record():
    out = np.zeros(int(2.0 * SR))
    for i, n in enumerate([72, 76, 79]):
        place(out, osc(midi(n), 0.14, "square", 0.3) * env(0.14, decay=0.06) * 0.5, i * 0.1)
    for n in [72, 76, 79, 84]:
        place(out, osc(midi(n), 1.1, "triangle") * env(1.1, attack=0.01, decay=0.45) * 0.4, 0.32)
        place(out, osc(midi(n), 1.1, "square", 0.3) * env(1.1, decay=0.2) * 0.12, 0.32)
    return finish(echo(out, 0.12, 0.25, 3))


def sfx_wave():
    d = 0.7
    whoosh = bandpass(noise(d), 400, 3000) * np.sin(np.linspace(0, np.pi, int(d * SR))) ** 2 * 0.5
    bell = np.zeros(int(1.2 * SR))
    place(bell, osc(midi(81), 0.9) * env(0.9, decay=0.3) * 0.5 + osc(midi(88), 0.9) * env(0.9, decay=0.2) * 0.2, 0.25)
    return finish(mix(whoosh, bell), 0.75)


# ---------------------------------------------------------------- музыка

BPM = 128
STEP = 60.0 / BPM / 2  # восьмая
BARS = 16
BAR = STEP * 8
CHORDS = [(57, 60, 64), (53, 57, 60), (48, 52, 55), (55, 59, 62)]  # Am F C G

# Мелодии: 8 восьмых на такт, None — продолжение предыдущей ноты, 0 — пауза.
MELODY_A = [
    [69, None, 72, None, 76, None, 74, 72],
    [72, None, 69, None, 65, None, 69, 72],
    [76, None, 79, None, 76, 74, 72, None],
    [74, None, 71, None, 67, None, 71, 74],
]
MELODY_B = [
    [76, None, 76, 74, 72, None, 69, None],
    [77, None, 76, None, 72, None, 69, None],
    [79, None, 76, None, 72, None, 76, 79],
    [74, None, None, 71, None, 67, 71, None],
]


def drum_kick():
    d = 0.22
    return osc(sweep(150, 45, d), d) * env(d, attack=0.001, decay=0.06)


def drum_snare():
    d = 0.18
    return mix(highpass(noise(d), 1200) * env(d, decay=0.05) * 0.8, osc(190, d, "triangle") * env(d, decay=0.03) * 0.5)


def drum_hat(open_hat=False):
    d = 0.12 if open_hat else 0.04
    return highpass(noise(d), 7000) * env(d, decay=0.04 if open_hat else 0.01)


def note(n, length, shape, duty=0.5, decay=None, vibrato=0.0):
    t = t_axis(length)
    f = midi(n) * (1 + vibrato * np.sin(2 * np.pi * 5.5 * t))
    tone = osc(f, length, shape, duty)
    e = env(length, attack=0.005, decay=decay, release=0.02)
    return tone * e


def render_melody(track, phrases, start_bar, shape, duty, gain, vibrato=0.006):
    steps = [s for bar in phrases for s in bar]
    i = 0
    while i < len(steps):
        n = steps[i]
        if not n:
            i += 1
            continue
        length = 1
        while i + length < len(steps) and steps[i + length] is None:
            length += 1
        dur = length * STEP * 0.95
        tone = note(n, dur, shape, duty, decay=0.5, vibrato=vibrato) * gain
        tone += note(n + 12, dur, "triangle", decay=0.25) * gain * 0.25
        place(track, tone, (start_bar * 8 + i) * STEP)
        i += length


def music():
    total = BAR * BARS
    tail = 1.5
    out = np.zeros(int((total + tail) * SR))
    drums = np.zeros_like(out)
    bass = np.zeros_like(out)
    arp = np.zeros_like(out)
    lead = np.zeros_like(out)

    kick, snare = drum_kick(), drum_snare()
    hat, open_hat = drum_hat(), drum_hat(True)
    for bar in range(BARS):
        chord = CHORDS[bar % 4]
        root = chord[0] - 12
        for s in range(8):
            at = (bar * 8 + s) * STEP
            # Ударные: бочка на 1 и 3 (+ подтяжка), малый на 2 и 4, хэт восьмыми.
            if s in (0, 4) or (s == 7 and bar % 2 == 1):
                place(drums, kick, at)
            if s in (2, 6):
                place(drums, snare * 0.55, at)
            place(drums, (open_hat if s % 2 == 1 and bar % 4 == 3 else hat) * (0.12 if s % 2 else 0.08), at)
            # Бас: восьмые с октавным подскоком.
            b = root + (12 if s % 2 == 1 else 0)
            place(bass, note(b, STEP * 0.9, "square", 0.25, decay=0.12) * 0.3, at)
            # Арпеджио шестнадцатыми, тихо.
            for half in range(2):
                n = chord[(s * 2 + half) % 3] + 12
                place(arp, note(n, STEP * 0.45, "triangle", decay=0.06) * 0.1, at + half * STEP / 2)
    # Мелодия в тактах 5–8 и 13–16, подголосок в 9–12.
    render_melody(lead, MELODY_A, 4, "square", 0.5, 0.17)
    render_melody(lead, MELODY_B, 12, "square", 0.5, 0.17)
    counter = [[c[2] + 12, None, None, None, c[1] + 12, None, None, None] for c in CHORDS]
    render_melody(lead, counter, 8, "triangle", 0.5, 0.16, 0.0)

    # Общий мягкий фильтр: музыка звучит под эффектами и не должна утомлять.
    out = lowpass(drums * 0.9 + bass + arp + lowpass(lead, 4500), 6500, order=4)
    # Склеиваем хвост с началом, чтобы петля была бесшовной.
    loop = out[: int(total * SR)].copy()
    rest = out[int(total * SR):]
    loop[: len(rest)] += rest
    loop = np.tanh(loop * 1.4) / np.tanh(1.4)
    loop /= np.max(np.abs(loop))
    return loop * 0.85


def main():
    effects = {
        "shot": sfx_shot, "squish": sfx_squish, "pump": sfx_pump, "gate_good": sfx_gate_good,
        "gate_bad": sfx_gate_bad, "crate_hit": sfx_crate_hit, "crate_break": sfx_crate_break,
        "token": sfx_token, "loss": sfx_loss, "boss_warn": sfx_boss_warn, "boss_die": sfx_boss_die,
        "bomb": sfx_bomb, "tap": sfx_tap, "game_over": sfx_game_over, "record": sfx_record, "wave": sfx_wave,
    }
    for name, make in effects.items():
        save(name, make())
    save("music", music(), quality=4)


if __name__ == "__main__":
    main()
