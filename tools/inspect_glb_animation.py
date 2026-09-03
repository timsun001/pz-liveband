#!/usr/bin/env python3
"""Inspect skeleton and animation metadata in a binary glTF file."""

from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path

import numpy as np


COMPONENT_DTYPES = {
    5120: np.dtype("i1"),
    5121: np.dtype("u1"),
    5122: np.dtype("<i2"),
    5123: np.dtype("<u2"),
    5125: np.dtype("<u4"),
    5126: np.dtype("<f4"),
}

TYPE_WIDTHS = {
    "SCALAR": 1,
    "VEC2": 2,
    "VEC3": 3,
    "VEC4": 4,
    "MAT2": 4,
    "MAT3": 9,
    "MAT4": 16,
}


def load_glb(path: Path):
    data = path.read_bytes()
    if len(data) < 12:
        raise ValueError("file is too short to be a GLB")
    magic, version, declared_length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67 or version != 2 or declared_length != len(data):
        raise ValueError("invalid glTF 2.0 binary header")

    document = None
    binary = None
    offset = 12
    while offset + 8 <= len(data):
        length, chunk_type = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset + length]
        offset += length
        if chunk_type == 0x4E4F534A:
            document = json.loads(chunk.rstrip(b" \t\r\n\0").decode("utf-8"))
        elif chunk_type == 0x004E4942:
            binary = chunk
    if document is None or binary is None:
        raise ValueError("GLB must contain JSON and BIN chunks")
    return document, binary


def accessor_array(document, binary, accessor_index):
    accessor = document["accessors"][accessor_index]
    view = document["bufferViews"][accessor["bufferView"]]
    dtype = COMPONENT_DTYPES[accessor["componentType"]]
    width = TYPE_WIDTHS[accessor["type"]]
    count = accessor["count"]
    start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    packed = dtype.itemsize * width
    stride = view.get("byteStride", packed)
    if stride == packed:
        return np.frombuffer(binary, dtype=dtype, count=count * width, offset=start).reshape(count, width)
    result = np.empty((count, width), dtype=dtype)
    for index in range(count):
        result[index] = np.frombuffer(binary, dtype=dtype, count=width, offset=start + index * stride)
    return result


def node_name(document, index):
    return document["nodes"][index].get("name", f"node_{index}")


def inspect(path: Path):
    document, binary = load_glb(path)
    animations = []
    for animation_index, animation in enumerate(document.get("animations", [])):
        channels = []
        minimum = float("inf")
        maximum = float("-inf")
        paths = {}
        for channel in animation.get("channels", []):
            sampler = animation["samplers"][channel["sampler"]]
            times = accessor_array(document, binary, sampler["input"]).reshape(-1)
            if len(times):
                minimum = min(minimum, float(times[0]))
                maximum = max(maximum, float(times[-1]))
            target = channel["target"]
            path_name = target["path"]
            paths[path_name] = paths.get(path_name, 0) + 1
            channels.append(
                {
                    "node": node_name(document, target["node"]),
                    "path": path_name,
                    "keys": int(len(times)),
                    "interpolation": sampler.get("interpolation", "LINEAR"),
                }
            )
        animations.append(
            {
                "index": animation_index,
                "name": animation.get("name", f"animation_{animation_index}"),
                "duration_seconds": round(maximum - minimum, 6) if maximum >= minimum else 0.0,
                "channels": len(channels),
                "paths": paths,
                "tracks": channels,
            }
        )

    skins = []
    for skin_index, skin in enumerate(document.get("skins", [])):
        joints = skin.get("joints", [])
        skins.append(
            {
                "index": skin_index,
                "name": skin.get("name", f"skin_{skin_index}"),
                "skeleton": node_name(document, skin["skeleton"]) if "skeleton" in skin else None,
                "joint_count": len(joints),
                "joints": [node_name(document, index) for index in joints],
            }
        )

    nodes = []
    for index, node in enumerate(document.get("nodes", [])):
        nodes.append(
            {
                "index": index,
                "name": node_name(document, index),
                "children": [node_name(document, child) for child in node.get("children", [])],
                "mesh": node.get("mesh"),
                "skin": node.get("skin"),
            }
        )

    return {
        "file": str(path),
        "asset": document.get("asset", {}),
        "counts": {
            "nodes": len(document.get("nodes", [])),
            "meshes": len(document.get("meshes", [])),
            "skins": len(document.get("skins", [])),
            "animations": len(document.get("animations", [])),
            "accessors": len(document.get("accessors", [])),
        },
        "skins": skins,
        "animations": animations,
        "nodes": nodes,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("glb", type=Path)
    parser.add_argument("--summary", action="store_true", help="omit per-track and full-node details")
    args = parser.parse_args()
    report = inspect(args.glb)
    if args.summary:
        report.pop("nodes", None)
        for animation in report["animations"]:
            animation.pop("tracks", None)
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
