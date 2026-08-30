#!/usr/bin/env python3
"""Generate original, dependency-free drum samples for the mod.

The synthesis is deterministic so packaged assets can always be rebuilt.
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


RATE = 44_100
ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build" / "audio-source"


def clamp(value: float) -> float:
    return max(-1.0, min(1.0, value))


def write_wave(name: str, samples: list[float]) -> None:
    OUTPUT.mkdir(parents=True, exist_ok=True)
    peak = max(abs(sample) for sample in samples) or 1.0
    gain = 0.92 / peak
    pcm = b"".join(struct.pack("<h", int(clamp(sample * gain) * 32767)) for sample in samples)
    with wave.open(str(OUTPUT / name), "wb") as audio:
        audio.setnchannels(1)
        audio.setsampwidth(2)
        audio.setframerate(RATE)
        audio.writeframes(pcm)


def kick() -> list[float]:
    duration = 0.55
    phase = 0.0
    result = []
    for index in range(int(RATE * duration)):
        t = index / RATE
        frequency = 47.0 + 105.0 * math.exp(-t * 24.0)
        phase += 2.0 * math.pi * frequency / RATE
        body = math.sin(phase) * math.exp(-t * 8.0)
        click = random.Random(index + 17).uniform(-1.0, 1.0) * math.exp(-t * 90.0)
        result.append(body + 0.22 * click)
    return result


def tom() -> list[float]:
    duration = 0.62
    phase = 0.0
    result = []
    rng = random.Random(4220)
    for index in range(int(RATE * duration)):
        t = index / RATE
        frequency = 92.0 + 98.0 * math.exp(-t * 18.0)
        phase += 2.0 * math.pi * frequency / RATE
        envelope = math.exp(-t * 6.5)
        body = math.sin(phase) + 0.26 * math.sin(phase * 1.52)
        attack = rng.uniform(-1.0, 1.0) * math.exp(-t * 65.0)
        result.append(0.86 * body * envelope + 0.16 * attack)
    return result


def snare() -> list[float]:
    duration = 0.38
    phase = 0.0
    result = []
    rng = random.Random(42069)
    previous = 0.0
    for index in range(int(RATE * duration)):
        t = index / RATE
        raw = rng.uniform(-1.0, 1.0)
        bright_noise = raw - 0.72 * previous
        previous = raw
        noise = bright_noise * math.exp(-t * 13.0)
        phase += 2.0 * math.pi * 185.0 / RATE
        shell = math.sin(phase) * math.exp(-t * 17.0)
        result.append(0.82 * noise + 0.38 * shell)
    return result


def hat() -> list[float]:
    duration = 0.15
    result = []
    rng = random.Random(424242)
    previous = 0.0
    for index in range(int(RATE * duration)):
        t = index / RATE
        raw = rng.uniform(-1.0, 1.0)
        high = raw - previous
        previous = raw
        metallic = (
            0.25 * math.sin(2.0 * math.pi * 5_311.0 * t)
            + 0.20 * math.sin(2.0 * math.pi * 7_129.0 * t)
            + 0.15 * math.sin(2.0 * math.pi * 8_777.0 * t)
        )
        result.append((0.70 * high + metallic) * math.exp(-t * 34.0))
    return result


def main() -> None:
    write_wave("kick.wav", kick())
    write_wave("tom.wav", tom())
    write_wave("snare.wav", snare())
    write_wave("hat.wav", hat())
    print(f"Generated four original samples in {OUTPUT}")


if __name__ == "__main__":
    main()

