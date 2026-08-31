#!/usr/bin/env python3
"""Encode generated instrument WAVs and write their deterministic PZ sound definitions."""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "build" / "instrument-audio-source"
DESTINATION = ROOT / "PlayableGuitar" / "common" / "media" / "sound" / "PlayableGuitar"
SCRIPT = ROOT / "PlayableGuitar" / "common" / "media" / "scripts" / "playable_instrument_sounds.txt"
NOTE_IDS = (
    "c3", "cs3", "d3", "ds3", "e3", "f3",
    "fs3", "g3", "gs3", "a3", "as3", "b3",
    "c4", "cs4", "d4", "ds4", "e4", "f4",
    "fs4", "g4", "gs4", "a4", "as4", "b4",
)
SOUND_IDS = (
    "C3", "Cs3", "D3", "Ds3", "E3", "F3",
    "Fs3", "G3", "Gs3", "A3", "As3", "B3",
    "C4", "Cs4", "D4", "Ds4", "E4", "F4",
    "Fs4", "G4", "Gs4", "A4", "As4", "B4",
)
VOICES = {
    "electric_guitar": ("ElectricGuitar", 0.43),
    "bass": ("Bass", 0.50),
    "banjo": ("Banjo", 0.38),
    "keytar": ("Keytar", 0.38),
    "violin": ("Violin", 0.38),
    "flute": ("Flute", 0.40),
    "saxophone": ("Saxophone", 0.40),
    "trumpet": ("Trumpet", 0.38),
    "harmonica": ("Harmonica", 0.40),
    "whistle": ("Whistle", 0.36),
    "piano": ("Piano", 0.38),
}


def sound_block(event_voice: str, folder: str, note_id: str, sound_id: str, volume: float) -> str:
    return f"""    sound PlayableGuitar_{event_voice}_Note_{sound_id}
    {{
        category = EHE: Main,
        loop = false,
        is3D = true,
        clip
        {{
            file = media/sound/PlayableGuitar/{folder}/{note_id}.ogg,
            distanceMax = 220,
            reverbFactor = 0.08,
            volume = {volume:.2f},
        }}
    }}
"""


def main() -> int:
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise SystemExit("ffmpeg is required to package instrument audio")

    blocks: list[str] = []
    encoded = 0
    for folder, (event_voice, volume) in VOICES.items():
        output_dir = DESTINATION / folder
        output_dir.mkdir(parents=True, exist_ok=True)
        for note_id, sound_id in zip(NOTE_IDS, SOUND_IDS):
            source = SOURCE / folder / f"{note_id}.wav"
            target = output_dir / f"{note_id}.ogg"
            if not source.is_file():
                raise SystemExit(f"missing generated source: {source}")
            subprocess.run(
                [ffmpeg, "-nostdin", "-loglevel", "error", "-y", "-i", str(source),
                 "-c:a", "libvorbis", "-q:a", "4", str(target)],
                check=True,
            )
            blocks.append(sound_block(event_voice, folder, note_id, sound_id, volume))
            encoded += 1

    SCRIPT.write_text("module PlayableGuitar\n{\n" + "\n".join(blocks) + "}\n", encoding="utf-8")
    print(f"Encoded {encoded} notes and wrote {SCRIPT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
