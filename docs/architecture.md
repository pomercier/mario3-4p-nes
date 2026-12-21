# Technical Architecture — Super Mario Bros. 3 (4 Players)

## ROM & Mapper Expansion (Stock MMC3 / Mapper 4)
- **Original ROM**: 256 KB PRG (32 × 8 KB banks) + 128 KB CHR (128 × 1 KB banks), Mapper 4 MMC3 (`NES-TSROM`, 8 KB WRAM `$6000-$7FFF`).
- **4-Player ROM**: 512 KB PRG (64 × 8 KB banks) + 256 KB CHR (256 × 1 KB banks), preserving exact Mapper 4 MMC3 hardware compatibility (`PRG030` fixed at `$8000` = Bank 62, `PRG031` fixed at `$E000` = Bank 63).
- **Custom PRG Banks**:
  - **Bank 30 (`MP_BANK_CORE`, `$C000`)**: DPCM-safe Four Score driver (`src/hardware/controllers.asm`), session/level init, 2-tier lazy `MP_BindPlayer`/`MP_CommitPlayer`, individual death/respawn, PvP head-bounce, horizontal & vertical cooperative cameras (`src/multiplayer/mp_core.asm`).
  - **Bank 31 (`MP_BANK_RENDER`, `$C000`)**: 4-way OAM rotation renderer, dynamic area palette alignment (`MP_SetupAreaPalettes`), 1P/4P CHR selector (`src/multiplayer/mp_render.asm`).
  - **Bank 32 (`MP_BANK_MENU`, `$A000`)**: Title Screen 1P–4P extension and standalone Character Select screen (`src/multiplayer/mp_menu.asm`).
  - **Bank 33 (`MP_BANK_WORLD`, `$A000`)**: World Map leader fallback, 4-player 28-slot inventory cycler, level/junction suit persistence (`src/multiplayer/mp_world.asm`).
  - **Bank 34 (`MP_BANK_OBJECTS`, `$C000`)**: Coarse-AABB multi-player candidate scanner for `Object_HitTest` (`PRG000`) and 4-player simultaneous Fire/Hammer thrower (`src/multiplayer/mp_objects.asm`).
  - **Bank 35 (`MP_BANK_FASTTILE`, `$C000`)**: Unrolled 4-tile solid collision lookup, fast head-tile lookup, exact O(1) `Player_DoSpecialTiles` LUT filter, and bit-exact unrolled `Scroll_DoColumn` + `Scroll_Do_AttrColumn` (`src/multiplayer/mp_fasttile.asm`).
  - **Banks 36–61**: 208 KB unused free PRG space.

## Custom CHR Layout (`tools/builder/chr_packer.py`)
- `$00-$7F`: Untouched original SMB3 CHR banks.
- `$80-$93`: 1P Solo Toad dedicated 20-bank suit set (original Bank `$05` Toad head grafted onto Bank `$53` Small & suit frames).
- `$98-$AB`: 1P Solo Princess Peach dedicated 20-bank suit set (original Bank `$13` Ending Peach head + dress grafted cleanly).
- `$B0/$B8`: 2P–4P Core Combo banks (outline-at-1 / outline-at-3 variants) containing Small & Tall Bros, Toad, and Peach + Raccoon tail.
- `$B1/$B9`: 2P–4P Mega All-Suits Combo banks (adds Frog, Tanooki, Hammer, Statue).
- `$C0`: Crisp Character Select UI font and box frame tiles.

## 4-Player Execution Pipeline
1. **NMI (`IntNMI` -> `Read_Joypads`)**: Reads 4-player Four Score inputs with DPCM-safe double-read verification and opposite-D-pad sanitization.
2. **Player Tick (`MP_Hook_PlayerUpdate`, Bank 62)**: Loops descending `MP_NumPlayers-1 .. 0`, binding each living player into SMB3's native ZP physics window, running vanilla `PRG008` physics (`ControlJmp`, `PowerUpdate`, `DetectSolids`, `TailAttack`, filtered `DoSpecialTiles`, `SetSpecialFrames`), and committing back to SoA.
3. **Post-Player Tick (`MP_PostAllPlayersTick`)**: Counts living players, executes `MP_PlayerVsPlayer`, runs horizontal/vertical cooperative cameras (`MP_DoScrolling`), clamps horizontal screen edges, and updates screen coordinates in one merged pass.
4. **Render (`MP_RenderAllPlayers`)**: Rotates OAM slot order `[0,1,2,3] -> [1,2,3,0] -> ...` into `Sprite_RAM+$00..$4F`, while enemy sprites use non-overlapping slots `$50..$FC`.
5. **Objects & Weapons**: `Object_HitTest` (`PRG000`) scans all living players via `MP_Hook_ObjHitTest` (skipping Commit on miss); `ObjState_Held` binds `MP_ObjectOwner[X]`; `Gameplay_UpdateAndDrawMisc` (`PRG007`) executes `MP_CheckThrowWeapon_4P` for all Fire/Hammer players.
6. **Junctions & Level Exit**: `PRG030_8ECC` (`Level_JctCtl`) and `PRG030_8F31` (`Level_ExitToMap`) both invoke `MP_Call_LevelExitCommit` so all 4 players preserve their suits across pipes, doors, bonus rooms, boss rooms, and World Map returns.
