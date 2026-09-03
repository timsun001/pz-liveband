#!/usr/bin/env python3
"""Compare a real-player PZ matrix audit with the offline pose model.

The companion development mod writes public ``AnimationPlayer`` matrices when
F11 is pressed during a guitar performance.  This checker treats that output
as the only runtime calibration source: no screenshot or camera coordinate is
used in the comparison.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from tools.render_pz_guitar_preview import XClip  # noqa: E402
from tools.solve_pz_guitar_pose import pose_with_prop2_reparent  # noqa: E402


TAG = "[PlayableAnimationLab][RUNTIME_AUDIT]"
MATRIX_RE = re.compile(r"bone=([^ ]+)\s+index=(-?\d+)\s+matrix=([-0-9.,]+)")


def last_completed_audit(console: Path) -> dict[str, np.ndarray]:
    """Parse exactly the final complete F11 audit block from ``console.txt``."""
    active: dict[str, np.ndarray] | None = None
    completed: dict[str, np.ndarray] | None = None
    for line in console.read_text(encoding="utf-8", errors="replace").splitlines():
        if TAG not in line:
            continue
        if "begin " in line:
            active = {}
            continue
        if active is None:
            continue
        match = MATRIX_RE.search(line)
        if match:
            values = [float(value) for value in match.group(3).split(",")]
            if len(values) != 16:
                raise ValueError(f"bad matrix width for {match.group(1)}")
            active[match.group(1)] = np.asarray(values, dtype=float).reshape(4, 4)
        elif "end" in line:
            completed = active
            active = None
    if completed is None:
        raise ValueError("no completed [RUNTIME_AUDIT] block in console")
    return completed


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--console", type=Path, required=True)
    parser.add_argument("--clip", type=Path, required=True)
    parser.add_argument("--tick", type=int, default=0)
    parser.add_argument(
        "--deltas-json", type=Path,
        help="optional Anim Forge delta map used for the captured candidate",
    )
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()

    deltas = {}
    if args.deltas_json:
        deltas = json.loads(args.deltas_json.read_text(encoding="utf-8"))
    captured = last_completed_audit(args.console)
    expected = pose_with_prop2_reparent(XClip(args.clip), args.tick, deltas)
    result: dict[str, object] = {
        "console": str(args.console),
        "clip": str(args.clip),
        "tick": args.tick,
        "bones": {},
    }
    passed = True
    for name in ("Bip01_L_Hand", "Bip01_R_Hand", "Bip01_Prop2"):
        if name not in captured:
            result["bones"][name] = {"status": "missing-runtime-sample"}
            passed = False
            continue
        error = np.abs(captured[name] - expected[name])
        max_error = float(error.max())
        result["bones"][name] = {
            "maxAbsError": max_error,
            "translationAbsError": error[3, :3].tolist(),
            "pass": max_error <= 2e-4,
        }
        passed = passed and max_error <= 2e-4
    result["pass"] = passed
    encoded = json.dumps(result, indent=2, sort_keys=True)
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(encoded + "\n", encoding="utf-8")
    print(encoded)
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
