#!/usr/bin/env python3
"""Render a three-view preview of the open-licensed guitar GLB animation."""

from __future__ import annotations

import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from inspect_glb_animation import accessor_array, load_glb


SEGMENTS = [
    ("Hips", "Spine"),
    ("Spine", "Spine1"),
    ("Spine1", "Spine2"),
    ("Spine2", "Neck"),
    ("Neck", "Head"),
    ("Spine2", "LeftShoulder"),
    ("LeftShoulder", "LeftArm"),
    ("LeftArm", "LeftForeArm"),
    ("LeftForeArm", "LeftHand"),
    ("Spine2", "RightShoulder"),
    ("RightShoulder", "RightArm"),
    ("RightArm", "RightForeArm"),
    ("RightForeArm", "RightHand"),
    ("Hips", "LeftUpLeg"),
    ("LeftUpLeg", "LeftLeg"),
    ("LeftLeg", "LeftFoot"),
    ("Hips", "RightUpLeg"),
    ("RightUpLeg", "RightLeg"),
    ("RightLeg", "RightFoot"),
]


def unit(value):
    value = np.asarray(value, dtype=float)
    length = float(np.linalg.norm(value))
    return value / (length if length > 1e-10 else 1.0)


def quat_normalize(q):
    return unit(q)


def quat_slerp(a, b, amount):
    a, b = quat_normalize(a), quat_normalize(b)
    dot = float(np.dot(a, b))
    if dot < 0.0:
        b, dot = -b, -dot
    if dot > 0.9995:
        return quat_normalize(a + amount * (b - a))
    theta = math.acos(max(-1.0, min(1.0, dot)))
    return quat_normalize(
        (math.sin((1.0 - amount) * theta) * a + math.sin(amount * theta) * b)
        / math.sin(theta)
    )


def quat_matrix(q):
    x, y, z, w = quat_normalize(q)
    return np.array(
        [
            [1 - 2 * y * y - 2 * z * z, 2 * x * y - 2 * z * w, 2 * x * z + 2 * y * w, 0],
            [2 * x * y + 2 * z * w, 1 - 2 * x * x - 2 * z * z, 2 * y * z - 2 * x * w, 0],
            [2 * x * z - 2 * y * w, 2 * y * z + 2 * x * w, 1 - 2 * x * x - 2 * y * y, 0],
            [0, 0, 0, 1],
        ],
        dtype=float,
    )


def trs_matrix(translation, rotation, scale):
    result = quat_matrix(rotation)
    result[:3, :3] = result[:3, :3] @ np.diag(scale)
    result[:3, 3] = translation
    return result


def font(size):
    for candidate in (
        "/System/Library/Fonts/PingFang.ttc",
        "/System/Library/Fonts/Supplemental/Arial.ttf",
    ):
        try:
            return ImageFont.truetype(candidate, size)
        except OSError:
            continue
    return ImageFont.load_default()


class GLBAnimation:
    def __init__(self, path: Path, animation_index=0):
        self.document, self.binary = load_glb(path)
        self.nodes = self.document["nodes"]
        self.names = [node.get("name", f"node_{index}") for index, node in enumerate(self.nodes)]
        self.name_to_index = {name: index for index, name in enumerate(self.names)}
        self.parents = [None] * len(self.nodes)
        for parent, node in enumerate(self.nodes):
            for child in node.get("children", []):
                self.parents[child] = parent

        animation = self.document["animations"][animation_index]
        self.animation_name = animation.get("name", f"animation_{animation_index}")
        self.tracks = {}
        self.duration = 0.0
        for channel in animation["channels"]:
            sampler = animation["samplers"][channel["sampler"]]
            times = accessor_array(self.document, self.binary, sampler["input"]).reshape(-1).astype(float)
            values = accessor_array(self.document, self.binary, sampler["output"]).astype(float)
            target = channel["target"]
            self.tracks[(target["node"], target["path"])] = (times, values)
            if len(times):
                self.duration = max(self.duration, float(times[-1]))

        self.guitar_vertices, self.guitar_faces = self._mesh_geometry(self.name_to_index["node_id30"])

    def _mesh_geometry(self, node_index):
        mesh = self.document["meshes"][self.nodes[node_index]["mesh"]]
        arrays = []
        faces = []
        vertex_offset = 0
        for primitive in mesh["primitives"]:
            position_accessor = primitive.get("attributes", {}).get("POSITION")
            if position_accessor is not None:
                vertices = accessor_array(self.document, self.binary, position_accessor).astype(float)
                arrays.append(vertices)
                if primitive.get("mode", 4) == 4:
                    if "indices" in primitive:
                        indices = accessor_array(
                            self.document, self.binary, primitive["indices"]
                        ).reshape(-1).astype(int)
                    else:
                        indices = np.arange(len(vertices), dtype=int)
                    usable = len(indices) - (len(indices) % 3)
                    faces.append(indices[:usable].reshape(-1, 3) + vertex_offset)
                vertex_offset += len(vertices)
        return np.concatenate(arrays, axis=0), np.concatenate(faces, axis=0)

    @staticmethod
    def _sample(times, values, when, rotation=False):
        if len(times) == 1 or when <= times[0]:
            return values[0].copy()
        if when >= times[-1]:
            return values[-1].copy()
        upper = int(np.searchsorted(times, when, side="right"))
        lower = upper - 1
        amount = (when - times[lower]) / (times[upper] - times[lower])
        if rotation:
            return quat_slerp(values[lower], values[upper], amount)
        return values[lower] + amount * (values[upper] - values[lower])

    def pose(self, when):
        when = when % self.duration if self.duration > 0 else 0.0
        locals_ = []
        for index, node in enumerate(self.nodes):
            if "matrix" in node:
                local = np.array(node["matrix"], dtype=float).reshape(4, 4).T
            else:
                translation = np.asarray(node.get("translation", [0, 0, 0]), dtype=float)
                rotation = np.asarray(node.get("rotation", [0, 0, 0, 1]), dtype=float)
                scale = np.asarray(node.get("scale", [1, 1, 1]), dtype=float)
                for path, current in (("translation", translation), ("rotation", rotation), ("scale", scale)):
                    track = self.tracks.get((index, path))
                    if track is not None:
                        sampled = self._sample(*track, when, rotation=path == "rotation")
                        if path == "translation":
                            translation = sampled
                        elif path == "rotation":
                            rotation = sampled
                        else:
                            scale = sampled
                local = trs_matrix(translation, rotation, scale)
            locals_.append(local)

        worlds = [None] * len(self.nodes)

        def resolve(index):
            if worlds[index] is not None:
                return worlds[index]
            parent = self.parents[index]
            worlds[index] = locals_[index] if parent is None else resolve(parent) @ locals_[index]
            return worlds[index]

        for index in range(len(self.nodes)):
            resolve(index)
        positions = {name: worlds[index][:3, 3].copy() for index, name in enumerate(self.names)}
        guitar_world = worlds[self.name_to_index["node_id30"]]
        homogeneous = np.column_stack((self.guitar_vertices, np.ones(len(self.guitar_vertices))))
        guitar_vertices = (guitar_world @ homogeneous.T).T[:, :3]
        return positions, guitar_vertices


def convex_hull(points):
    unique = sorted(set((round(float(x), 3), round(float(y), 3)) for x, y in points))
    if len(unique) <= 2:
        return unique

    def cross(origin, a, b):
        return (a[0] - origin[0]) * (b[1] - origin[1]) - (a[1] - origin[1]) * (b[0] - origin[0])

    lower = []
    for point in unique:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], point) <= 0:
            lower.pop()
        lower.append(point)
    upper = []
    for point in reversed(unique):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], point) <= 0:
            upper.pop()
        upper.append(point)
    return lower[:-1] + upper[:-1]


def character_axes(positions, guitar_vertices):
    up = unit(positions["Head"] - positions["Hips"])
    right = unit(positions["RightShoulder"] - positions["LeftShoulder"])
    right = unit(right - np.dot(right, up) * up)
    forward = unit(np.cross(right, up))
    chest = positions["Spine2"]
    if np.dot(guitar_vertices.mean(axis=0) - chest, forward) < 0:
        forward = -forward
    return right, up, forward


def draw_view(draw, rect, positions, guitar_vertices, guitar_faces, angle_deg, title):
    left, top, right_px, bottom = rect
    width, height = right_px - left, bottom - top
    right, up, forward = character_axes(positions, guitar_vertices)
    angle = math.radians(angle_deg)
    view_right = unit(math.cos(angle) * right + math.sin(angle) * forward)
    view_forward = unit(-math.sin(angle) * right + math.cos(angle) * forward)
    center = positions["Hips"] + up * 0.72
    scale = min(width / 2.3, height / 2.15)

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
    for start_name, end_name in SEGMENTS:
        start, end = project(positions[start_name]), project(positions[end_name])
        arm = "Arm" in start_name or "Hand" in start_name or "Shoulder" in start_name
        primitives.append(
            {
                "kind": "segment",
                "depth": (start[2] + end[2]) / 2,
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
    for hand_name in ("LeftHand", "RightHand"):
        point = project(positions[hand_name])
        primitives.append({"kind": "hand", "depth": point[2] + 0.006, "point": point})

    for primitive in sorted(primitives, key=lambda item: item["depth"]):
        if primitive["kind"] == "segment":
            start, end = primitive["start"], primitive["end"]
            color = (242, 194, 92) if primitive["arm"] else (164, 174, 190)
            draw.line((start[0], start[1], end[0], end[1]), fill=color, width=9)
            draw.ellipse((end[0] - 4, end[1] - 4, end[0] + 4, end[1] + 4), fill=(220, 225, 232))
        elif primitive["kind"] == "guitar":
            points = primitive["points"]
            for face in primitive["faces"]:
                draw.polygon(
                    [(points[index][0], points[index][1]) for index in face],
                    fill=(161, 85, 54),
                )
            draw.line(
                convex_hull([(point[0], point[1]) for point in points]) + [
                    convex_hull([(point[0], point[1]) for point in points])[0]
                ],
                fill=(239, 177, 94),
                width=1,
            )
        else:
            point = primitive["point"]
            draw.ellipse(
                (point[0] - 7, point[1] - 7, point[0] + 7, point[1] + 7),
                fill=(207, 168, 128),
                outline=(255, 222, 171),
                width=2,
            )

    draw.text((left + 14, bottom - 25), "Source GLB — unmodified motion", fill=(122, 205, 166), font=font(13))


def render_frame(animation, when, size=(1280, 640)):
    positions, guitar_vertices = animation.pose(when)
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
            guitar_vertices,
            animation.guitar_faces,
            angle,
            title,
        )
    draw.text(
        (20, 12),
        f"CC BY source motion — {animation.animation_name} — {when:0.2f}s / {animation.duration:0.2f}s",
        fill=(245, 247, 250),
        font=font(24),
    )
    return image


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("glb", type=Path)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--animation", type=int, default=0)
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    animation = GLBAnimation(args.glb, args.animation)
    static_path = args.out_dir / "guitar-reference-source.png"
    render_frame(animation, animation.duration * 0.25).save(static_path)

    frame_count = 55
    frames = [render_frame(animation, animation.duration * index / frame_count) for index in range(frame_count)]
    gif_path = args.out_dir / "guitar-reference-source.gif"
    frames[0].save(
        gif_path,
        save_all=True,
        append_images=frames[1:],
        duration=100,
        loop=0,
        optimize=True,
    )
    print(f"rendered {animation.animation_name}: {animation.duration:.3f}s")
    print(static_path)
    print(gif_path)


if __name__ == "__main__":
    main()
