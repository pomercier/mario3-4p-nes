# Memory Map — Super Mario Bros. 3 (4 Players)

All multiplayer state lives in verified free Zero-Page, Internal RAM, and cartridge WRAM (`$6000-$7FFF`) with zero collisions across all 11,647 assembled symbols.

## Zero-Page (`$00-$FF`, 11 bytes)
| Address | Symbol | Purpose |
|---|---|---|
| `$11` | `MP_CurrentSlot` | Active bound player slot (`0..3`) |
| `$1F` | `MP_OAMCursor` | Current `Sprite_RAM` write offset (`$00..$4F`) |
| `$21` | `MP_NMI_Shift` | NMI Four Score serial shift register |
| `$5F`, `$60` | `MP_SavedC000`, `MP_SavedA000` | Trampoline PRG bank save slots |
| `$67`, `$68`, `$F9`, `$FA` | `MP_Temp0..3` | Shared hot-loop scratch registers |
| `$FB` | `MP_RenderFlags` | Cached `MP_PalOutlineAt1` render flag |
| `$FE` | `MP_NMI_Tmp` | NMI temporary scratch |

## Controller & Hardware Status (`$078E-$07EF`, `$03CB-$03D1`)
- `$07E3-$07E6`: `MP_PadHeld[4]` (sanitized held buttons P1–P4)
- `$07E7-$07EA`: `MP_PadPress[4]` (rising edges P1–P4)
- `$07EB-$07EE`: `MP_PadRelease[4]` (falling edges P1–P4)
- `$07EF`: `MP_FourScoreDetected` (`1` = verified `$10/$20` signatures)
- `$078E-$0793`: `MP_PadRawA[6]` (P1..P4 + Sig1/Sig2); `$03CB-$03D0`: `MP_PadRawB[6]`; `$03D1`: `MP_DPCM_GlitchCnt`
- `$0794`: `MP_InGameplay`; `$0795`: `MP_FrameTick`

## Persistent Session WRAM (`$7997-$79E7`, `$7D40-$7D77`)
- `$7997`: `MP_NumPlayers` (`1..4`); `$7998`: `MP_ActiveMask` (`$01/$03/$07/$0F`)
- `$7999-$799C`: `MP_PlayerChar[4]` (`0`=Mario, `1`=Luigi, `2`=Toad, `3`=Peach)
- `$799D-$79A0`: `MP_Lives[4]`; `$79A1-$79A4`: `MP_MapPower[4]`; `$79A5-$79A8`: `MP_Coins[4]`
- `$79A9-$79B4`: `MP_Cards[12]`; `$79B5-$79C0`: `MP_Score[12]`
- `$79C1`: `MP_MapNavSlot` (active World Map leader); `$79C2`: `MP_InvViewSlot`
- `$79C5`: `MP_SessionMagic` (`$A5`); `$79C6-$79D5`: Character Select state
- `$79D6-$79E2`: Palette/CHR/OAM rotation & level-init flags
- `$79E3-$79E6`: `MP_P_ExtDirty[4]` (`0`=clean, `1`=Tier-1 combat/water/slope, `3`=Tier-2 full); `$79E7`: `MP_PrevHadExt`
- `$7D40-$7D5B`: `MP_InventoryP3` (28 slots); `$7D5C-$7D77`: `MP_InventoryP4` (28 slots) — reclaimed from unused P2 `Map_Completions` half (shared co-op map progress).

## Per-Level 4-Player SoA (`$7A73-$7ADE`, `$7BD0-$7C1F`, `$0400-$04CE`)
- **Block A (`$7A73-$7ADE`)**: 27 × 4 arrays (world X/Y, velocities, sprite X/Y, suit, frame, flip, InAir, ducking, holding, water).
- **Block B (`$7BD0-$7C1F`)**: 20 × 4 arrays (swim, slopes, ice, sand, behind, Kuribo, statue, P-meter, flight, tail).
- **Block C (`$0463-$04CE`)**: 27 × 4 arrays (timers, pipe state, invincibility, dying, `MP_P_Active`, respawn timer, bounce cooldown, offscreen counter, `PredYHi`).
- **Block D (`$0400-$0460`)**: Camera telemetry (`MP_CamLockFlags`, `MP_CamUnblockCnt`, `MP_CamOffscreenMask`, `MP_CamVertLevel`, `MP_CamEmergCount`, `MP_VertOscCount`), `MP_ObjectOwner[8]`, `MP_ProjOwner[2]`, `MP_BounceCount`, `MP_P_PrevYHi/Lo[4]`.
