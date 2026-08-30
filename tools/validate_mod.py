#!/usr/bin/env python3
"""Small offline validator for the Playable Drums distribution."""

from __future__ import annotations

import json
import re
import sys
import wave
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "PlayableDrums" / "common"


def fail(message: str) -> None:
    print(f"FAIL: {message}")
    raise SystemExit(1)


def check_balanced_lua(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    scrubbed = re.sub(r"--\[\[.*?\]\]", "", text, flags=re.S)
    scrubbed = re.sub(r"--[^\n]*", "", scrubbed)
    scrubbed = re.sub(r'"(?:\\.|[^"\\])*"', '""', scrubbed)

    pairs = {"(": ")", "[": "]", "{": "}"}
    stack: list[tuple[str, int]] = []
    for line_no, line in enumerate(scrubbed.splitlines(), 1):
        for char in line:
            if char in pairs:
                stack.append((char, line_no))
            elif char in pairs.values():
                if not stack or pairs[stack[-1][0]] != char:
                    fail(f"{path}: unmatched {char!r} on line {line_no}")
                stack.pop()
    if stack:
        char, line_no = stack[-1]
        fail(f"{path}: unmatched {char!r} opened on line {line_no}")

    function_count = len(re.findall(r"\bfunction\b", scrubbed))
    block_count = len(re.findall(r"\b(?:if|for|while)\b[^\n]*\b(?:then|do)\b", scrubbed))
    end_count = len(re.findall(r"\bend\b", scrubbed))
    if end_count < function_count + block_count:
        fail(f"{path}: too few 'end' tokens for the visible Lua blocks")


def main() -> int:
    required = [
        MOD / "mod.info",
        MOD / "media/scripts/playable_drums_recipe.txt",
        MOD / "media/scripts/playable_drums_sounds.txt",
        MOD / "media/lua/client/PlayableDrums_Client.lua",
        MOD / "media/lua/shared/TimedActions/ISPlayDrumAction.lua",
        MOD / "media/lua/server/PlayableDrums_Server.lua",
    ]
    for path in required:
        if not path.is_file():
            fail(f"missing required file: {path}")

    for path in (
        MOD / "media/AnimSets",
        MOD / "media/actiongroups",
        ROOT / "PlayableDrums/42.0/media/AnimSets",
        ROOT / "PlayableDrums/42.0/media/actiongroups",
    ):
        if not path.is_dir():
            fail(f"missing compatibility directory: {path}")

    info = (MOD / "mod.info").read_text(encoding="utf-8")
    for field in ("id=PlayableDrums", "modversion=1.0.1", "versionMin=42.20.0"):
        if field not in info:
            fail(f"mod.info is missing {field!r}")

    recipe = (MOD / "media/scripts/playable_drums_recipe.txt").read_text(encoding="utf-8")
    for token in (
        "craftRecipe CarveDrumsticks",
        "timedAction = SharpenStakeWood",
        "[Base.TreeBranch2]",
        "tags[SharpKnife] mode:keep",
        "item 2 Base.Drumstick",
        "category = Carving",
    ):
        if token not in recipe:
            fail(f"recipe is missing {token!r}")

    for path in (MOD / "media/lua/shared/Translate").glob("*/*.json"):
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            fail(f"invalid UTF-8 JSON in {path}: {exc}")
        if not isinstance(payload, dict) or not payload:
            fail(f"translation must be a non-empty object: {path}")

    for path in (MOD / "media/lua").rglob("*.lua"):
        check_balanced_lua(path)

    sound_dir = MOD / "media/sound/PlayableDrums"
    for name in ("kick.wav", "tom.wav", "snare.wav", "hat.wav"):
        source = ROOT / "build/audio-source" / name
        if not source.is_file():
            fail(f"missing generated source audio: {source}")
        with wave.open(str(source), "rb") as audio:
            if audio.getnchannels() != 1 or audio.getsampwidth() != 2:
                fail(f"audio must be mono 16-bit PCM: {source}")
            if audio.getframerate() != 44100:
                fail(f"audio must be 44.1 kHz: {source}")

        packaged = sound_dir / name.replace(".wav", ".ogg")
        if not packaged.is_file() or packaged.stat().st_size < 1000:
            fail(f"missing or suspiciously small packaged audio: {packaged}")

    print("OK: PlayableDrums structure, translations, recipe, Lua blocks, and audio passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
