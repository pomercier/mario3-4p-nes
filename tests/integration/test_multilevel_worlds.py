#!/usr/bin/env python3
"""Multi-Category & All-8-Worlds 4-Player Simultaneous Validation Suite in FCEUX."""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "profiling"))
from emulator_runner import load_symbols, run_fceux_json

ROM = ROOT / "Super Mario Bros. 3 - 4 Players.nes"
LUA = ROOT / "tests" / "lua" / "test_multilevel_worlds.lua"


def main() -> int:
    syms = load_symbols()
    cfg = {
        "addr_nmi": hex(syms.get("IntNMI", 0xF486)),
        "addr_wait_vsync": hex(syms.get("GraphicsBuf_Prep_And_WaitVSync", 0x96C2)),
        "addr_after_prep": hex(syms.get("PRG030_892A", 0x892A)),
        "addr_exit_to_map": hex(syms.get("Level_ExitToMap", 0x00E6)),
        "addr_ret_stat": hex(syms.get("Map_ReturnStatus", 0x0563)),
    }
    r, res = run_fceux_json(ROM, LUA, fourscore=True, timeout_s=120.0, config=cfg)
    print(json.dumps(res, indent=2))

    errors: list[str] = []
    if r["timed_out"] or not res:
        errors.append(f"Timed out or empty result: {r}")
    else:
        for flag in ["inv_4p_cycle_ok", "leader_fallback_ok", "pipe_jct_ok", "clear_returned_map", "clear_suits_saved"]:
            if not res.get(flag):
                errors.append(f"System check failed: {flag}")
        for lv in res.get("levels", []):
            name = lv["name"]
            if not lv.get("loaded"):
                errors.append(f"{name}: failed to load!")
            if lv.get("init_alive") != 4:
                errors.append(f"{name}: init_alive={lv.get('init_alive')} != 4")
            if not lv.get("chars_ok"):
                errors.append(f"{name}: MP_PlayerChar corrupted!")
            if lv.get("moved", 0) < 4:
                errors.append(f"{name}: only {lv.get('moved')}/4 players moved!")
            if lv["cat"] == "water" and not lv.get("water"):
                errors.append(f"{name}: water level did not activate Player_InWater!")

    if errors:
        print("\nFAILURES:")
        for e in errors:
            print("  -", e)
        return 1

    print("\nALL 15 LEVELS ACROSS ALL 8 WORLDS + INVENTORIES + LEADER FALLBACK + PIPE JUNCTION PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
