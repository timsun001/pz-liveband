#!/usr/bin/env python3
"""Solve the guitar support pose from B42's actual mesh and skeleton data.

This tool deliberately does *not* score screenshots.  It evaluates the same
data PZ consumes:

    skinned hand vertex -> skin-offset matrix -> animated bone matrix
    guitar vertex       -> model attachment -> Prop2 bone matrix

The Prop2 reparent and attachment multiplication order are taken from B42.20's
Java implementation.  In particular, ``AnimationPlayer.getTrackTransform``
does *not* implement a naïve ``Prop2 = local @ leftHand`` reparent.  It uses
the original Prop2 parent, the current target-hand matrix, and both unweighted
matrices as a correction chain.  This module transcribes that chain exactly in
row-vector form and asserts its no-delta invariant.

The solver uses only geometry constraints:

* a real R-hand mesh triangle must approach a real guitar underside triangle;
* their outward normals must face one another;
* the hand must be below the guitar contact point (a support, not a carry);
* elbow bend and authored deltas stay within conservative limits.

Screenshots are an acceptance artifact after this tool reports PASS; they are
not input to the numerical search.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from tools.render_pz_guitar_preview import (  # noqa: E402
    XClip,
    euler_to_quat,
    matching_brace,
    quat_matrix_row,
)


NUMBER = r"-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?"
# Mesh vertices end with one delimiter (``x;y;z;,``); X animation key values
# use ``;;`` but they are parsed by XClip instead.
VEC3_RE = re.compile(
    rf"\s*({NUMBER})\s*;\s*({NUMBER})\s*;\s*({NUMBER})\s*;\s*[,;]?"
)
FACE_RE = re.compile(r"\s*(\d+)\s*;\s*([^;]+)\s*;\s*[,;]?")


def normalize(vector: np.ndarray) -> np.ndarray:
    length = float(np.linalg.norm(vector))
    return vector / (length if length > 1e-12 else 1.0)


def row_translation(offset: Iterable[float]) -> np.ndarray:
    result = np.eye(4)
    result[3, :3] = np.asarray(tuple(offset), dtype=float)
    return result


def attachment_matrix_row(offset: Iterable[float], rotate_xyz_deg: Iterable[float]) -> np.ndarray:
    """B42 ``translation(offset).rotateXYZ(x,y,z)`` in X's row convention."""
    return quat_matrix_row(euler_to_quat(tuple(rotate_xyz_deg), order="XYZ")) @ row_translation(offset)


@dataclass(frozen=True)
class Mesh:
    vertices: np.ndarray
    faces: tuple[tuple[int, ...], ...]
    block: str


@dataclass(frozen=True)
class SkinWeight:
    bone: str
    vertex_indices: np.ndarray
    weights: np.ndarray
    offset_matrix: np.ndarray


def mesh_blocks(text: str):
    for match in re.finditer(r"\bMesh\s+[A-Za-z0-9_]+\s*\{", text):
        opening = match.end() - 1
        close = matching_brace(text, opening)
        yield text[opening + 1:close]


def parse_first_mesh(path: Path) -> Mesh:
    text = path.read_text(encoding="utf-8", errors="replace")
    for block in mesh_blocks(text):
        count_match = re.match(r"\s*(\d+)\s*;", block)
        if not count_match:
            continue  # The file's ``template Mesh`` declaration.
        vertex_count = int(count_match.group(1))
        cursor = count_match.end()
        vertices = []
        for _ in range(vertex_count):
            match = VEC3_RE.match(block, cursor)
            if not match:
                raise ValueError(f"cannot parse mesh vertex in {path}")
            vertices.append(tuple(float(value) for value in match.groups()))
            cursor = match.end()
        face_count_match = re.match(r"\s*(\d+)\s*;", block[cursor:])
        if not face_count_match:
            raise ValueError(f"cannot parse face count in {path}")
        face_count = int(face_count_match.group(1))
        cursor += face_count_match.end()
        faces = []
        for _ in range(face_count):
            match = FACE_RE.match(block, cursor)
            if not match:
                raise ValueError(f"cannot parse mesh face in {path}")
            count = int(match.group(1))
            indices = tuple(int(value) for value in re.findall(r"\d+", match.group(2)))
            if len(indices) != count:
                raise ValueError(f"bad mesh face in {path}: expected {count}, got {indices}")
            faces.append(indices)
            cursor = match.end()
        return Mesh(np.asarray(vertices, dtype=float), tuple(faces), block)
    raise ValueError(f"no concrete Mesh block in {path}")


def parse_skinweights(mesh: Mesh) -> dict[str, SkinWeight]:
    result: dict[str, SkinWeight] = {}
    text = mesh.block
    for match in re.finditer(r"\bSkinWeights\s*\{", text):
        opening = match.end() - 1
        close = matching_brace(text, opening)
        block = text[opening + 1:close]
        name_match = re.match(r'\s*"([^"]+)"\s*;\s*(\d+)\s*;', block)
        if not name_match:
            continue
        bone = name_match.group(1)
        count = int(name_match.group(2))
        numbers = [float(value) for value in re.findall(NUMBER, block[name_match.end():])]
        if len(numbers) < count * 2 + 16:
            raise ValueError(f"truncated SkinWeights for {bone}")
        indices = np.asarray([int(value) for value in numbers[:count]], dtype=int)
        weights = np.asarray(numbers[count:count * 2], dtype=float)
        matrix = np.asarray(numbers[count * 2:count * 2 + 16], dtype=float).reshape(4, 4)
        result[bone] = SkinWeight(bone, indices, weights, matrix)
    return result


def parse_model_attachment(script: Path, model_name: str, attachment_name: str) -> tuple[np.ndarray, np.ndarray]:
    text = script.read_text(encoding="utf-8", errors="replace")
    model_match = re.search(rf"\bmodel\s+{re.escape(model_name)}\s*\{{", text)
    if not model_match:
        raise ValueError(f"model {model_name!r} not found in {script}")
    model_open = model_match.end() - 1
    model_block = text[model_open + 1:matching_brace(text, model_open)]
    attachment_match = re.search(rf"\battachment\s+{re.escape(attachment_name)}\s*\{{", model_block)
    if not attachment_match:
        raise ValueError(f"attachment {attachment_name!r} not found on {model_name}")
    opening = attachment_match.end() - 1
    block = model_block[opening + 1:matching_brace(model_block, opening)]
    offset_match = re.search(rf"\boffset\s*=\s*({NUMBER})\s+({NUMBER})\s+({NUMBER})", block)
    rotate_match = re.search(rf"\brotate\s*=\s*({NUMBER})\s+({NUMBER})\s+({NUMBER})", block)
    if not offset_match or not rotate_match:
        raise ValueError(f"incomplete attachment {attachment_name!r} on {model_name}")
    return (
        np.asarray([float(value) for value in offset_match.groups()], dtype=float),
        np.asarray([float(value) for value in rotate_match.groups()], dtype=float),
    )


def pose_with_prop2_reparent(clip: XClip, tick: int, deltas: dict[str, list[float]]) -> dict[str, np.ndarray]:
    """Return B42's actual Prop2-reparented model transforms.

    B42.20's ``AnimationPlayer.getTrackTransform`` evaluates a reparent pair
    ``A=Prop2`` and ``B=L_Hand`` in *column* notation as::

        local_A = P_A · U_parent(A) · inv(U_B) · M_B · inv(M_parent(A))
        M_A     = M_parent(A) · local_A

    ``P_A`` is A's unweighted local animation matrix, ``U`` matrices are the
    unweighted model transforms, and ``M`` matrices are the current model
    transforms.  The solver uses DirectX/X row notation, so the exact
    transposed equation is used below.  This matters: a simple parent swap
    produces a different guitar location and invalidates every contact score.
    """
    unweighted = clip.pose_matrices(tick, {})
    transforms = clip.pose_matrices(tick, deltas)
    prop_name = "Bip01_Prop2"
    target_name = "Bip01_L_Hand"
    frame = clip.frames.get(prop_name)
    if not frame or not frame.parent or target_name not in transforms:
        raise ValueError("clip is missing Bip01_Prop2, its parent, or Bip01_L_Hand")

    parent_name = frame.parent
    parent_current = transforms[parent_name]
    target_current = transforms[target_name]
    parent_unweighted = unweighted[parent_name]
    target_unweighted = unweighted[target_name]
    prop_local_unweighted = unweighted[prop_name] @ np.linalg.inv(parent_unweighted)

    # Transpose of the shipped Java equation above.  The product is the final
    # *model* transform for Prop2 (not a local transform to multiply again).
    transforms[prop_name] = (
        np.linalg.inv(parent_current)
        @ target_current
        @ np.linalg.inv(target_unweighted)
        @ parent_unweighted
        @ prop_local_unweighted
        @ parent_current
    )
    return transforms


def verify_prop2_reparent_identity(clip: XClip, tick: int) -> float:
    """Return the max error of B42's required zero-delta invariant.

    With no procedural bone deltas, B42's correction chain must leave Prop2 at
    its authored model transform.  A non-negligible value indicates that the
    convention or multiplication order is wrong, so callers must not accept
    any numerical pose result.
    """
    authored = clip.pose_matrices(tick, {})["Bip01_Prop2"]
    runtime = pose_with_prop2_reparent(clip, tick, {})["Bip01_Prop2"]
    return float(np.max(np.abs(authored - runtime)))


def transform_points(points: np.ndarray, matrix: np.ndarray) -> np.ndarray:
    homogeneous = np.concatenate((points, np.ones((len(points), 1))), axis=1)
    return (homogeneous @ matrix)[:, :3]


def character_axes(transforms: dict[str, np.ndarray]) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    positions = {name: matrix[3, :3] for name, matrix in transforms.items()}
    pelvis = positions["Bip01_Pelvis"]
    head = positions["Bip01_Head"]
    left = positions["Bip01_L_UpperArm"]
    right = positions["Bip01_R_UpperArm"]
    up = normalize(head - pelvis)
    lateral = normalize(right - left)
    lateral = normalize(lateral - np.dot(lateral, up) * up)
    forward = normalize(np.cross(lateral, up))
    return lateral, up, forward


def guitar_world_matrix(
    transforms: dict[str, np.ndarray],
    character_prop2_attachment: np.ndarray,
    guitar_attachment: np.ndarray,
) -> np.ndarray:
    # In B42.20 UI3DScene this is the row-vector transpose of
    # parentGlobal * parentAttachment * childAttachment.
    return guitar_attachment @ character_prop2_attachment @ transforms["Bip01_Prop2"]


def face_centroids_and_normals(vertices: np.ndarray, faces: Iterable[tuple[int, ...]]):
    centroids = []
    normals = []
    kept_faces = []
    for face in faces:
        if len(face) < 3:
            continue
        points = vertices[list(face)]
        normal = np.cross(points[1] - points[0], points[2] - points[0])
        area2 = float(np.linalg.norm(normal))
        if area2 < 1e-9:
            continue
        centroids.append(points.mean(axis=0))
        normals.append(normal / area2)
        kept_faces.append(face)
    return np.asarray(centroids), np.asarray(normals), tuple(kept_faces)


def world_normals(vertices: np.ndarray, faces: Iterable[tuple[int, ...]]) -> tuple[np.ndarray, np.ndarray, tuple[tuple[int, ...], ...]]:
    return face_centroids_and_normals(vertices, faces)


def body_face_indices(mesh: Mesh) -> set[int]:
    """Find the broad instrument bout purely from mesh dimensions, not an image."""
    points = mesh.vertices
    centered = points - points.mean(axis=0)
    _, _, right = np.linalg.svd(centered, full_matrices=False)
    long_axis = right[0]
    longitudinal = centered @ long_axis
    transverse = np.linalg.norm(centered - np.outer(longitudinal, long_axis), axis=1)
    lo, hi = float(longitudinal.min()), float(longitudinal.max())
    width = max(hi - lo, 1e-9)
    bins = np.linspace(lo, hi, 13)
    best_center = 0.0
    best_width = -1.0
    for a, b in zip(bins[:-1], bins[1:]):
        samples = transverse[(longitudinal >= a) & (longitudinal <= b)]
        if len(samples) < 5:
            continue
        score = float(np.quantile(samples, 0.85))
        if score > best_width:
            best_width, best_center = score, (a + b) / 2.0
    # The widest cross-section is the body. Keep a deliberately broad band
    # around it, rejecting the narrow neck/headstock without hand-picked axes.
    half_band = width * 0.28
    result = set()
    for index, face in enumerate(mesh.faces):
        center = points[list(face)].mean(axis=0)
        if abs(float((center - points.mean(axis=0)) @ long_axis) - best_center) <= half_band:
            result.add(index)
    if not result:
        raise ValueError("could not isolate guitar body faces")
    return result


@dataclass(frozen=True)
class ContactMetric:
    distance: float
    opposing_normal_dot: float
    support_height: float
    hand_face: tuple[int, ...]
    guitar_face: tuple[int, ...]


class GuitarSupportModel:
    def __init__(
        self,
        clip: XClip,
        body_mesh: Mesh,
        guitar_mesh: Mesh,
        char_attachment: np.ndarray,
        guitar_attachment: np.ndarray,
        tick: int,
        support_side: str = "R",
    ):
        self.clip = clip
        self.body_mesh = body_mesh
        self.guitar_mesh = guitar_mesh
        self.char_attachment = char_attachment
        self.guitar_attachment = guitar_attachment
        self.tick = tick
        self.skin = parse_skinweights(body_mesh)
        if support_side not in {"L", "R"}:
            raise ValueError("support_side must be L or R")
        self.support_side = support_side
        self.support_bone = f"Bip01_{support_side}_Hand"
        self.support_hand = self.skin[self.support_bone]
        self.hand_face_indices = self._hand_surface_faces(self.support_hand)
        self.guitar_body_indices = body_face_indices(guitar_mesh)

    def _hand_surface_faces(self, skin: SkinWeight) -> tuple[int, ...]:
        weights = {int(index): float(weight) for index, weight in zip(skin.vertex_indices, skin.weights)}
        result = []
        for index, face in enumerate(self.body_mesh.faces):
            if len(face) < 3:
                continue
            if all(weights.get(vertex, 0.0) >= 0.999 for vertex in face):
                result.append(index)
        if not result:
            raise ValueError("no fully R-hand weighted mesh faces")
        return tuple(result)

    def hand_surface(self, transforms: dict[str, np.ndarray]):
        faces = tuple(self.body_mesh.faces[index] for index in self.hand_face_indices)
        # All selected faces are 100% weighted to the selected hand bone, so this is
        # the exact B42 skinning equation for their vertices.
        world = transform_points(
            self.body_mesh.vertices,
            self.support_hand.offset_matrix @ transforms[self.support_bone],
        )
        centroids, normals, valid_faces = world_normals(world, faces)
        return centroids, normals, valid_faces

    def guitar_underside(self, transforms: dict[str, np.ndarray], up: np.ndarray):
        world = transform_points(
            self.guitar_mesh.vertices,
            guitar_world_matrix(transforms, self.char_attachment, self.guitar_attachment),
        )
        faces = tuple(self.guitar_mesh.faces[index] for index in sorted(self.guitar_body_indices))
        centroids, normals, valid_faces = world_normals(world, faces)
        # The outward face of the underside points toward gravity. This rule
        # uses character space rather than a camera direction.
        keep = np.dot(normals, up) < -0.15
        if not np.any(keep):
            raise ValueError("no downward-facing guitar body faces")
        return centroids[keep], normals[keep], tuple(face for face, flag in zip(valid_faces, keep) if flag)

    def support_metric(self, deltas: dict[str, list[float]]) -> ContactMetric:
        transforms = pose_with_prop2_reparent(self.clip, self.tick, deltas)
        _, up, _ = character_axes(transforms)
        hand_centers, hand_normals, hand_faces = self.hand_surface(transforms)
        guitar_centers, guitar_normals, guitar_faces = self.guitar_underside(transforms, up)
        delta = hand_centers[:, None, :] - guitar_centers[None, :, :]
        distance = np.linalg.norm(delta, axis=2)
        normal_dot = hand_normals @ guitar_normals.T
        height = (delta @ up)
        # A support contact sits below the underside.  Use a large penalty
        # during pair selection, then report the physical values separately.
        score = distance + 0.030 * np.maximum(0.0, normal_dot + 0.35) + 0.12 * np.maximum(0.0, height - 0.010)
        hand_index, guitar_index = np.unravel_index(int(np.argmin(score)), score.shape)
        return ContactMetric(
            distance=float(distance[hand_index, guitar_index]),
            opposing_normal_dot=float(normal_dot[hand_index, guitar_index]),
            support_height=float(height[hand_index, guitar_index]),
            hand_face=hand_faces[hand_index],
            guitar_face=guitar_faces[guitar_index],
        )

    def elbow_penalty(self, deltas: dict[str, list[float]]) -> float:
        transforms = pose_with_prop2_reparent(self.clip, self.tick, deltas)
        shoulder = transforms["Bip01_R_UpperArm"][3, :3]
        elbow = transforms["Bip01_R_Forearm"][3, :3]
        wrist = transforms["Bip01_R_Hand"][3, :3]
        a = normalize(shoulder - elbow)
        b = normalize(wrist - elbow)
        bend = math.degrees(math.acos(float(np.clip(np.dot(a, b), -1.0, 1.0))))
        return max(0.0, 50.0 - bend) / 50.0 + max(0.0, bend - 155.0) / 25.0

    def objective(self, deltas: dict[str, list[float]]) -> float:
        metric = self.support_metric(deltas)
        contact = metric.distance
        normal = max(0.0, metric.opposing_normal_dot + 0.60)
        height = max(0.0, metric.support_height - 0.006)
        magnitude = sum(abs(value) for bone in ("Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Hand")
                        for value in deltas.get(bone, (0.0, 0.0, 0.0))) / 900.0
        return contact + 0.060 * normal + 0.180 * height + 0.035 * self.elbow_penalty(deltas) + 0.010 * magnitude


def solve_support(model: GuitarSupportModel, seed: dict[str, list[float]]) -> tuple[dict[str, list[float]], ContactMetric, float]:
    """Deterministic bounded coordinate descent in the same delta space x_edit bakes."""
    variable_bones = ("Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Hand")
    values = {bone: list(seed.get(bone, (0.0, 0.0, 0.0))) for bone in variable_bones}

    def materialize():
        result = {bone: list(value) for bone, value in seed.items()}
        result.update({bone: list(value) for bone, value in values.items()})
        return result

    for step in (30.0, 15.0, 7.5, 3.0, 1.0):
        moved = True
        rounds = 0
        while moved and rounds < 14:
            moved = False
            rounds += 1
            for bone in variable_bones:
                for axis in range(3):
                    current = values[bone][axis]
                    best_value = current
                    best_score = model.objective(materialize())
                    for candidate in (max(-95.0, current - step), min(95.0, current + step)):
                        values[bone][axis] = candidate
                        score = model.objective(materialize())
                        if score + 1e-9 < best_score:
                            best_value, best_score = candidate, score
                    values[bone][axis] = best_value
                    moved = moved or best_value != current
    solution = materialize()
    return solution, model.support_metric(solution), model.objective(solution)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--clip", type=Path, required=True)
    parser.add_argument("--tick", type=int, default=8320)
    parser.add_argument("--male-body", type=Path, required=True)
    parser.add_argument("--guitar-mesh", type=Path, required=True)
    parser.add_argument("--character-models", type=Path, required=True)
    parser.add_argument("--guitar-models", type=Path, required=True)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--solve", action="store_true")
    args = parser.parse_args()

    clip = XClip(args.clip)
    body_mesh = parse_first_mesh(args.male_body)
    guitar_mesh = parse_first_mesh(args.guitar_mesh)
    char_offset, char_rotate = parse_model_attachment(args.character_models, "MaleBody", "Bip01_Prop2")
    guitar_offset, guitar_rotate = parse_model_attachment(
        args.guitar_models, "PlayableGuitar_Acoustic_Play", "Bip01_Prop2")
    model = GuitarSupportModel(
        clip, body_mesh, guitar_mesh,
        attachment_matrix_row(char_offset, char_rotate),
        attachment_matrix_row(guitar_offset, guitar_rotate),
        args.tick,
    )
    left_model = GuitarSupportModel(
        clip, body_mesh, guitar_mesh,
        attachment_matrix_row(char_offset, char_rotate),
        attachment_matrix_row(guitar_offset, guitar_rotate),
        args.tick, support_side="L",
    )
    # This is the current production's static L-shoulder hold.  The support
    # solve changes only R-arm joints; it cannot silently rotate the guitar
    # attachment or alter the head/spine/legs.  Prop2 itself is still solved
    # with B42's correction-chain reparent model above.
    seed = {"Bip01_L_UpperArm": [25.0, 0.0, 0.0]}
    baseline = model.support_metric(seed)
    left_baseline = left_model.support_metric(seed)
    reparent_identity_error = verify_prop2_reparent_identity(clip, args.tick)
    payload: dict[str, object] = {
        "inputs": {
            "clip": str(args.clip), "tick": args.tick,
            "bodyVertices": int(len(body_mesh.vertices)), "guitarVertices": int(len(guitar_mesh.vertices)),
            "rightHandSurfaceFaces": int(len(model.hand_face_indices)),
            "guitarBodyFaces": int(len(model.guitar_body_indices)),
            "prop2ReparentIdentityError": reparent_identity_error,
        },
        "baseline": {
            "distance": baseline.distance,
            "opposingNormalDot": baseline.opposing_normal_dot,
            "supportHeight": baseline.support_height,
            "handFace": baseline.hand_face,
            "guitarFace": baseline.guitar_face,
            "objective": model.objective(seed),
        },
        "leftHandRelativeToGuitar": {
            "distance": left_baseline.distance,
            "opposingNormalDot": left_baseline.opposing_normal_dot,
            "supportHeight": left_baseline.support_height,
            "handFace": left_baseline.hand_face,
            "guitarFace": left_baseline.guitar_face,
            "note": "Evaluated with B42's correction-chain Prop2 reparent; it is not a simple parent swap.",
        },
    }
    if args.solve:
        solution, metric, objective = solve_support(model, seed)
        passed = metric.distance <= 0.025 and metric.opposing_normal_dot <= -0.45 and metric.support_height <= 0.010
        payload["solution"] = {
            "deltas": solution,
            "distance": metric.distance,
            "opposingNormalDot": metric.opposing_normal_dot,
            "supportHeight": metric.support_height,
            "handFace": metric.hand_face,
            "guitarFace": metric.guitar_face,
            "objective": objective,
            "pass": passed,
            "thresholds": {"distanceMax": 0.025, "opposingNormalDotMax": -0.45, "supportHeightMax": 0.010},
        }
    encoded = json.dumps(payload, indent=2, sort_keys=True)
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(encoded + "\n", encoding="utf-8")
    print(encoded)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
