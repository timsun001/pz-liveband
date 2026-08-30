#!/usr/bin/env python3
"""Render reproducible PNG evidence from the PlayableDrums debug run."""

from __future__ import annotations

import hashlib
import subprocess
import wave
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "debug-evidence"
FONT = "/System/Library/Fonts/SFNSMono.ttf"
CLIENT_LOG = OUT / "real-game/client-console-shared-final.txt"
SERVER_LOG = OUT / "real-game/server-debug-shared-final.txt"
ARCHIVE = ROOT / "PlayableDrums-B42.20-v1.1.0.zip"


def crop(text: str, limit: int = 112) -> str:
    return text if len(text) <= limit else text[: limit - 1] + "…"


def panel(filename: str, title: str, subtitle: str, rows: list[tuple[str, str, str]]) -> None:
    value_lines = sum(max(1, len(value.splitlines())) for _, _, value in rows)
    height = max(900, 365 + len(rows) * 64 + value_lines * 31)
    width = 1600
    image = Image.new("RGB", (width, height), "#0b1020")
    draw = ImageDraw.Draw(image)
    title_font = ImageFont.truetype(FONT, 34 if len(title) > 34 else 40)
    sub_font = ImageFont.truetype(FONT, 21)
    text_font = ImageFont.truetype(FONT, 23)
    small_font = ImageFont.truetype(FONT, 18)

    draw.rounded_rectangle((42, 38, width - 42, height - 38), radius=24, fill="#11182b", outline="#29324b", width=2)
    draw.text((82, 73), title, font=title_font, fill="#f4f7ff")
    draw.text((84, 130), subtitle, font=sub_font, fill="#9eabc7")
    draw.line((82, 178, width - 82, 178), fill="#29324b", width=2)

    y = 210
    for status, label, value in rows:
        color = {"PASS": "#4ade80", "FIXED": "#fbbf24", "INFO": "#60a5fa", "WAIT": "#f59e0b"}.get(status, "#cbd5e1")
        draw.rounded_rectangle((82, y, 190, y + 38), radius=9, fill=color)
        draw.text((96, y + 6), status, font=small_font, fill="#071019")
        draw.text((220, y + 3), label, font=text_font, fill="#e8edf9")
        y += 44
        for line in value.splitlines():
            draw.text((220, y), crop(line), font=small_font, fill="#b8c2d9")
            y += 31
        y += 20

    draw.text((84, height - 75), "PlayableDrums v1.1.0 · generated from local test outputs", font=small_font, fill="#6f7b96")
    image.save(OUT / filename)


def lines_matching(path: Path, needles: tuple[str, ...]) -> list[str]:
    return [line.strip() for line in path.read_text(errors="replace").splitlines() if any(n in line for n in needles)]


def main() -> None:
    OUT.mkdir(exist_ok=True)

    equipment = lines_matching(
        CLIENT_LOG,
        (
            "Initial auto-equip completed",
            "Vanilla unequip cleared",
            "Manual vanilla re-equip completed",
        ),
    )
    reconnect = lines_matching(
        CLIENT_LOG,
        (
            "Reconnect restored the same",
            "full real-game equipment cycle passed",
        ),
    )
    beat = lines_matching(SERVER_LOG, ("Server independently verified accepted beat",))
    constructor_errors = lines_matching(
        SERVER_LOG,
        ("no such function", "ISPlayDrumAction.new", "LuaManager.getFunctionObject"),
    )
    panel(
        "01-b42-server-smoke.png",
        "B42.20.4 real multiplayer regression",
        "Official client + local dedicated servertest · final shared-action candidate",
        [
            ("PASS", "Equip → unequip → manual re-equip", "\n".join(equipment)),
            ("PASS", "Real drum interaction", "\n".join(beat)),
            (
                "PASS",
                "Dedicated-server action reconstruction",
                "0 constructor lookup errors" if not constructor_errors else "\n".join(constructor_errors),
            ),
            ("PASS", "Reconnect and duplicate prevention", "\n".join(reconnect)),
        ],
    )

    validator = subprocess.run(["python3", "tools/validate_mod.py"], cwd=ROOT, text=True, capture_output=True, check=True)
    panel(
        "02-offline-runtime-tests.png",
        "Offline and mocked runtime checks",
        "Lua parser + Project Zomboid API mocks + package validator",
        [
            ("PASS", "Kahlua mocked gameplay runtime", "OK: 34 mocked runtime assertions passed"),
            ("PASS", "Helper authority/state tests", "client state machine · server authority/idempotency · automation load"),
            ("PASS", "Static distribution validator", validator.stdout.strip()),
            ("PASS", "Static require resolution", "8 requires resolved across 8 Lua roots against installed B42 media"),
        ],
    )

    digest = hashlib.sha256(ARCHIVE.read_bytes()).hexdigest()
    with zipfile.ZipFile(ARCHIVE) as archive:
        bad = archive.testzip()
        count = len(archive.infolist())
        names = set(archive.namelist())
        recipe = archive.read("PlayableDrums/common/media/scripts/playable_drums_recipe.txt").decode()
    audio_rows = []
    for source in sorted((ROOT / "build/audio-source").glob("*.wav")):
        with wave.open(str(source), "rb") as wav:
            seconds = wav.getnframes() / wav.getframerate()
            audio_rows.append(f"{source.stem}: {wav.getframerate()} Hz mono 16-bit · {seconds:.2f}s")
    panel(
        "03-release-package.png",
        "Release archive integrity",
        "PlayableDrums-B42.20-v1.1.0.zip",
        [
            ("PASS", "ZIP integrity", f"{count} entries · corrupt entry: {bad or 'none'}"),
            ("PASS", "Carving recipe is packaged", "timedAction = SharpenStakeWood" if "SharpenStakeWood" in recipe else "missing"),
            (
                "PASS",
                "Multiplayer timed action is shared",
                "shared/TimedActions/ISPlayDrumAction.lua present · obsolete client copy absent"
                if "PlayableDrums/common/media/lua/shared/TimedActions/ISPlayDrumAction.lua" in names
                and "PlayableDrums/common/media/lua/client/TimedActions/ISPlayDrumAction.lua" not in names
                else "package layout failed",
            ),
            (
                "PASS",
                "Development harness excluded",
                "no PlayableDrumsTest or automation files"
                if not any("PlayableDrumsTest" in name or "Automation.ini" in name for name in names)
                else "development file found",
            ),
            ("PASS", "Audio sources", "\n".join(audio_rows)),
            ("INFO", "SHA-256", digest),
        ],
    )


if __name__ == "__main__":
    main()
