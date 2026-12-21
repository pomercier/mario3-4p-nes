#!/usr/bin/env python3
"""Hardware Four Score (ON & OFF) validation suite in FCEUX."""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "profiling"))
from emulator_runner import run_fceux_json

ROM = ROOT / "Super Mario Bros. 3 - 4 Players.nes"
LUA = ROOT / "tests" / "lua" / "test_fourscore.lua"


def main() -> int:
    print("=== Test 1: Four Score ENABLED (--fourscore 1) ===")
    r_on, res_on = run_fceux_json(ROM, LUA, fourscore=True, timeout_s=30.0, config={"expect_fs": "1"})
    print(json.dumps(res_on, indent=2))

    print("=== Test 2: Four Score DISABLED (--fourscore 0) ===")
    r_off, res_off = run_fceux_json(ROM, LUA, fourscore=False, timeout_s=30.0, config={"expect_fs": "0"})
    print(json.dumps(res_off, indent=2))

    errors: list[str] = []

    # Check ON
    if r_on["timed_out"] or not res_on:
        errors.append(f"FS ON timed out or empty result: {r_on}")
    else:
        if res_on.get("session_magic") != 0xA5:
            errors.append(f"FS ON: session_magic={res_on.get('session_magic')} != 0xA5")
        if res_on.get("fs_detected") != 1:
            errors.append(f"FS ON: fs_detected={res_on.get('fs_detected')} != 1 (sig1={res_on.get('sig1')}, sig2={res_on.get('sig2')})")
        if res_on.get("held_idle") != [0, 0, 0, 0]:
            errors.append(f"FS ON: held_idle={res_on.get('held_idle')} != [0,0,0,0]")
        if res_on.get("held_sim") != [0x01, 0x02, 0x80, 0x40]:
            errors.append(f"FS ON: held_sim={res_on.get('held_sim')} != [1,2,128,64]")
        if res_on.get("press_sim") != [0x01, 0x02, 0x80, 0x40]:
            errors.append(f"FS ON: press_sim={res_on.get('press_sim')} != [1,2,128,64]")
        if res_on.get("press_sim2") != [0, 0, 0, 0]:
            errors.append(f"FS ON: press_sim2={res_on.get('press_sim2')} != [0,0,0,0]")
        if res_on.get("rel_after") != [0x01, 0x02, 0x80, 0x40]:
            errors.append(f"FS ON: rel_after={res_on.get('rel_after')} != [1,2,128,64]")
        if res_on.get("held_opp") != [0x80, 0, 0x40, 0]:
            errors.append(f"FS ON: opposite D-pad not sanitized: {res_on.get('held_opp')} != [128,0,64,0]")
        if res_on.get("title_after_2sel") != 2:
            errors.append(f"FS ON: title_after_2sel={res_on.get('title_after_2sel')} != 2 (3P)")
        if res_on.get("menu_active_after_3p") != 1 or res_on.get("num_players_after_3p") != 3:
            errors.append(f"FS ON: 3P did not launch Char Select: active={res_on.get('menu_active_after_3p')}, numP={res_on.get('num_players_after_3p')}")

    # Check OFF
    if r_off["timed_out"] or not res_off:
        errors.append(f"FS OFF timed out or empty result: {r_off}")
    else:
        if res_off.get("fs_detected") != 0:
            errors.append(f"FS OFF: fs_detected={res_off.get('fs_detected')} != 0")
        if res_off.get("held_sim") != [0x01, 0x02, 0, 0]:
            errors.append(f"FS OFF: held_sim={res_off.get('held_sim')} != [1,2,0,0]")
        if res_off.get("menu_active_after_3p") != 0:
            errors.append(f"FS OFF: 3P erroneously entered Char Select without Four Score!")
        if res_off.get("fs_warn_after_3p", 0) == 0:
            errors.append(f"FS OFF: MP_MenuNeedFSWarn was not triggered when 3P rejected!")

    if errors:
        print("\nFAILURES:")
        for e in errors:
            print("  -", e)
        return 1

    print("\nALL HARDWARE FOUR SCORE CHECKS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
