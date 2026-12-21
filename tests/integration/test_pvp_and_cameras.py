#!/usr/bin/env python3
"""4P PvP Head-Bounce, Horizontal & Smart Vertical Camera, and 4P Weapon Suite in FCEUX."""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "profiling"))
from emulator_runner import load_symbols, run_fceux_json

ROM = ROOT / "Super Mario Bros. 3 - 4 Players.nes"
LUA = ROOT / "tests" / "lua" / "test_pvp_and_cameras.lua"


def main() -> int:
    syms = load_symbols()
    cfg = {
        "addr_nmi": hex(syms.get("IntNMI", 0xF486)),
        "addr_wait_vsync": hex(syms.get("GraphicsBuf_Prep_And_WaitVSync", 0x96C2)),
    }
    r, res = run_fceux_json(ROM, LUA, fourscore=True, timeout_s=60.0, config=cfg)
    print(json.dumps(res, indent=2))

    errors: list[str] = []
    if r["timed_out"] or not res:
        errors.append(f"Timed out or empty result: {r}")
    else:
        if res.get("pvp_pairs_passed") != 6:
            errors.append(f"pvp_pairs_passed={res.get('pvp_pairs_passed')} != 6")
        for flag in [
            "pvp_high_bounce_higher",
            "pvp_zero_friendly_fire",
            "pvp_cooldown_active",
            "pvp_dead_ignored",
            "pvp_side_by_side_nonblocking",
            "hcam_zero_p1_bias_scrolled",
            "hcam_outbound_lock_engaged",
            "hcam_jump_free_while_locked",
            "hcam_inward_free_while_locked",
            "hcam_auto_unblocked",
            "wpn_zero_friendly_fire",
            "vcam_tracked_high_flyers",
            "vcam_offscreen_player_alive",
            "vcam_offscreen_physics_intact",
            "vcam_returned_to_ground",
            "pit_individual_death",
            "pit_teammates_unblocked",
            "pit_safe_respawn",
            "pit_only_victim_loses_life",
            "pit_ext_dirty_active",
        ]:
            if not res.get(flag):
                errors.append(f"Check failed: {flag}")
        if res.get("pvp_chain_bounces", 0) < 2:
            errors.append(f"pvp_chain_bounces={res.get('pvp_chain_bounces')} < 2")
        for wkey in ("wpn_p1_firecnt", "wpn_p2_firecnt", "wpn_p3_firecnt", "wpn_p4_firecnt"):
            if res.get(wkey, 0) == 0:
                errors.append(f"Weapon did not fire for {wkey}")
        if res.get("vcam_emerg_reinsert_count", 0) < 1:
            errors.append(f"vcam_emerg_reinsert_count={res.get('vcam_emerg_reinsert_count')} < 1")
        if res.get("lag_frames", 99) != 0:
            errors.append(f"Detected {res.get('lag_frames')} lag frames during PvP/Camera tests!")

    if errors:
        print("\nFAILURES:")
        for e in errors:
            print("  -", e)
        return 1

    print("\nALL PvP HEAD-BOUNCE, HORIZONTAL/VERTICAL CAMERA & 4P WEAPON CHECKS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
