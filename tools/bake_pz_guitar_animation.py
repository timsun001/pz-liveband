#!/usr/bin/env python3
"""Bake a retargeted guitar performance into a native PZ ``.x`` clip.

The retarget specs in ``artifacts/animation-previews`` contain rotations in
the author-space convention used by the project's preview tools. This baker
freezes the known-good vanilla Bob pose, applies the retargeted upper-body
rotations, and closes every track at the loop boundary. No private AnimForge
checkout is required to reproduce the release asset.
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

import numpy as np

from render_pz_guitar_preview import XClip, euler_to_quat, matching_brace, qconj, qmul, qnorm


TRACK_KIND = {"R": (0, 4), "S": (1, 3), "T": (2, 3)}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--retarget-json", type=Path, required=True)
    parser.add_argument("--base-x", type=Path, required=True)
    parser.add_argument("--dst", type=Path, required=True)
    parser.add_argument("--animforge-root", type=Path)  # old-build compatibility
    parser.add_argument("--base-set", default="Bob_IdleRifle")
    parser.add_argument("--animation-set", default="PlayableGuitar_PlayGuitar")
    parser.add_argument("--ticks-per-second", type=int, default=4800)
    return parser.parse_args()


def format_values(values: np.ndarray) -> str:
    return ",".join(f"{float(value):.6f}" for value in values)


def key_block(kind: str, keys: list[tuple[int, np.ndarray]], indent: str = "  ") -> str:
    key_type, component_count = TRACK_KIND[kind]
    lines = [f"{indent}AnimationKey {kind} {{", f"{indent} {key_type};", f"{indent} {len(keys)};"]
    for index, (tick, values) in enumerate(keys):
        suffix = "," if index + 1 < len(keys) else ";"
        lines.append(f"{indent} {tick};{component_count};{format_values(values)};;{suffix}")
    lines.append(f"{indent}}}")
    return "\n".join(lines)


def animation_blocks(text: str, set_name: str):
    set_match = re.search(rf"\bAnimationSet\s+{re.escape(set_name)}\s*\{{", text)
    if not set_match:
        raise ValueError(f"animation set {set_name!r} not found")
    set_close = matching_brace(text, set_match.end() - 1)
    cursor = set_match.end()
    while cursor < set_close:
        match = re.search(r"\bAnimation\s*\{", text[cursor:set_close])
        if not match:
            break
        opening = cursor + match.end() - 1
        close = matching_brace(text, opening)
        block = text[opening + 1:close]
        bone_match = re.search(r"\{\s*([A-Za-z0-9_]+)\s*\}", block)
        if bone_match:
            yield bone_match.group(1), opening, close
        cursor = close + 1


def replace_track(block: str, kind: str, replacement: str) -> str:
    match = re.search(rf"\bAnimationKey\s+{kind}\s*\{{", block)
    if not match:
        raise ValueError(f"missing {kind} track")
    close = matching_brace(block, match.end() - 1)
    return block[:match.start()] + replacement + block[close + 1:]


def bake(base_path: Path, spec: dict, base_set: str, output_set: str, ticks_per_second: int) -> tuple[str, dict]:
    clip = XClip(base_path)
    if clip.set_name != base_set:
        raise ValueError(f"expected base set {base_set!r}, found {clip.set_name!r}")

    frames = spec.get("frames") or []
    duration = float(spec.get("source_duration") or 0.0)
    if not frames or duration <= 0.0:
        raise ValueError("retarget spec has no usable frames or duration")
    duration_tick = int(round(duration * ticks_per_second))
    deltas_by_bone: dict[str, list[tuple[int, list[float]]]] = {}
    for frame in frames:
        tick = min(duration_tick, int(round(float(frame["time"]) * ticks_per_second)))
        for bone, delta in frame["deltas"].items():
            deltas_by_bone.setdefault(bone, []).append((tick, delta))
    for timeline in deltas_by_bone.values():
        timeline.append((duration_tick, list(timeline[0][1])))

    source = base_path.read_text(encoding="utf-8", errors="replace")
    replacements: list[tuple[int, int, str]] = []
    for bone, opening, close in animation_blocks(source, base_set):
        tracks = clip.tracks.get(bone, {})
        if not all(kind in tracks for kind in TRACK_KIND):
            continue
        block = source[opening + 1:close]
        for kind in ("S", "R", "T"):
            base_value = XClip._sample_keys(tracks[kind], 0, rotation=(kind == "R"))
            if kind == "R" and bone in deltas_by_bone:
                keys = [(tick, qnorm(qmul(qconj(euler_to_quat(delta)), base_value))) for tick, delta in deltas_by_bone[bone]]
            else:
                keys = [(0, base_value), (duration_tick, base_value)]
            block = replace_track(block, kind, key_block(kind, keys))
        replacements.append((opening + 1, close, block))

    for start, end, replacement in reversed(replacements):
        source = source[:start] + replacement + source[end:]
    source, renamed = re.subn(
        rf"(\bAnimationSet\s+){re.escape(base_set)}(\s*\{{)",
        rf"\g<1>{output_set}\g<2>", source, count=1,
    )
    if renamed != 1:
        raise ValueError("could not rename output animation set")
    return source, {
        "ok": True,
        "animationSet": output_set,
        "retargetMode": spec.get("retarget_mode", "upper-body"),
        "sourceDurationSeconds": duration,
        "durationTick": duration_tick,
        "ticksPerSecond": ticks_per_second,
        "animatedBones": sorted(deltas_by_bone),
        "frozenTrackBones": len(replacements),
    }


def main() -> int:
    args = parse_args()
    spec = json.loads(args.retarget_json.read_text(encoding="utf-8"))
    text, report = bake(args.base_x, spec, args.base_set, args.animation_set, args.ticks_per_second)
    args.dst.parent.mkdir(parents=True, exist_ok=True)
    with args.dst.open("w", encoding="utf-8", newline="") as handle:
        handle.write(text)
    report["dst"] = str(args.dst.resolve())
    print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
