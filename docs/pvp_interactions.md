# Player-vs-Player Interactions (`MP_PlayerVsPlayer`)

Implemented in Bank 30 (`src/multiplayer/mp_core.asm`) and executed once per frame after all active players run `PRG008` physics.

## Design Rules
- **All 6 Unordered Pairs**: Iterates `(i < j)` over active living slots (`0..MP_NumPlayers-1`), automatically skipping `NONE`, `DYING`, `RESPAWN`, `OUT`, and players inside pipes.
- **Ultra-Fast Early Rejection**: 8-bit `|dx| <= 11` rejects >95% of non-overlapping pairs in ~14 cycles before verifying 16-bit `XHi` and `|dy| <= 34`.
- **Character-Identical Hitboxes**: Head offset depends solely on SMB3 suit state (`$10` small/ducking, `$1A` tall) — strictly identical across Mario, Luigi, Toad, and Peach.
- **Descending Head-Stomp Bounce (`MP_TryHeadBounce_XonY`)**:
  - Requires `MP_P_BounceCD[X] == 0`, `InAir != 0`, descending `YVel >= $04`, and feet within `±6 px` of target player's head.
  - Snaps bouncer's feet cleanly onto target's head (no penetration).
  - Sets deterministic SMB3 bounce velocity: `-$38` (`$C8`) normal hop, or `-$48` (`$B8`) while holding `A` (never accumulates unbounded speed).
  - Zero friendly damage, zero suit loss, zero crushing; sets 8-frame `MP_P_BounceCD` to prevent double-bounce loops; plays authentic SMB3 bounce SFX and increments `MP_BounceCount`.
- **Permissive Side-by-Side Movement**: Applies only a gentle `±1` velocity nudge when `|dx| < 5` and `|dy| < 12`, preventing hard blocking in narrow corridors.

## Verified FCEUX Results (`tests/integration/test_pvp_and_cameras.py`)
- All 6/6 pairs verified for both normal and A-hold high bounce.
- 4-hit cooperative bounce chain verified.
- Dead/dying exclusion, cooldown enforcement, zero friendly fire, and non-blocking corridor run verified with 0 lag frames.
