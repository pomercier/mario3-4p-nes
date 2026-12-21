#!/usr/bin/env python3
"""4-Player Simultaneous World 1-1 Integration & CPU/OAM Profiler in FCEUX."""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "profiling"))
from emulator_runner import load_symbols, run_fceux_json

ROM = ROOT / "Super Mario Bros. 3 - 4 Players.nes"
LUA = ROOT / "tests" / "lua" / "test_4p_gameplay.lua"


def main() -> int:
    syms = load_symbols()
    cfg = {
        "shot_cs": str(ROOT / "artifacts" / "4p_char_select.png"),
        "shot_w1": str(ROOT / "artifacts" / "4p_w1_1_spawn.png"),
        "shot_w1_mid": str(ROOT / "artifacts" / "4p_w1_1_action.png"),
        "addr_nmi": hex(syms.get("IntNMI", 0xF486)),
        "addr_nmi_rti": hex(0xF59F),
        "addr_wait_vsync": hex(syms.get("GraphicsBuf_Prep_And_WaitVSync", 0x96D1)),
    }
    r, res = run_fceux_json(ROM, LUA, fourscore=True, timeout_s=40.0, config=cfg)
    print(json.dumps(res, indent=2))

    errors: list[str] = []
    if r["timed_out"] or not res:
        errors.append(f"Timed out or empty result: {r}")
    else:
        if res.get("num_players") != 4:
            errors.append(f"num_players={res.get('num_players')} != 4")
        if not res.get("reached_1_1"):
            errors.append("Did not reach World 1-1!")
        expected_chars = [3, 2, 1, 0]  # Peach, Toad, Luigi, Mario
        got_chars = [p["char"] for p in res.get("init_4p", [])]
        if got_chars != expected_chars:
            errors.append(f"Character assignment mismatch: got {got_chars}, expected {expected_chars}")
        if res.get("moved") != [True, True, True, True]:
            errors.append(f"Not all 4 players moved: {res.get('moved')}")
        if res.get("jumped") != [True, True, True, True]:
            errors.append(f"Not all 4 players jumped: {res.get('jumped')}")
        if res.get("horz_scroll", 0) < 32:
            errors.append(f"Camera did not scroll right: horz_scroll={res.get('horz_scroll')}")
        if res.get("oam_rot_phases", 0) != 4:
            errors.append(f"OAM rotation phases={res.get('oam_rot_phases')} != 4")
        if res.get("lag_frames", 999) > 0:
            errors.append(f"Detected {res.get('lag_frames')} lag frames in 4P World 1-1!")

    if errors:
        print("\nFAILURES:")
        for e in errors:
            print("  -", e)
        return 1
    print("\nALL 4-PLAYER SIMULTANEOUS WORLD 1-1 CHECKS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
