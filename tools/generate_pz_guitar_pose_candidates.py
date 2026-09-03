#!/usr/bin/env python3
"""Bake stable guitar-pose candidates from a known-good vanilla PZ clip.

The source pose is sampled in the original .x coordinate frame, then every
bone track is held at that sample for the whole clip.  Small author-space arm
deltas are applied afterwards through AnimForge's in-game-verified convention.
This avoids both GLB retarget drift and the large motion of the source crafting
animation while retaining PZ's native Human skeleton exactly.
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path
import re
import sys


def freeze_set_at_fraction(text, anim_set, fraction, x_edit):
    first_tick, last_tick = x_edit.clip_tick_span(text, anim_set)
    sample_tick = int(round(first_tick + (last_tick - first_tick) * fraction))
    set_lo, set_hi = x_edit._find_set_span(text, anim_set)
    set_text = text[set_lo:set_hi]
    bones = sorted(set(re.findall(
        r"Animation\s*\{\s*\{\s*([^{}]+?)\s*\}", set_text)))

    tracks = 0
    for bone in bones:
        for letter, full_re, ncomp, interp in (
            ("R", x_edit._R_KEY_FULL, 4, x_edit.qslerp),
            ("S", x_edit._T_KEY_FULL, 3, x_edit._lerp3),
            ("T", x_edit._T_KEY_FULL, 3, x_edit._lerp3),
        ):
            span = x_edit._find_set_span(text, anim_set)
            blocks = list(x_edit._iter_bone_key_blocks(
                text, span, bone.strip(), letter))
            for body_start, body_end in reversed(blocks):
                body = text[body_start:body_end]
                keys = x_edit._parse_body_keys(body, full_re)
                if not keys:
                    continue
                value = x_edit._sample_keys(keys, sample_tick, interp)
                frozen = [(tick, value) for tick, _ in keys]
                new_body = x_edit._rebuild_key_body(
                    body, full_re, frozen, ncomp)
                text = text[:body_start] + new_body + text[body_end:]
                tracks += 1
    if not tracks:
        raise RuntimeError("no animation tracks were frozen")
    return text, sample_tick, tracks


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-x", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--animforge-root", type=Path, required=True)
    parser.add_argument("--fraction", type=float, default=0.50)
    parser.add_argument("--release-x", type=Path)
    args = parser.parse_args()

    sys.path.insert(0, str(args.animforge_root))
    from pzanimforge import x_edit

    base_set = "Bob_IdleCraftWeapon2H"
    source = args.base_x.read_text(encoding="utf-8", errors="replace")
    frozen, sample_tick, tracks = freeze_set_at_fraction(
        source, base_set, args.fraction, x_edit)

    # X controls elbow height in the PZ renderer; small Y changes move the
    # fretting hand across the neck.  These candidates deliberately keep all
    # other bones byte-derived from the vanilla clip.
    cases = (
        ("PG_GuitarPose_A", (("Bip01_L_UpperArm", (35.0, 0.0, 0.0)),)),
        ("PG_GuitarPose_B", (("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),)),
        ("PG_GuitarPose_C", (("Bip01_L_UpperArm", (45.0, 0.0, 0.0)),)),
        ("PG_GuitarPose_D", (("Bip01_L_UpperArm", (35.0, 10.0, 0.0)),)),
        ("PG_GuitarPose_E", (("Bip01_L_UpperArm", (35.0, -10.0, 0.0)),)),
        ("PG_GuitarPose_RF_XP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (12.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RF_XM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (-12.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RF_YP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (0.0, 12.0, 0.0)))),
        ("PG_GuitarPose_RF_YM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (0.0, -12.0, 0.0)))),
        ("PG_GuitarPose_RF_ZP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (0.0, 0.0, 12.0)))),
        ("PG_GuitarPose_RF_ZM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (0.0, 0.0, -12.0)))),
        # Left-arm support calibration.  The upper arm stays on the accepted
        # guitar pose; only one downstream joint moves in each candidate so
        # the native viewer reveals which local axis changes "pulling from
        # above" into "supporting from below".
        ("PG_GuitarPose_LF_XP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (20.0, 0.0, 0.0)))),
        ("PG_GuitarPose_LF_XM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (-20.0, 0.0, 0.0)))),
        ("PG_GuitarPose_LF_YP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 20.0, 0.0)))),
        ("PG_GuitarPose_LF_YM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, -20.0, 0.0)))),
        ("PG_GuitarPose_LF_ZP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, 20.0)))),
        ("PG_GuitarPose_LF_ZM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -20.0)))),
        ("PG_GuitarPose_LH_XP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (30.0, 0.0, 0.0)))),
        ("PG_GuitarPose_LH_XM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (-30.0, 0.0, 0.0)))),
        ("PG_GuitarPose_LH_YP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (0.0, 30.0, 0.0)))),
        ("PG_GuitarPose_LH_YM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (0.0, -30.0, 0.0)))),
        ("PG_GuitarPose_LH_ZP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (0.0, 0.0, 30.0)))),
        ("PG_GuitarPose_LH_ZM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_Support_ZM08", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -8.0)))),
        ("PG_GuitarPose_Support_ZM12", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)))),
        ("PG_GuitarPose_Support_ZM16", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -16.0)))),
        ("PG_GuitarPose_Support_XP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)),
            ("Bip01_L_Hand", (20.0, 0.0, 0.0)))),
        ("PG_GuitarPose_Support_XM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)),
            ("Bip01_L_Hand", (-20.0, 0.0, 0.0)))),
        ("PG_GuitarPose_Support_YP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)),
            ("Bip01_L_Hand", (0.0, 20.0, 0.0)))),
        ("PG_GuitarPose_Support_YM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)),
            ("Bip01_L_Hand", (0.0, -20.0, 0.0)))),
        ("PG_GuitarPose_Support_ZP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)),
            ("Bip01_L_Hand", (0.0, 0.0, 20.0)))),
        ("PG_GuitarPose_Support_ZM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)),
            ("Bip01_L_Hand", (0.0, 0.0, -20.0)))),
        ("PG_GuitarPose_Support_UX00", (
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)),)),
        ("PG_GuitarPose_Support_UX10", (
            ("Bip01_L_UpperArm", (10.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)))),
        ("PG_GuitarPose_Support_UX15", (
            ("Bip01_L_UpperArm", (15.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)))),
        ("PG_GuitarPose_Support_UX20", (
            ("Bip01_L_UpperArm", (20.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)))),
        ("PG_GuitarPose_Support_UY_P10", (
            ("Bip01_L_UpperArm", (15.0, 10.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)))),
        ("PG_GuitarPose_Support_UY_M10", (
            ("Bip01_L_UpperArm", (15.0, -10.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)))),
        ("PG_GuitarPose_Support_UZ_P10", (
            ("Bip01_L_UpperArm", (15.0, 0.0, 10.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)))),
        ("PG_GuitarPose_Support_UZ_M10", (
            ("Bip01_L_UpperArm", (15.0, 0.0, -10.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -12.0)))),
        # Right-arm reach calibration.  The current right hand is visibly
        # above the strings, so screen its upstream shoulder axes before
        # composing a smaller forearm strum adjustment.
        ("PG_GuitarPose_RU_XP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (25.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RU_XM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (-25.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RU_YP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (0.0, 25.0, 0.0)))),
        ("PG_GuitarPose_RU_YM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (0.0, -25.0, 0.0)))),
        ("PG_GuitarPose_RU_ZP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (0.0, 0.0, 25.0)))),
        ("PG_GuitarPose_RU_ZM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (0.0, 0.0, -25.0)))),
        # Second-pass reach calibration.  The first orthogonal scan establishes
        # that positive R-upper X is the only axis that moves the picking hand
        # down toward the strings.  These are deliberate, bounded combinations
        # to solve the remaining vertical reach and the wrist's lateral offset.
        ("PG_GuitarPose_RC_X35", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (35.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RC_X45", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (45.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RC_X55", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (55.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RC_X45_YP15", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (45.0, 15.0, 0.0)))),
        ("PG_GuitarPose_RC_X45_YM15", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (45.0, -15.0, 0.0)))),
        ("PG_GuitarPose_RC_X45_RFXP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (45.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (12.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RC_X45_RFXM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (45.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (-12.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RC_X45_RFZP", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (45.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (0.0, 0.0, 12.0)))),
        ("PG_GuitarPose_RC_X45_RFZM", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (45.0, 0.0, 0.0)),
            ("Bip01_R_Forearm", (0.0, 0.0, -12.0)))),
        # The first left-forearm scan leaves -Z as the only direction that
        # approaches the neck underside.  Sweep shoulder height, forearm reach
        # and lateral shoulder placement around that point.  The target test
        # checks these from front, rear and side before one can be called
        # "supporting" rather than merely overlapping in projection.
        ("PG_GuitarPose_LC_UX35_ZM20", (
            ("Bip01_L_UpperArm", (35.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -20.0)))),
        ("PG_GuitarPose_LC_UX45_ZM20", (
            ("Bip01_L_UpperArm", (45.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -20.0)))),
        ("PG_GuitarPose_LC_UX55_ZM20", (
            ("Bip01_L_UpperArm", (55.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -20.0)))),
        ("PG_GuitarPose_LC_UX25_ZM30", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_LC_UX25_ZM40", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -40.0)))),
        ("PG_GuitarPose_LC_UX25_YP15_ZM20", (
            ("Bip01_L_UpperArm", (25.0, 15.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -20.0)))),
        ("PG_GuitarPose_LC_UX25_YM15_ZM20", (
            ("Bip01_L_UpperArm", (25.0, -15.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -20.0)))),
        # Targeted left-hand solve.  The small-marker three-view pass proves
        # that decreasing L-upper X lowers the wrist, while negative L-upper Y
        # advances it along the neck.  Sweep only that measured direction.
        ("PG_GuitarPose_L2_UX10_YM30_ZM30", (
            ("Bip01_L_UpperArm", (10.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L2_UX05_YM30_ZM30", (
            ("Bip01_L_UpperArm", (5.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L2_UX00_YM30_ZM30", (
            ("Bip01_L_UpperArm", (0.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L2_UX10_YM40_ZM30", (
            ("Bip01_L_UpperArm", (10.0, -40.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L2_UX05_YM30_ZM35", (
            ("Bip01_L_UpperArm", (5.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -35.0)))),
        ("PG_GuitarPose_L2_UX00_YM40_ZM35", (
            ("Bip01_L_UpperArm", (0.0, -40.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -35.0)))),
        # None of the L2 poses puts the wrist below the actual neck target in
        # both the front and true-side renderer views.  Continue only in the
        # two measured reach directions: decreasing upper-arm X lowers the
        # wrist, and negative Y advances it along the fretboard.  Do not add a
        # hand rotation yet: a palm rotation cannot fix an unsupported wrist.
        ("PG_GuitarPose_L3_UXM10_YM30_ZM30", (
            ("Bip01_L_UpperArm", (-10.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L3_UXM10_YM40_ZM30", (
            ("Bip01_L_UpperArm", (-10.0, -40.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L3_UXM20_YM30_ZM30", (
            ("Bip01_L_UpperArm", (-20.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L3_UXM10_YM40_ZM35", (
            ("Bip01_L_UpperArm", (-10.0, -40.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -35.0)))),
        ("PG_GuitarPose_L3_UXM20_YM40_ZM35", (
            ("Bip01_L_UpperArm", (-20.0, -40.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -35.0)))),
        ("PG_GuitarPose_L3_UX00_YM50_ZM35", (
            ("Bip01_L_UpperArm", (0.0, -50.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -35.0)))),
        # L3 confirms the vertical response in every view but remains above
        # the neck.  Keep Y near the best lateral landing (-30) and extend X
        # in 10-degree steps.  The last two bracket the forearm reach so we
        # can distinguish a real underside support from passing through it.
        ("PG_GuitarPose_L4_UXM30_YM30_ZM30", (
            ("Bip01_L_UpperArm", (-30.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L4_UXM40_YM30_ZM30", (
            ("Bip01_L_UpperArm", (-40.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L4_UXM50_YM30_ZM30", (
            ("Bip01_L_UpperArm", (-50.0, -30.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -30.0)))),
        ("PG_GuitarPose_L4_UXM30_YM25_ZM35", (
            ("Bip01_L_UpperArm", (-30.0, -25.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -35.0)))),
        ("PG_GuitarPose_L4_UXM40_YM25_ZM35", (
            ("Bip01_L_UpperArm", (-40.0, -25.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -35.0)))),
        ("PG_GuitarPose_L4_UXM40_YM20_ZM40", (
            ("Bip01_L_UpperArm", (-40.0, -20.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -40.0)))),
        # L4 shows that further shoulder lowering bends the full arm away from
        # the neck instead of creating support.  Hold the least distorted
        # shoulder region and sweep the one downstream axis that moves the
        # wrist toward the actual underside target.
        ("PG_GuitarPose_L5_UXM30_YM25_ZM50", (
            ("Bip01_L_UpperArm", (-30.0, -25.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -50.0)))),
        ("PG_GuitarPose_L5_UXM30_YM25_ZM65", (
            ("Bip01_L_UpperArm", (-30.0, -25.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -65.0)))),
        ("PG_GuitarPose_L5_UXM30_YM25_ZM80", (
            ("Bip01_L_UpperArm", (-30.0, -25.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -80.0)))),
        ("PG_GuitarPose_L5_UXM35_YM25_ZM50", (
            ("Bip01_L_UpperArm", (-35.0, -25.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -50.0)))),
        ("PG_GuitarPose_L5_UXM30_YM20_ZM60", (
            ("Bip01_L_UpperArm", (-30.0, -20.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -60.0)))),
        ("PG_GuitarPose_L5_UXM25_YM20_ZM70", (
            ("Bip01_L_UpperArm", (-25.0, -20.0, 0.0)),
            ("Bip01_L_Forearm", (0.0, 0.0, -70.0)))),
        # The arm-only sweep cannot turn a carrying grip into a supporting
        # grip without distorting the elbow.  Keep the natural shoulder pose
        # and independently screen each left-hand local axis with markers
        # hidden, so the actual palm mesh—not a wrist marker—can be judged.
        ("PG_GuitarPose_LH0_Base", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),)),
        ("PG_GuitarPose_LH0_XP30", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (30.0, 0.0, 0.0)))),
        ("PG_GuitarPose_LH0_XM30", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (-30.0, 0.0, 0.0)))),
        ("PG_GuitarPose_LH0_YP30", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (0.0, 30.0, 0.0)))),
        ("PG_GuitarPose_LH0_YM30", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (0.0, -30.0, 0.0)))),
        ("PG_GuitarPose_LH0_ZP30", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (0.0, 0.0, 30.0)))),
        ("PG_GuitarPose_LH0_ZM30", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_L_Hand", (0.0, 0.0, -30.0)))),
        # Body-support reach calibration. The three-view mesh probes locate
        # the lower face of the guitar body; move only the measured vertical
        # upper-arm axis first, keeping the palm neutral until it reaches the
        # actual underside.
        ("PG_GuitarPose_Body_UX15", (
            ("Bip01_L_UpperArm", (15.0, 0.0, 0.0)),)),
        ("PG_GuitarPose_Body_UX05", (
            ("Bip01_L_UpperArm", (5.0, 0.0, 0.0)),)),
        ("PG_GuitarPose_Body_UXM05", (
            ("Bip01_L_UpperArm", (-5.0, 0.0, 0.0)),)),
        ("PG_GuitarPose_Body_UXM15", (
            ("Bip01_L_UpperArm", (-15.0, 0.0, 0.0)),)),
        ("PG_GuitarPose_Body_UXM25", (
            ("Bip01_L_UpperArm", (-25.0, 0.0, 0.0)),)),
        # With X established as a height-only control, sweep shoulder lateral
        # and depth axes from the least distorted lowered arm.  The aim is to
        # move the hand toward the guitar-body support point, not farther along
        # the neck.
        ("PG_GuitarPose_Body_UXM15_YP30", (
            ("Bip01_L_UpperArm", (-15.0, 30.0, 0.0)),)),
        ("PG_GuitarPose_Body_UXM15_YM30", (
            ("Bip01_L_UpperArm", (-15.0, -30.0, 0.0)),)),
        ("PG_GuitarPose_Body_UXM15_YP60", (
            ("Bip01_L_UpperArm", (-15.0, 60.0, 0.0)),)),
        ("PG_GuitarPose_Body_UXM15_YM60", (
            ("Bip01_L_UpperArm", (-15.0, -60.0, 0.0)),)),
        ("PG_GuitarPose_Body_UXM15_ZP30", (
            ("Bip01_L_UpperArm", (-15.0, 0.0, 30.0)),)),
        ("PG_GuitarPose_Body_UXM15_ZM30", (
            ("Bip01_L_UpperArm", (-15.0, 0.0, -30.0)),)),
        # The three-view marker map shows that the body-side visual arm is the
        # R branch, not the L branch.  Start its reach calibration from the
        # release left-arm pose, varying exactly one R-shoulder axis at a time.
        ("PG_GuitarPose_RBody_UX00", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (0.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RBody_UX20", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (20.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RBody_UX40", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (40.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RBody_UX60", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (60.0, 0.0, 0.0)))),
        ("PG_GuitarPose_RBody_UX80", (
            ("Bip01_L_UpperArm", (25.0, 0.0, 0.0)),
            ("Bip01_R_UpperArm", (80.0, 0.0, 0.0)))),
    )

    args.out_dir.mkdir(parents=True, exist_ok=True)
    for name, edits in cases:
        edited = frozen
        for bone, euler in edits:
            delta = x_edit.euler_to_quat(*euler, order="XYZ")
            edited, _, _ = x_edit.apply_delta(
                edited, bone, delta, anim_set=base_set, mode="post")
        edited, _ = x_edit.rename_set(edited, base_set, name)
        dst = args.out_dir / (name + ".x")
        with dst.open("w", encoding="utf-8", newline="") as handle:
            handle.write(edited)
        print(dst)

    # Three cycles over the 3.4667-second vanilla clip produce a natural
    # roughly one-second down/up strum.  Frame zero and the loop endpoint are
    # neutral, which is important because the gameplay action freezes there
    # until the player actually plays a note.
    pose = frozen
    left_delta = x_edit.euler_to_quat(25.0, 0.0, 0.0, order="XYZ")
    pose, _, _ = x_edit.apply_delta(
        pose, "Bip01_L_UpperArm", left_delta,
        anim_set=base_set, mode="post")
    first_tick, last_tick = x_edit.clip_tick_span(pose, base_set)
    insert_ticks = range(first_tick, last_tick + 1, 160)  # 30 fps at 4800 tps
    for name, amplitude in (
        ("PG_GuitarStrum_Soft", 7.0),
        ("PG_GuitarStrum_Natural", 10.0),
        ("PG_GuitarStrum_Wide", 14.0),
    ):
        def sample_delta(tick, amplitude=amplitude):
            phase = 2.0 * math.pi * 3.0 * (
                (tick - first_tick) / float(last_tick - first_tick))
            return x_edit.euler_to_quat(
                0.0, 0.0, amplitude * math.sin(phase), order="XYZ")

        animated, _, _, _ = x_edit.apply_rot_timeline(
            pose, "Bip01_R_Forearm", sample_delta,
            insert_ticks=insert_ticks, anim_set=base_set, mode="post")
        animated, _ = x_edit.rename_set(animated, base_set, name)
        dst = args.out_dir / (name + ".x")
        with dst.open("w", encoding="utf-8", newline="") as handle:
            handle.write(animated)
        print(dst)
        if args.release_x and name == "PG_GuitarStrum_Natural":
            release, _ = x_edit.rename_set(
                animated, name, "PlayableGuitar_PlayGuitar")
            args.release_x.parent.mkdir(parents=True, exist_ok=True)
            with args.release_x.open(
                    "w", encoding="utf-8", newline="") as handle:
                handle.write(release)
            print(args.release_x)

    print("sample_tick=%d frozen_tracks=%d" % (sample_tick, tracks))


if __name__ == "__main__":
    main()
