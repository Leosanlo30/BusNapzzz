#!/usr/bin/env python3
"""Sonidos originales de BusNap, sintetizados desde cero.

    python3 Data/build_sounds.py            # todos
    python3 Data/build_sounds.py ticket     # solo uno

Escribe en BusNap/Resources/Sounds: alarm.mp3 (Clásica), alarm2.mp3 (Pulso),
alarm3.mp3 (Amanecer) y ticket.caf (el boleto al imprimirse). No usa
grabaciones ni muestras de nadie. Necesita numpy y ffmpeg.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

RATE = 44_100
OUT = Path(__file__).resolve().parent.parent / "BusNap/Resources/Sounds"


def note(freq, seconds, partials, attack=0.004, decay=None):
    """Suma de armónicos (múltiplo, volumen); con `decay`, se apaga como una campana."""
    t = np.arange(int(seconds * RATE)) / RATE
    wave = sum(level * np.sin(2 * np.pi * freq * k * t) * (np.exp(-t * k**0.6 / decay) if decay else 1)
               for k, level in partials)
    fade = np.minimum(1, t / attack) * np.minimum(1, (seconds - t) / 0.012)
    return wave * fade


def mix(length, events):
    track = np.zeros(int(length * RATE))
    for start, wave, level in events:
        i = int(start * RATE)
        end = min(len(track), i + len(wave))
        track[i:end] += wave[: end - i] * level
    return track


def clasica():
    """Reloj despertador: cuatro pitidos y una pausa, alternando dos alturas."""
    partials = [(1, 1), (2, 0.45), (3, 0.35), (5, 0.12)]
    events = []
    for bar in range(8):
        freq = 988 if bar % 2 == 0 else 1175
        events += [(bar + beep * 0.15, note(freq, 0.1, partials), 1) for beep in range(4)]
    return mix(8, events)


def pulso():
    """Madera percutida que insiste: grave, grave, aguda, con contratiempo."""
    partials = [(1, 1), (2, 0.3), (3.93, 0.5), (9.2, 0.12)]
    pattern = [(0, 659), (0.25, 659), (0.5, 988), (0.875, 784), (1.125, 988), (1.5, 1319), (1.75, 988)]
    events = [(bar * 2 + at, note(freq, 0.45, partials, 0.002, 0.16), 0.8 + 0.2 * (at in (0, 0.5, 1.5)))
              for bar in range(4) for at, freq in pattern]
    return mix(8, events)


def amanecer():
    """Campanas que suben y crecen: empieza suave y termina a todo volumen."""
    partials = [(1, 1), (2, 0.5), (3, 0.25), (4.2, 0.12)]
    scale = [523, 659, 784, 988, 1047, 1319, 1568, 1976]
    events = []
    for step in range(32):
        at = step * 0.3
        climb = step // 8
        freq = scale[min(step % 8, 3 + climb + step % 2)]
        events.append((at, note(freq, 1.6, partials, 0.006, 0.55), 0.35 + 0.65 * step / 31))
        if step % 4 == 0:
            events.append((at, note(freq / 2, 1.8, partials, 0.01, 0.7), 0.25 + 0.4 * step / 31))
    return mix(10.8, events)


# Los tres tirones de `TicketPrinter.pulls`: a qué hora empieza cada uno, cuánto dura y cuánto papel sale.
PULLS = [(0.0, 0.2, 0.36), (0.28, 0.2, 0.34), (0.56, 0.28, 0.30)]


def band(noise, low, high):
    """Deja pasar solo de `low` a `high` Hz, con orillas suaves."""
    freqs = np.fft.rfftfreq(len(noise), 1 / RATE)
    gate = 1 / (1 + (low / np.maximum(freqs, 1)) ** 6) / (1 + (freqs / high) ** 6)
    return np.fft.irfft(np.fft.rfft(noise) * gate, len(noise))


def boleto():
    """La maquinita del camión: el motor empuja el papel a pasos, frena y hace tac. Al final, el papel queda suelto."""
    rng = np.random.default_rng(60)
    track = np.zeros(int(1.0 * RATE))
    ring = np.arange(int(0.012 * RATE)) / RATE
    # Cada paso del motor golpea la caja de plástico, que suena un instante.
    step = sum(level * np.sin(2 * np.pi * freq * ring) * np.exp(-ring / decay)
               for freq, level, decay in ((740, 0.7, 0.0030), (1_850, 1, 0.0018), (3_300, 0.6, 0.0011)))
    tac = sum(level * np.sin(2 * np.pi * freq * ring) * np.exp(-ring / decay)
              for freq, level, decay in ((520, 1, 0.0035), (1_400, 0.6, 0.0016)))
    for start, seconds, paper in PULLS:
        t = np.arange(int(seconds * RATE)) / RATE
        speed = (1 - t / seconds) ** 0.8  # sale rápido y frena, como el papel en pantalla
        pace = 95 + 150 * speed * paper / 0.36
        phase = np.cumsum(pace) / RATE
        motor = np.zeros(len(t))
        motor[np.flatnonzero(np.diff(np.floor(phase), prepend=-1))] = 1
        motor = np.convolve(motor * (0.35 + 0.65 * speed), step)[: len(t)]
        rub = band(rng.standard_normal(len(t)), 2_600, 7_500) * speed * 0.30
        fade = np.minimum(1, t / 0.004) * np.minimum(1, (seconds - t) / 0.02)
        i = int(start * RATE)
        track[i:i + len(t)] += (motor + rub) * fade
        j = i + int((seconds - 0.012) * RATE)
        track[j:j + len(tac)] += tac * 0.55
    end = PULLS[-1][0] + PULLS[-1][1]
    t = np.arange(int(0.09 * RATE)) / RATE
    flick = band(rng.standard_normal(len(t)), 1_800, 6_000) * np.minimum(1, t / 0.006) * np.exp(-t / 0.020) * 0.30
    i = int((end + 0.02) * RATE)
    track[i:i + len(flick)] += flick
    return track


def write(name, track, drive, peak, *codec):
    track = np.tanh(drive * track / np.abs(track).max())  # más presencia en la bocina del iPhone
    pcm = (track / np.abs(track).max() * peak * 32_767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    *codec, "-metadata", "title=BusNap", str(OUT / name)], input=pcm, check=True)


MP3 = ("-c:a", "libmp3lame", "-b:a", "192k")
SOUNDS = {
    "alarm": lambda: write("alarm.mp3", clasica(), 1.5, 0.84, *MP3),
    "alarm2": lambda: write("alarm2.mp3", pulso(), 1.5, 0.84, *MP3),
    "alarm3": lambda: write("alarm3.mp3", amanecer(), 1.5, 0.84, *MP3),
    "ticket": lambda: write("ticket.caf", boleto(), 1.2, 0.7, "-c:a", "pcm_s16le"),
}

for name in sys.argv[1:] or SOUNDS:
    SOUNDS[name]()
