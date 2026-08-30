#!/usr/bin/env python3
"""Check static Project Zomboid Lua require paths against B42 and mod roots."""

from __future__ import annotations

import argparse
import re
from pathlib import Path


REQUIRE = re.compile(r"\brequire\s*(?:\(\s*)?[\"']([^\"']+)[\"']\s*\)?")


def lua_roots(media: Path, mods: list[Path]) -> list[Path]:
    roots = [media / "lua" / side for side in ("client", "shared", "server")]
    for mod in mods:
        roots.extend(
            path
            for path in mod.rglob("*")
            if path.is_dir()
            and path.name in {"client", "shared", "server"}
            and path.parent.name == "lua"
        )
    unique: list[Path] = []
    for root in roots:
        resolved = root.resolve()
        if resolved.is_dir() and resolved not in unique:
            unique.append(resolved)
    return unique


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--pz-media", required=True, type=Path)
    parser.add_argument("mods", nargs="+", type=Path)
    args = parser.parse_args()

    roots = lua_roots(args.pz_media.resolve(), [path.resolve() for path in args.mods])
    missing: list[tuple[Path, int, str]] = []
    checked = 0

    for mod in args.mods:
        for lua_file in sorted(mod.rglob("*.lua")):
            for line_number, line in enumerate(lua_file.read_text(errors="replace").splitlines(), 1):
                for module in REQUIRE.findall(line):
                    checked += 1
                    relative = Path(*module.split("/"))
                    if not any((root / relative).with_suffix(".lua").is_file() for root in roots):
                        missing.append((lua_file, line_number, module))

    if missing:
        for lua_file, line_number, module in missing:
            print(f"MISSING {lua_file}:{line_number}: require {module!r}")
        print(f"FAILED: {len(missing)} missing of {checked} static require(s)")
        return 1

    print(f"OK: resolved {checked} static require(s) across {len(roots)} Lua root(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
