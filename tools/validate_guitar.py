#!/usr/bin/env python3
"""Offline structure and asset validator for Playable Guitar."""

from __future__ import annotations

import json
import re
import sys
import wave
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "PlayableGuitar" / "common"
TEST_MOD = ROOT / "dev" / "PlayableGuitarTest"
NOTE_IDS = (
    "c3", "cs3", "d3", "ds3", "e3", "f3",
    "fs3", "g3", "gs3", "a3", "as3", "b3",
    "c4", "cs4", "d4", "ds4", "e4", "f4",
    "fs4", "g4", "gs4", "a4", "as4", "b4",
)
INSTRUMENT_VOICES = {
    "electric_guitar": "ElectricGuitar",
    "bass": "Bass",
    "banjo": "Banjo",
    "keytar": "Keytar",
    "violin": "Violin",
    "flute": "Flute",
    "saxophone": "Saxophone",
    "trumpet": "Trumpet",
    "harmonica": "Harmonica",
    "whistle": "Whistle",
    "piano": "Piano",
}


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
        for character in line:
            if character in pairs:
                stack.append((character, line_no))
            elif character in pairs.values():
                if not stack or pairs[stack[-1][0]] != character:
                    fail(f"{path}: unmatched {character!r} on line {line_no}")
                stack.pop()
    if stack:
        character, line_no = stack[-1]
        fail(f"{path}: unmatched {character!r} opened on line {line_no}")


def main() -> int:
    required = (
        MOD / "mod.info",
        MOD / "media/scripts/playable_guitar_sounds.txt",
        MOD / "media/scripts/playable_instrument_sounds.txt",
        MOD / "media/scripts/playable_guitar_models.txt",
        MOD / "media/lua/shared/PlayableGuitar_Instruments.lua",
        MOD / "media/lua/shared/PlayableGuitar_Theory.lua",
        MOD / "media/lua/shared/TimedActions/ISPlayGuitarAction.lua",
        MOD / "media/lua/client/PlayableGuitar_Client.lua",
        MOD / "media/lua/client/ISUI/ISGuitarUI.lua",
        MOD / "media/lua/server/PlayableGuitar_Server.lua",
        TEST_MOD / "common/mod.info",
        TEST_MOD / "common/media/lua/client/PlayableGuitar_TestEnvironment.lua",
        TEST_MOD / "common/media/lua/client/PlayableGuitar_TestAutomation.lua",
        TEST_MOD / "common/media/lua/server/PlayableGuitar_TestServer.lua",
        TEST_MOD / "automation/PlayableGuitarTest_Automation.ini",
    )
    for path in required:
        if not path.is_file():
            fail(f"missing required file: {path}")

    for path in (
        MOD / "media/AnimSets",
        MOD / "media/actiongroups",
        ROOT / "PlayableGuitar/42.0/media/AnimSets",
        ROOT / "PlayableGuitar/42.0/media/actiongroups",
        TEST_MOD / "common/media/AnimSets",
        TEST_MOD / "common/media/actiongroups",
        TEST_MOD / "42.0/media/AnimSets",
        TEST_MOD / "42.0/media/actiongroups",
    ):
        if not path.is_dir():
            fail(f"missing compatibility directory: {path}")

    info = (MOD / "mod.info").read_text(encoding="utf-8")
    for field in ("id=PlayableGuitar", "modversion=1.2.0", "versionMin=42.20.0"):
        if field not in info:
            fail(f"mod.info is missing {field!r}")

    for path in (MOD / "media/lua/shared/Translate").glob("*/*.json"):
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            fail(f"invalid UTF-8 JSON in {path}: {exc}")
        if not isinstance(payload, dict) or not payload:
            fail(f"translation must be a non-empty object: {path}")

    for path in (MOD / "media/lua").rglob("*.lua"):
        check_balanced_lua(path)

    theory = (MOD / "media/lua/shared/PlayableGuitar_Theory.lua").read_text(encoding="utf-8")
    for token in ("FunctionNames", "MAJOR_SCALE", "getChord", "resolvePerformance"):
        if token not in theory:
            fail(f"functional harmony engine is missing {token!r}")

    registry = (MOD / "media/lua/shared/PlayableGuitar_Instruments.lua").read_text(encoding="utf-8")
    for token in (
        "Base.GuitarAcoustic", "Base.GuitarElectric", "Base.GuitarElectricBass",
        "Base.Banjo", "Base.Keytar", "Base.Violin", "Base.Flute", "Base.Saxophone",
        "Base.Trumpet", "Base.Harmonica", "Base.Whistle", "Base.Whistle_Bone",
        "polyphonic = false", "worldObject = true", "findNearbyPiano", "supportsPerformance",
        'actionAnim = "PlayGuitar"', 'playModel = "PlayableGuitar_Acoustic_Play"',
        'actionAnim = "CraftWeapon1H"',
        'actionAnim = "BlowGlass"', 'actionAnim = "Craft"',
    ):
        if token not in registry:
            fail(f"instrument registry is missing {token!r}")

    client = (MOD / "media/lua/client/PlayableGuitar_Client.lua").read_text(encoding="utf-8")
    for token in (
        'Events.OnGameStart.Add(PlayableGuitar.onGameStart)',
        'Events.OnKeyStartPressed.Add(PlayableGuitar.onKeyStartPressed)',
        'Events.OnFillInventoryObjectContextMenu.Add(PlayableGuitar.onFillInventoryContextMenu)',
        'Events.OnFillWorldObjectContextMenu.Add(PlayableGuitar.onFillWorldContextMenu)',
        'value = PlayableGuitar.KEY_BINDING',
        'key = Keyboard.KEY_K',
        'ISGuitarUI.open(player, instrument, definition, square)',
        'sendClientCommand(player, "PlayableGuitar", "playPerformance"',
    ):
        if token not in client:
            fail(f"guitar client is missing {token!r}")

    action = (MOD / "media/lua/shared/TimedActions/ISPlayGuitarAction.lua").read_text(encoding="utf-8")
    for token in (
        'definition.actionAnim or "Craft"',
        "setOverrideHandModelsString(nil, definition.playModel, true)",
        "setOverrideHandModels(instrument, instrument",
    ):
        if token not in action:
            fail(f"visible guitar action is missing {token!r}")

    model_text = (MOD / "media/scripts/playable_guitar_models.txt").read_text(encoding="utf-8")
    for token in (
        "model PlayableGuitar_Acoustic_Play",
        "mesh = weapons/2handed/Guitar_Acoustic",
        "attachment Bip01_Prop2",
        "rotate = 180.0 60.0 180.0",
    ):
        if token not in model_text:
            fail(f"release guitar model is missing {token!r}")

    anim_node = MOD / "media/AnimSets/player/actions/PlayGuitar.xml"
    animation = MOD / "media/anims_X/Bob/PlayableGuitar_PlayGuitar.x"
    if not anim_node.is_file() or not animation.is_file():
        fail("custom PlayGuitar animation assets are missing")
    node_text = anim_node.read_text(encoding="utf-8")
    animation_text = animation.read_text(encoding="utf-8", errors="replace")
    for token in ("<m_Name>PlayGuitar</m_Name>",
                  "<m_AnimName>PlayableGuitar_PlayGuitar</m_AnimName>",
                  "<m_Looped>true</m_Looped>"):
        if token not in node_text:
            fail(f"PlayGuitar AnimNode is missing {token!r}")
    if "AnimationSet PlayableGuitar_PlayGuitar" not in animation_text:
        fail("custom guitar .x file has the wrong AnimationSet name")

    ui = (MOD / "media/lua/client/ISUI/ISGuitarUI.lua").read_text(encoding="utf-8")
    for token in (
        '"CHORD_MODE"', '"NOTE_MODE"', "Keyboard.KEY_1", "Keyboard.KEY_EQUALS",
        "keySelector", "octaveSelector",
    ):
        if token not in ui:
            fail(f"guitar UI is missing {token!r}")

    server = (MOD / "media/lua/server/PlayableGuitar_Server.lua").read_text(encoding="utf-8")
    for token in ("getHeldInstrument", "supportsPerformance", "isRateLimited", "addSound"):
        if token not in server:
            fail(f"server validation is missing {token!r}")

    sounds = (MOD / "media/scripts/playable_guitar_sounds.txt").read_text(encoding="utf-8")
    for note_id in NOTE_IDS:
        source = ROOT / "build/guitar-audio-source" / f"{note_id}.wav"
        packaged = MOD / "media/sound/PlayableGuitar" / f"{note_id}.ogg"
        if not source.is_file():
            fail(f"missing generated guitar source: {source}")
        with wave.open(str(source), "rb") as audio:
            if audio.getnchannels() != 1 or audio.getsampwidth() != 2:
                fail(f"guitar source must be mono 16-bit PCM: {source}")
            if audio.getframerate() != 44_100:
                fail(f"guitar source must be 44.1 kHz: {source}")
        if not packaged.is_file() or packaged.stat().st_size < 5_000:
            fail(f"missing or suspiciously small guitar Ogg: {packaged}")
        if packaged.read_bytes()[:4] != b"OggS":
            fail(f"invalid Ogg header: {packaged}")
        if f"media/sound/PlayableGuitar/{note_id}.ogg" not in sounds:
            fail(f"sound script does not reference {note_id}.ogg")

    instrument_sounds = (MOD / "media/scripts/playable_instrument_sounds.txt").read_text(
        encoding="utf-8"
    )
    for folder, event_voice in INSTRUMENT_VOICES.items():
        for note_id, sound_id in zip(NOTE_IDS, PlayableGuitarTheorySoundIds()):
            source = ROOT / "build/instrument-audio-source" / folder / f"{note_id}.wav"
            packaged = MOD / "media/sound/PlayableGuitar" / folder / f"{note_id}.ogg"
            if not source.is_file():
                fail(f"missing generated {folder} source: {source}")
            with wave.open(str(source), "rb") as audio:
                if audio.getnchannels() != 1 or audio.getsampwidth() != 2:
                    fail(f"{folder} source must be mono 16-bit PCM: {source}")
                if audio.getframerate() != 44_100:
                    fail(f"{folder} source must be 44.1 kHz: {source}")
            if not packaged.is_file() or packaged.stat().st_size < 3_000:
                fail(f"missing or suspiciously small {folder} Ogg: {packaged}")
            if packaged.read_bytes()[:4] != b"OggS":
                fail(f"invalid Ogg header: {packaged}")
            event = f"PlayableGuitar_{event_voice}_Note_{sound_id}"
            if event not in instrument_sounds:
                fail(f"sound script is missing {event}")

    print("OK: PlayableGuitar structure, theory, UI, networking, Lua blocks, and audio passed.")
    return 0


def PlayableGuitarTheorySoundIds() -> tuple[str, ...]:
    return (
        "C3", "Cs3", "D3", "Ds3", "E3", "F3",
        "Fs3", "G3", "Gs3", "A3", "As3", "B3",
        "C4", "Cs4", "D4", "Ds4", "E4", "F4",
        "Fs4", "G4", "Gs4", "A4", "As4", "B4",
    )


if __name__ == "__main__":
    sys.exit(main())
