#!/usr/bin/env python3
"""Tonos de alarma originales de BusNap, sintetizados desde cero.

    python3 Data/build_sounds.py

Escribe BusNap/Resources/Sounds/alarm.mp3 (Clásica), alarm2.mp3 (Pulso) y
alarm3.mp3 (Amanecer). No usa grabaciones ni muestras de nadie. Necesita numpy
y ffmpeg.
"""
import subprocess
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


for name, track in (("alarm", clasica()), ("alarm2", pulso()), ("alarm3", amanecer())):
    track = np.tanh(1.5 * track / np.abs(track).max())  # más presencia en la bocina del iPhone
    pcm = (track / np.abs(track).max() * 0.84 * 32_767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    "-c:a", "libmp3lame", "-b:a", "192k", "-metadata", "title=BusNap", str(OUT / f"{name}.mp3")],
                   input=pcm, check=True)
