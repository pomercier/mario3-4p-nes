#!/usr/bin/env python3
"""4-Player Extreme Stress, OAM Fairness [16,16,16,16], Multi-Suit Showcase & Chaos Fuzzer in FCEUX."""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "profiling"))
from emulator_runner import load_symbols, run_fceux_json

ROM = ROOT / "Super Mario Bros. 3 - 4 Players.nes"
LUA = ROOT / "tests" / "lua" / "stress_4p.lua"


def main() -> int:
    syms = load_symbols()
    cfg = {
        "shot_suits": str(ROOT / "artifacts" / "4p_suits_showcase.png"),
        "addr_nmi": hex(syms.get("IntNMI", 0xF486)),
        "addr_wait_vsync": hex(syms.get("GraphicsBuf_Prep_And_WaitVSync", 0x96C2)),
    }
    r, res = run_fceux_json(ROM, LUA, fourscore=True, timeout_s=60.0, config=cfg)
    print(json.dumps(res, indent=2))

    errors: list[str] = []
    if r["timed_out"] or not res:
        errors.append(f"Timed out or empty result: {r}")
    else:
        if not res.get("oam_fair_exact"):
            errors.append(f"OAM fairness not exact [16,16,16,16]: {res.get('oam_first')}")
        if res.get("max_spr", 99) > 64:
            errors.append(f"OAM overflow: {res.get('max_spr')} > 64")
        if res.get("mega_chr_bank") not in (0xB1, 0xB2, 0xB3, 0xB9, 0xBA, 0xBB):
            errors.append(f"Expected Mega All-Suits CHR bank ($B1-$B3/$B9-$BB), got {hex(res.get('mega_chr_bank',0))}")
        for flag in ["chars_intact", "still_in_game", "wipeout_clean_map"]:
            if not res.get(flag):
                errors.append(f"Stress check failed: {flag}")
        if res.get("dpcm_glitches", 1) != 0:
            errors.append(f"DPCM glitches: {res.get('dpcm_glitches')}")

    if errors:
        print("\nFAILURES:")
        for e in errors:
            print("  -", e)
        return 1

    print("\nALL 4-PLAYER EXTREME STRESS, OAM FAIRNESS & MULTI-SUIT CHECKS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
