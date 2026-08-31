#!/usr/bin/env python3
"""Generate deterministic, original plucked-guitar note samples."""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


RATE = 44_100
ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build" / "guitar-audio-source"
NOTE_IDS = (
    "c3", "cs3", "d3", "ds3", "e3", "f3",
    "fs3", "g3", "gs3", "a3", "as3", "b3",
    "c4", "cs4", "d4", "ds4", "e4", "f4",
    "fs4", "g4", "gs4", "a4", "as4", "b4",
)


def plucked_string(midi_note: int) -> list[float]:
    frequency = 440.0 * 2.0 ** ((midi_note - 69) / 12.0)
    duration = 1.85
    sample_count = int(RATE * duration)
    delay = max(2, round(RATE / frequency))
    rng = random.Random(42_200 + midi_note)

    # A shaped noise burst through a Karplus-Strong delay line creates an
    # original string-like source without shipping third-party recordings.
    ring = [rng.uniform(-1.0, 1.0) for _ in range(delay)]
    for index in range(1, delay):
        ring[index] = 0.58 * ring[index] + 0.42 * ring[index - 1]

    result: list[float] = []
    damping = 0.9962 - (midi_note - 48) * 0.000035
    for index in range(sample_count):
        position = index % delay
        current = ring[position]
        following = ring[(position + 1) % delay]
        ring[position] = damping * 0.5 * (current + following)

        time = index / RATE
        soundboard = (
            0.08 * math.sin(2.0 * math.pi * frequency * 2.0 * time)
            + 0.035 * math.sin(2.0 * math.pi * frequency * 3.0 * time)
        ) * math.exp(-time * 4.2)
        pick = rng.uniform(-1.0, 1.0) * math.exp(-time * 145.0)
        result.append(0.84 * current + soundboard + 0.08 * pick)
    return result


def write_wave(path: Path, samples: list[float]) -> None:
    peak = max(abs(sample) for sample in samples) or 1.0
    gain = 0.78 / peak
    pcm = b"".join(
        struct.pack("<h", int(max(-1.0, min(1.0, sample * gain)) * 32767))
        for sample in samples
    )
    with wave.open(str(path), "wb") as audio:
        audio.setnchannels(1)
        audio.setsampwidth(2)
        audio.setframerate(RATE)
        audio.writeframes(pcm)


def main() -> None:
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for offset, note_id in enumerate(NOTE_IDS):
        write_wave(OUTPUT / f"{note_id}.wav", plucked_string(48 + offset))
    print(f"Generated {len(NOTE_IDS)} original guitar notes in {OUTPUT}")


if __name__ == "__main__":
    main()
