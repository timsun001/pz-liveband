#!/usr/bin/env python3
"""Render an offline Project Zomboid guitar-pose preview from a vanilla .x clip.

This intentionally has no game/runtime dependency.  It reads the same Bob skeleton and
animation-key quaternions that B42 consumes, solves a two-arm pose with local bone deltas,
then renders a three-view contact sheet and a short strumming GIF.  The emitted JSON uses
Anim Forge's delta schema so the approved pose can be baked into a game-ready .x clip.
"""

from __future__ import annotations

import argparse
import json
import math
import re
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont


NUM = r"-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?"


def qnorm(q):
    q = np.asarray(q, dtype=float)
    n = float(np.linalg.norm(q))
    return q / (n if n > 1e-12 else 1.0)


def qmul(a, b):
    aw, ax, ay, az = a
    bw, bx, by, bz = b
    return np.array(
        [
            aw * bw - ax * bx - ay * by - az * bz,
            aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw,
        ],
        dtype=float,
    )


def qconj(q):
    return np.array([q[0], -q[1], -q[2], -q[3]], dtype=float)


def euler_to_quat(euler, order="XYZ"):
    rx, ry, rz = [math.radians(float(v)) for v in euler]

    def axis_q(angle, axis):
        s = math.sin(angle / 2.0)
        return np.array([math.cos(angle / 2.0), axis[0] * s, axis[1] * s, axis[2] * s])

    values = {
        "X": axis_q(rx, (1, 0, 0)),
        "Y": axis_q(ry, (0, 1, 0)),
        "Z": axis_q(rz, (0, 0, 1)),
    }
    result = np.array([1.0, 0.0, 0.0, 0.0])
    for axis in order:
        result = qmul(result, values[axis])
    return qnorm(result)


def qslerp(a, b, f):
    a, b = qnorm(a), qnorm(b)
    dot = float(np.dot(a, b))
    if dot < 0:
        b, dot = -b, -dot
    if dot > 0.9995:
        return qnorm(a + (b - a) * f)
    theta = math.acos(max(-1.0, min(1.0, dot)))
    return qnorm((math.sin((1 - f) * theta) * a + math.sin(f * theta) * b) / math.sin(theta))


def quat_matrix_row(q):
    """DirectX row-vector rotation matrix for a (w,x,y,z) quaternion."""
    w, x, y, z = qnorm(q)
    return np.array(
        [
            [1 - 2 * y * y - 2 * z * z, 2 * x * y + 2 * z * w, 2 * x * z - 2 * y * w, 0],
            [2 * x * y - 2 * z * w, 1 - 2 * x * x - 2 * z * z, 2 * y * z + 2 * x * w, 0],
            [2 * x * z + 2 * y * w, 2 * y * z - 2 * x * w, 1 - 2 * x * x - 2 * y * y, 0],
            [0, 0, 0, 1],
        ],
        dtype=float,
    )


def matching_brace(text, opening):
    depth = 0
    for index in range(opening, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return index
    raise ValueError("unclosed brace")


@dataclass
class Frame:
    name: str
    parent: str | None
    bind: np.ndarray


class XClip:
    def __init__(self, path: Path):
        self.path = path
        self.text = path.read_text(encoding="utf-8", errors="replace")
        self.frames = self._parse_frames()
        self.set_name, self.tracks, self.tick_max = self._parse_animation()

    def _parse_frames(self):
        animation_match = re.search(r"\nAnimationSet\s+[A-Za-z0-9_]+\s*\{", self.text)
        animation_at = animation_match.start() if animation_match else -1
        source = self.text[:animation_at] if animation_at >= 0 else self.text
        found = []
        for match in re.finditer(r"\bFrame\s+([A-Za-z0-9_]+)\s*\{", source):
            opening = match.end() - 1
            end = matching_brace(source, opening)
            found.append((match.start(), end, match.group(1), match.end()))
        frames = {}
        for start, end, name, body_start in found:
            parents = [item for item in found if item[0] < start < item[1]]
            parent = min(parents, key=lambda item: item[1] - item[0])[2] if parents else None
            child_starts = [item[0] for item in found if start < item[0] < end]
            direct_end = min(child_starts) if child_starts else end
            direct = source[body_start:direct_end]
            matrix_match = re.search(r"FrameTransformMatrix\s*\{([^}]*)\}", direct, re.S)
            if not matrix_match:
                continue
            values = [float(value) for value in re.findall(NUM, matrix_match.group(1))]
            if len(values) < 16:
                continue
            frames[name] = Frame(name, parent, np.array(values[:16], dtype=float).reshape(4, 4))
        return frames

    def _parse_animation(self):
        set_match = re.search(r"AnimationSet\s+([A-Za-z0-9_]+)\s*\{", self.text)
        if not set_match:
            raise ValueError(f"no AnimationSet in {self.path}")
        end = matching_brace(self.text, set_match.end() - 1)
        body = self.text[set_match.end():end]
        tracks = {}
        tick_max = 0
        cursor = 0
        while True:
            match = re.search(r"\bAnimation\s*\{", body[cursor:])
            if not match:
                break
            opening = cursor + match.end() - 1
            close = matching_brace(body, opening)
            block = body[opening + 1:close]
            bone_match = re.search(r"\{\s*([A-Za-z0-9_]+)\s*\}", block)
            if bone_match:
                bone = bone_match.group(1)
                per_bone = tracks.setdefault(bone, {})
                for key_match in re.finditer(r"AnimationKey\s+([RST])\s*\{", block):
                    key_close = matching_brace(block, key_match.end() - 1)
                    key_body = block[key_match.end():key_close]
                    keys = []
                    for value_match in re.finditer(
                        r"(\d+)\s*;\s*(\d+)\s*;\s*([^;]+);;", key_body
                    ):
                        tick = int(value_match.group(1))
                        count = int(value_match.group(2))
                        values = [float(value) for value in re.findall(NUM, value_match.group(3))]
                        if len(values) == count:
                            keys.append((tick, np.array(values, dtype=float)))
                            tick_max = max(tick_max, tick)
                    if keys:
                        per_bone[key_match.group(1)] = keys
            cursor = close + 1
        return set_match.group(1), tracks, tick_max

    @staticmethod
    def _sample_keys(keys, tick, rotation=False):
        if tick <= keys[0][0]:
            return keys[0][1].copy()
        if tick >= keys[-1][0]:
            return keys[-1][1].copy()
        for (ta, va), (tb, vb) in zip(keys, keys[1:]):
            if ta <= tick <= tb:
                f = (tick - ta) / float(tb - ta) if tb > ta else 0.0
                return qslerp(va, vb, f) if rotation else va + (vb - va) * f
        return keys[-1][1].copy()

    def pose_matrices(self, tick=0, deltas=None):
        """Return world matrices in the same row-vector convention as PZ's X loader."""
        deltas = deltas or {}
        local = {}
        for name, frame in self.frames.items():
            track = self.tracks.get(name, {})
            if "R" in track and "T" in track:
                rot = self._sample_keys(track["R"], tick, rotation=True)
                pos = self._sample_keys(track["T"], tick)
                scale = self._sample_keys(track["S"], tick) if "S" in track else np.ones(3)
                delta = deltas.get(name)
                if delta is not None:
                    # Anim Forge's verified .x -> runtime compensation for mode=post.
                    rot = qnorm(qmul(qconj(euler_to_quat(delta)), rot))
                smat = np.diag([scale[0], scale[1], scale[2], 1.0])
                tmat = np.eye(4)
                tmat[3, :3] = pos
                local[name] = smat @ quat_matrix_row(rot) @ tmat
            else:
                local[name] = frame.bind

        global_mats = {}

        def resolve(name):
            if name in global_mats:
                return global_mats[name]
            frame = self.frames[name]
            parent = resolve(frame.parent) if frame.parent in self.frames else np.eye(4)
            global_mats[name] = local[name] @ parent
            return global_mats[name]

        for name in self.frames:
            resolve(name)
        return global_mats

    def pose(self, tick=0, deltas=None):
        global_mats = self.pose_matrices(tick, deltas)
        positions = {name: matrix[3, :3].copy() for name, matrix in global_mats.items()}
        return positions


ARM_BONES = {
    "L": ("Bip01_L_UpperArm", "Bip01_L_Forearm", "Bip01_L_Hand"),
    "R": ("Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Hand"),
}

STYLES = {
    "a": {
        "label": "A — Standard standing",
        "left_hand": (-0.225, -0.035, 0.115),
        "right_hand": (0.045, -0.090, 0.145),
        "body": (0.005, -0.105, 0.125),
        "neck": (-0.330, -0.035, 0.115),
        "strum": 7.0,
    },
    "b": {
        "label": "B — Raised neck / folk",
        "left_hand": (-0.215, 0.020, 0.120),
        "right_hand": (0.045, -0.060, 0.145),
        "body": (0.005, -0.080, 0.125),
        "neck": (-0.320, 0.035, 0.115),
        "strum": 6.0,
    },
    "c": {
        "label": "C3 — Reference standing posture",
        # Reference-derived neutral stance: body at upper-waist height, neck rising only
        # slightly, fretting wrist near straight, and strumming forearm crossing the bout.
        "left_hand": (-0.245, -0.058, 0.135),
        "right_hand": (0.032, -0.105, 0.155),
        "body": (0.012, -0.112, 0.130),
        "neck": (-0.345, -0.048, 0.125),
        "strum": 7.5,
    },
}


def unit(value):
    value = np.asarray(value, dtype=float)
    norm = float(np.linalg.norm(value))
    return value / (norm if norm > 1e-9 else 1.0)


def character_axes(positions):
    pelvis = positions["Bip01_Pelvis"]
    head = positions["Bip01_Head"]
    left_shoulder = positions["Bip01_L_UpperArm"]
    right_shoulder = positions["Bip01_R_UpperArm"]
    up = unit(head - pelvis)
    right = unit(right_shoulder - left_shoulder)
    right = unit(right - np.dot(right, up) * up)
    forward = unit(np.cross(right, up))
    hands = (positions["Bip01_L_Hand"] + positions["Bip01_R_Hand"]) / 2
    chest = positions["Bip01_Spine1"]
    if np.dot(hands - chest, forward) < 0:
        forward = -forward
    return right, up, forward


def solve_pose(clip, style):
    base = clip.pose(0)
    right, up, forward = character_axes(base)
    chest = base["Bip01_Spine1"]
    def located(values):
        lateral, vertical, depth = values
        return chest + right * lateral + up * vertical + forward * depth

    left_hand_target = located(style["left_hand"])
    right_hand_target = located(style["right_hand"])
    targets = {"L": left_hand_target, "R": right_hand_target}
    deltas = {}

    # Coordinate descent is deterministic and operates in the exact local-delta frame that will
    # be baked.  Each arm is solved independently; modest angle bounds keep elbows human-looking.
    for side in ("L", "R"):
        upper, forearm, hand = ARM_BONES[side]
        variables = [(upper, axis) for axis in range(3)] + [(forearm, axis) for axis in range(3)]
        values = {(bone, axis): 0.0 for bone, axis in variables}

        def materialize():
            result = dict(deltas)
            for bone in (upper, forearm):
                result[bone] = [values[(bone, axis)] for axis in range(3)]
            return result

        def objective():
            pose = clip.pose(0, materialize())
            hand_error = float(np.linalg.norm(pose[hand] - targets[side]))
            elbow = pose[forearm]
            shoulder = pose[upper]
            # Standing-guitar references show different jobs for the elbows: the fretting elbow
            # hangs below the neck, while the strumming elbow stays close to the ribs so the
            # forearm can cross the upper bout diagonally.
            if side == "L":
                elbow_target = shoulder - right * 0.015 - up * 0.125 + forward * 0.060
            else:
                elbow_target = shoulder + right * 0.015 - up * 0.135 + forward * 0.035
            elbow_error = float(np.linalg.norm(elbow - elbow_target))
            behind = max(0.0, -np.dot(elbow - shoulder, forward) - 0.025)
            return hand_error + 0.35 * elbow_error + 0.14 * behind

        for step in (35.0, 18.0, 9.0, 4.0, 2.0, 1.0):
            changed = True
            rounds = 0
            while changed and rounds < 8:
                changed = False
                rounds += 1
                for key in variables:
                    current = values[key]
                    best_value, best_score = current, objective()
                    for candidate in (max(-115.0, current - step), min(115.0, current + step)):
                        values[key] = candidate
                        score = objective()
                        if score + 1e-7 < best_score:
                            best_value, best_score = candidate, score
                    values[key] = best_value
                    changed = changed or abs(best_value - current) > 1e-8
        deltas.update(materialize())

    # Wrist corrections align both palms more naturally with the guitar plane.
    deltas["Bip01_L_Hand"] = [8.0, -12.0, 4.0]
    deltas["Bip01_R_Hand"] = [-5.0, 8.0, -8.0]
    anchor = (located(style["body"]), located(style["neck"]))
    return deltas, targets, (right, up, forward), anchor


SKELETON_SEGMENTS = [
    ("Bip01_Pelvis", "Bip01_Spine"),
    ("Bip01_Spine", "Bip01_Spine1"),
    ("Bip01_Spine1", "Bip01_Neck"),
    ("Bip01_Neck", "Bip01_Head"),
    ("Bip01_L_UpperArm", "Bip01_L_Forearm"),
    ("Bip01_L_Forearm", "Bip01_L_Hand"),
    ("Bip01_R_UpperArm", "Bip01_R_Forearm"),
    ("Bip01_R_Forearm", "Bip01_R_Hand"),
    ("Bip01_L_Thigh", "Bip01_L_Calf"),
    ("Bip01_L_Calf", "Bip01_L_Foot"),
    ("Bip01_R_Thigh", "Bip01_R_Calf"),
    ("Bip01_R_Calf", "Bip01_R_Foot"),
]


def font(size=18):
    candidates = [
        "/System/Library/Fonts/PingFang.ttc",
        "/System/Library/Fonts/Supplemental/Arial.ttf",
    ]
    for candidate in candidates:
        try:
            return ImageFont.truetype(candidate, size)
        except OSError:
            pass
    return ImageFont.load_default()


def draw_view(draw, rect, positions, axes, targets, angle_deg, title, guitar_anchor):
    left, top, right_px, bottom = rect
    width, height = right_px - left, bottom - top
    right, up, forward = axes
    angle = math.radians(angle_deg)
    view_right = unit(math.cos(angle) * right + math.sin(angle) * forward)
    view_forward = unit(-math.sin(angle) * right + math.cos(angle) * forward)
    center = positions["Bip01_Pelvis"] + up * 0.28
    scale = min(width / 0.9, height / 1.25)

    def project(point):
        rel = point - center
        return (
            left + width / 2 + float(np.dot(rel, view_right)) * scale,
            top + height / 2 - float(np.dot(rel, up)) * scale,
            float(np.dot(rel, view_forward)),
        )

    draw.rounded_rectangle(rect, radius=18, fill=(23, 27, 34), outline=(70, 77, 91), width=2)
    draw.text((left + 14, top + 10), title, fill=(232, 235, 240), font=font(19))

    primitives = []
    for a, b in SKELETON_SEGMENTS:
        if a in positions and b in positions:
            pa, pb = project(positions[a]), project(positions[b])
            primitives.append({
                "depth": (pa[2] + pb[2]) / 2,
                "kind": "segment",
                "pa": pa,
                "pb": pb,
                "name": a,
            })

    # Shoulders and hips make the stick skeleton read as a torso.
    for a, b in (("Bip01_L_UpperArm", "Bip01_R_UpperArm"), ("Bip01_L_Thigh", "Bip01_R_Thigh")):
        if a in positions and b in positions:
            pa, pb = project(positions[a]), project(positions[b])
            primitives.append({
                "depth": (pa[2] + pb[2]) / 2,
                "kind": "torso",
                "pa": pa,
                "pb": pb,
            })

    # Guitar proxy is fixed to the torso plane; hands move independently over it.
    body_center, neck_end = guitar_anchor
    body2 = project(body_center)
    neck2 = project(neck_end)
    long_vec = np.array([neck2[0] - body2[0], neck2[1] - body2[1]])
    length = float(np.linalg.norm(long_vec)) or 1.0
    long_vec /= length
    normal = np.array([-long_vec[1], long_vec[0]])
    body_radius_long, body_radius_short = 0.078 * scale, 0.105 * scale
    polygon = []
    for index in range(32):
        theta = 2 * math.pi * index / 32
        radius_mod = 0.78 + 0.22 * abs(math.sin(2 * theta))
        point = (
            np.array(body2[:2])
            + long_vec * math.cos(theta) * body_radius_long * radius_mod
            + normal * math.sin(theta) * body_radius_short
        )
        polygon.append(tuple(point))
    primitives.append({
        "depth": (body2[2] + neck2[2]) / 2,
        "kind": "guitar_neck",
        "body": body2,
        "neck": neck2,
        "width": max(7, int(scale * 0.025)),
    })
    primitives.append({
        "depth": body2[2],
        "kind": "guitar_body",
        "body": body2,
        "neck": neck2,
        "polygon": polygon,
    })

    # Hands are separate depth primitives.  A tiny positive bias represents fingers wrapping over
    # the strings, while the upper arms naturally remain behind the instrument plane.
    for side in ("L", "R"):
        hand = project(positions[f"Bip01_{side}_Hand"])
        primitives.append({"depth": hand[2] + 0.008, "kind": "hand", "point": hand, "side": side})

    head = project(positions["Bip01_Head"])
    primitives.append({"depth": head[2], "kind": "head", "point": head})

    for primitive in sorted(primitives, key=lambda item: item["depth"]):
        kind = primitive["kind"]
        if kind == "segment":
            pa, pb, name = primitive["pa"], primitive["pb"], primitive["name"]
            arm = "UpperArm" in name or "Forearm" in name
            color = (242, 194, 92) if arm else (164, 174, 190)
            draw.line((pa[0], pa[1], pb[0], pb[1]), fill=color, width=10 if arm else 9)
            if not name.endswith("Forearm"):
                draw.ellipse((pb[0] - 5, pb[1] - 5, pb[0] + 5, pb[1] + 5), fill=(220, 225, 232))
        elif kind == "torso":
            pa, pb = primitive["pa"], primitive["pb"]
            draw.line((pa[0], pa[1], pb[0], pb[1]), fill=(164, 174, 190), width=9)
        elif kind == "guitar_neck":
            body, neck = primitive["body"], primitive["neck"]
            draw.line((body[0], body[1], neck[0], neck[1]), fill=(130, 76, 38), width=primitive["width"])
            draw.line((body[0], body[1], neck[0], neck[1]), fill=(231, 211, 165), width=2)
        elif kind == "guitar_body":
            body = primitive["body"]
            draw.polygon(primitive["polygon"], fill=(196, 123, 59), outline=(92, 53, 28))
            draw.ellipse((body[0] - 10, body[1] - 10, body[0] + 10, body[1] + 10), fill=(50, 33, 25))
        elif kind == "hand":
            point = primitive["point"]
            draw.ellipse((point[0] - 7, point[1] - 7, point[0] + 7, point[1] + 7),
                         fill=(207, 168, 128), outline=(255, 222, 171), width=2)
        elif kind == "head":
            point = primitive["point"]
            draw.ellipse((point[0] - 15, point[1] - 15, point[0] + 15, point[1] + 15),
                         fill=(188, 160, 133))

    for side, target in targets.items():
        px, py, _ = project(target)
        draw.ellipse((px - 7, py - 7, px + 7, py + 7), outline=(93, 214, 154), width=3)

    draw.text((left + 14, bottom - 25), "Depth-sorted: hands wrap over strings",
              fill=(122, 205, 166), font=font(13))


def render_frame(clip, base_deltas, targets, axes, guitar_anchor, style, phase, size=(1280, 520)):
    deltas = {bone: list(values) for bone, values in base_deltas.items()}
    # Local Z was selected because it produces a compact forearm strum on this Bob clip.
    deltas["Bip01_R_Forearm"][2] += math.sin(phase) * style["strum"]
    deltas["Bip01_R_Hand"][0] += math.sin(phase) * style["strum"] * 0.55
    positions = clip.pose(0, deltas)
    image = Image.new("RGB", size, (13, 16, 21))
    draw = ImageDraw.Draw(image)
    margin, gap = 18, 14
    panel_width = (size[0] - 2 * margin - 2 * gap) // 3
    views = [(0, "Front"), (45, "45 degrees"), (90, "Side")]
    for index, (angle, title) in enumerate(views):
        left = margin + index * (panel_width + gap)
        draw_view(
            draw,
            (left, 48, left + panel_width, size[1] - 18),
            positions,
            axes,
            targets,
            angle,
            title,
            guitar_anchor,
        )
    draw.text((20, 12), f"Playable Instruments — Guitar pose {style['label']}", fill=(245, 247, 250), font=font(24))
    return image


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--clip", required=True, type=Path)
    parser.add_argument("--out-dir", required=True, type=Path)
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    clip = XClip(args.clip)
    results = []
    for style_id, style in STYLES.items():
        deltas, targets, axes, anchor = solve_pose(clip, style)
        static = render_frame(clip, deltas, targets, axes, anchor, style, 0.0)
        static_path = args.out_dir / f"guitar-pose-{style_id}.png"
        static.save(static_path)

        frames = [
            render_frame(clip, deltas, targets, axes, anchor, style, 2 * math.pi * index / 16)
            for index in range(16)
        ]
        gif_path = args.out_dir / f"guitar-strum-{style_id}.gif"
        frames[0].save(gif_path, save_all=True, append_images=frames[1:], duration=75, loop=0, optimize=True)

        spec = {
            "clip": clip.set_name,
            "order": "XYZ",
            "mode": "post",
            "style": style,
            "deltas": {
                bone: {"rot": [round(float(v), 3) for v in values], "pos": [0, 0, 0]}
                for bone, values in deltas.items()
            },
            "preview": {
                "static": str(static_path),
                "gif": str(gif_path),
                "note": "Right-forearm strum is previewed separately and will be authored as a timeline after pose approval.",
            },
        }
        spec_path = args.out_dir / f"guitar-pose-{style_id}.json"
        spec_path.write_text(json.dumps(spec, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        results.append({"style": style_id, "static": str(static_path), "gif": str(gif_path), "spec": str(spec_path)})
    print(json.dumps({"ok": True, "clip": clip.set_name, "results": results}, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
