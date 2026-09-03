#!/usr/bin/env python3
"""Generate dev-only one-axis clips for calibrating PZ's runtime bone frame."""

from __future__ import annotations

import argparse
from pathlib import Path
import sys


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-x", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--animforge-root", type=Path, required=True)
    args = parser.parse_args()

    sys.path.insert(0, str(args.animforge_root))
    from pzanimforge import x_edit

    base_set = "Bob_IdleCraftWeapon2H"
    bone = "Bip01_L_UpperArm"
    cases = (
        ("PG_Cal_LU_XP", (35.0, 0.0, 0.0)),
        ("PG_Cal_LU_XM", (-35.0, 0.0, 0.0)),
        ("PG_Cal_LU_YP", (0.0, 35.0, 0.0)),
        ("PG_Cal_LU_YM", (0.0, -35.0, 0.0)),
        ("PG_Cal_LU_ZP", (0.0, 0.0, 35.0)),
        ("PG_Cal_LU_ZM", (0.0, 0.0, -35.0)),
    )
    args.out_dir.mkdir(parents=True, exist_ok=True)
    text = args.base_x.read_text(encoding="utf-8", errors="replace")
    for name, euler in cases:
        delta = x_edit.euler_to_quat(*euler, order="XYZ")
        edited, _, _ = x_edit.apply_delta(
            text, bone, delta, anim_set=base_set, mode="post")
        edited, _ = x_edit.rename_set(edited, base_set, name)
        dst = args.out_dir / f"{name}.x"
        with dst.open("w", encoding="utf-8", newline="") as handle:
            handle.write(edited)
        print(dst)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
