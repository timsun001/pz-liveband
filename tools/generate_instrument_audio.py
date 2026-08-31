#!/usr/bin/env python3
"""Generate deterministic, original note samples for every supported instrument voice."""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build" / "instrument-audio-source"
RATE = 44_100
NOTE_IDS = (
    "c3", "cs3", "d3", "ds3", "e3", "f3",
    "fs3", "g3", "gs3", "a3", "as3", "b3",
    "c4", "cs4", "d4", "ds4", "e4", "f4",
    "fs4", "g4", "gs4", "a4", "as4", "b4",
)
VOICES = {
    "electric_guitar": ("electric", 48, 1.45),
    "bass": ("bass", 36, 1.55),
    "banjo": ("banjo", 48, 1.15),
    "keytar": ("keytar", 48, 1.20),
    "violin": ("violin", 48, 1.35),
    "flute": ("flute", 60, 1.30),
    "saxophone": ("saxophone", 48, 1.30),
    "trumpet": ("trumpet", 48, 1.25),
    "harmonica": ("harmonica", 60, 1.20),
    "whistle": ("whistle", 72, 1.05),
    "piano": ("piano", 48, 1.65),
}


def frequency(midi_note: int) -> float:
    return 440.0 * 2.0 ** ((midi_note - 69) / 12.0)


def envelope(t: float, duration: float, attack: float, release: float, decay: float = 0.0) -> float:
    value = min(1.0, t / max(attack, 0.0001))
    if decay:
        value *= math.exp(-decay * t)
    if t > duration - release:
        value *= max(0.0, (duration - t) / release)
    return value


def synthesize(kind: str, hz: float, duration: float, seed: int) -> list[float]:
    rng = random.Random(seed)
    phase_jitter = [rng.random() * math.tau for _ in range(10)]
    samples: list[float] = []
    for index in range(int(RATE * duration)):
        t = index / RATE
        vibrato = 1.0
        value = 0.0

        if kind in {"violin", "flute", "saxophone", "trumpet", "harmonica"}:
            vibrato += 0.004 * math.sin(math.tau * 5.2 * t)
        phase = math.tau * hz * vibrato * t

        if kind == "electric":
            env = envelope(t, duration, 0.004, 0.20, 2.2)
            raw = sum((1.0 / harmonic) * math.sin(phase * harmonic + phase_jitter[harmonic])
                      for harmonic in range(1, 7))
            value = math.tanh(1.7 * raw) * env
        elif kind == "bass":
            env = envelope(t, duration, 0.003, 0.24, 1.65)
            value = (math.sin(phase) + 0.38 * math.sin(2 * phase)
                     + 0.15 * math.sin(3 * phase)) * env
            value += 0.09 * math.sin(0.5 * phase) * envelope(t, duration, 0.002, 0.18, 3.0)
        elif kind == "banjo":
            env = envelope(t, duration, 0.002, 0.15, 4.2)
            value = sum((1.0 / math.sqrt(harmonic))
                        * math.sin(phase * harmonic + phase_jitter[harmonic])
                        for harmonic in range(1, 8)) * env
            value += (rng.random() * 2 - 1) * 0.08 * math.exp(-42 * t)
        elif kind == "keytar":
            env = envelope(t, duration, 0.015, 0.16, 0.55)
            saw = sum(math.sin(phase * harmonic) / harmonic for harmonic in range(1, 9))
            value = (0.78 * saw + 0.22 * math.sin(phase * 0.5)) * env
        elif kind == "violin":
            env = envelope(t, duration, 0.075, 0.20, 0.18)
            value = sum((1.0 / harmonic) * math.sin(phase * harmonic)
                        for harmonic in range(1, 8)) * env
            value += (rng.random() * 2 - 1) * 0.018 * env
        elif kind == "flute":
            env = envelope(t, duration, 0.065, 0.18, 0.12)
            value = (math.sin(phase) + 0.13 * math.sin(2 * phase)
                     + 0.045 * math.sin(3 * phase)) * env
            value += (rng.random() * 2 - 1) * 0.025 * env
        elif kind == "saxophone":
            env = envelope(t, duration, 0.045, 0.17, 0.25)
            growl = 1.0 + 0.018 * math.sin(math.tau * 31 * t)
            value = sum((0.82 / harmonic) * math.sin(phase * harmonic * growl)
                        for harmonic in range(1, 8)) * env
        elif kind == "trumpet":
            env = envelope(t, duration, 0.035, 0.16, 0.22)
            brightness = min(1.0, t / 0.12)
            value = sum((brightness ** (harmonic - 1)) * (0.9 / harmonic)
                        * math.sin(phase * harmonic)
                        for harmonic in range(1, 8)) * env
        elif kind == "harmonica":
            env = envelope(t, duration, 0.025, 0.15, 0.28)
            value = sum((0.95 / harmonic) * math.sin(phase * harmonic)
                        for harmonic in (1, 3, 5, 7, 9)) * env
            value *= 1.0 + 0.055 * math.sin(math.tau * 6.1 * t)
        elif kind == "whistle":
            env = envelope(t, duration, 0.035, 0.13, 0.22)
            value = (math.sin(phase) + 0.06 * math.sin(2 * phase)) * env
            value += (rng.random() * 2 - 1) * 0.012 * env
        elif kind == "piano":
            env = envelope(t, duration, 0.003, 0.24, 1.55)
            value = sum((1.0 / (harmonic ** 1.25))
                        * math.sin(phase * harmonic + phase_jitter[harmonic])
                        for harmonic in range(1, 9)) * env
            value += 0.08 * math.sin(phase * 2.003) * envelope(t, duration, 0.002, 0.2, 2.4)
        else:
            raise ValueError(kind)

        samples.append(value)
    return samples


def write_wave(path: Path, samples: list[float]) -> None:
    peak = max(abs(sample) for sample in samples) or 1.0
    gain = 0.86 / peak
    pcm = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, sample * gain)) * 32767))
                   for sample in samples)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as audio:
        audio.setnchannels(1)
        audio.setsampwidth(2)
        audio.setframerate(RATE)
        audio.writeframes(pcm)


def main() -> int:
    generated = 0
    for voice_index, (voice, (kind, base_midi, duration)) in enumerate(VOICES.items()):
        for note_index, note_id in enumerate(NOTE_IDS):
            samples = synthesize(kind, frequency(base_midi + note_index), duration,
                                 10_000 + voice_index * 100 + note_index)
            write_wave(OUTPUT / voice / f"{note_id}.wav", samples)
            generated += 1
    print(f"Generated {generated} original instrument notes in {OUTPUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
