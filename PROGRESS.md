# PROGRESS — Super Mario Bros. 3 : 4 Players Simultaneous Co-op (NES)

## Final Validated Release Checkpoint
- **Original ROM (untouched)**: `Super Mario Bros. 3 (USA) (Rev 1).nes` — SHA-256 `1ddc4b429490e298c05fa70389034107c0cb50f671c7c1baaa3f228224afc2e9`
- **Final ROM**: `Super Mario Bros. 3 - 4 Players.nes` (786,448 bytes, 512KB PRG + 256KB CHR, stock Mapper 4 MMC3 NES-TSROM, `NMI=$F486 RESET=$FF3F IRQ=$F795`)
- **Final SHA-256**: `5ed4a4a45f01b3b1e33e0b3ea3a7347a3b858222c72272b53b1a794f4aeb06f8`
- **Golden Backup**: `artifacts/golden/Super Mario Bros. 3 - 4 Players.golden.nes` & `build/golden/Super Mario Bros. 3 - 4 Players.nes` (identical SHA-256)
- **xdelta3 Binary Patch**: `patches/Super Mario Bros. 3 - 4 Players.xdelta` (`27,876` bytes, SHA-256 `4531361eff22cdd9405454303dc14613160d5ab24b47cef1011a7e8b5050b04d`, round-trip verified)
- **IPS Binary Patch**: `patches/Super Mario Bros. 3 - 4 Players.ips` (`591,052` bytes, SHA-256 `54509a75367731ef2c9eca1de530f08905ed1d53785053fb772dff8c53faa20d`, round-trip verified)
- **Ultra-Varied 4P Showcase Video**: `artifacts/smb3_4p_showcase.mp4` (93.57s, 5,614 frames @ 60 FPS, 16 multi-world segments across all 8 worlds including live Reserve Fire Flower entry, Raccoon Flying L/R, 4-Tile Jizo Statue, Frog/Hammer/Tanooki, W5-Tower Castle, W7-1 Pipe World, Airship, Tank Armada & Final Bowser)
- **Build Command**: `./compile.sh` or `python3 build.py "Super Mario Bros. 3 (USA) (Rev 1).nes" "Super Mario Bros. 3 - 4 Players.nes" --symbols`

## Complete Verified Test Matrix (FCEUX 2.8.1, Stock NTSC 2A03 Timing, Zero Overclock)
| Suite | Status | Key Verified Results |
|---|---|---|
| Vanilla Rev 1 Baseline | PASS | Byte-identical rebuild; 284f W1-1, `0` lag, max `19,688` (`33.89%` headroom) |
| Hardware Four Score (`tests/hardware/test_fourscore.py`) | PASS | `--fourscore 1`: `$10/$20`, 4-pad edges & opposite D-pad exact, 3P accepted, `0` DPCM glitches. `--fourscore 0`: `$FF/$FF`, P3/P4 `0`, 3P rejected (`fs_warn=120`) |
| 1P Solo Parity (`tests/regression/test_solo_parity.py`) | PASS | Mario, Luigi, Toad, Peach bit-for-bit == vanilla Rev 1; `0` lag; `work_mean=9,191..9,196`, `work_max=13,762..14,456` (`51.46%–53.79%` headroom) |
| 4P World 1-1 Gameplay (`tests/integration/test_4p_gameplay.py`) | PASS | `[Peach,Toad,Luigi,Mario]`, `0/196` lag frames, `mean=24,037.6`, `p95=26,711`, `p99=27,394`, `max=29,650`, `max_spr=16`, 4-phase OAM rotation |
| 64 Permutations Real Gameplay (`tests/integration/test_char_select_64.py`) | PASS | **64/64** (`16×1P/2P` w/o Four Score, `48×3P/4P` w/ Four Score) verified in real W1-1 gameplay + duplicate refusal, B-cancel liberation, incomplete START block, 2P & 4P same-frame conflicts |
| PvP Bounce, H/V Cameras, `$71` Respawn & 4P Weapons (`tests/integration/test_pvp_and_cameras.py`) | PASS | All 6 pairs, A-hold high bounce, 4-hit chain, zero friendly fire/loops, dead exclusion, non-blocking side-by-side, H-cam zero P1 bias + outbound lock + inward/jump freedom + auto-unblock, V-cam high flight + offscreen tolerance + Level 4 safe reinsertion, individual death (`FlashInv=$71`, `ExtDirty!=0`), 4P Fire/Hammer throwing, `0` lag (`max=27,462`) |
| All 8 Worlds & 15 Level Categories (`tests/integration/test_multilevel_worlds.py`) | PASS | **15/15** levels across Worlds 1–8 (`0` lag across 13/15 categories including `W3-5_Underwater`, `W4-1_Giant`, `W5-Tower1_Vert`, `W7-1_VertPipe`, `W8-BowserBoss`!) + 4P inventory SELECT cycling + P1 Game Over leader fallback + Pipe/Door junction suit preservation + Map clear commit |
| 4P Extreme Stress & OAM Fairness (`tests/performance/stress_4p.py`) | PASS | Exact `[16, 16, 16, 16]` OAM fairness over 64f, `max_spr=20`, Mega All-Suits bank `$B2`, `0` DPCM glitches, chars intact, simultaneous wipeout cleanly returns to World Map |
| Live Visual, Reserve 8/8 & Castle/Pipe Audit (`tests/lua/validate_all_visuals_and_fixes.lua`) | PASS | Exact Toad House Toad on Char Select; **8/8** World Map Reserve items (`Mushroom, Fire, Leaf, Frog, Tanooki, Hammer, P-Wing, Starman`) verified applied to ALL 4 active players entering W1-1; all 3 CHR Modes (`$B0/$B1/$B2`), crisp Small Toad/Peach, Raccoon Stand & Flying L/R, REAL Tanooki + Tanooki Fly + 4-Tile Jizo Statue, complete rounded Frog, Hammer; **0 crashes** (`bad_pc=0`) on left-facing Fire/Hammer throws in `W5-Tower1_Castle` & `W7-1_PipeWorld`; zero `PRG007` OAM clobber on `$00..$4F` |

## Latest Visual, Sprite, OAM & Stability Fixes (All Verified in FCEUX)
- **3-Mode Dynamic 2P–4P CHR Engine (`chr_packer.py` + `mp_render.asm`)**:
  - **Mode 0 (`$B0/$B8`)**: Mixed Small + Tall (crisp 16×16 Small Toad & Small Peach, symmetric Small Die freeing pairs so Tall Toad uses 100% exact Toad House Toad `$05:$38-$3E`, real `PF02` `$54:$18/$1A` upright Mario/Luigi Stand + `PF00` `$54:$04/$06` Walk/Jump).
  - **Mode 1 (`$B1/$B9`)**: Full Tall Big/Fire/Raccoon with sleek Nintendo-style pointed Raccoon ears fused seamlessly onto Toad's cap & Peach's hair, authentic Mario-style airplane-wings Flying bodies (`PF29` `$02:$04/$06` + matching Toad & Peach Flying bodies facing flight direction), and flush 2-frame flapping tail (`+13`/`-5` with edge-wrap guard).
  - **Mode 2 (`$B2/$BA`)**: 100% real Nintendo Tanooki Suit (`$40:$00/$02` + `$40:$04/$06`), real Tanooki Flying (`$42:$04/$06`), real 4-tile Jizo Statue (`$41:$30-$36` with staff), complete rounded 16px Frog Suit (zero clipped back), and real Hammer Suit (`$44:$00-$06`).
  - **Character Select Toad**: 100% exact unstretched Toad House Toad (`$05:$38/$3A` + `$05:$3C/$3E` in Bank `$C4`).
- **Eliminated Castle / Weird Screen Crash (`mp_objects.asm`)**: Inlined `PlayerProj_ThrowWeapon` inside Bank 34 `MP_CheckThrowWeapon_4P` with inline two's-complement negation, fixing the Bank-0 `JSR Negate` crash (`PC=$E000` `DMC01` hang) whenever a Fire or Hammer player threw while facing left.
- **Eliminated Player Sprite Half-Erasure / Flickering (`apply_hooks.py`)**: Relocated all 6 `PRG007` hardcoded effect OAM tables (`ShellKillFlash`, `Fireball_Poof`, `Bubble`, `BrickBust`, `BrickPoof`, `Microgoomba`), `PRG000` `Object_GetRandNearUnusedSpr` fallback, and capped `SprRamOffsets` at `$D4` strictly outside the player OAM band `$00..$4F`.

## Recent Visual, UI, HUD & Gameplay Additions (All Verified in FCEUX)
- **Title Screen**: Removed left 8px black clip bar (`$1E`), added `1..4 PLAYER GAME` options with single SMB3 cursor, and centered `© 1988 Nintendo 🄯 2026 pomercier`.
- **Authentic Toad House Toad & Upright Small Sprites**: Rebuilt Toad directly from Toad House Toad (`Bank $05:$38-$3E` with `(0,3,2,1)` remap + Bank `$C4` tunic), replaced Small swimming poses with upright Bank `$53` poses across all 4 characters, fixed symmetric mirrored death sprite, and widened Character Select box.
- **4P World X Intro Box & 4P Bottom Status Bar HUD**: World X Intro Box announces `WORLD X` + `P1..P4` characters & lives; 5-row NTSC-safe (`256×224`) Bottom Status Bar displays `W<world> <P-Meter> $<coins> <time>` + all active players (`P1..P4`) in order with letter badge (`M/L/T/P`), individual lives (`x0..x9` / `10..99`), and individual 6-digit BCD score (`MP_ScoreDigits`), while keeping 3 Card Boxes and Map Inventory Drawer flip intact.
- **Individual Respawn & Item Rules**: Individual death costs 1 life only to the dead player without freezing teammates or scenery (`PRG030_8EAD` always runs `Scroll_Update_Ranges`), respawning as Small with exact SMB3 damage invincibility `FlashInv = $71` and `ExtDirty = $03`; World Map Reserve items benefit all active living players while in-level hitbox items/1-UPs benefit only the touching player.
- **6502 CPU Optimizations**: 4× unrolled `Sprite_RAM_Clear`, zero-swap 8-bit X/Y pre-filter in `PRG000_D83D`, empty-slot fast skip at `PRG000_C9B6`, directional `$80` QBlock/Brick filter in `MP_IsSpecialTile_LUT`, direct LUT attribute column packer in Bank 35, 6-pair static PvP table, and redundant MMC3 bank-swap elimination in `MP_Hook_PlayerUpdate`.
