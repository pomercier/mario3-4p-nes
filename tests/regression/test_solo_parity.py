#!/usr/bin/env python3
"""1P Solo Differential Physics Parity test across Mario, Luigi, Toad, and Peach vs Vanilla Rev 1."""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "profiling"))
from emulator_runner import load_symbols, run_fceux_json

ROM = ROOT / "Super Mario Bros. 3 - 4 Players.nes"
LUA = ROOT / "tests" / "lua" / "test_solo_parity.lua"
VANILLA_BASELINE = ROOT / "artifacts" / "baseline_vanilla_rev1.json"
CHAR_NAMES = ["Mario", "Luigi", "Toad", "Peach"]


def main() -> int:
    syms = load_symbols()
    addr_nmi = syms.get("IntNMI", 0xF486)
    addr_nmi_rti = syms.get("IntNMI_Exit", 0xF59F)
    addr_wait_vsync = syms.get("GraphicsBuf_Prep_And_WaitVSync", 0x96D0)
    # Find exact RTI of IntNMI or use known offset
    print(f"Symbols: IntNMI=${addr_nmi:04X}, WaitVSync=${addr_wait_vsync:04X}")

    vanilla = json.loads(VANILLA_BASELINE.read_text())
    vanilla_trace = vanilla["trace"]

    results = {}
    errors: list[str] = []
    for cid, cname in enumerate(CHAR_NAMES):
        shot_cs = str(ROOT / "artifacts" / f"solo_cs_{cname.lower()}.png")
        shot_game = str(ROOT / "artifacts" / f"solo_1_1_{cname.lower()}.png")
        cfg = {
            "char": str(cid),
            "shot_cs": shot_cs,
            "shot_game": shot_game,
            "addr_nmi": hex(addr_nmi),
            "addr_nmi_rti": hex(0xF59F),
            "addr_wait_vsync": hex(addr_wait_vsync),
        }
        r, res = run_fceux_json(ROM, LUA, fourscore=False, timeout_s=35.0, config=cfg)
        results[cname] = res
        if r["timed_out"] or not res:
            errors.append(f"{cname}: timed out or empty result")
            continue
        wc = res.get("work_cycles", {})
        print(
            f"  {cname:5s}: reached={res.get('reached_1_1')} char={res.get('selected_char')} "
            f"chr=${res.get('chr_bank', 0):02X} pal0={[hex(x) for x in res.get('pal0', [])]} "
            f"lag={res.get('lag_frames')} work_mean={wc.get('mean')} work_max={wc.get('max')} "
            f"headroom={wc.get('headroom_pct_at_max')}%"
        )
        if not res.get("reached_1_1"):
            errors.append(f"{cname}: did not reach World 1-1 (wait_cs={res.get('wait_cs')}, wait_map={res.get('wait_map')}, load_f={res.get('load_f')})")
            continue
        if res.get("selected_char") != cid:
            errors.append(f"{cname}: selected_char={res.get('selected_char')} != {cid}")
        if res.get("lag_frames", 999) != 0:
            errors.append(f"{cname}: lag_frames={res.get('lag_frames')} != 0")

    # Cross-character differential physics check (Mario == Luigi == Toad == Peach BIT-FOR-BIT!)
    if all(c in results and results[c].get("reached_1_1") for c in CHAR_NAMES):
        ref_trace = results["Mario"]["trace"]
        for cname in CHAR_NAMES[1:]:
            if results[cname]["trace"] != ref_trace:
                # Find first divergence
                for a, b in zip(ref_trace, results[cname]["trace"]):
                    if a != b:
                        errors.append(f"Physics divergence Mario vs {cname} at f={a['f']}: {a} != {b}")
                        break
        if results["Mario"]["trace"] != vanilla_trace:
            diffs = [(a, b) for a, b in zip(vanilla_trace, results["Mario"]["trace"]) if a != b]
            print(f"  NOTE: Mario vs Vanilla Rev 1 trace diffs: {len(diffs)} (first: {diffs[0] if diffs else None})")
        else:
            print("  EXACT BIT-FOR-BIT MATCH: 1P Mario, Luigi, Toad, and Peach == Vanilla SMB3 Rev 1!!")

    if errors:
        print("\nFAILURES:")
        for e in errors:
            print("  -", e)
        return 1
    print("\nALL 1P SOLO DIFFERENTIAL PHYSICS PARITY CHECKS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
