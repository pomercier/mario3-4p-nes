#!/usr/bin/env python3
"""
Deterministic, exact-match surgical hook injector for Super Mario Bros. 3 - 4 Players.

Applies minimal, auditable assembly hooks onto the staged upstream CaptainSouthbird SMB3
PRG files inside build/work/PRG/ without ever modifying src/upstream/ or the original ROM.
Every replacement asserts an exact single-occurrence match so drift is impossible.
"""

from __future__ import annotations

from pathlib import Path


def _patch_once(path: Path, target: str, replacement: str, desc: str) -> None:
    text = path.read_text(errors="replace")
    count = text.count(target)
    if count != 1:
        raise RuntimeError(
            f"Hook '{desc}' failed in {path.name}: expected 1 match, found {count}.\n"
            f"Target snippet:\n{target[:240]}"
        )
    path.write_text(text.replace(target, replacement, 1))


def apply_all_hooks(work_dir: Path) -> None:
    prg = work_dir / "PRG"

    # =========================================================================
    # 1. PRG031 (Fixed Bank 63, $E000-$FFFF): Four Score & Fixed Trampolines
    # =========================================================================
    p31 = prg / "prg031.asm"
    _patch_once(
        p31,
        """; FIXME: Anybody want to claim this?
; Seems to clear the screen based on specific Vert_Scroll values
PRG031_FE25:\t.byte $00, $30, $70, $B0, $EF

\t; High and Low VRAM Addresses
PRG031_FE2A:\t.byte $20, $20, $21, $22, $28
PRG031_FE2F:\t.byte $00, $C0, $C0, $C0, $00

; $FE34
\tLDY #$04\t; Y = 4
\tLDA <Vert_Scroll
PRG031_FE38:
\tCMP PRG031_FE25,Y
\tBEQ PRG031_FE40\t ; If Vert_Scroll = this value, jump to PRG031_FE40

\tDEY\t\t ; Y--
\tBPL PRG031_FE38\t ; While Y >= 0, loop

PRG031_FE40:

\t; Load FIXME values -> Temp_Var1/2
\tLDA PRG031_FE2A,Y
\tSTA <Temp_Var1
\tLDA PRG031_FE2F,Y
\tSTA <Temp_Var2

\tLDY #$00\t ; Y = 0
\tLDX #$03\t ; X = 3

\tLDA <Vert_Scroll
\tCMP #$ef
\tBEQ PRG031_FE58\t ; If Vert_Scroll = $EF (bottom of horizontal scroll level), jump to PRG031_FE58

\tLDY #$20\t ; Y = $20
\tLDX #$04\t ; X = 4

PRG031_FE58:
\tLDA PPU_STAT

\t; Disable display
\tLDA #$00
\tSTA PPU_CTL1
PRG031_FE60:
\t; Set VRAM High/Low Addresses
\tLDA <Temp_Var1
\tSTA PPU_VRAM_ADDR
\tLDA <Temp_Var2
\tSTA PPU_VRAM_ADDR

PRG031_FE6A:
\tLDA ClearPattern\t ; Get the clearing pattern
\tSTA PPU_VRAM_DATA\t ; Store it

\tDEY\t\t ; Y--
\tBNE PRG031_FE76\t ; If Y <> 0, jump to PRG031_FE76

\tDEX\t\t ; X--
\tBEQ PRG031_FE98\t ; If X = 0, jump to PRG031_FE98 (RTS)

PRG031_FE76:

\t; Next VRAM byte
\tLDA <Temp_Var2
\tADD #$01
\tSTA <Temp_Var2
\tLDA <Temp_Var1
\tADC #$00
\tSTA <Temp_Var1

\tCMP #$23
\tBNE PRG031_FE6A\t ; If haven't possibly hit the end of the nametable, jump to PRG031_FE6A

\tLDA <Temp_Var2
\tCMP #$c0
\tBNE PRG031_FE6A\t ; If haven't hit the end of the nametable, jump to PRG031_FE6A

\t; Set address to second nametable
\tLDA #$28
\tSTA <Temp_Var1
\tLDA #$00
\tSTA <Temp_Var2

\tJMP PRG031_FE60\t; Loop!

PRG031_FE98:
\tRTS\t\t ; Return""",
        '\t.include "multiplayer/mp_fixed63_hit.asm"',
        "PRG031 reclaim 116B orphaned block ($FE25-$FE98) for MP_Hook_ObjHitTest",
    )
    _patch_once(
        p31,
        """Sprite_RAM_Clear:\t; $FD84
\tLDY #$00\t ; Y = 0

PRG031_FD86:
\tLDA #$f8\t \t; A = $F8 
\tSTA Sprite_RAM,  Y\t; Next X value
\tLDA #$01\t \t; A = $01
\tSTA Sprite_RAM+1,Y\t; Next Y value
\tINY\t\t ; 
\tINY\t\t ; 
\tINY\t\t ; 
\tINY\t\t ; Y += 4
\tBNE PRG031_FD86\t ; While Y does not equal zero (covers all 256 bytes)

\tRTS\t\t ; Return""",
        """Sprite_RAM_Clear:
\tLDA #$f8
\tLDY #$3c
PRG031_FD86:
\tSTA Sprite_RAM+$00,Y
\tSTA Sprite_RAM+$40,Y
\tSTA Sprite_RAM+$80,Y
\tSTA Sprite_RAM+$C0,Y
\tDEY
\tDEY
\tDEY
\tDEY
\tBPL PRG031_FD86
\tRTS""",
        "PRG031 unroll Sprite_RAM_Clear 4x (~1,104 cycles saved every frame!)",
    )
    _patch_once(
        p31,
        """Read_Joypads_UnkTable:
\t.byte\t$00, $01, $02, $00, $04, $05, $06, $04, $08, $09, $0A, $08, $00, $01, $02, $00

Read_Joypads:

\t; Read joypads
\tLDY #$01\t ; Joypad 2 then 1

PRG031_FEC0:
\tJSR Read_Joypad\t ; Read Joypad Y

\t; FIXME: I THINK this is for switch debouncing??
PRG031_FEC3:
\tLDA <Temp_Var1\t ; Pull result out of $00 -> A
\tPHA\t\t ; Push A
\tJSR Read_Joypad\t ; Read Joypad
\tPLA\t\t ; Pull A
\tCMP <Temp_Var1\t ; Check if same
\tBNE PRG031_FEC3\t ; If not, do it again

\tORA <Temp_Var2\t ; 
\tPHA\t\t ; Push A
\tAND #$0f\t ; A &= $0F
\tTAX\t\t ; A -> X
\tPLA\t\t ; Pull A
\tAND #$f0\t ; A &= $F0

\tORA Read_Joypads_UnkTable,X\t ; FIXME: A |= Read_Joypads_UnkTable[X]
\tPHA\t\t \t; Save A
\tSTA <Temp_Var3\t \t; Temp_Var3 = A
\tEOR Controller1,Y\t; 
\tAND <Temp_Var3\t \t; 
\tSTA Controller1Press,Y\t; Figures which buttons have only been PRESSED this frame as opposed to those which are being held down
\tSTA <Pad_Input\t \t; 
\tPLA\t\t \t; Restore A
\tSTA Controller1,Y\t; 
\tSTA <Pad_Holding\t ; 
\tDEY\t\t ; Y-- 
\tBPL PRG031_FEC0\t ; If Y hasn't gone negative (it should just now be 0), Read other joypad

\t; Done reading joypads
\tLDY Player_Current\t 
\tBEQ PRG031_FF11\t ; If Player_Curren = 0 (Mario), jump to PRG031_FF11

\tLDA <Controller1
\tAND #$30
\tSTA <Temp_Var1
\tLDA <Controller2
\tAND #$cf
\tORA <Temp_Var1
\tSTA <Pad_Holding
\tLDA <Controller1Press
\tAND #$30
\tSTA <Temp_Var1
\tLDA <Controller2Press
\tAND #$cf
\tORA <Temp_Var1
\tSTA <Pad_Input

PRG031_FF11:
\tRTS\t\t ; Return

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; Read_Joypad
;
; This subroutine does some tricky business to read out the joypad
; into Temp_Var1 / Temp_Var2
; Register Y should be 0 for Joypad 1 and 1 for Joypad 2
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

Read_Joypad:\t; $FF12

\t; Joypad reading is weird, and actually requires 8 accesses to the joypad I/O to get all the buttons:
\t; Read #1: A 
\t;      #2: B 
\t;      #3: Select
\t;      #4: Start 
\t;      #5: Up    
\t;      #6: Down  
\t;      #7: Left  
\t;      #8: Right 

\t; This Resets BOTH controllers
\tLDA #$01\t ; A = 1 (strobe)
\tSTA JOYPAD\t ; Strobe joypad 1 (hi)
\tLSR A\t\t ; A = 0 (clear), 1 -> Carry
\tSTA JOYPAD\t ; Clear strobe joypad 1

\t; Needs cleanup and commentary, but basically this does 8 loops to
\t; read all buttons and store the result for return
\tLDX #$08\t ; X = 8
Read_Joypad_Loop:
\tLDA JOYPAD,Y\t ; Get joypad data
\tLSR A
\tROL <Temp_Var1
\tLSR A
\tROL <Temp_Var2
\tDEX
\tBNE Read_Joypad_Loop\t ; Loop until 8 reads complete

\tRTS\t\t ; Return

\t; Most likely filler / reserved space here
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff
\t.byte $ff""",
        '\t.include "multiplayer/mp_fixed63.asm"',
        "PRG031 Four Score & fixed bank 63 trampolines",
    )

    # Zero-byte NMI OAM DMA lag-frame guard in PRG031:
    # Vanilla SMB3 runs STA SPR_DMA BEFORE checking VBlank_Tick != 0!
    # On any lag frame (e.g. 4P Raccoon flying simultaneously), Sprite_RAM has been
    # cleared to $F8 and not yet refilled, causing NMI to DMA an empty OAM (30 Hz flicker!).
    # Moving VBlank_Tick check BEFORE SPR_DMA preserves the previous complete OAM frame
    # with 0 extra bytes in Bank 63! (A is already $00 when BNE falls through.)
    _patch_once(
        p31,
        """\tLDA #$00\t ; A = 0
\tSTA PPU_CTL2\t ; Hide sprites and bg (most importantly)
\tSTA PPU_SPR_ADDR ; Resets to sprite 0 in memory
\tLDA #$02\t ; A = 2
\tSTA SPR_DMA\t ; DMA sprites from RAM @ $200 (probably trying to blank them out)
\tJSR PT2_Full_CHRROM_Switch\t ; Set up PT2 (Sprites) CHRROM

\tLDA <VBlank_Tick\t
\tBNE PRG031_F51D\t \t; If VBlank_Tick <> 0, jump to PRG031_F51D""",
        """\tLDA #$00\t ; A = 0
\tSTA PPU_CTL2\t ; Hide sprites and bg (most importantly)
\tJSR PT2_Full_CHRROM_Switch\t ; Set up PT2 (Sprites) CHRROM

\tLDA <VBlank_Tick\t
\tBNE PRG031_F51D\t \t; If lag frame, keep previous complete OAM (ZERO 30Hz flicker!)
\tSTA PPU_SPR_ADDR ; Resets to sprite 0 in memory (A=0)
\tLDA #$02\t ; A = 2
\tSTA SPR_DMA\t ; DMA sprites from RAM @ $200""",
        "PRG031_F4E3 zero-byte NMI OAM DMA lag-frame guard (Normal)",
    )
    _patch_once(
        p31,
        """\tLDA #$00\t ; A = 0
\tSTA PPU_CTL2\t ; Hide sprites and bg (most importantly)
\tSTA PPU_SPR_ADDR ; Resets to sprite 0 in memory
\tLDA #$02\t ; A = 2
\tSTA SPR_DMA\t ; DMA sprites from RAM @ $200 (probably trying to blank them out)
\tJSR PT2_Full_CHRROM_Switch\t ; Set up PT2 (Sprites) CHRROM

\tLDA <VBlank_Tick\t 
\tBNE PRG031_F5D3\t \t\t; If VBlank_Tick <> 0, jump to PRG031_F5D3""",
        """\tLDA #$00\t ; A = 0
\tSTA PPU_CTL2\t ; Hide sprites and bg (most importantly)
\tJSR PT2_Full_CHRROM_Switch\t ; Set up PT2 (Sprites) CHRROM

\tLDA <VBlank_Tick\t 
\tBNE PRG031_F5D3\t \t\t; If lag frame, keep previous complete OAM
\tSTA PPU_SPR_ADDR ; Resets to sprite 0 in memory (A=0)
\tLDA #$02\t ; A = 2
\tSTA SPR_DMA\t ; DMA sprites from RAM @ $200""",
        "PRG031 zero-byte NMI OAM DMA lag-frame guard (32PixPart)",
    )
    _patch_once(
        p31,
        """\tLDA #$00\t ; A = 0
\tSTA PPU_CTL2\t ; Hide sprites and bg (most importantly)
\tSTA PPU_SPR_ADDR ; Resets to sprite 0 in memory

\tLDA #$02\t ; A = 2
\tSTA SPR_DMA\t ; DMA sprites from RAM @ $200 (probably trying to blank them out)
\tJSR PT2_Full_CHRROM_Switch\t ; Set up PT2 (Sprites) CHRROM

\tLDA <VBlank_Tick
\tBNE PRG031_F6BC\t \t\t; If VBlank_Tick <> 0, jump to PRG031_F6BC""",
        """\tLDA #$00\t ; A = 0
\tSTA PPU_CTL2\t ; Hide sprites and bg (most importantly)
\tJSR PT2_Full_CHRROM_Switch\t ; Set up PT2 (Sprites) CHRROM

\tLDA <VBlank_Tick
\tBNE PRG031_F6BC\t \t\t; If lag frame, keep previous complete OAM
\tSTA PPU_SPR_ADDR ; Resets to sprite 0 in memory (A=0)

\tLDA #$02\t ; A = 2
\tSTA SPR_DMA\t ; DMA sprites from RAM @ $200""",
        "PRG031 zero-byte NMI OAM DMA lag-frame guard (Vertical)",
    )

    # =========================================================================
    # 2. PRG030 (Fixed Bank 62, $8000-$9FFF): Session Init, Char Select,
    #    Shared Map_Completions, Level Exit Commit, & Hot 4P Loop Driver
    # =========================================================================
    p30 = prg / "prg030.asm"
    _patch_once(
        p30,
        """\t; Reset_Latch = $5A (magic value that prevents reset vector from being run)
\tLDA #$5a
\tSTA Reset_Latch""",
        """\t; Reset_Latch = $5A (magic value that prevents reset vector from being run)
\tLDA #$5a
\tSTA Reset_Latch
\tJSR MP_Call_InitSession""",
        "PRG030 cold boot MP_InitSession",
    )

    _patch_once(
        p30,
        "\tJSR Do_Title_Screen\t; Do the title screen!",
        """\tJSR Do_Title_Screen\t; Do the title screen!
\tJSR MP_Call_RunCharSelect\t; Run 1-4P Character Select screen!""",
        "PRG030 launch Character Select after Title Screen",
    )

    _patch_once(
        p30,
        """\t; The following clears Map_Completions (stores completed levels on the map)
\tLDY #$7f\t ; Y = $7F""",
        """\t; Clear shared team Map_Completions ($7D00-$7D3F); preserve P3/P4 inventories ($7D40-$7D77)!
\tLDY #$3f\t ; Y = $3F""",
        "PRG030 preserve P3/P4 persistent inventories in $7D40-$7D77",
    )

    _patch_once(
        p30,
        """PRG030_8F31:
\tLDA <Level_ExitToMap
\tBEQ PRG030_8F42\t ; If Level_ExitToMap flag is not set, jump to PRG030_8F42

\tLDX Player_Current\t ; X = Player_Current

\t; Transfer Player's current power up to the World Map counterpart
\tLDA <Player_Suit
\tSTA World_Map_Power,X""",
        """PRG030_8F31:
\tLDA <Level_ExitToMap
\tBEQ PRG030_8F42\t ; If Level_ExitToMap flag is not set, jump to PRG030_8F42

\tJSR MP_Call_LevelExitCommit\t; Commit ALL active players' suits & state!""",
        "PRG030 commit all 4 players' powerups on Level Exit",
    )

    # Remove the 21 dead NOPs at pause handler so Bank 62 has ample space for mp_fixed62.asm!
    _patch_once(
        p30,
        """\t; Wow, what the heck did they remove here??
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP""",
        "\t; (21 dead NOPs reclaimed for fixed-bank 4P loop)",
        "PRG030 reclaim 21 dead NOPs",
    )

    # Reclaim unused $FF padding blocks near tail of PRG030 (99B; keeps all IRQ loops inside page $9Fxx)
    _patch_once(
        p30,
        """\t; Probably unused space
\t.byte $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff
\t.byte $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff
\t.byte $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff""",
        "\t; (48B $FF filler reclaimed)",
        "PRG030 reclaim 48B $FF filler",
    )
    _patch_once(
        p30,
        """\t; Filler space
\t.byte $ff, $ff, $ff, $ff, $ff""",
        "\t; (5B $FF filler reclaimed)",
        "PRG030 reclaim 5B $FF filler",
    )
    _patch_once(
        p30,
        """\t; Probably unused space
\t.byte $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF
\t.byte $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF""",
        "\t; (30B $FF filler reclaimed)",
        "PRG030 reclaim 30B $FF filler",
    )
    _patch_once(
        p30,
        """\t; Unused space
\t.byte $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF""",
        "\t; (16B $FF filler reclaimed)",
        "PRG030 reclaim 16B $FF filler",
    )

    _patch_once(
        p30,
        """\t; Map_Unused7992 = 0 (used only in dead code it seems)
\tLDA #$00
\tSTA Map_Unused7992""",
        "\t; (dead Map_Unused7992 init reclaimed)",
        "PRG030 reclaim dead Map_Unused7992 init",
    )
    _patch_once(
        p30,
        """\t; Unused699 = 3 (never used)
\tLDA #$03\t 
\tSTA Unused699""",
        "\t; (dead Unused699 init reclaimed)",
        "PRG030 reclaim dead Unused699 init",
    )
    _patch_once(
        p30,
        """\tSTA <Player_Slopes
\tSTA <Player_Slopes+1\t; Not used; see below with Temp_Var1 assignment
\tSTA <Player_Slopes+2\t; Not used; see below with Temp_Var1 assignment""",
        "\tSTA <Player_Slopes",
        "PRG030 remove unused Player_Slopes+1/+2 stores",
    )

    _patch_once(
        p30,
        """\tSTA TileAddr_Off
\tSTA LevLoad_Unused4
\tSTA LevLoad_Unused3
\tSTA LevLoad_Unused1
\tSTA LevLoad_Unused2""",
        "\tSTA TileAddr_Off",
        "PRG030 reclaim 12 dead bytes (LevLoad_Unused1..4)",
    )
    _patch_once(
        p30,
        """\t; Finally, bit 7 sets Level_UnusedFlag (unused; only set, never read)
\tLDA [Level_LayPtr_AddrL],Y
\tAND #$80\t
\tSTA Level_UnusedFlag """,
        "\t; (7 dead Level_UnusedFlag bytes reclaimed)",
        "PRG030 reclaim 7 dead bytes (Level_UnusedFlag)",
    )
    _patch_once(
        p30,
        """\t; Init for lost bonus game??
\tLDA #$2b
\tSTA Bonus_UnusedVH
\tLDA #$35
\tSTA Bonus_UnusedVL""",
        "\t; (10 dead Bonus_UnusedVH/VL bytes reclaimed)",
        "PRG030 reclaim 10 dead bytes (Bonus_UnusedVH/VL)",
    )
    _patch_once(
        p30,
        """\t; Map_UnusedGOFlag = $F8?
\tLDA #$f8
\tSTA <Map_UnusedGOFlag""",
        "\t; (4 dead Map_UnusedGOFlag bytes reclaimed)",
        "PRG030 reclaim 4 dead bytes (Map_UnusedGOFlag)",
    )
    _patch_once(
        p30,
        """\tSTA Map_Unused72C \t; Map_Unused72C = 0""",
        "\t; (3 dead Map_Unused72C bytes reclaimed)",
        "PRG030 reclaim 3 dead bytes (Map_Unused72C)",
    )
    _patch_once(
        p30,
        """\t; Map_Unused749 = 1 (just set here, never read back)
\tLDA #$01
\tSTA Map_Unused749,X""",
        "\t; (5 dead Map_Unused749 bytes reclaimed)",
        "PRG030 reclaim 5 dead bytes (Map_Unused749)",
    )
    _patch_once(
        p30,
        """\t; Init for lost bonus game??
\tLDA #$04
\tSTA BonusText_CharPause
\tSTA Bonus_DieCnt""",
        "\t; (8 dead BonusText_CharPause/Bonus_DieCnt bytes reclaimed)",
        "PRG030 reclaim 8 dead bytes (BonusText_CharPause/Bonus_DieCnt)",
    )
    _patch_once(
        p30,
        """\tLDA Map_Previous_UnusedPVal2,X
\tSTA <Map_UnusedPlayerVal2,X

\t; Map_UnusedPlayerVal = $20 each Player (not used for anything)
\tLDA #$20
\tSTA <Map_UnusedPlayerVal,X""",
        "\t; (9 dead Map_UnusedPlayerVal/2 bytes reclaimed)",
        "PRG030 reclaim 9 dead bytes (Map_UnusedPlayerVal/2)",
    )
    _patch_once(
        p30,
        """\t; Not sure what this assignment means here?
\tLDA #$00
\tSTA Bonus_UnusedFlag""",
        "\t; (5 dead Bonus_UnusedFlag bytes reclaimed)",
        "PRG030 reclaim 5 dead bytes (Bonus_UnusedFlag)",
    )
    _patch_once(
        p30,
        """\tLDA <Map_UnusedPlayerVal2,X
\tSTA Map_Previous_UnusedPVal2,X\t

\tLDA #$00
\tSTA Map_Player_SkidBack,X""",
        """\tLDA #$00
\tSTA Map_Player_SkidBack,X""",
        "PRG030 reclaim 5 dead bytes (Map_UnusedPlayerVal2 backup 1)",
    )
    _patch_once(
        p30,
        """\tLDA <Map_UnusedPlayerVal2,X\t
\tSTA Map_Previous_UnusedPVal2,X\t

\tLDA #$00
\tSTA <Map_EnterLevelFX""",
        """\tLDA #$00
\tSTA <Map_EnterLevelFX""",
        "PRG030 reclaim 5 dead bytes (Map_UnusedPlayerVal2 backup 2)",
    )
    _patch_once(
        p30,
        """PRG030_8F42:

\t; Load page 29 @ C000
\tLDA #29
\tSTA PAGE_C000
\tJSR PRGROM_Change_C000

\tJSR BlockChange_Do\t ; Do Block Change event, if necessary

\t; Load page 0 @ C000
\tLDA #$00
\tSTA PAGE_C000
\tJSR PRGROM_Change_C000""",
        """PRG030_8F42:
\tLDA Level_ChgTileEvent
\tBEQ .skip_blkchg_29
\tLDA #29
\tSTA PAGE_C000
\tJSR PRGROM_Change_C000
\tJSR BlockChange_Do
\tLDA #$00
\tSTA PAGE_C000
\tJSR PRGROM_Change_C000
.skip_blkchg_29:""",
        "PRG030 skip redundant Bank 29 BlockChange_Do swap when Level_ChgTileEvent==0",
    )

    p30_text = p30.read_text(errors="replace")
    p30_text += '\n\t.include "multiplayer/mp_fixed62.asm"\n'
    p30.write_text(p30_text)

    # =========================================================================
    # 3. PRG008 (Bank 8, $A000-$BFFF): Player_DoGameplay & Level_SetPlayerPUpPal
    # =========================================================================
    p08 = prg / "prg008.asm"
    # Reclaim 11 bytes of unused padding data inside PRG008 so small hooks fit inside Bank 8 (1B free!)
    _patch_once(
        p08,
        "\t; Unused space I guess!  Reserved for the non-gameplay tilesets perhaps?\n\t.byte $FF, $FF, $FF, $FF",
        "\t; (4 unused bytes reclaimed)",
        "PRG008 reclaim 4 unused bytes",
    )
    _patch_once(
        p08,
        "\t; Unused data?\n\t.byte $FE, $02, $05, $FB, $01\n\t.byte $02, $03, $00",
        "\t; (8 unused bytes reclaimed)",
        "PRG008 reclaim 8 unused bytes",
    )
    _patch_once(
        p08,
        "\tJSR Player_Update\t ; WHERE THE PLAYER DOES EVERYTHING!! (Except touch other objects)",
        """\tJMP MP_Hook_PlayerUpdate\t; 1P fast-path returns to PRG008_MP_SoloTail; 2P-4P returns to Level_MainLoop!
PRG008_MP_SoloTail:""",
        "PRG008 hook Player_Update -> MP_Hook_PlayerUpdate",
    )
    # Trigger MP_Level_InitPlayers on every Level_Initialize and LevelJunction_PartialInit!
    _patch_once(
        p08,
        """\t; Level_UnusedFlag = 1 (unused; only set, never read!)
\tLDA #$01
\tSTA Level_UnusedFlag

\tRTS\t\t ; Return""",
        """\tJMP MP_Call_LevelInitPlayers""",
        "PRG008 trigger MP_Level_InitPlayers at end of Level_Initialize",
    )
    _patch_once(
        p08,
        """\tLDA Event_Countdown_Init,Y
\tSTA Event_Countdown\t ; Event_Countdown = Event_Countdown_Init[Y]

PRG008_A3C9:
\tRTS\t\t ; Return""",
        """\tLDA Event_Countdown_Init,Y
\tSTA Event_Countdown\t ; Event_Countdown = Event_Countdown_Init[Y]
\tLDA #$00
\tSTA MP_LevelInitFlag

PRG008_A3C9:
\tRTS\t\t ; Return""",
        "PRG008 reset MP_LevelInitFlag on LevelJunction_PartialInit",
    )
    # Reclaim dead Level_UnusedSlopesTS5 check (11 bytes) and hook PRG008_B9F4 to Bank 35 Fast4Tiles!
    _patch_once(
        p08,
        """\tCMP #$05
\tBNE PRG008_A345\t ; If Level_Tileset = 5 (pipe world plant infestation style), jump to PRG008_A345

\t; Level_Tileset = 5...

\tLDA Level_UnusedSlopesTS5\t; Never set, so this is unused...
\tCMP #$02
\tBEQ PRG008_A347\t ; If Level_UnusedSlopesTS5 = 2, jump to PRG008_A347 (force slopes to be enabled on tileset 5)""",
        "\t; (dead Level_UnusedSlopesTS5 check reclaimed)",
        "PRG008 reclaim 11 dead bytes (Level_UnusedSlopesTS5)",
    )
    _patch_once(
        p08,
        """PRG008_B4CA:
\tTYA\t\t ; Offset -> 'A'
\tPHA\t\t ; Save offset

\t; Get X/Y offset for use in detection routine
\tLDA TileAttrAndQuad_OffsFlat,Y
\tSTA <Temp_Var10\t ; Temp_Var10 (Y offset)
\tLDA TileAttrAndQuad_OffsFlat+1,Y
\tSTA <Temp_Var11\t ; Temp_Var11 (X offset)

\tJSR Player_GetTileAndSlope\t ; Get tile
\tSTA Level_Tile_GndL,X\t ; Store it

\tPHA\t\t ; Save tile

\tAND #%11000000\t ; Get quadrant
\tASL A\t\t 
\tROL A\t\t 
\tROL A\t\t ;
\tSTA Level_Tile_Quad,X\t ; Store quadrant number

\tPLA\t\t ; Restore tile

\tJSR Level_DoCommonSpecialTiles\t ; Handle tile apporiately

\tPLA\t\t 
\tTAY\t\t ; Restore 'Y' index
\tDEY
\tDEY\t\t ; Y -= 2 (next pair of offsets)

\tDEX\t\t ; X--

\tBMI PRG008_B4F3\t ; If X < 0, jump to PRG008_B4F3
\tJMP PRG008_B4CA\t ; Otherwise, loop!""",
        """PRG008_B4CA:
\tCLC
\tJSR MP_Call_Fast4Tiles_Sloped\t; Ultra-fast exact 4-tile lookup (Flat, Bank 35)!
\tBCS PRG008_B4F3
PRG008_B4CA_Slow:
\tTYA\t\t ; Offset -> 'A'
\tPHA\t\t ; Save offset

\t; Get X/Y offset for use in detection routine
\tLDA TileAttrAndQuad_OffsFlat,Y
\tSTA <Temp_Var10\t ; Temp_Var10 (Y offset)
\tLDA TileAttrAndQuad_OffsFlat+1,Y
\tSTA <Temp_Var11\t ; Temp_Var11 (X offset)

\tJSR Player_GetTileAndSlope\t ; Get tile
\tSTA Level_Tile_GndL,X\t ; Store it

\tPHA\t\t ; Save tile

\tAND #%11000000\t ; Get quadrant
\tASL A\t\t 
\tROL A\t\t 
\tROL A\t\t ;
\tSTA Level_Tile_Quad,X\t ; Store quadrant number

\tPLA\t\t ; Restore tile

\tJSR Level_DoCommonSpecialTiles\t ; Handle tile apporiately

\tPLA\t\t 
\tTAY\t\t ; Restore 'Y' index
\tDEY
\tDEY\t\t ; Y -= 2 (next pair of offsets)

\tDEX\t\t ; X--

\tBMI PRG008_B4F3\t ; If X < 0, jump to PRG008_B4F3
\tJMP PRG008_B4CA_Slow\t ; Otherwise, loop!""",
        "PRG008 hook PRG008_B4CA (Flat) -> Bank 35 MP_Fast4Tiles",
    )
    _patch_once(
        p08,
        """PRG008_B9F4:
\tJSR Player_GetTileSlopeAndQuad\t ; Get quadrant and tile attribute info
\tJSR Level_DoCommonSpecialTiles\t ; Handle any common special tiles

\tDEY
\tDEY\t\t ; Y -= 2

\tDEX\t\t ; X--
\tBPL PRG008_B9F4\t ; While X >= 0, loop!""",
        """\tSEC
\tJSR MP_Call_Fast4Tiles_Sloped\t; Ultra-fast exact 4-tile lookup (Sloped, Bank 35)!
\tBCS PRG008_B9F4_Done
PRG008_B9F4:
\tJSR Player_GetTileSlopeAndQuad\t ; Get quadrant and tile attribute info
\tJSR Level_DoCommonSpecialTiles\t ; Handle any common special tiles

\tDEY
\tDEY\t\t ; Y -= 2

\tDEX\t\t ; X--
\tBPL PRG008_B9F4\t ; While X >= 0, loop!
PRG008_B9F4_Done:""",
        "PRG008 hook PRG008_B9F4 -> Bank 35 MP_Fast4Tiles_Sloped",
    )

    # Hook Player_ControlJmp:1435 head-tile lookup -> Bank 35 MP_FastHeadTile (0 extra bytes in PRG008!)
    _patch_once(
        p08,
        """\tJSR Player_GetTileAndSlope ; Get tile above Player

\tSTA Level_Tile_Head\t ; -> Level_Tile_Head""",
        """\tJSR MP_Call_FastHeadTile ; Fast exact head-tile lookup (Bank 35, saves ~600 cyc/frame!)

\tSTA Level_Tile_Head\t ; -> Level_Tile_Head""",
        "PRG008 hook Player_ControlJmp:1435 -> MP_Call_FastHeadTile",
    )

    # In Level_SetPlayerPUpPal: in 2P-4P skip overwriting Palette 0 (keeps Peach Pink Pal 0 intact!);
    # in 1P solo, use MP_PlayerChar+0 so Toad/Peach keep their true colors!
    _patch_once(
        p08,
        """Level_SetPlayerPUpPal:
\tLDY #$07\t ; Y = 7 (select statue palette)""",
        """Level_SetPlayerPUpPal:
\tLDA MP_NumPlayers
\tCMP #$02
\tBCC .pal_solo
\tRTS
.pal_solo:
\tLDY #$07\t ; Y = 7 (select statue palette)""",
        "PRG008 preserve Palette 0 in 2P-4P mode",
    )

    # =========================================================================
    # 4. PRG029 (Bank 29, $C000-$DFFF): 1P Solo Toad & Peach Full-Suit CHR Banking
    # =========================================================================
    p29 = prg / "prg029.asm"
    _patch_once(
        p29,
        """\tLDY <Player_Suit
\tLDA Player_PUpRootPage,Y ; Get VROM root page for this power up
\tADD <Temp_Var1\t\t ; Add appropriate offset to the VROM base for the animation frame

\tSTA PatTable_BankSel+2\t ; Set VROM bank switch for sprites 1/4""",
        """\tJSR MP_Call_SoloCHRBank\t; Sets PatTable_BankSel+2 for Mario/Luigi/Toad/Peach solo!
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP""",
        "PRG029 1P solo Toad & Peach dedicated full-suit CHR banks",
    )

    # =========================================================================
    # 5. PRG024 (Bank 24, $A000-$BFFF): Title Screen 1P-4P Selector Hook
    # =========================================================================
    p24 = prg / "prg024.asm"
    _patch_once(
        p24,
        """\tLDA <Pad_Input\t\t 
\tAND #PAD_SELECT
\tBEQ PRG024_AC6B\t \t; If Player is not pressing SELECT, jump to PRG024_AC6B

\tLDA #SND_MAPPATHMOVE\t 
\tSTA Sound_QMap\t \t; "Path move" sound (in this case, the "bleep" for the menu)

\t; Basically makes sure that the value of Total_Players is 0 or 1 
\tINC Total_Players
\tLDA Total_Players
\tAND #$01\t 
\tSTA Total_Players

PRG024_AC6B:
\tLDY Total_Players\t ; Y = Total_Players (0 or 1)
\tLDA Title_Menu_1P2PCursorY,Y\t ; Get proper Y value for where cursor is at
\tSTA Sprite_RAM+$F0\t ; Store into sprite

\tLDA #$df\t 
\tSTA Sprite_RAM+$F1\t ; Store pattern value into sprite

\tLDA #$00\t 
\tSTA Sprite_RAM+$F2\t ; Store attribute value into sprite

\tLDA #72
\tSTA Sprite_RAM+$F3\t ; Store X value into sprite

\tJSR Title_3Glow\t \t; Keep the big '3' glowing!

\tLDA <Pad_Input\t
\tAND #PAD_START
\tBEQ PRG024_ACBA\t \t; If Player is not pressing START, jump to PRG024_ACBA (RTS)

\tLDA #SND_LEVELCOIN\t 
\tSTA Sound_QLevel1\t; Play coin sound (in this case, selected and begin!)""",
        """\tJSR Title_3Glow\t \t; Keep the big '3' glowing!
\tJSR MP_Call_TitleHandleInput\t; 1P-4P selector + Four Score check for 3P/4P!
\tBCC PRG024_ACBA""",
        "PRG024 hook Title_Do1P2PMenu -> MP_Call_TitleHandleInput",
    )

    _patch_once(
        p24,
        """\tLDA #%00011000
\tSTA <PPU_CTL2_Copy\t; Show BG + sprites

\tLDA #$02\t 
\tSTA <Title_State\t; Title_State = 2 (prep for 1P/2P menu)""",
        """\tLDA #%00011110
\tSTA <PPU_CTL2_Copy\t; Show BG + sprites (no left 8px black clip bar!)

\tLDA #$02\t 
\tSTA <Title_State\t; Title_State = 2 (prep for 1P/2P menu)""",
        "PRG024 remove left 8px black bar on Title_IntroSkip",
    )

    # =========================================================================
    # 5b. PRG025 (Bank 25, $C000-$DFFF): 1-4 PLAYER GAME Menu & Centered Copyleft
    # =========================================================================
    p25 = prg / "prg025.asm"
    # Replace Nintendo's 12 redundant all-zero blank tiles inside TitleScreen_LogoLine1..15
    # with canonical blank tile $5C so $3A/$79-$7C/$8C/$B0/$BD/$C2/$C5/$CD/$F8 are 100% free!
    _free_title_tiles = {"$3A", "$79", "$7A", "$7B", "$7C", "$8C", "$B0", "$BD", "$C2", "$C5", "$CD", "$F8"}
    p25_txt = p25.read_text(encoding="utf-8")
    ls1 = p25_txt.index("TitleScreen_LogoLine01:")
    ls16 = p25_txt.index("TitleScreen_LogoLine16:")
    logo_lines = p25_txt[ls1:ls16].splitlines()
    new_logo_lines = []
    in_run_first_byte = False
    for ln in logo_lines:
        stripped = ln.strip()
        if stripped.startswith("vaddr "):
            in_run_first_byte = True
            new_logo_lines.append(ln)
            continue
        if stripped.startswith(".byte ") and "VU_REPEAT" not in stripped and stripped != ".byte $00":
            code, *comment = ln.split(";", 1)
            prefix = code[: code.index(".byte ") + 6]
            toks = [t.strip() for t in code[code.index(".byte ") + 6 :].split(",")]
            for ti, tok in enumerate(toks):
                if in_run_first_byte and ti == 0:
                    in_run_first_byte = False
                    continue
                if tok.upper() in _free_title_tiles:
                    toks[ti] = "$5C"
            rebuilt = prefix + ", ".join(toks)
            if comment:
                rebuilt += ";" + comment[0]
            new_logo_lines.append(rebuilt)
            continue
        if stripped.startswith(".byte "):
            in_run_first_byte = False
        new_logo_lines.append(ln)
    p25.write_text(p25_txt[:ls1] + "\n".join(new_logo_lines) + p25_txt[ls16:], encoding="utf-8")

    # Trim right hill overhang on LogoLine13..15 cleanly to cols 30..31 matching LogoLine16..24!
    _patch_once(
        p25,
        """TitleScreen_LogoLine13:
\tvaddr $2180
\t.byte $20, $5B, $6B, $5C, $5C, $5C, $5C, $B1, $B2, $B3, $B4, $B5, $B6, $B7, $B8, $B9
\t.byte $BA, $BB, $BC, $5C, $BE, $BF, $C6, $C7, $C8, $D6, $D7, $D8, $E8, $04, $05, $06
\t.byte $07

\t; Terminator
\t.byte $00

TitleScreen_LogoLine14:
\tvaddr $21A0
\t.byte VU_REPEAT | $0E, $5C

\tvaddr $21AE
\t.byte $12, $C9, $CA, $CB, $CC, $5C, $CE, $CF, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $14
\t.byte $21, $21, $17

\t; Terminator
\t.byte $00

TitleScreen_LogoLine15:
\tvaddr $21C0
\t.byte VU_REPEAT | $0E, $5C

\tvaddr $21CE
\t.byte $12, $D9, $DA, $DB, $DC, $DD, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $20
\t.byte $21, $21, $23""",
        """TitleScreen_LogoLine13:
\tvaddr $2180
\t.byte $20, $5B, $6B, $5C, $5C, $5C, $5C, $B1, $B2, $B3, $B4, $B5, $B6, $B7, $B8, $B9
\t.byte $BA, $BB, $BC, $5C, $BE, $BF, $C6, $C7, $C8, $D6, $D7, $D8, $E8, $5C, $5C, $04
\t.byte $05

\t; Terminator
\t.byte $00

TitleScreen_LogoLine14:
\tvaddr $21A0
\t.byte VU_REPEAT | $0E, $5C

\tvaddr $21AE
\t.byte $12, $C9, $CA, $CB, $CC, $5C, $CE, $CF, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C
\t.byte $5C, $14, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine15:
\tvaddr $21C0
\t.byte VU_REPEAT | $0E, $5C

\tvaddr $21CE
\t.byte $12, $D9, $DA, $DB, $DC, $DD, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C
\t.byte $5C, $20, $23""",
        "PRG025 align right hill top cols 30-31 on LogoLine13-15",
    )
    _patch_once(
        p25,
        """TitleScreen_LogoLine16:
\tvaddr $21E0
\t.byte VU_REPEAT | $0E, $5C

\tvaddr $21EE
\t.byte $12, $E9, $EA, $EB, $EC, $ED, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $20
\t.byte $21, $21, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine17:
\tvaddr $2200
\t.byte $20, $04, $05, $06, $07, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $F9
\t.byte $FA, $FB, $FF, $FD, $FE, $5C, $5C, $5C, $5C, $5C, $5C, $04, $05, $02, $03, $21
\t.byte $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine18:
\tvaddr $2220
\t.byte $20, $14, $21, $21, $22, $24, $25, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $6C
\t.byte $6D, $6E, $6F, $DE, $DF, $5C, $5C, $5C, $5C, $5C, $5C, $14, $21, $21, $13, $21
\t.byte $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine19:
\tvaddr $2240
\t.byte $20, $20, $21, $21, $23, $5F, $11, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C
\t.byte $5C, $EE, $EF, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $20, $21, $21, $21, $21
\t.byte $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine20:
\tvaddr $2260
\t.byte $06, $20, $21, $21, $23, $5F, $5F

\tvaddr $2266
\t.byte VU_REPEAT | $14, $5C

\tvaddr $227A
\t.byte $06, $20, $21, $21, $21, $21, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine21:
\tvaddr $2280
\t.byte $06, $20, $21, $00, $01, $26, $27

\tvaddr $2286
\t.byte VU_REPEAT | $14, $5C

\tvaddr $229A
\t.byte $06, $20, $21, $21, $21, $21, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine22:
\tvaddr $22A0
\t.byte $08, $20, $21, $10, $21, $21, $22, $24, $25

\tvaddr $22A8
\t.byte VU_REPEAT | $12, $5C

\tvaddr $22BA
\t.byte $06, $20, $21, $21, $21, $21, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine23:
\tvaddr $22C0
\t.byte $08, $20, $21, $21, $21, $21, $23, $5F, $11

\tvaddr $22C8
\t.byte VU_REPEAT | $10, $5C

\tvaddr $22D8
\t.byte $08, $04, $05, $02, $03, $21, $21, $21, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine24:
\tvaddr $22E0
\t.byte $08, $20, $21, $21, $21, $21, $23, $5F, $5F

\tvaddr $22E8
\t.byte VU_REPEAT | $10, $5C

\tvaddr $22F8
\t.byte $08, $14, $21, $21, $13, $21, $21, $21, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoAttr1:
\tvaddr $23C0
\t.byte $20, $F0, $F0, $F0, $F0, $F0, $F0, $F0, $F0, $2A, $8A, $66, $55, $55, $99, $A2
\t.byte $A8, $AA, $55, $55, $55, $55, $55, $55, $A9, $A8, $A6, $A5, $ED, $77, $B5, $A5
\t.byte $AA

\t; Terminator
\t.byte $00

TitleScreen_LogoAttr2:
\tvaddr $23E0
\t.byte $20, $AA, $AA, $0A, $0E, $0F, $0B, $AA, $AA, $AA, $AA, $22, $00, $00, $00, $AA
\t.byte $AA, $00, $00, $00, $00, $00, $00, $00, $00, $0A, $0A, $0A, $0A, $0A, $0A, $0A
\t.byte $0A""",
        """TitleScreen_LogoLine16:
\tvaddr $21E0
\t.byte VU_REPEAT | $0E, $5C

\tvaddr $21EE
\t.byte $12, $E9, $EA, $EB, $EC, $ED, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C
\t.byte $5C, $20, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine17:
\tvaddr $2200
\t.byte $20, $06, $07, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $F9
\t.byte $FA, $FB, $FF, $FD, $FE, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $20
\t.byte $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine18:
\tvaddr $2220
\t.byte $20, $21, $23, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $6C
\t.byte $6D, $6E, $6F, $DE, $DF, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $20
\t.byte $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine19:
\tvaddr $2240
\t.byte $20, $20, $23, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C
\t.byte $5C, $EE, $EF, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $5C, $20
\t.byte $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine20:
\tvaddr $2260
\t.byte $02, $20, $23

\tvaddr $2262
\t.byte VU_REPEAT | $1C, $5C

\tvaddr $227E
\t.byte $02, $20, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine21:
\tvaddr $2280
\t.byte $02, $20, $23

\tvaddr $2282
\t.byte VU_REPEAT | $1C, $5C

\tvaddr $229E
\t.byte $02, $20, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine22:
\tvaddr $22A0
\t.byte $02, $20, $23

\tvaddr $22A2
\t.byte VU_REPEAT | $1C, $5C

\tvaddr $22BE
\t.byte $02, $20, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine23:
\tvaddr $22C0
\t.byte $02, $20, $23

\tvaddr $22C2
\t.byte VU_REPEAT | $1C, $5C

\tvaddr $22DE
\t.byte $02, $20, $23

\t; Terminator
\t.byte $00

TitleScreen_LogoLine24:
\tvaddr $22E0
\t.byte $20, $20, $23, $3F, $5C, $0E, $0F, $1F, $1F, $5C, $2A, $2B, $2C, $2D, $2E, $2F
\t.byte $5C, $7C, $5C, $1E, $7A, $1E, $7B, $5C, $8C, $B0, $BD, $C2, $C5, $CD, $F8, $20
\t.byte $23

\t; Terminator
\t.byte $00

TitleScreen_LogoAttr1:
\tvaddr $23C0
\t.byte $20, $F0, $F0, $F0, $F0, $F0, $F0, $F0, $F0, $2A, $8A, $66, $55, $55, $99, $A2
\t.byte $A8, $AA, $55, $55, $55, $55, $55, $55, $A9, $A8, $A6, $A5, $ED, $77, $B5, $A5
\t.byte $88

\t; Terminator
\t.byte $00

TitleScreen_LogoAttr2:
\tvaddr $23E0
\t.byte $20, $22, $00, $0A, $0E, $0F, $0B, $00, $88, $22, $00, $00, $00, $00, $00, $00
\t.byte $88, $00, $00, $00, $00, $00, $00, $00, $00, $0A, $0A, $0A, $0A, $0A, $0A, $0A
\t.byte $0A""",
        "PRG025 frame Title Screen hills cleanly at cols 0-1 & 30-31 for centered 4P menu/copyright",
    )
    _patch_once(
        p25,
        """Title_LoadMenu:

\t; 1 PLAYER GAME
\tvaddr $226A
\t.byte 13\t; 13 bytes to follow
\t.byte $0E, $5C, $0A, $0B, $0C, $1A, $1B, $0D, $5C, $1C, $0C, $1D, $1B

\t; 2 PLAYER GAME
\tvaddr $22AA
\t.byte 13\t; 13 bytes to follow
\t.byte $1E, $5C, $0A, $0B, $0C, $1A, $1B, $0D, $5C, $1C, $0C, $1D, $1B

\t; C 1988 Nintendo
\tvaddr $22EA
\t.byte 13\t; 13 bytes to follow
\t.byte $3F, $5C, $0E, $0F, $1F, $1F, $5C, $2A, $2B, $2C, $2D, $2E, $2F

\t.byte $00\t; Terminator""",
        """Title_LoadMenu:

\t; 1 PLAYER GAME (row 19, Y=151)
\tvaddr $226A
\t.byte 13
\t.byte $0E, $5C, $0A, $0B, $0C, $1A, $1B, $0D, $5C, $1C, $0C, $1D, $1B

\t; 2 PLAYER GAME (row 20, Y=159)
\tvaddr $228A
\t.byte 13
\t.byte $1E, $5C, $0A, $0B, $0C, $1A, $1B, $0D, $5C, $1C, $0C, $1D, $1B

\t; 3 PLAYER GAME (row 21, Y=167)
\tvaddr $22AA
\t.byte 13
\t.byte $3A, $5C, $0A, $0B, $0C, $1A, $1B, $0D, $5C, $1C, $0C, $1D, $1B

\t; 4 PLAYER GAME (row 22, Y=175)
\tvaddr $22CA
\t.byte 13
\t.byte $79, $5C, $0A, $0B, $0C, $1A, $1B, $0D, $5C, $1C, $0C, $1D, $1B

\t.byte $00\t; Terminator (65 bytes total -> 100% fits in 1 VBlank!)""",
        "PRG025 Title_LoadMenu 1P-4P options (copyright drawn cleanly in LogoLine24)",
    )

    # =========================================================================
    # 6. PRG027 (Bank 27, $A000-$BFFF): Dynamic Area Palette Alignment
    # =========================================================================
    p27 = prg / "prg027.asm"
    _patch_once(
        p27,
        """\tLDA Map_PlayerPalFix,X\t; Get correct color for Player
\tSTA Pal_Data+17\t \t; Store it!

PRG027_B8F9:
\tRTS\t\t ; Return""",
        """\tLDA Map_PlayerPalFix,X\t; Get correct color for Player
\tSTA Pal_Data+17\t \t; Store it!

PRG027_B8F9:
\tJMP MP_Call_SetupAreaPalettes""",
        "PRG027 hook Setup_PalData -> MP_Call_SetupAreaPalettes",
    )

    # =========================================================================
    # 7. PRG010 (Bank 10, $C000-$DFFF): Shared Team World Map, 4P World Intro Box & Inventory
    # =========================================================================
    p10 = prg / "prg010.asm"
    # Clean World X Intro Box (remove hardcoded single-MARIO text; MP_WorldIntro_BuildBuf fills WORLD X + P1..P4!)
    _patch_once(
        p10,
        """\tvaddr $294C
\t.byte $05, $D8, $F0, $E9, $EC, $EE\t; WORLD

\tvaddr $29AA
\t.byte $05, $BA, $BC, $E9, $FC, $F0\t; MARIO

\tvaddr $29B3
\t.byte $01, $FB""",
        """\t; (4P World X + P1..P4 character/lives lines rendered dynamically by MP_WorldIntro_BuildBuf)""",
        "PRG010 Video_DoWXMario00 clear static single-MARIO text",
    )
    _patch_once(
        p10,
        """\tvaddr $295C
\t.byte $04, $D8, $F0, $E9, $EC\t; WORL

\tvaddr $2940
\t.byte $01, $EE\t\t\t; D

\tvaddr $29BA
\t.byte $05, $BA, $BC, $E9, $FC, $F0 ; MARIO

\tvaddr $29A3
\t.byte $01, $FB""",
        """\t; (4P World X + P1..P4 character/lives lines rendered dynamically by MP_WorldIntro_BuildBuf)""",
        "PRG010 Video_DoWXMario80 clear static single-MARIO text",
    )
    _patch_once(
        p10,
        """Map_ConfigWorldIntro:

\t; High byte
\tLDA #$29\t \t""",
        """Map_ConfigWorldIntro:
\tJMP MP_Call_WorldIntroBuf\t; Announce WORLD X + all active P1..P4 chars & lives!

\t; High byte
\tLDA #$29\t \t""",
        "PRG010 hook Map_ConfigWorldIntro -> MP_Call_WorldIntroBuf",
    )
    _patch_once(
        p10,
        """Map_WorldIntro_DrawPlayer:

\t; Copies in the 2 sprites from Map_WorldIntro_PSpr""",
        """Map_WorldIntro_DrawPlayer:
\tRTS\t\t\t; All active characters & lives are shown in text inside the World X box!

\t; Copies in the 2 sprites from Map_WorldIntro_PSpr""",
        "PRG010 hide single-Mario icon in 4P World Intro Box",
    )
    _patch_once(
        p10,
        """\t; Mark lock busted / bridge built (Luigi)
\tLDA Map_Completions+$40,Y
\tORA <Temp_Var12\t
\tSTA Map_Completions+$40,Y""",
        "\t; (Co-op shared team Map_Completions; $7D40-$7D77 reserved for P3/P4 inventories)",
        "PRG010 preserve $7D40-$7D77 for P3/P4 inventories",
    )
    _patch_once(
        p30,
        """\t; Load title screen graphics
\tLDA #$78
\tSTA PatTable_BankSel
\tLDA #$7a\t
\tSTA PatTable_BankSel+1""",
        """\t; Load custom 4P title screen graphics ($C6/$C7 + $C8/$C9: 1P-4P digits + copyleft pomercier!)
\tLDA #$C6
\tSTA PatTable_BankSel
\tLDA #$C8\t
\tSTA PatTable_BankSel+1""",
        "PRG030 use custom Title Screen BG banks $C6/$C8",
    )
    _patch_once(
        p30,
        """\t; Load world map graphics
\tLDA #$14
\tSTA PatTable_BankSel
\tLDA #$16
\tSTA PatTable_BankSel+1""",
        """\t; Load world map graphics ($CA/$CB = copy of $16/$17 with 'H' at $FD for PEACH!)
\tLDA #$14
\tSTA PatTable_BankSel
\tLDA #$CA
\tSTA PatTable_BankSel+1""",
        "PRG030 use custom World Map font bank $CA (init)",
    )
    _patch_once(
        p30,
        """\t; Load up graphics
\tLDA #$14
\tSTA PatTable_BankSel
\tLDA #$16
\tSTA PatTable_BankSel+1""",
        """\t; Load up graphics ($CA/$CB = copy of $16/$17 with 'H' at $FD for PEACH!)
\tLDA #$14
\tSTA PatTable_BankSel
\tLDA #$CA
\tSTA PatTable_BankSel+1""",
        "PRG030 use custom World Map font bank $CA (return)",
    )
    _patch_once(
        p30,
        """PRG030_8EAD:
\t; Not paused!

\tLDA <Player_IsDying
\tBNE PRG030_8ECC\t \t; If Player is dying, jump to PRG030_8ECC""",
        """PRG030_8EAD:
\t; Not paused! (Always keep Scroll_Update_Ranges synced so Scroll_ColumnR never goes stale!)""",
        "PRG030 fix background scenery corruption by never skipping Scroll_Update_Ranges",
    )
    _patch_once(
        p30,
        """\tLDX #$03\t ; X = 3
PRG030_9695:
\tLSR A\t\t ; Pushes the LSb -> Carry
\tROR <Scroll_Temp\t ; Shift everything in Scroll_Temp to the right, and pull in the carry
\tDEX\t\t ; X--
\tBPL PRG030_9695\t ; If X >= 0, loop!""",
        """\tLSR A
\tROR <Scroll_Temp
\tLSR A
\tROR <Scroll_Temp
\tLSR A
\tROR <Scroll_Temp
\tLSR A
\tROR <Scroll_Temp""",
        "PRG030 unroll Scroll_Update_Ranges 4-bit shift loop",
    )
    _patch_once(
        p30,
        """WorldMap_Loop:
\tJSR GraphicsBuf_Prep_And_WaitVSync\t; This is probably just using it to VSync
\tJSR Sprite_RAM_Clear\t \t\t; Clear sprites!""",
        """WorldMap_Loop:
\tJSR GraphicsBuf_Prep_And_WaitVSync\t; This is probably just using it to VSync
\tJSR Sprite_RAM_Clear\t \t\t; Clear sprites!
\tJSR MP_Call_WorldMapSync\t\t; Sync 4P Map leader fallback & 4P inventory cycling""",
        "PRG030 hook WorldMap_Loop -> MP_Call_WorldMapSync (runs with Inventory open too!)",
    )

    # =========================================================================
    # 8. PRG000 (Bank 0, $C000-$DFFF): 4-Player Enemy Collisions, Held Ownership,
    #    and Non-Overlapping Enemy OAM Slots ($50..$FC)
    # =========================================================================
    p00 = prg / "prg000.asm"
    # Reclaim the 25-byte dead debug routine at $C3E7 so PRG000 (0 bytes free!) has clean headroom!
    _patch_once(
        p00,
        """PRG000_C3E7:
\t.byte $00, $30, -$30

; FIXME: Anybody want to claim this?
; Looks like maybe a leftover debug routine for some kind of "float around" mode maybe!!
; $C3EA 
\tLDA <Pad_Holding
\tAND #(PAD_LEFT | PAD_RIGHT)
\tTAY\t\t ; Y = 1 or 2

\t; Set Player X velocity directly??
\tLDA PRG000_C3E7,Y
\tSTA <Player_XVel

\tLDA <Pad_Holding
\tLSR A
\tLSR A
\tAND #((PAD_UP | PAD_DOWN) >> 2)
\tTAY\t\t ; Y = 1 or 2

\t; Set Player Y velocity directly??
\tLDA PRG000_C3E7,Y
\tSTA <Player_YVel

\tRTS\t\t ; Return""",
        "\t; (Dead debug routine reclaimed for 4P collision hooks)",
        "PRG000 reclaim dead debug routine",
    )
    # 6 completely disjoint 24-byte ($18), 8-byte-aligned enemy OAM slots in $50..$DF!
    #   - Every entry has (addr & 7) == 0 -> EOR #$04 in Troopa_Draw & GiantEnemy_Draw works 100%!
    #   - Full 24-byte (6-sprite) stride -> ZERO overlap between Koopas, Paratroopas, Goombas, Giants!
    #   - Strictly outside 4P OAM ($00..$4F) and 4P odd-frame demoted slot ($E0..$EF) and BounceBlock ($F0/$F8)!
    _patch_once(
        p00,
        "\t.byte $40, $E8, $58, $D0, $70, $B8, $88, $A0, $40, $E8, $58, $D0, $70, $B8, $88",
        "\t.byte $50, $C8, $68, $B0, $80, $98, $50, $C8, $68, $B0, $80, $98, $50, $C8, $68",
        "PRG000 6 disjoint 8-byte-aligned 24-byte enemy OAM slots ($50..$DF)",
    )
    # Match Counter_7to0 cycle to the 6 disjoint 24-byte slots (0..5) so slots 0..5 NEVER collide!
    _patch_once(
        p00,
        """\tDEC Counter_7to0 ; Counter_7to0--
\tBPL PRG000_C973\t ; If Counter_7to0 >= 0, jump to PRG000_C973

\tLDA #$07
\tSTA Counter_7to0 ; Otherwise, reset Counter_7to0 to 7""",
        """\tDEC Counter_7to0 ; Counter_7to0--
\tBPL PRG000_C973\t ; If Counter_7to0 >= 0, jump to PRG000_C973

\tLDA #$05
\tSTA Counter_7to0 ; 6-slot cycle matching 6 disjoint 24-byte OAM slots ($50..$DF)!""",
        "PRG000 match Counter_7to0 cycle to 6 disjoint 24-byte enemy OAM slots",
    )
    # Reclaim unreachable dead SMB3-J suit-loss block in PRG000 (48 dead bytes after JMP PRG000_DA15!)
    _patch_once(
        p00,
        """\t; SB: Dead data: Specified frame of "suit lost" object
\t; to display when the cooresponding suit was lost (not
\t; used for any of the "regular" power ups)
SMB3J_SuitLossFrame:\t.byte $00, $00, $00, $00, $01, $02, $03""",
        "\t; (7 dead SMB3J_SuitLossFrame bytes reclaimed)",
        "PRG000 reclaim 7 dead SMB3J_SuitLossFrame bytes",
    )
    _patch_once(
        p00,
        """\tJMP PRG000_DA15\t ; Jump to PRG000_DA15 (skips lost/dead Japanese version code)

\t;;;;;;;;;;;;;; Begin SMB3-J Only Code ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

\t; SB: Lost/Dead Code -- This was the Japanese version suit loss code
\t; For detail why it was removed, see PRG007 LostShoe_Pattern
; $D9EC
\tLDA Player_Kuribo
\tBNE PRG000_D9F7\t ; If Player is in Kuribo's Shoe, jump to PRG000_D9F7

\t; Player is NOT in Kuribo's Shoe...

\tLDA <Player_Suit
\tCMP #PLAYERSUIT_SUPERSUITBEGIN
\tBLS PRG000_DA4E\t ; If Player is not in one of the Super Suits, jump to PRG000_DA4E

PRG000_D9F7:

\t; Player was in a Kuribo's Shoe or one of the Super Suits

\t; Play "shoe lost" sound
\tLDA Sound_QLevel1
\tORA #SND_LEVELSHOE
\tSTA Sound_QLevel1

\tLDY <Player_Suit\t; Y = Player's power up
\tLDA SMB3J_SuitLossFrame,Y\t ; Get correct "loss" frame
\tSTA <Temp_Var1\t\t ; -> Temp_Var1
\tJSR Player_LoseKuribo\t ; Suit pops off

\t; Switch back to just Big
\tLDA #$01
\tSTA Player_QueueSuit

\t; You no longer have the Kuribo's Shoe
\tLDA #$00
\tSTA Player_Kuribo

\tBEQ PRG000_DA6D\t ; Jump (technically always) to PRG000_DA6D

\t;;;;;;;;;;;;;; End SMB3-J Only Code ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;""",
        "\t; (41 unreachable dead SMB3-J bytes reclaimed; falls directly into PRG000_DA15!)",
        "PRG000 reclaim 41 unreachable dead SMB3-J bytes",
    )
    # Keep Object_GetRandNearUnusedSpr fallback ($20/$24) out of 4P OAM ($00..$4F) -> $F0/$F4!
    _patch_once(
        p00,
        """\tLDX #$20\t ; X = $20

\tLDA RandomN
\tBPL PRG000_D760\t ; 50/50, jump to PRG000_D760

\tLDX #$24\t ; Otherwise, X = $24""",
        """\tLDX #$F0\t ; Fallback kept strictly outside 4P OAM ($00..$4F)!

\tLDA RandomN
\tBPL PRG000_D760\t ; 50/50, jump to PRG000_D760

\tLDX #$F4\t ; Otherwise, X = $F4""",
        "PRG000 keep Object_GetRandNearUnusedSpr fallback outside 4P OAM $00..$4F",
    )
    _patch_once(
        p00,
        """Objects_HandleScrollAndUpdate:
\tJMP PRG000_C927\t ; Jump to PRG000_C927

PRG000_C918:
\t.byte $35, $F0, $0C

; FIXME: Anybody want to claim this?
; Appears to be a debug routine that would toggle the Player to be invincible by pressing SELECT
; $C91B
\tLDA <Pad_Input
\tAND #PAD_SELECT
\tBEQ PRG000_C927\t ; If Player is NOT pressing SELECT, jump to PRG000_C927

\t; Toggle invincibility flag
\tEOR Player_DebugNoHitFlag
\tSTA Player_DebugNoHitFlag

PRG000_C927:""",
        """Objects_HandleScrollAndUpdate:
PRG000_C927:""",
        "PRG000 reclaim dead debug SELECT-invincibility block",
    )
    _patch_once(
        p00,
        """; FIXME: Anybody want to claim this?
; Appears it would return a free object slot
; $DD5B 
\tLDY #$04\t; Y = 4
PRG000_DD5D:
\tLDA Objects_State,Y
\tBEQ PRG000_DD65\t ; If this object slot is dead/empty, jump to PRG000_DD65

\tDEY\t\t ; Y--
\tBPL PRG000_DD5D\t ; While Y >= 0, loop

PRG000_DD65:
\tRTS\t\t ; Return""",
        "\t; (Dead unlabeled routine at $DD5B reclaimed for zero-swap XY pre-filter)",
        "PRG000 reclaim dead unlabeled routine at $DD5B",
    )
    _patch_once(
        p00,
        """; FIXME: Anybody want to claim this?
; Appears to apply offsets to Player X/Y (Temp_Var11/Temp_Var10) and get a tile there
; $DD66 

\t; Temp_Var13 = Player_YHi
\tLDA <Player_YHi
\tSTA <Temp_Var13

\t; Temp_Var14 = Temp_Var10 (? input var?) + Player_Y
\tLDA <Temp_Var10
\tADD <Player_Y
\tSTA <Temp_Var14

\tBCC PRG000_DD75\t ; If no carry, jump to PRG000_DD75

\tINC <Temp_Var13\t\t ; Apply carry

PRG000_DD75:
\tLDA <Temp_Var13
\tBNE PRG000_DD84\t ; If Temp_Var13 <> 0 (Player is on lower screen), jump to PRG000_DD84

\t; Temp_Var14 -= 16
\tLDA <Temp_Var14
\tSUB #16
\tSTA <Temp_Var14
\tBCS PRG000_DD84\t ; If carry set, jump to PRG000_DD84

\tDEC <Temp_Var13\t\t ; Apply carry

PRG000_DD84:

\t; Temp_Var15 = Player_XHi
\tLDA <Player_XHi
\tSTA <Temp_Var15

\tLDA <Temp_Var11
\tBPL PRG000_DD8E\t ; If Temp_Var11 (? input var?) >= 0, jump to PRG000_DD8E

\tDEC <Temp_Var15\t\t ; Otherwise, Temp_Var15--

PRG000_DD8E:

\t; Temp_Var16 = Player_X + Temp_Var11 (? input var)
\tLDA <Player_X
\tADD <Temp_Var11
\tSTA <Temp_Var16
\tBCC PRG000_DD99\t ; If no carry, jump to PRG000_DD99

\tINC <Temp_Var15\t\t ; Apply carry

PRG000_DD99:
\t; Backup X/Y
\tSTY <Temp_Var10
\tSTX <Temp_Var11

\tJSR Player_GetTileAndSlope_Normal

\t; Restore X/Y
\tLDY <Temp_Var10
\tLDX <Temp_Var11
\tRTS\t\t ; Return""",
        "\t; (65 dead bytes at $DD66 reclaimed for 4P tail attack & held shell fixes)",
        "PRG000 reclaim 65 dead unlabeled bytes at $DD66",
    )
    # Fix held Koopa shell invisibility in 2P-4P: vanilla checked Sprite_RAM+$28 == $F8
    # (which is Mario's OAM slot in 1P, but ALWAYS $F8 in 2P/3P/4P Small & 2P Tall!),
    # hiding held shells completely! In 2P-4P always draw held shell cleanly.
    _patch_once(
        p00,
        """\tLDA Sprite_RAM+$28
\tCMP #$f8
\tBEQ PRG000_CFA8\t ; ?? If Sprite_RAM+$28 (10th sprite) Y coordinate = $F8 (unused), jump to PRG000_CFA8 ??

PRG000_CFA5:
\tJSR Object_DrawShelled\t ; Draw shelled object

PRG000_CFA8:
\tRTS\t\t ; Return


\t; Unused space... deleted code?
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP
\tNOP""",
        """\tLDA MP_NumPlayers
\tCMP #$02
\tBCS PRG000_CFA5\t ; In 2P-4P always draw held shell (Sprite_RAM+$28 is 1P-only!)
\tLDA Sprite_RAM+$28
\tCMP #$f8
\tBEQ PRG000_CFA8

PRG000_CFA5:
\tJSR Object_DrawShelled\t ; Draw shelled object

PRG000_CFA8:
\tRTS\t\t ; Return""",
        "PRG000 fix invisible held Koopa shell in 2P-4P (Sprite_RAM+$28 check) & reclaim 8 dead NOPs",
    )
    _patch_once(
        p00,
        """; FIXME: Anybody want to claim this?
; $C893
\t.byte $FC, $04, $01, $02""",
        "\t; (4 dead bytes at $C893 reclaimed)",
        "PRG000 reclaim 4 dead bytes at $C893",
    )
    _patch_once(
        p00,
        """; FIXME: Anybody want to claim this?
; $D92B
\t.byte $F0, $00, $10, $20""",
        "\t; (4 dead bytes at $D92B reclaimed)",
        "PRG000 reclaim 4 dead bytes at $D92B",
    )
    # Keep held-in-pipe object OAM ($10 -> $F0) and BounceBlock_SprOff ($08/$10 -> $F0/$F8) outside $00..$4F and $50..$EF!
    _patch_once(
        p00,
        """PRG000_CF1A:

\t; Set object to occupy Sprite_RAM offset $10
\tLDA #$10
\tSTA Object_SprRAM,X""",
        """PRG000_CF1A:

\t; Set held-in-pipe object to occupy Sprite_RAM offset $F0 (8-byte aligned, outside $00..$EF!)
\tLDA #$F0
\tSTA Object_SprRAM,X""",
        "PRG000 move held-in-pipe object Sprite_RAM offset from $10 to $F0",
    )
    _patch_once(
        prg / "prg001.asm",
        """BounceBlock_SprOff:
\t.byte $08, $10""",
        """BounceBlock_SprOff:
\t.byte $F0, $F8\t; Relocated outside 4P OAM ($00..$4F), enemy OAM ($50..$DF) & 4P odd slot ($E0..$EF)!""",
        "PRG001 relocate BounceBlock_SprOff from $08/$10 to $F0/$F8",
    )
    # Fix vanilla SMB3 bug in PRG004_B719 (Giant Goomba): when clipped at PRG004_B629, Y was 0 or 1 instead of Object_SprRAM,X,
    # clobbering Sprite_RAM+$11/$12/$15/$16 right inside 4P player OAM!
    _patch_once(
        prg / "prg004.asm",
        """PRG004_B719:

\t; Giant Goomba only...

\tLDA Objects_State,X""",
        """PRG004_B719:

\t; Giant Goomba only... (fix vanilla Y=0/1 bug when offscreen-clipped at PRG004_B629!)
\tLDY Object_SprRAM,X
\tLDA Objects_State,X""",
        "PRG004 fix vanilla Giant Goomba Y=0/1 Sprite_RAM+$11/$15 clobber",
    )
    _patch_once(
        p00,
        """PRG000_C975:
\tSTX <SlotIndexBackup\t ; Backup current object index -> SlotIndexBackup""",
        """PRG000_C975:
\tLDA Objects_State,X
\tBEQ PRG000_ObjEmptyFast\t ; Skip ~130 cyc of dead timers/SprRAM/StateAction/TailHit on empty slots!
\tSTX <SlotIndexBackup\t ; Backup current object index -> SlotIndexBackup""",
        "PRG000 fast-skip empty object slots at top of PRG000_C975 (saves ~300 cyc/frame!)",
    )
    _patch_once(
        p00,
        """PRG000_C9B6:
\tTXA\t\t ; Object index -> 'A'
\tADD Counter_7to0 ; Add current value of Counter_7to0
\tTAY\t\t ; -> 'Y' (anywhere from 0 to 14)

\tLDA SprRamOffsets,Y
\tSTA Object_SprRAM,X\t ; Store this object's Sprite_RAM offset

\tJSR Object_DoStateAction \t; Do whatever's required by this object by its current state
\tJSR Object_HitByTailOrBouncer\t; Test and respond if object was hit by Player tail attack or left/right bouncer

\tLDA Objects_State,X
\tBNE PRG000_C9D2\t ; If object's state is not 0 (dead/empty), jump to PRG000_C9D2

\t; Remove object's associated spawn index
\tLDA #$ff
\tSTA Objects_SpawnIdx,X

PRG000_C9D2:""",
        """PRG000_C9B6:
\tTXA\t\t ; Object index -> 'A'
\tADD Counter_7to0 ; Add current value of Counter_7to0
\tTAY\t\t ; -> 'Y' (anywhere from 0 to 14)

\tLDA SprRamOffsets,Y
\tSTA Object_SprRAM,X\t ; Store this object's Sprite_RAM offset

\tJSR Object_DoStateAction \t; Do whatever's required by this object by its current state
\tLDA MP_ObjHitDirty
\tBEQ .no_obj_flush
\tJSR MP_Call_FlushObjHit\t; Commit post-Object_HitTest player/held state (Player_HitEnemy, platforms, shells!)
.no_obj_flush:
\tLDA MP_TailAnyActive
\tORA Player_TailAttack
\tBNE .do_thb
\tLDA LRBounce_Y
\tCMP #$ff
\tBEQ .skip_thb
.do_thb:
\tJSR Object_HitByTailOrBouncer\t; Test and respond if object was hit by Player tail attack or left/right bouncer
.skip_thb:

\tLDA Objects_State,X
\tBNE PRG000_C9D2\t ; If object's state is not 0 (dead/empty), jump to PRG000_C9D2

PRG000_ObjEmptyFast:
\t; Remove object's associated spawn index
\tLDA #$ff
\tSTA Objects_SpawnIdx,X

PRG000_C9D2:""",
        "PRG000 post-Object_DoStateAction commit & fast TailOrBouncer guard",
    )
    # Hook Object_HitTest / Object_HitTestRespond -> zero-swap 8-bit X/Y pre-filter at end of PRG000
    _patch_once(
        p00,
        """PRG000_D83D:
\tSTA <Temp_Var16\t ; Temp_Var16 = 0 or 1, depending on entry point""",
        """PRG000_D83D:
\tJMP MP_FastObjHitPreFilter
PRG000_D83D_Vanilla:
\tSTA <Temp_Var16\t ; Temp_Var16 = 0 or 1, depending on entry point
PRG000_D83D_Solo:""",
        "PRG000 hook Object_HitTest / Object_HitTestRespond -> MP_FastObjHitPreFilter",
    )
    # Hook Object_RespondToTailAttack so ALL 4 Raccoon/Tanooki players can tail-whip enemies!
    _patch_once(
        p00,
        """Object_RespondToTailAttack:
\tLDA Player_TailAttack""",
        """Object_RespondToTailAttack:
\tJMP MP_Hook_TailAttack4P
Object_RespondToTailAttack_Solo:
\tLDA Player_TailAttack""",
        "PRG000 hook Object_RespondToTailAttack -> MP_Hook_TailAttack4P",
    )
    p00.write_text(
        p00.read_text(encoding="utf-8")
        + """
MP_FastObjHitPreFilter:
\tSTA <Temp_Var16
\tLDA MP_NumPlayers
\tCMP #$02
\tBCS .mp_x_go
\tJMP PRG000_D83D_Solo
.mp_x_go:
\tLDY Level_ObjectID,X
\tLDA Object_AttrFlags,Y
\tAND #$0F
\tCMP #$03
\tBCS .fast_x_hit
\tLDA <Objects_X,X
\tSEC
\tSBC #23
\tSTA <MP_Temp2
\tLDY MP_NumPlayers
\tDEY
.fast_x_lp:
\tLDA MP_P_X,Y
\tSEC
\tSBC <MP_Temp2
\tCMP #47
\tBCS .fast_xy_nx
\tLDA MP_P_Y,Y
\tSEC
\tSBC <Objects_Y,X
\tCLC
\tADC #33
\tCMP #67
\tBCC .fast_x_hit
.fast_xy_nx:
\tDEY
\tBPL .fast_x_lp
\tLDY ObjGroupRel_Idx
\tCLC
\tRTS
.fast_x_hit:
\tJMP MP_Hook_ObjHitTest

MP_Hook_TailAttack4P:
\tLDA MP_NumPlayers
\tCMP #$02
\tBCS .t4_mp
\tJMP Object_RespondToTailAttack_Solo
.t4_mp:
\tLDY MP_NumPlayers
\tDEY
.t4_lp:
\tLDA MP_P_TailAttack,Y
\tCMP #$0C
\tBEQ .t4_hit
\tCMP #$09
\tBNE .t4_nx
.t4_hit:
\tLDA MP_P_Active,Y
\tCMP #MP_ACTIVE_ALIVE
\tBNE .t4_nx
\tSTY <MP_Temp2
\tSTY MP_LastScoreSlot
\tSTY <MP_CurrentSlot
\tLDA MP_P_FlipBits,Y
\tSTA <Player_FlipBits
\tLDA MP_P_SpriteX,Y
\tSTA <Player_SpriteX
\tLDA MP_P_SpriteY,Y
\tSTA <Player_SpriteY
\tLDA MP_P_X,Y
\tSTA <Player_X
\tLDA MP_P_XHi,Y
\tSTA <Player_XHi
\tJSR PRG000_DB26
\tLDX <SlotIndexBackup
\tLDY <MP_Temp2
\tLDA #$FF
\tSTA <MP_CurrentSlot
.t4_nx:
\tDEY
\tBPL .t4_lp
.t4_rts:
\tRTS
""",
        encoding="utf-8",
    )
    # Hook ObjState_Held -> MP_Hook_ObjStateHeld
    _patch_once(
        p00,
        """ObjState_Held:
\tLDA <Player_IsDying """,
        """ObjState_Held:
\tJMP MP_Hook_ObjStateHeld
ObjState_Held_Vanilla:
\tLDA <Player_IsDying """,
        "PRG000 hook ObjState_Held -> MP_Hook_ObjStateHeld",
    )

    # =========================================================================
    # 9. PRG026 (Bank 26, $A000-$BFFF), PRG030, PRG031, PRG000, PRG007:
    #    - 4-Player Bottom Status Bar HUD (Letter M/L/T/P + Lives + 6-Digit Score in P1..P4 order!)
    #    - World Map Reserve Items apply to ALL active players vs In-Level Hitbox single player!
    #    - Per-player Score & 1-UP Popup ownership attribution!
    # =========================================================================
    p26 = prg / "prg026.asm"
    # 9a. StatusBar_UpdateValues -> tick exact game clock then run Bank 34 MP_StatusBar_Update!
    _patch_once(
        p26,
        """StatusBar_UpdateValues:
\tJSR StatusBar_Fill_PowerMT\t; Fill in StatusBar_PMT with tiles of current Power Meter state
\tJSR StatusBar_Fill_Coins\t; Fill in StatusBar_CoinsL/H with tiles for coins held; also applies Coins_Earned
\tJSR StatusBar_Fill_Lives\t; Fill in StatusBar_LivesL/H with tiles for lives held
\tJSR StatusBar_Fill_Score \t; Fill in StatusBar_Score with tiles for score; also applies Score_Earned
\tJSR StatusBar_Fill_Time\t \t; Fill in StatusBar_Time with tiles for time; also updates clock""",
        """StatusBar_UpdateValues:
\tJSR StatusBar_Fill_Time\t \t; Always tick game clock at exact 100% authentic speed!
\tLDA Coins_Earned
\tORA Score_Earned
\tORA Score_Earned+1
\tORA MP_StatusBarForce
\tBNE .sb_call_mp
\tLDA Graphics_BufCnt
\tBNE .sb_skip_odd\t\t; Buffer already busy -> zero bank-swap fast exit!
\tLDA <Counter_1
\tAND #$07
\tCMP #$07
\tBEQ .sb_call_mp
\tCMP #$06
\tBCS .sb_skip_odd
\tAND #$01
\tBNE .sb_skip_odd\t\t; Zero bank-swap fast exit on idle phases 1,3,5,6!
.sb_call_mp:
\tJMP MP_Call_StatusBarUpdate\t; 4P HUD (Row 1: W/P-Meter/Coins/Time, Row 2: P1/P2, Row 3: P3/P4)!
.sb_skip_odd:
\tRTS""",
        "PRG026 StatusBar_UpdateValues -> MP_Call_StatusBarUpdate",
    )
    # 9b. StatusBar_Fill_World -> col 3 ($23) when HUD closed + set MP_StatusBarForce=1; col 6 ($26) when Inventory open!
    _patch_once(
        p26,
        """\t; VRAM Address Low
\tLDA #$26
\tSTA Graphics_Buffer+1,Y

\t; Run length of 1
\tLDA #$01
\tSTA Graphics_Buffer+2,Y

\t; Update Graphics_BufCnt
\tLDA Graphics_BufCnt
\tADD #$04\t 
\tSTA Graphics_BufCnt

\tRTS\t\t ; Return""",
        """\t; VRAM Address Low ($26 when Inventory open, $23 for compact "W1" on 4P Status Bar!)
\tLDA #$26
\tLDX Inventory_Open
\tBNE .sbfw_lo
\tLDA #$01
\tSTA MP_StatusBarForce
\tLDA #$23
.sbfw_lo:
\tSTA Graphics_Buffer+1,Y

\t; Run length of 1
\tLDA #$01
\tSTA Graphics_Buffer+2,Y

\t; Update Graphics_BufCnt
\tLDA Graphics_BufCnt
\tADD #$04\t 
\tSTA Graphics_BufCnt

\tLDA Inventory_Open
\tBNE .sbfw_ret
\tJMP MP_Call_StatusBarUpdate
.sbfw_ret:
\tRTS\t\t ; Return""",
        "PRG026 StatusBar_Fill_World compact W1 & trigger 4P HUD refresh",
    )
    # 9c. StatusBar_Fill_MorL -> no-op when Status Bar closed (preserves P1 badge at $xx42!);
    #     when Inventory open, show active viewer's [M]/[L]/[T]/[P] badge ($78+$char, $FE)!
    _patch_once(
        p26,
        """StatusBar_Fill_MorL:
\tLDA Player_Current
\tASL A\t\t \t; A = Player_Current << 1
\tTAX\t\t \t; X = A
\tLDA #$01\t \t; A = 1
\tSTA <Temp_Var15\t\t; Temp_Var15 = 1
\tLDY Graphics_BufCnt\t; Y = Graphics_BufCnt

\t; Loop to copy the two tiles
PRG026_B114:
\tLDA PRG026_B104,X\t; Get player-relevant tile
\tSTA Graphics_Buffer+3,Y ; -> graphics buffer
 
\tINX\t\t \t; X++
\tINY\t\t \t; Y++
\tDEC <Temp_Var15\t\t; Temp_Var15--
\tBPL PRG026_B114\t \t; While Temp_Var15 > 0, loop!""",
        """StatusBar_Fill_MorL:
\tLDA Inventory_Open
\tBNE .sbfm_inv
\tRTS\t\t\t; Closed Status Bar draws all P1..P4 badges directly!
.sbfm_inv:
\tLDX MP_InvViewSlot
\tLDA MP_PlayerChar,X
\tAND #$03
\tCLC
\tADC #$78\t\t; $78=[M], $79=[L], $7A=[T], $7B=[P]
\tLDY Graphics_BufCnt
\tSTA Graphics_Buffer+3,Y
\tLDA #$FE
\tSTA Graphics_Buffer+4,Y
\tINY
\tINY""",
        "PRG026 StatusBar_Fill_MorL preserve 4P HUD & show viewer badge in open Inventory",
    )
    # 9d. Inventory flip templates in PRG026: clean Row 4 ($2B80) erase on open, 5-row 4P HUD restore on close!
    _patch_once(
        p26,
        """Flip_BottomBarInv:\t
\tvaddr $2B60
\t.byte   2, $FC, $A8
\t
\tvaddr $2B62
\t.byte VU_REPEAT | 28, $A4

\tvaddr $2B7E
\t.byte 2, $A5, $FC

\t.byte $00""",
        """Flip_BottomBarInv:\t
\tvaddr $2B60
\t.byte   2, $FC, $A8
\t
\tvaddr $2B62
\t.byte VU_REPEAT | 28, $A4

\tvaddr $2B7E
\t.byte 2, $A5, $FC

\tvaddr $2B81
\t.byte VU_REPEAT | 30, $FC

\t.byte $00""",
        "PRG026 Flip_BottomBarInv erase 5th row white border when opening Inventory",
    )
    _patch_once(
        p26,
        """Flip_TopBarCards:
\tvaddr $2B00
\t.byte 2, $FC, $A0

\tvaddr $2B02
\t.byte VU_REPEAT | 18, $A1\t; Bar across the top

\tvaddr $2B14
\t.byte 12, $A2, $A0, $A1, $A1, $A3, $A1, $A1, $A3, $A1, $A1, $A2, $FC\t; top of card slots

\t.byte $00

\t; Sync with PRG030 "StatusBar" macro
\t; If editing this, check out note under PRG026_A2E4, "MAGIC 12 OFFSET"
Flip_MidTStatCards:\t
\tvaddr $2B20

\t.byte $20, $FC, $A6, $70, $71, $72, $73, $FE, $FE, $EF, $EF, $EF, $EF, $EF, $EF, $3C\t; |WORLD  >>>>>>[P] $  | |  | |  | |  | |
\t.byte $3D, $FE, $EC, $FE, $F0, $A7, $A6, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $A7, $FC
\t; Discrepency --------^  (Pattern is ... $F0, $F0 ... in PRG030 status bar graphics)

\t.byte $00

\t; Sync with PRG030 "StatusBar" macro
\t; If editing this, check out note under PRG026_A2E4, "MAGIC 12 OFFSET"
Flip_MidBStatCards:\t
\tvaddr $2B40

\t; Discrepency --------v  (Pattern is ... $FE, $FE ... in PRG030 status bar)  Unimportant; inserts <M> which is replaced anyway
\t.byte  32, $FC, $A6, $74, $75, $FB, $FE, $F3, $FE, $F0, $F0, $F0, $F0, $F0, $F0\t; [M/L]x  000000 c000| etc.
\t.byte $F0, $FE, $ED, $F0, $F0, $F0, $A7, $A6, $FE, $FE, $AA, $FE, $FE, $AA, $FE
\t.byte $FE, $A7, $FC
\t; Discrepency --------^  (Pattern is ... $F4, $F0 ... in PRG030 status bar graphics)

\t.byte $00

\t; Sync with PRG030 "StatusBar" macro
Flip_BottomBarCards:\t
\tvaddr $2B60
\t.byte $02, $FC, $A8\t; Lower corner

\tvaddr $2B62
\t.byte VU_REPEAT | 18, $A4\t; Bottom bar

\tvaddr $2B74
\t.byte $0C, $A5, $A8, $A4, $A4, $A9, $A4, $A4, $A9, $A4, $A4, $A5, $FC\t; lower corner and card bottoms

\t.byte $00""",
        """Flip_TopBarCards:
\tvaddr $2B00
\t.byte 2, $FC, $A0

\tvaddr $2B02
\t.byte VU_REPEAT | 19, $A1\t; Bar across the top (19-tile 4P main box!)

\tvaddr $2B15
\t.byte 11, $A3, $A1, $A1, $A3, $A1, $A1, $A3, $A1, $A1, $A2, $FC\t; shared divider + top of card slots

\t.byte $00

\t; Sync with PRG030 "StatusBar" macro
\t; If editing this, check out note under PRG026_A2E4, "MAGIC 12 OFFSET"
Flip_MidTStatCards:\t
\tvaddr $2B20
\t.byte $20, $FC, $A6, $7C, $F1, $FE, $EF, $EF, $EF, $EF, $EF, $EF, $3C, $3D, $FE, $EC
\t.byte $FE, $F0, $ED, $F0, $F0, $F0, $AA, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $A7, $FC
\t.byte $00

Flip_MidBStatCards:\t
\tvaddr $2B40
\t.byte 32, $FC, $A6, $FE, $FE, $FE, $FE, $FE, $FE, $FE, $FE, $FE, $FE, $FE, $FE
\t.byte $FE, $FE, $FE, $FE, $FE, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $AA, $FE
\t.byte $FE, $A7, $FC
\t.byte $00

Flip_BottomBarCards:\t
\tvaddr $2B60
\t.byte $02, $FC, $A6

\tvaddr $2B62
\t.byte VU_REPEAT | 19, $FE

\tvaddr $2B75
\t.byte $0B, $AA, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $A7, $FC

\tvaddr $2B80
\t.byte $02, $FC, $A8

\tvaddr $2B82
\t.byte VU_REPEAT | 19, $A4

\tvaddr $2B95
\t.byte $0B, $A9, $A4, $A4, $A9, $A4, $A4, $A9, $A4, $A4, $A5, $FC

\t.byte $00""",
        "PRG026 sync Inventory close templates with 5-row 4P Status Bar",
    )
    _patch_once(
        p26,
        """InvFlipFrame_DrawWorldCoins:
\tJSR StatusBar_Fill_World ; Put world number in status bar

\tLDA InvFlip_Frame
\tAND #$08
\tBNE PRG026_A3CC\t ; If we're doing the opening, jump to PRG026_A3CC

\tJSR StatusBar_Fill_Coins ; Put coins in status bar

\tLDX <Temp_Var9\t\t ; X = Temp_Var9

\tLDA StatusBar_CoinH
\tSTA Graphics_Buffer+$15,X
\tLDA StatusBar_CoinL
\tSTA Graphics_Buffer+$16,X

PRG026_A3CC:
\tRTS\t\t ; Return

InvFlipFrame_DrawMLLivesScore:
\tJSR StatusBar_Fill_MorL\t ; Put <M> or <L> in status bar
\tJSR StatusBar_Fill_Lives ; Put lives in status bar

\tLDX <Temp_Var9\t\t ; X = Temp_Var9

\tLDA StatusBar_LivesH
\tSTA Graphics_Buffer+8,X
\tLDA StatusBar_LivesL
\tSTA Graphics_Buffer+9,X

\tLDA InvFlip_Frame
\tAND #$08
\tBNE PRG026_A3FB\t ; If we're doing the opening, jump to PRG026_A3FB (RTS)

\tJSR StatusBar_Fill_Score ; Put score in status bar

\t; Patch in all of the digits of score
\tLDX <Temp_Var9\t ; X = Temp_Var9
\tLDY #$00\t ; Y = 0
PRG026_A3EF:
\tLDA StatusBar_Score,Y
\tSTA Graphics_Buffer+11,X

\tINX\t\t ; X++ (next graphics buffer byte)
\tINY\t\t ; Y++ (next digit of score)

\tCPY #$06
\tBNE PRG026_A3EF\t ; While 'Y' <> $06, loop

PRG026_A3FB:
\tRTS\t\t ; Return""",
        """InvFlipFrame_DrawWorldCoins:
\tLDA InvFlip_Frame
\tAND #$08
\tBEQ .iff_wc_close
\tJMP StatusBar_Fill_World
.iff_wc_close:
\tLDA #$01
\tSTA MP_StatusBarForce
\tRTS

InvFlipFrame_DrawMLLivesScore:
\tLDA InvFlip_Frame
\tAND #$08
\tBEQ .iff_ml_close
\tJSR StatusBar_Fill_MorL
\tJSR StatusBar_Fill_Lives
\tLDX <Temp_Var9
\tLDA StatusBar_LivesH
\tSTA Graphics_Buffer+8,X
\tLDA StatusBar_LivesL
\tSTA Graphics_Buffer+9,X
\tRTS
.iff_ml_close:
\tLDA #$01
\tSTA MP_StatusBarForce
\tRTS""",
        "PRG026 Inventory close triggers clean MP_StatusBarForce refresh",
    )
    # 9e. World Map Reserve Item Usage -> benefit ALL active players!
    _patch_once(
        p26,
        """\tLDA InvItem_PerPowerUp_Disp,X\t; Store proper power-up to display -> A
\tLDX Player_Current\t \t; X = Player_Current
\tSTA Map_Power_Disp\t \t; Power-up to display -> Map_Power_Disp

\tCMP #$07
\tBEQ PRG026_A60B\t \t\t; If Map_Power_Disp = $07 (Judgem's Cloud), jump to PRG026_A60B (does NOT update Player's map power!)

\tCMP #$08\t 
\tBNE PRG026_A608\t \t\t; If Map_Power_Disp <> $08 (P-Wing), jump to PRG026_A608
\tLDA #$03\t \t\t; For P-Wing, "Map Power Up" is set as Leaf

PRG026_A608:
\tSTA World_Map_Power,X\t \t; Update appropriate player's "Map Power Up"

PRG026_A60B:""",
        """\tLDA InvItem_PerPowerUp_Disp,X
\tSTA Map_Power_Disp
\tCMP #$07
\tBEQ PRG026_A60B\t\t\t; Judgem's Cloud -> map effect only
\tCMP #$08
\tBNE .rsv_norm_suit
\tLDA MP_ActiveMask
\tSTA MP_MapPWingMask
\tLDA #$03
\tBNE .rsv_apply_all
.rsv_norm_suit:
\tLDY #$00
\tSTY MP_MapPWingMask
.rsv_apply_all:
\tSTA World_Map_Power+0
\tSTA World_Map_Power+1
\tLDX #$00
.rsv_lp:
\tCPX MP_NumPlayers
\tBCS PRG026_A60B
\tLDY MP_Lives,X
\tBMI .rsv_nx
\tSTA MP_MapPower,X
.rsv_nx:
\tINX
\tBNE .rsv_lp
PRG026_A60B:""",
        "PRG026 Inv_UseItem_Powerup applies reserve item to ALL active players",
    )
    _patch_once(
        p26,
        """Inv_UseItem_Starman:
\tINC Map_Starman\t \t\t; Set Starman active (Nintendo's betting you never would have more than 255 on the map!)""",
        """Inv_UseItem_Starman:
\tINC Map_Starman
\tLDA MP_ActiveMask
\tSTA MP_MapStarmanMask\t\t; Reserve Starman applies to ALL active living players!""",
        "PRG026 Inv_UseItem_Starman applies reserve Starman to ALL active players",
    )

    # 9f. PRG030 StatusBar macro (5-row 4P HUD + explicit Pal 0 attributes!) & PRG031 StatusBarCHR=$CC
    _patch_once(
        p30,
        """\t; Sync next three with PRG026 Flip_TopBarCards
\tvaddr \\1 + $00
\t.byte $02, $FC, $A0\t\t; Upper left corner

\tvaddr \\1 + $02
\t.byte VU_REPEAT | $12, $A1\t; Bar across the top

\tvaddr \\1 + $14
\t.byte $0C, $A2, $A0, $A1, $A1, $A3, $A1, $A1, $A3, $A1, $A1, $A2, $FC\t; top of card slots

\t; Sync this with PRG026 Flip_MidTStatCards
\tvaddr \\1 + $20
\t.byte $20, $FC, $A6, $70, $71, $72, $73, $FE, $FE, $EF, $EF, $EF, $EF, $EF, $EF, $3C\t; |WORLD  >>>>>>[P] $  | |  | |  | |  | |
\t.byte $3D, $FE, $EC, $F0, $F0, $A7, $A6, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $A7, $FC
\t; Discrepency --------^  (Pattern is ... $FE, $F0 ... in PRG026 status bar graphics)

\t; Sync this with PRG026 Flip_MidBStatCards
\tvaddr \\1 + $40
\t; Discrepency --------v  (Pattern is ... $FE, $FE ... in PRG030 status bar)  Unimportant; inserts <M> which is replaced anyway
\t.byte $20, $FC, $A6, $FE, $FE, $FB, $FE, $F3, $FE, $F0, $F0, $F0, $F0, $F0, $F0, $F0\t; [M/L]x  000000 c000| etc.
\t.byte $FE, $ED, $F4, $F0, $F0, $A7, $A6, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $A7, $FC
\t; Discrepency --------^  (Pattern is ... $F4, $F0 ... in PRG030 status bar graphics)

\t; Sync next three with PRG026 Flip_BottomBarCards
\tvaddr \\1 + $60
\t.byte $02, $FC, $A8\t; Lower corner

\tvaddr \\1 + $62
\t.byte VU_REPEAT | $12, $A4\t; Bottom bar

\tvaddr \\1 + $74
\t.byte $0C, $A5, $A8, $A4, $A4, $A9, $A4, $A4, $A9, $A4, $A4, $A5, $FC\t; lower corner and card bottoms

\t; End PRG026 sync

\tvaddr \\1 + $80
\t.byte VU_REPEAT | $20, $FC\t; black space

\tvaddr \\1 + $A0
\t.byte VU_REPEAT | $20, $FC\t; black space""",
        """\tvaddr \\1 + $00
\t.byte $02, $FC, $A0\t\t; Upper left corner

\tvaddr \\1 + $02
\t.byte VU_REPEAT | $13, $A1\t; Bar across the top (19-tile 4P main box!)

\tvaddr \\1 + $15
\t.byte $0B, $A3, $A1, $A1, $A3, $A1, $A1, $A3, $A1, $A1, $A2, $FC\t; shared divider + top of card slots

\tvaddr \\1 + $20
\t.byte $20, $FC, $A6, $7C, $F1, $FE, $EF, $EF, $EF, $EF, $EF, $EF, $3C, $3D, $FE, $EC
\t.byte $FE, $F0, $ED, $F4, $F0, $F0, $AA, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $A7, $FC

\tvaddr \\1 + $40
\t.byte $02, $FC, $A6

\tvaddr \\1 + $42
\t.byte VU_REPEAT | $13, $FE

\tvaddr \\1 + $55
\t.byte $0B, $AA, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $A7, $FC

\tvaddr \\1 + $60
\t.byte $02, $FC, $A6

\tvaddr \\1 + $62
\t.byte VU_REPEAT | $13, $FE

\tvaddr \\1 + $75
\t.byte $0B, $AA, $FE, $FE, $AA, $FE, $FE, $AA, $FE, $FE, $A7, $FC

\tvaddr \\1 + $80
\t.byte $02, $FC, $A8

\tvaddr \\1 + $82
\t.byte VU_REPEAT | $13, $A4

\tvaddr \\1 + $95
\t.byte $0B, $A9, $A4, $A4, $A9, $A4, $A4, $A9, $A4, $A4, $A5, $FC

\tvaddr \\1 + $A0
\t.byte VU_REPEAT | $20, $FC

\tvaddr \\1 + $F0
\t.byte VU_REPEAT | $10, $00""",
        "PRG030 expand StatusBar macro cleanly to 3 interior rows (W/PMT/Coins/Time + P1/P2 + P3/P4)",
    )
    _patch_once(
        p31,
        """StatusBarMTCHR_0000:\t.byte $5c\t; Standard status bar part 1 ($5C and $5D are loaded)
StatusBarMTCHR_0800:\t.byte $5e\t; Standard status bar part 2 ($5E and $5F are loaded)""",
        """StatusBarMTCHR_0000:\t.byte $CC\t; Custom 4P status bar part 1 ($CC and $CD: M/L/T/P + x0..x9!)
StatusBarMTCHR_0800:\t.byte $5e\t; Standard status bar part 2 ($5E and $5F are loaded)""",
        "PRG031 use custom Status Bar CHR bank $CC (Map/Toad/N-Spade)",
    )
    _patch_once(
        p31,
        """StatusBarCHR_0000:\t.byte $5c\t; Standard status bar part 1 ($5C and $5D are loaded)
StatusBarCHR_0800:\t.byte $5e\t; Standard status bar part 2 ($5E and $5F are loaded)""",
        """StatusBarCHR_0000:\t.byte $CC\t; Custom 4P status bar part 1 ($CC and $CD: M/L/T/P + x0..x9!)
StatusBarCHR_0800:\t.byte $5e\t; Standard status bar part 2 ($5E and $5F are loaded)""",
        "PRG031 use custom Status Bar CHR bank $CC (Levels)",
    )

    # 9g. PRG000 Score_FindFreeSlot -> tag MP_ScorePopupOwner[Y] (saves 12 bytes in Bank 0!)
    _patch_once(
        p00,
        """Score_FindFreeSlot:
\tLDY #$04\t ; Y = 4
PRG000_C490:
\tLDA Scores_Value,Y
\tBEQ PRG000_C49A\t ; If Scores_Value[Y] = 0, jump to PRG000_C49A (RTS)

\tDEY\t\t ; Y--
\tBPL PRG000_C490\t ; While Y >= 0, loop

\tLDY #$04\t ; Y = 4

PRG000_C49A:
\tRTS\t\t ; Return""",
        """Score_FindFreeSlot:
\tJMP MP_Call_ScoreFindFreeSlot""",
        "PRG000 Score_FindFreeSlot tags MP_ScorePopupOwner[Y] for per-player score & 1-UP",
    )

    # =========================================================================
    # 10. PRG007 (Bank 7, $A000-$BFFF): Per-player Popup Score / 1-UP,
    #     Isolate ALL PRG007 OAM slots outside $00..$4F (ZERO player flicker!),
    #     and skip empty JSRs
    # =========================================================================
    p07 = prg / "prg007.asm"
    _patch_once(
        p07,
        """\tDEC ShellKillFlash_Cnt\t ; ShellKillFlash_Cnt--

\tLDY #$00\t ; Y = 0""",
        """\tDEC ShellKillFlash_Cnt\t ; ShellKillFlash_Cnt--

\tLDY #$F8\t ; Relocated outside 4P OAM ($00..$4F)!""",
        "PRG007 move ShellKillFlash OAM slot to $F8 (outside 4P OAM)",
    )
    _patch_once(
        p07,
        """\tADC #$18\t; A = $18 or $20
\tTAY\t\t; -> 'Y'""",
        """\tADC #$E8\t; Relocated ($E8/$F0) outside 4P OAM ($00..$4F)!
\tTAY\t\t; -> 'Y'""",
        "PRG007 move Fireball_Poof OAM slots to $E8/$F0 (outside 4P OAM)",
    )
    _patch_once(
        p07,
        "Bubble_SprRAMOff:\t.byte $10, $14, $0C, $FF, $10, $14, $0C",
        "Bubble_SprRAMOff:\t.byte $F0, $F4, $F8, $FF, $F0, $F4, $F8",
        "PRG007 move Bubble OAM slots to $E0..$EC (outside 4P OAM)",
    )
    _patch_once(
        p07,
        """BrickBust_SprRAMOff:\t.byte $08, $18\t; Four sprites required here
BrickPoof_SprRAMOff:\t.byte $08, $10\t; Only two sprites required here""",
        """BrickBust_SprRAMOff:\t.byte $D8, $E8\t; Relocated outside 4P OAM ($00..$4F)!
BrickPoof_SprRAMOff:\t.byte $F0, $F8\t; Relocated outside 4P OAM ($00..$4F) & 4P demoted slot ($E0..$EF)!""",
        "PRG007 move BrickBust & BrickPoof OAM slots outside 4P OAM",
    )
    _patch_once(
        p07,
        "Microgoomba_SprRAMAlt:\t.byte $00, $04, $08, $0C, $10, $14, $18, $1C, $20, $24",
        "Microgoomba_SprRAMAlt:\t.byte $D8, $DC, $E0, $E4, $E8, $EC, $F0, $F4, $F8, $FC",
        "PRG007 move Microgoomba OAM slots outside 4P OAM",
    )
    # Hook SObj_Cannonball (PRG007:3958) AND SObj_PlayerCollide so Cannonballs (stomp + hurt!),
    # Enemy Fireballs, Hammers, Wrenches, Lasers & Boss Wand ALL work on all 4 players!
    _patch_once(
        p07,
        """\tLDA SpecialObj_Data,X
\tORA Player_IsDying
\tORA Player_OffScreen
\tBNE PRG007_B445\t ; If cannonon ball is already stomped, Player is dying, or Player is off-screen, jump to PRG007_B445 (RTS)""",
        """\tJMP MP_Call_SObjCollide4P
SObj_Cannonball_Solo:
\tLDA SpecialObj_Data,X
\tORA Player_IsDying
\tORA Player_OffScreen
\tBNE PRG007_B445""",
        "PRG007 hook SObj_Cannonball -> MP_Call_SObjCollide4P (all 4P stomp/hurt by cannonballs!)",
    )
    _patch_once(
        p07,
        """SObj_PlayerCollide:

\t; Player to Special Object collision logic...

\tTXA\t\t ; object slot index -> 'A'
\tADD <Counter_1\t ; Keep it interesting
\tLSR A
\tBCC PRG007_B826\t ; Every other tick, jump to PRG007_B826 (RTS)""",
        """SObj_PlayerCollide:
\tJMP MP_Call_SObjCollide4P
SObj_PlayerCollide_Solo:""",
        "PRG007 hook SObj_PlayerCollide -> MP_Call_SObjCollide4P (all 4P hit by cannonballs/projectiles!)",
    )
    _patch_once(
        p07,
        """\tLDY <Temp_Var1\t ; Y = score value

\t; Add Score's value to Score_Earned
\tLDA Score_Earned
\tADD ScoreAdd_L-1,Y\t; -1 because a score value of zero is "empty"
\tSTA Score_Earned
\tLDA Score_Earned+1
\tADC ScoreAdd_H-1,Y
\tSTA Score_Earned+1

\tCPY #$0d
\tBNE PRG007_AB02\t ; If this is not 1-up level score, jump to PRG007_AB02

\t; Play 1-up sound!
\tLDA Sound_QLevel1
\tORA #SND_LEVEL1UP
\tSTA Sound_QLevel1

\tLDX Player_Current\t ; X = current Player

\tLDA Player_Lives,X
\tBMI PRG007_AB02\t \t; If this Player is dead (and how could we be here, hmm?), jump to PRG007_AB02

\tINC Player_Lives,X\t; Otherwise, give them the extra life!

PRG007_AB02:
\tLDX <SlotIndexBackup\t; X = score slot index""",
        """\tJSR MP_Call_CashInPopup\t; Credit points or 1-UP exclusively to popup owner slot!
PRG007_AB02:""",
        "PRG007 cash in floating score / 1-UP exclusively to owner player slot",
    )
    _patch_once(
        p07,
        """PRG007_AF1B:
\tSTX <SlotIndexBackup ; Store current checked index -> SlotIndexBackup

\tJSR SpecialObj_UpdateAndDraw\t ; Does the update and draw routines of Special OBjects

\tDEX\t\t ; X--""",
        """PRG007_AF1B:
\tLDA SpecialObj_ID,X
\tBEQ PRG007_AF22_Skip
\tSTX <SlotIndexBackup ; Store current checked index -> SlotIndexBackup

\tJSR SpecialObj_UpdateAndDraw\t ; Does the update and draw routines of Special OBjects
PRG007_AF22_Skip:
\tDEX\t\t ; X--""",
        "PRG007 skip empty SpecialObj_UpdateAndDraw JSRs",
    )
    _patch_once(
        p07,
        """PRG007_BB78:
\tSTX <SlotIndexBackup\t ; Update index backup

\tJSR CannonFire_DrawAndUpdate\t; Draw and Update Cannon Fire

\tDEX\t\t ; X--""",
        """PRG007_BB78:
\tLDA CannonFire_ID,X
\tBEQ PRG007_BB7E_Skip
\tSTX <SlotIndexBackup\t ; Update index backup

\tJSR CannonFire_DrawAndUpdate\t; Draw and Update Cannon Fire
PRG007_BB7E_Skip:
\tDEX\t\t ; X--""",
        "PRG007 skip empty CannonFire_DrawAndUpdate JSRs",
    )
    _patch_once(
        p07,
        """PRG007_ABC7:
\tSTX <SlotIndexBackup\t; -> SlotIndexBackup

\tJSR BrickBust_DrawAndUpdate\t ; Draw and update this brick bust

\tDEX\t\t ; X--""",
        """PRG007_ABC7:
\tLDA BrickBust_En,X
\tBEQ PRG007_ABCE_Skip
\tSTX <SlotIndexBackup\t; -> SlotIndexBackup

\tJSR BrickBust_DrawAndUpdate\t ; Draw and update this brick bust
PRG007_ABCE_Skip:
\tDEX\t\t ; X--""",
        "PRG007 skip empty BrickBust_DrawAndUpdate JSRs",
    )
    _patch_once(
        p07,
        """Bubbles_UpdateAndDraw:
\tLDX #$03\t ; X = 3
PRG007_A86A:
\tSTX <SlotIndexBackup\t ; -> Slot index backup

\tLDA Bubble_Cnt,X
\tBEQ PRG007_A874\t ; If this bubble slot is not in use, jump to PRG007_A874""",
        """Bubbles_UpdateAndDraw:
\tLDA Bubble_Cnt+0
\tORA Bubble_Cnt+1
\tORA Bubble_Cnt+2
\tORA Bubble_Cnt+3
\tBEQ PRG007_A874_Ret
\tLDX #$03\t ; X = 3
PRG007_A86A:
\tLDA Bubble_Cnt,X
\tBEQ PRG007_A874
\tSTX <SlotIndexBackup""",
        "PRG007 fast-exit Bubbles_UpdateAndDraw when all 4 bubble slots empty",
    )
    _patch_once(
        p07,
        """PRG007_A874:
\tDEX\t\t; X--
\tBPL PRG007_A86A\t; While X >= 0, loop!

\tRTS\t\t ; Return""",
        """PRG007_A874:
\tDEX\t\t; X--
\tBPL PRG007_A86A\t; While X >= 0, loop!
PRG007_A874_Ret:
\tRTS\t\t ; Return""",
        "PRG007 Bubbles_UpdateAndDraw fast return label",
    )
    _patch_once(
        p07,
        """CoinPUps_DrawAndUpdate:
\tLDX #$03\t ; X = 3 (all "power up" coin slots)
PRG007_ADB2: 
\tSTX <SlotIndexBackup\t ; -> slot index backup

\tLDA CoinPUp_State,X
\tBEQ PRG007_ADBC\t ; If there's no active "powerup coin" here, jump to PRG007_ADBC""",
        """CoinPUps_DrawAndUpdate:
\tLDA CoinPUp_State+0
\tORA CoinPUp_State+1
\tORA CoinPUp_State+2
\tORA CoinPUp_State+3
\tBEQ PRG007_ADBC_Ret
\tLDX #$03
PRG007_ADB2:
\tLDA CoinPUp_State,X
\tBEQ PRG007_ADBC
\tSTX <SlotIndexBackup""",
        "PRG007 fast-exit CoinPUps_DrawAndUpdate when all 4 coin popups empty",
    )
    _patch_once(
        p07,
        """PRG007_ADBC:
\tDEX\t\t ; X--
\tBPL PRG007_ADB2\t ; While X >= 0, loop!

\tRTS\t\t ; Return""",
        """PRG007_ADBC:
\tDEX\t\t ; X--
\tBPL PRG007_ADB2\t ; While X >= 0, loop!
PRG007_ADBC_Ret:
\tRTS\t\t ; Return""",
        "PRG007 CoinPUps_DrawAndUpdate fast return label",
    )
    _patch_once(
        p07,
        """Splash_UpdateAndDraw:
\tLDX #$02\t ; X = 2
PRG007_A97B:
\tSTX <SlotIndexBackup\t ; -> Slot Index backup

\tLDA Splash_Counter,X
\tBEQ PRG007_A9A0\t ; If no splash is active here, jump to PRG007_A9A0""",
        """Splash_UpdateAndDraw:
\tLDA Splash_Counter+0
\tORA Splash_Counter+1
\tORA Splash_Counter+2
\tBNE .spl_go
\tRTS
.spl_go:
\tLDX #$02
PRG007_A97B:
\tLDA Splash_Counter,X
\tBEQ PRG007_A9A0
\tSTX <SlotIndexBackup""",
        "PRG007 fast-exit Splash_UpdateAndDraw when all 3 splashes empty",
    )
    _patch_once(
        p07,
        """PRG007_AA8F:
\tSTX <SlotIndexBackup\t ; Update SlotIndexBackup

\tLDA Scores_Value,X
\tAND #$7f\t ; Keep only lower 7 bits
\tBEQ PRG007_AAAD\t ; If this score's value is $00 or $80, jump to PRG007_AAAD""",
        """PRG007_AA8F:
\tLDA Scores_Value,X
\tAND #$7f
\tBEQ PRG007_AAAD
\tSTX <SlotIndexBackup""",
        "PRG007 Scores_GiveAndDraw skip SlotIndexBackup store on empty slots",
    )
    _patch_once(
        p07,
        """\tJSR PlayerProjs_UpdateAndDraw\t ; Update and draw Player's weapon projectiles

\tLDA <Player_Suit
\tCMP #PLAYERSUIT_HAMMER""",
        """\tLDA PlayerProj_ID+0
\tORA PlayerProj_ID+1
\tBEQ .skip_pproj_upd
\tJSR PlayerProjs_UpdateAndDraw\t ; Update and draw Player's weapon projectiles
.skip_pproj_upd:
\tJSR MP_Call_ThrowWeapon4P
\tBCS PRG007_A268

\tLDA <Player_Suit
\tCMP #PLAYERSUIT_HAMMER""",
        "PRG007 fast-skip empty PlayerProjs + hook 4P Fire/Hammer throwing",
    )

    # =========================================================================
    # 11. PRG030 (Bank 62, $8000-$9FFF): Fast unrolled Scroll_DoColumn &
    #     Scroll_Do_AttrColumn in Bank 35 (saves ~2,250 cycles on scroll-column
    #     frames AND frees ~170 bytes in fixed Bank 62!)
    # =========================================================================
    _patch_once(
        p30,
        """\tLDA #26\t \t\t; Number of rows to update (NTSC res of 224, two screens tall, is 448 / 16px-per-tile = 26)
\tSTA <Temp_Var1\t\t; Temp_Var1 = 26 (see immediately above)
\tLDA <Scroll_ColumnR,X\t; Get the column we're on
\tAND #$0f\t \t; Make it relative to THIS screen, 0-15
\tSTA <Temp_Var2\t\t; Temp_Var2 stores this value

\tLDX #$00\t \t; X = 0
PRG030_9C40:
\tLDY <Temp_Var2\t\t; Y = Temp_Var2 (screen relative column)
\tLDA [Temp_Var15],Y\t; Get tile to display
\tTAY\t\t \t; Tile becomes offset 'Y'

\t; Store the top block for this tile
\tLDA [Temp_Var11],Y
\tSTA Scroll_PatStrip,X

\t; Store the bottom block for this tile
\tLDA [Temp_Var13],Y
\tSTA Scroll_PatStrip+1,X

\tLDA <Temp_Var2
\tADD #16\t
\tSTA <Temp_Var2\t \t; Temp_Var2 += 16 (next row in this column is 16 bytes down)
\tBCC PRG030_9C5A\t \t; If we haven't overflowed, jump to PRG030_9C5A
\tINC <Temp_Var16\t; Otherwise we need to increment the upper part of the tile address
PRG030_9C5A:
\tINX\t\t 
\tINX\t\t ; X += 2 (two tiles added)

\tDEC <Temp_Var1\t ; Temp_Var1--
\tBPL PRG030_9C40\t ; If more tiles to go, loop!""",
        """\tLDA #MP_BANK_FASTTILE
\tJSR MP_SwitchC000_Save
\tLDX <Scroll_LastDir
\tLDA <Scroll_ColumnR,X
\tAND #$0f
\tJSR MP_FastScroll_DoColumnBody
\tJSR MP_RestoreC000""",
        "PRG030 fast unrolled Scroll_DoColumn -> Bank 35 MP_FastScroll_DoColumnBody",
    )
    _patch_once(
        p30,
        """Scroll_Do_AttrColumn:
\tLDX <Scroll_LastDir\t; X = Scroll_LastDir
\tLDY <Scroll_ColumnR,X\t; Y = get column
\tTYA\t\t \t; A = Y
\tAND #$01\t \t; Get odd/even
\tBEQ PRG030_9C87\t \t; If even, jump to PRG030_9C87

\tTYA\t\t \t; A = back to column again
\tADD PRG030_9C76,X\t; Add appropriate value, whether going right or left (-1 or +15)
\tTAY\t\t \t; Y = A

PRG030_9C87:
\tSTY <Temp_Var1\t\t; column, possibly offset, into Temp_Var1
\tLDA #$00\t \t
\tSTA <Temp_Var2\t\t; Temp_Var2 = 0

PRG030_9C8D:
\tLDA <Temp_Var1\t\t; A = Temp_Var1 (column, possibly offset)
\tAND #$f0\t \t; Figure out which SCREEN we're on
\tLSR A\t\t 
\tLSR A\t\t 
\tLSR A\t\t \t; A >> 3 (2 byte per screen index)
\tTAY\t\t \t; Y = A

\t; Setup pointer to tile memory we need to be focusing on!
\tLDA Tile_Mem_Addr,Y\t
\tSTA <Temp_Var15\t\t
\tLDA Tile_Mem_Addr+1,Y\t
\tSTA <Temp_Var16\t

\tLDX <Temp_Var2\t \t; X = Temp_Var2
\tLDA <Temp_Var1\t \t; A = Temp_Var1
\tAND #$0f\t \t; Current screen-relative column
\tTAY\t\t \t; Y = A (screen relative column)
PRG030_9CA6:
\tLDA [Temp_Var15],Y\t; Get next tile
\tAND #$c0\t \t; Set attributes based on the "range" of the tile, like palette 0 for tiles 00-3f, palette 1 for tiles 40-7f, etc.
\tSTA <Scroll_ColorStrip,X\t; Store this into the attribute strip
\tTYA\t\t \t; A = Y (the tile offset)
\tADD #16\t\t \t; A += 16 (every tile row is 16 bytes)
\tTAY\t\t \t; Y = A
\tBCC PRG030_9CB5\t \t; If we didn't overflow, jump to PRG030_9CB5
\tINC <Temp_Var16\t; Increment the high byte
PRG030_9CB5:
\tINX\t\t\t; X++ (next byte in the Scroll_ColorStrip)
\tSTX <Temp_Var2\t\t; Temp_Var2 = X
\tCPX #27\t
\tBNE PRG030_9CD0\t \t; If X <> 27, jump to PRG030_9CD0

\t; X is 27, we need to go to the next page
\tLDX <Scroll_LastDir\t; X = Scroll_LastDir
\tLDY <Scroll_ColumnR,X\t; Get the column
\tTYA\t\t \t; A = Y
\tAND #$01\t \t; 
\tBNE PRG030_9CCB\t \t; If odd, jump to PRG030_9CCB
\tTYA\t\t\t; A = Y (back to the column)
\tADD PRG030_9C74,X
\tTAY\t\t \t; -> 'Y'
PRG030_9CCB:
\tSTY <Temp_Var1\t\t; -> Temp_Var1
\tJMP PRG030_9C8D\t \t; Loop around again...

PRG030_9CD0:
\tCPX #54
\tBNE PRG030_9CA6\t ; If A <> 54, loop!


\tLDY #$00\t ; Y = 0
\tLDX #$00\t ; X = 0 

PRG030_9CD8:
\t; Attributes store colors for 4 tiles in one byte, this
\t; forms the coloring information for all four blocks; this
\t; also explains the odd-but-necessary offsets
\tLDA <Scroll_ColorStrip,X
\tLSR A\t\t 
\tLSR A\t\t ; A >>= 2
\tORA <Scroll_ColorStrip+27,X
\tLSR A\t\t 
\tLSR A\t\t ; A >>= 2 
\tORA <Scroll_ColorStrip+1,X
\tLSR A\t\t 
\tLSR A\t\t ; A >>= 2
\tORA <Scroll_ColorStrip+28,X

\tSTA Scroll_AttrStrip,Y
\tINX\t\t ; X++
\tINX\t\t ; X++
\tCPY #$07\t 
\tBNE PRG030_9CF8\t ; If Y <> 7, jump to PRG030_9CF8

\t; Only store half the attribute data on row 7
\tLDA Scroll_AttrStrip,Y\t
\tAND #$0f
\tSTA Scroll_AttrStrip,Y\t
\tDEX\t\t ; X--\t; Redo other half later!

PRG030_9CF8:
\tINY\t\t ; Y++
\tCPY #14\t \t 
\tBNE PRG030_9CD8\t ; If Y <> 14, loop!

\tLDA #$23\t 
\tSTA Scroll_ToVRAMHA\t; Scroll_ToVRAMHA = $23
\tLDX <Scroll_LastDir\t
\tLDA <Scroll_ColumnR,X\t; Get column
\tAND #$0f\t \t; Screen relative
\tLSR A\t\t \t; A >> 1 (every two blocks when dealing with attributes)
\tORA #$c0\t \t; $C0 is the base offset into Attribute Table 0/2
\tSTA Scroll_LastAttr\t; Store into Scroll_LastAttr

\t; Scroll_UpdAttrFlag = 0
\tLDA #$00\t 
\tSTA Scroll_UpdAttrFlag

\tRTS\t\t \t; Return!""",
        """Scroll_Do_AttrColumn:
\tLDA #MP_BANK_FASTTILE
\tJSR MP_SwitchC000_Save
\tJSR MP_FastScroll_DoAttrBody
\tJMP MP_RestoreC000""",
        "PRG030 fast unrolled Scroll_Do_AttrColumn -> Bank 35 MP_FastScroll_DoAttrBody",
    )
    _patch_once(
        p30,
        """PRG030_8ECC:
\tLDA Level_JctCtl\t 
\tBEQ PRG030_8EE7\t \t; If not junctioning, jump to PRG030_8EE7

\t; Level junction!""",
        """PRG030_8ECC:
\tLDA Level_JctCtl\t 
\tBEQ PRG030_8EE7\t \t; If not junctioning, jump to PRG030_8EE7

\t; Level junction! Commit all 4 players' suits before regrouping in destination room!
\tJSR MP_Call_LevelExitCommit""",
        "PRG030 preserve all 4 players suits across pipe/door junctions",
    )
