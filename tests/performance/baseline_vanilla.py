#!/usr/bin/env python3
"""Run and record the unmodified vanilla SMB3 (USA Rev 1) World 1-1 baseline in FCEUX."""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT_DIR / "tools" / "profiling"))

from emulator_runner import load_symbols, run_fceux_json


def main() -> int:
    rom_path = ROOT_DIR / "roms" / "vanilla_rev1.nes"
    lua_path = ROOT_DIR / "tests" / "lua" / "baseline_solo.lua"
    syms = load_symbols()

    addr_nmi = syms.get("IntNMI", 0xF486)
    addr_nmi_rti = syms.get("UpdSel_Vertical", 0xF5A0) - 1
    addr_wait_vsync = syms.get("GraphicsBuf_Prep_And_WaitVSync", 0x96E5)

    run_info, data = run_fceux_json(
        rom_path,
        lua_path,
        fourscore=False,
        timeout_s=30.0,
        config={
            "addr_nmi": hex(addr_nmi),
            "addr_nmi_rti": hex(addr_nmi_rti),
            "addr_wait_vsync": hex(addr_wait_vsync),
            "screenshot": str(ROOT_DIR / "artifacts" / "vanilla_1_1.png"),
        },
    )
    if run_info["timed_out"] or not data or not data.get("reached_1_1"):
        print(f"FAIL vanilla baseline: run_info={run_info}, data={data}")
        return 1

    wc = data["work_cycles"]
    nc = data["nmi_cycles"]
    print(
        f"Vanilla SMB3 W1-1: reached=True frames={data['seq_frames']} lag={data['lag_frames']} "
        f"end=({data['final_xhi']}:{data['final_x']:02X},{data['final_yhi']}:{data['final_y']:02X}) "
        f"scroll=({data['final_hsh']}:{data['final_hs']:02X}) die={data['final_die']}"
    )
    print(
        f"  work_cycles: mean={wc['mean']:.1f} p95={wc['p95']} p99={wc['p99']} "
        f"max={wc['max']} headroom={wc['headroom_pct_at_max']:.2f}%"
    )
    print(
        f"  nmi_cycles : mean={nc['mean']:.1f} max={nc['max']} ({run_info['elapsed_s']}s)"
    )

    out_path = ROOT_DIR / "artifacts" / "baseline_vanilla_rev1.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(data, indent=2))
    print(f"Saved baseline to {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
