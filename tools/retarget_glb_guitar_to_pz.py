#!/usr/bin/env python3
"""Retarget an open-licensed guitar performance to the PZ Bob upper body."""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from render_glb_guitar_reference import GLBAnimation, character_axes as source_axes, convex_hull, unit
from render_pz_guitar_preview import ARM_BONES, SKELETON_SEGMENTS, XClip, character_axes as pz_axes, font


SOURCE_ARMS = {
    "L": ("LeftArm", "LeftForeArm", "LeftHand"),
    "R": ("RightArm", "RightForeArm", "RightHand"),
}

SOURCE_LEGS = {
    "L": ("LeftUpLeg", "LeftLeg", "LeftFoot"),
    "R": ("RightUpLeg", "RightLeg", "RightFoot"),
}

TARGET_LEGS = {
    "L": ("Bip01_L_Thigh", "Bip01_L_Calf", "Bip01_L_Foot"),
    "R": ("Bip01_R_Thigh", "Bip01_R_Calf", "Bip01_R_Foot"),
}


def in_axes(vector, axes):
    return np.array([float(np.dot(vector, axis)) for axis in axes], dtype=float)


def from_axes(components, axes):
    return sum((axis * component for axis, component in zip(axes, components)), np.zeros(3))


def arm_targets(source_positions, source_frame_axes, target_positions, target_frame_axes):
    targets = {}
    for side in ("L", "R"):
        source_shoulder_name, source_elbow_name, source_hand_name = SOURCE_ARMS[side]
        target_shoulder_name, target_elbow_name, target_hand_name = ARM_BONES[side]

        source_upper = source_positions[source_elbow_name] - source_positions[source_shoulder_name]
        source_forearm = source_positions[source_hand_name] - source_positions[source_elbow_name]
        upper_direction = unit(from_axes(in_axes(unit(source_upper), source_frame_axes), target_frame_axes))
        forearm_direction = unit(from_axes(in_axes(unit(source_forearm), source_frame_axes), target_frame_axes))

        target_shoulder = target_positions[target_shoulder_name]
        target_upper_length = float(
            np.linalg.norm(target_positions[target_elbow_name] - target_positions[target_shoulder_name])
        )
        target_forearm_length = float(
            np.linalg.norm(target_positions[target_hand_name] - target_positions[target_elbow_name])
        )
        target_elbow = target_shoulder + upper_direction * target_upper_length
        target_hand = target_elbow + forearm_direction * target_forearm_length
        targets[side] = {"elbow": target_elbow, "hand": target_hand}
    return targets


def solve_frame(clip, targets, previous=None):
    previous = previous or {}
    deltas = {bone: list(values) for bone, values in previous.items()}
    prior = {bone: list(values) for bone, values in previous.items()}

    for side in ("L", "R"):
        upper, forearm, hand = ARM_BONES[side]
        variables = [(upper, axis) for axis in range(3)] + [(forearm, axis) for axis in range(3)]
        values = {}
        for bone, axis in variables:
            values[(bone, axis)] = float(deltas.get(bone, [0.0, 0.0, 0.0])[axis])

        def materialize():
            result = {bone: list(value) for bone, value in deltas.items()}
            result[upper] = [values[(upper, axis)] for axis in range(3)]
            result[forearm] = [values[(forearm, axis)] for axis in range(3)]
            return result

        def objective():
            pose = clip.pose(0, materialize())
            elbow_error = float(np.linalg.norm(pose[forearm] - targets[side]["elbow"]))
            hand_error = float(np.linalg.norm(pose[hand] - targets[side]["hand"]))
            continuity = 0.0
            if prior:
                for bone, axis in variables:
                    continuity += abs(values[(bone, axis)] - prior.get(bone, [0.0, 0.0, 0.0])[axis])
            return hand_error + 0.75 * elbow_error + 0.00008 * continuity

        for step in (24.0, 12.0, 6.0, 3.0, 1.5):
            changed = True
            rounds = 0
            while changed and rounds < 5:
                changed = False
                rounds += 1
                for key in variables:
                    current = values[key]
                    best_value, best_score = current, objective()
                    bone, axis = key
                    lower, upper_bound = -150.0, 150.0
                    if prior:
                        previous_value = prior.get(bone, [0.0, 0.0, 0.0])[axis]
                        lower = max(lower, previous_value - 18.0)
                        upper_bound = min(upper_bound, previous_value + 18.0)
                    for candidate in (max(lower, current - step), min(upper_bound, current + step)):
                        values[key] = candidate
                        score = objective()
                        if score + 1e-7 < best_score:
                            best_value, best_score = candidate, score
                    values[key] = best_value
                    changed = changed or abs(best_value - current) > 1e-8
        deltas.update(materialize())

    # Keep hands aligned to the existing PZ guitar attachment while the arm motion comes from mocap.
    deltas["Bip01_L_Hand"] = [8.0, -12.0, 4.0]
    deltas["Bip01_R_Hand"] = [-5.0, 8.0, -8.0]
    return deltas


def solve_position_chain(
    clip,
    deltas,
    variables,
    checkpoints,
    targets,
    prior,
    checkpoint_weights,
):
    values = {
        (bone, axis): float(deltas.get(bone, [0.0, 0.0, 0.0])[axis])
        for bone in variables
        for axis in range(3)
    }
    keys = list(values)

    def materialize():
        result = {bone: list(value) for bone, value in deltas.items()}
        for bone in variables:
            result[bone] = [values[(bone, axis)] for axis in range(3)]
        return result

    def objective():
        pose = clip.pose(0, materialize())
        error = sum(
            weight * float(np.linalg.norm(pose[checkpoint] - target))
            for checkpoint, target, weight in zip(checkpoints, targets, checkpoint_weights)
        )
        continuity = sum(
            abs(values[(bone, axis)] - prior.get(bone, [0.0, 0.0, 0.0])[axis])
            for bone, axis in keys
        ) if prior else 0.0
        return error + 0.00008 * continuity

    for step in (20.0, 10.0, 5.0, 2.5, 1.25):
        changed = True
        rounds = 0
        while changed and rounds < 5:
            changed = False
            rounds += 1
            for key in keys:
                current = values[key]
                bone, axis = key
                lower, upper_bound = -150.0, 150.0
                if prior:
                    previous_value = prior.get(bone, [0.0, 0.0, 0.0])[axis]
                    lower = max(lower, previous_value - 18.0)
                    upper_bound = min(upper_bound, previous_value + 18.0)
                best_value, best_score = current, objective()
                for candidate in (max(lower, current - step), min(upper_bound, current + step)):
                    values[key] = candidate
                    score = objective()
                    if score + 1e-7 < best_score:
                        best_value, best_score = candidate, score
                values[key] = best_value
                changed = changed or abs(best_value - current) > 1e-8
    deltas.update(materialize())
    return deltas


def solve_full_body(clip, source_positions, source_frame_axes, target_frame_axes, previous=None):
    previous = previous or {}
    deltas = {bone: list(values) for bone, values in previous.items()}
    prior = {bone: list(values) for bone, values in previous.items()}
    pose = clip.pose(0, deltas)

    # PZ has one fewer torso segment than the source rig. Combine the source's two
    # lower-spine sections, then preserve its chest, neck, and head directions.
    spine_vectors = (
        source_positions["Spine2"] - source_positions["Spine"],
        source_positions["Neck"] - source_positions["Spine2"],
        source_positions["Head"] - source_positions["Neck"],
    )
    spine_lengths = (
        float(np.linalg.norm(pose["Bip01_Spine1"] - pose["Bip01_Spine"])),
        float(np.linalg.norm(pose["Bip01_Neck"] - pose["Bip01_Spine1"])),
        float(np.linalg.norm(pose["Bip01_Head"] - pose["Bip01_Neck"])),
    )
    spine_targets = []
    cursor = pose["Bip01_Spine"]
    for vector, length in zip(spine_vectors, spine_lengths):
        direction = unit(from_axes(in_axes(unit(vector), source_frame_axes), target_frame_axes))
        cursor = cursor + direction * length
        spine_targets.append(cursor)
    deltas = solve_position_chain(
        clip,
        deltas,
        ("Bip01_Spine", "Bip01_Spine1", "Bip01_Neck"),
        ("Bip01_Spine1", "Bip01_Neck", "Bip01_Head"),
        spine_targets,
        prior,
        (0.5, 0.8, 1.0),
    )

    pose = clip.pose(0, deltas)
    for side in ("L", "R"):
        source_hip, source_knee, source_ankle = SOURCE_LEGS[side]
        target_hip, target_knee, target_ankle = TARGET_LEGS[side]
        upper_direction = unit(
            from_axes(
                in_axes(unit(source_positions[source_knee] - source_positions[source_hip]), source_frame_axes),
                target_frame_axes,
            )
        )
        lower_direction = unit(
            from_axes(
                in_axes(unit(source_positions[source_ankle] - source_positions[source_knee]), source_frame_axes),
                target_frame_axes,
            )
        )
        knee_target = pose[target_hip] + upper_direction * float(
            np.linalg.norm(pose[target_knee] - pose[target_hip])
        )
        ankle_target = knee_target + lower_direction * float(
            np.linalg.norm(pose[target_ankle] - pose[target_knee])
        )
        deltas = solve_position_chain(
            clip,
            deltas,
            (target_hip, target_knee),
            (target_knee, target_ankle),
            (knee_target, ankle_target),
            prior,
            (0.75, 1.0),
        )
        pose = clip.pose(0, deltas)

    pose = clip.pose(0, deltas)
    targets = arm_targets(
        source_positions,
        source_frame_axes,
        pose,
        target_frame_axes,
    )
    return solve_frame(clip, targets, deltas)


def smooth_loop(solved, passes=2):
    """Suppress equivalent-Euler solution flips while preserving a seamless loop."""
    bones = sorted(solved[0][1])
    times = [item[0] for item in solved]
    arrays = {
        bone: np.asarray([item[1][bone] for item in solved], dtype=float)
        for bone in bones
    }
    weights = np.asarray([1.0, 2.0, 3.0, 2.0, 1.0]) / 9.0
    for bone, values in arrays.items():
        if bone.endswith("_Hand"):
            continue
        for _ in range(passes):
            values = sum(
                weight * np.roll(values, shift, axis=0)
                for weight, shift in zip(weights, (-2, -1, 0, 1, 2))
            )
        arrays[bone] = values
    return [
        (
            when,
            {bone: arrays[bone][index].tolist() for bone in bones},
        )
        for index, when in enumerate(times)
    ]


def map_guitar(source_positions, source_vertices, source_frame_axes, target_positions, target_frame_axes):
    source_chest = source_positions["Spine2"]
    target_chest = target_positions["Bip01_Spine1"]
    source_width = float(
        np.linalg.norm(source_positions["RightArm"] - source_positions["LeftArm"])
    )
    target_width = float(
        np.linalg.norm(target_positions["Bip01_R_UpperArm"] - target_positions["Bip01_L_UpperArm"])
    )
    scale = target_width / source_width
    mapped = []
    for vertex in source_vertices:
        components = in_axes(vertex - source_chest, source_frame_axes)
        mapped.append(target_chest + from_axes(components * scale, target_frame_axes))
    return np.asarray(mapped)


def draw_view(draw, rect, positions, guitar_vertices, guitar_faces, axes, angle_deg, title):
    left, top, right_px, bottom = rect
    width, height = right_px - left, bottom - top
    right, up, forward = axes
    angle = math.radians(angle_deg)
    view_right = unit(math.cos(angle) * right + math.sin(angle) * forward)
    view_forward = unit(-math.sin(angle) * right + math.cos(angle) * forward)
    center = positions["Bip01_Pelvis"] + up * 0.28
    scale = min(width / 0.9, height / 1.25)

    def project(point):
        relative = point - center
        return (
            left + width / 2 + float(np.dot(relative, view_right)) * scale,
            top + height / 2 - float(np.dot(relative, up)) * scale,
            float(np.dot(relative, view_forward)),
        )

    draw.rounded_rectangle(rect, radius=18, fill=(23, 27, 34), outline=(70, 77, 91), width=2)
    draw.text((left + 14, top + 10), title, fill=(232, 235, 240), font=font(19))
    primitives = []
    for start_name, end_name in SKELETON_SEGMENTS:
        if start_name not in positions or end_name not in positions:
            continue
        start, end = project(positions[start_name]), project(positions[end_name])
        arm = "UpperArm" in start_name or "Forearm" in start_name
        depth = (start[2] + end[2]) / 2
        # The instrument is supported behind the upper arms, while both forearms wrap
        # over its front surface.  Force that contact order in the simplified preview.
        if "Forearm" in start_name:
            depth = 1000.0
        primitives.append(
            {
                "kind": "segment",
                "depth": depth,
                "start": start,
                "end": end,
                "arm": arm,
            }
        )

    projected_guitar = [project(vertex) for vertex in guitar_vertices]
    primitives.append(
        {
            "kind": "guitar",
            "depth": float(np.mean([point[2] for point in projected_guitar])),
            "points": projected_guitar,
            "faces": guitar_faces,
        }
    )
    for side in ("L", "R"):
        hand = project(positions[f"Bip01_{side}_Hand"])
        primitives.append({"kind": "hand", "depth": 1001.0, "point": hand})
    head = project(positions["Bip01_Head"])
    primitives.append({"kind": "head", "depth": head[2], "point": head})

    for primitive in sorted(primitives, key=lambda item: item["depth"]):
        kind = primitive["kind"]
        if kind == "segment":
            start, end = primitive["start"], primitive["end"]
            color = (242, 194, 92) if primitive["arm"] else (164, 174, 190)
            draw.line((start[0], start[1], end[0], end[1]), fill=color, width=10 if primitive["arm"] else 9)
            draw.ellipse((end[0] - 4, end[1] - 4, end[0] + 4, end[1] + 4), fill=(220, 225, 232))
        elif kind == "guitar":
            points = primitive["points"]
            for face in primitive["faces"]:
                draw.polygon(
                    [(points[index][0], points[index][1]) for index in face],
                    fill=(161, 85, 54),
                )
            hull = convex_hull([(point[0], point[1]) for point in points])
            if hull:
                draw.line(hull + [hull[0]], fill=(239, 177, 94), width=1)
        elif kind == "hand":
            point = primitive["point"]
            draw.ellipse(
                (point[0] - 7, point[1] - 7, point[0] + 7, point[1] + 7),
                fill=(207, 168, 128),
                outline=(255, 222, 171),
                width=2,
            )
        else:
            point = primitive["point"]
            draw.ellipse((point[0] - 15, point[1] - 15, point[0] + 15, point[1] + 15), fill=(188, 160, 133))
    draw.text((left + 14, bottom - 25), "Mocap upper body + PZ standing base", fill=(122, 205, 166), font=font(13))


def render_frame(
    clip,
    source,
    when,
    deltas,
    base_axes,
    source_mapping_axes=None,
    full_body=False,
    size=(1280, 520),
):
    source_positions, source_guitar = source.pose(when)
    source_frame_axes = source_mapping_axes or source_axes(source_positions, source_guitar)
    positions = clip.pose(0, deltas)
    guitar = map_guitar(source_positions, source_guitar, source_frame_axes, positions, base_axes)
    image = Image.new("RGB", size, (13, 16, 21))
    draw = ImageDraw.Draw(image)
    margin, gap = 18, 14
    panel_width = (size[0] - 2 * margin - 2 * gap) // 3
    for index, (angle, title) in enumerate(((0, "Front"), (45, "45 degrees"), (90, "Side"))):
        left = margin + index * (panel_width + gap)
        draw_view(
            draw,
            (left, 48, left + panel_width, size[1] - 18),
            positions,
            guitar,
            source.guitar_faces,
            base_axes,
            angle,
            title,
        )
    draw.text(
        (20, 12),
        f"PZ Bob {'full-motion' if full_body else 'upper-body'} retarget — source {when:0.2f}s / {source.duration:0.2f}s",
        fill=(245, 247, 250),
        font=font(24),
    )
    return image


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--glb", type=Path, required=True)
    parser.add_argument("--pz-clip", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--frames", type=int, default=55)
    parser.add_argument("--full-body", action="store_true")
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    source = GLBAnimation(args.glb, 0)
    clip = XClip(args.pz_clip)
    base_positions = clip.pose(0)
    base_frame_axes = pz_axes(base_positions)
    source_reference_positions, source_reference_guitar = source.pose(0)
    source_reference_axes = source_axes(source_reference_positions, source_reference_guitar)
    solved = []
    previous = None
    for index in range(args.frames):
        when = source.duration * index / args.frames
        source_positions, source_guitar = source.pose(when)
        if args.full_body:
            previous = solve_full_body(
                clip,
                source_positions,
                source_reference_axes,
                base_frame_axes,
                previous,
            )
        else:
            targets = arm_targets(
                source_positions,
                source_axes(source_positions, source_guitar),
                base_positions,
                base_frame_axes,
            )
            previous = solve_frame(clip, targets, previous)
        solved.append((when, previous))
    solved = smooth_loop(solved)

    static_when, static_deltas = solved[len(solved) // 4]
    stem = "guitar-retarget-fullbody-pz" if args.full_body else "guitar-retarget-pz"
    static_path = args.out_dir / f"{stem}.png"
    render_frame(
        clip,
        source,
        static_when,
        static_deltas,
        base_frame_axes,
        source_reference_axes if args.full_body else None,
        args.full_body,
    ).save(static_path)

    frames = [
        render_frame(
            clip,
            source,
            when,
            deltas,
            base_frame_axes,
            source_reference_axes if args.full_body else None,
            args.full_body,
        )
        for when, deltas in solved
    ]
    gif_path = args.out_dir / f"{stem}.gif"
    duration_ms = max(40, round(source.duration * 1000 / args.frames))
    frames[0].save(
        gif_path,
        save_all=True,
        append_images=frames[1:],
        duration=duration_ms,
        loop=0,
        optimize=True,
    )

    spec_path = args.out_dir / f"{stem}.json"
    spec_path.write_text(
        json.dumps(
            {
                "source": str(args.glb),
                "source_animation": source.animation_name,
                "source_duration": source.duration,
                "pz_base_clip": clip.set_name,
                "retarget_mode": "full-body" if args.full_body else "upper-body",
                "frames": [
                    {
                        "time": round(when, 6),
                        "deltas": {bone: [round(float(value), 3) for value in values] for bone, values in deltas.items()},
                    }
                    for when, deltas in solved
                ],
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(static_path)
    print(gif_path)
    print(spec_path)


if __name__ == "__main__":
    main()
