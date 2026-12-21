#!/usr/bin/env python3
"""Exhaustive 64-Permutation Character Select & Real World 1-1 Gameplay Suite in FCEUX."""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "profiling"))
from emulator_runner import load_symbols, run_fceux_json

ROM = ROOT / "Super Mario Bros. 3 - 4 Players.nes"
LUA = ROOT / "tests" / "lua" / "test_char_select_64.lua"


def main() -> int:
    syms = load_symbols()
    base_cfg = {
        "addr_nmi": hex(syms.get("IntNMI", 0xF486)),
        "addr_wait_vsync": hex(syms.get("GraphicsBuf_Prep_And_WaitVSync", 0x96C2)),
    }

    print("=== Batch 1: 1P (4 perms) + 2P (12 perms) WITHOUT Four Score + Menu Edge Cases ===")
    r1, res1 = run_fceux_json(
        ROM, LUA, fourscore=False, timeout_s=120.0, config={**base_cfg, "mode": "nofs"}
    )
    print(json.dumps(res1, indent=2))

    print("=== Batch 2: 3P (24 perms) + 4P (24 perms) WITH Four Score + 4-Way Conflict ===")
    r2, res2 = run_fceux_json(
        ROM, LUA, fourscore=True, timeout_s=240.0, config={**base_cfg, "mode": "fs"}
    )
    print(json.dumps(res2, indent=2))

    errors: list[str] = []
    for name, r, res, exp_total in [
        ("nofs(1P+2P)", r1, res1, 16),
        ("fs(3P+4P)", r2, res2, 48),
    ]:
        if r["timed_out"] or not res:
            errors.append(f"{name} timed out or empty result: {r}")
            continue
        if res.get("total_perms") != exp_total:
            errors.append(f"{name} total_perms={res.get('total_perms')} != {exp_total}")
        if res.get("passed") != exp_total:
            errors.append(f"{name} passed={res.get('passed')}/{exp_total}, failed={res.get('failed')}")
        if res.get("lag_frames", 99) != 0:
            errors.append(f"{name} detected {res.get('lag_frames')} lag frames!")
        for k, v in res.get("edge_checks", {}).items():
            if not v:
                errors.append(f"{name} edge check failed: {k}")

    total_passed = (res1.get("passed", 0) if res1 else 0) + (res2.get("passed", 0) if res2 else 0)
    print(f"\nTOTAL VALIDATED PERMUTATIONS IN REAL WORLD 1-1 GAMEPLAY: {total_passed}/64")

    if errors:
        print("\nFAILURES:")
        for e in errors:
            print("  -", e)
        return 1

    print("\nALL 64/64 PERMUTATIONS & MENU EDGE CASES PASSED WITH 0 LAG FRAMES!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
