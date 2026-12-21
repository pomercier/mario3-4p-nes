# Performance Report (FCEUX 2.8.0 — Stock NTSC 29,780.5 cyc/frame)

## Optimization Progression (4-Player Simultaneous World 1-1)
| Stage | Key Optimization | Mean Cycles | Peak Cycles | Lag Frames (196f) |
|---|---|---:|---:|---:|
| Initial 4P Integration | Baseline 4-slot SoA loop | 35,094 | >38,000 | 97 |
| Pass 1 | Descending loop (`3..0`), Hot/Ext split Bind/Commit, 8-bit PvP reject, inline Render LUTs | 31,143 | >34,000 | 77 |
| Pass 2 | Bank 35 `MP_Fast4Tiles` + `MP_FastHeadTile` + `MP_IsSpecialTile_LUT`, lazy `StatusBar_UpdateValues`, skip idle `BlockChange_Do`, merged Clamp+ScreenCoords | 23,100 | 29,781 | 6 |
| Pass 3 | `MP_Hook_ObjHitTest` skip Commit on miss + `24×34` coarse AABB, `PRG007` empty-JSR skips, O(1) `Player_DoSpecialTiles` LUT, 2-tier `ExtDirty` (combat/water/slope vs rare) | 22,607 | 29,781 | 3 |
| **Final** | **Bank 35 bit-exact unrolled `Scroll_DoColumn` + `Scroll_Do_AttrColumn` (~2,250 cyc saved on scroll-column spikes; +170B freed in Bank 62)** | **22,562.6** | **29,461** | **0 (100% 60 FPS)** |

## Benchmark Summary Across Suites
- **Vanilla Rev 1 Baseline (W1-1, 284f)**: `0` lag, `mean 12,572.6`, `max 19,688` (`33.89%` headroom).
- **1P Solo (Mario / Luigi / Toad / Peach)**: `0` lag, `mean 11,609–11,612`, `max 16,509–16,675` (**`44.01%–44.56%` headroom — faster than vanilla Rev 1!**), bit-for-bit identical physics trace.
- **4P World 1-1 (`[Peach, Toad, Luigi, Mario]`, 196f)**: **`0` lag**, `mean 22,562.6`, `p95 27,355`, `p99 28,958`, `max 29,461` (`+1.07%` headroom on worst-case column-scroll + enemy frame).
- **64/64 Character Permutations (W1-1)**: **`0` lag** across all 64 real gameplay runs.
- **4P PvP + H/V Cameras + Raccoon Flight + 4P Weapons**: **`0` lag**, `max 28,720` (`3.56%` headroom).
- **4P Multi-World Survey (15 levels across Worlds 1–8)**:
  - **0 lag**: W1-4 Autoscroll (`max 26,391`), W1-Fortress (`24,515`), W1-Airship (`27,304`), W1-ToadHouse (`26,322`), W2-1 Desert (`28,792`), W5-Tower1 Vertical (`25,786`), W6-1 Ice (`26,658`), W7-1 Vertical Pipe (`26,016`), W8-Tank1 (`26,355`), W8-Bowser's Castle (`26,059`).
  - **Known CPU Spikes**: Heavy sloped levels (`W1-2`, `W4-1`) and Bowser's boss arena (`W8-BowserBoss`) exhibit brief frame drops under simultaneous 4P action due to vanilla sloped collision fallbacks and Bowser's multi-sprite AI.
- **4P Extreme Stress (240f random chaos + 4 different suits + Starman)**: `1` lag frame (`99.6%` 60 FPS), exact `[16,16,16,16]` OAM rotation, `0` DPCM glitches.
