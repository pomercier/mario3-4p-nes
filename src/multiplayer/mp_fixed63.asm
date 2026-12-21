; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Compact Fixed-Bank Trampolines (Bank 63 $E000-$FFFF + Bank 62 $8000-$9FFF)
; ============================================================================
; Included at the freed Read_Joypads area in Bank 63 (PRG031) and tail of Bank 62 (PRG030).
; Zero bank conflicts: always preserves & restores PAGE_C000 / PAGE_A000 cleanly!
; ============================================================================

; --- Bank 63 ($E000-$FFFF) Trampolines (replaces vanilla Read_Joypads + Read_Joypad + $FF padding) ---
; Exact size budget: <= 145 bytes! (Read_Joypads_UnkTable moved to controllers.asm in Bank 30)

Read_Joypads:
    ; Map MP_BANK_CORE (30) at $C000, run DPCM-safe Four Score driver, restore PAGE_C000!
    LDA #MMC3_8K_TO_PRG_C000
    STA MMC3_COMMAND
    LDA #MP_BANK_CORE
    STA MMC3_PAGE
    JSR MP_Read_Joypads
    JMP PRGROM_Change_C000

; Helper: call subroutine in C000 bank A while preserving/restoring PAGE_C000
MP_SwitchC000_Save:
    LDY PAGE_C000
    STY <MP_SavedC000
    STA PAGE_C000
    JMP PRGROM_Change_C000

MP_RestoreC000:
    LDA <MP_SavedC000
    STA PAGE_C000
    JMP PRGROM_Change_C000

; Helper: call subroutine in A000 bank A while preserving/restoring PAGE_A000
MP_SwitchA000_Save:
    LDY PAGE_A000
    STY <MP_SavedA000
    STA PAGE_A000
    JMP PRGROM_Change_A000

MP_RestoreA000:
    LDA <MP_SavedA000
    STA PAGE_A000
    JMP PRGROM_Change_A000

MP_Call_InitSession:
    LDA #MP_BANK_CORE
    JSR MP_SwitchC000_Save
    JSR MP_InitSession
    JMP MP_RestoreC000

MP_Call_LevelInitPlayers:
    LDA #MP_BANK_CORE
    JSR MP_SwitchC000_Save
    JSR MP_Level_InitPlayers
    JMP MP_RestoreC000

MP_Call_SetupAreaPalettes:
    LDA #MP_BANK_RENDER
    JSR MP_SwitchC000_Save
    JSR MP_SetupAreaPalettes
    JMP MP_RestoreC000

MP_Call_TitleHandleInput:
    LDA #MP_BANK_MENU
    JSR MP_SwitchA000_Save
    JSR MP_Title_HandleInput
    PHP
    JSR MP_RestoreA000
    PLP
    RTS

MP_Call_RunCharSelect:
    LDA #MP_BANK_MENU
    JSR MP_SwitchA000_Save
    JSR MP_RunCharSelect
    JMP MP_RestoreA000

MP_Call_WorldMapSync:
    LDA #MP_BANK_WORLD
    JSR MP_SwitchA000_Save
    JSR MP_WorldMap_SyncTick
    JMP MP_RestoreA000

MP_Call_LevelExitCommit:
    LDA #MP_BANK_WORLD
    JSR MP_SwitchA000_Save
    JSR MP_LevelExit_CommitAll
    JMP MP_RestoreA000

MP_Call_SoloCHRBank:
    ; Called from PRG029 (C000) with Temp_Var1 = frame page offset (0..3)
    LDA #MP_BANK_RENDER
    JSR MP_SwitchC000_Save
    JSR MP_SelectSoloCHR_FromP29
    JMP MP_RestoreC000

; Compact C000 bank helpers used by fixed-bank 4P gameplay/object hooks
MP_MapC000_0:
    LDA #$00
    BEQ MP_MapC000_A
MP_MapC000_Core:
    LDA #MP_BANK_CORE
MP_MapC000_A:
    STA PAGE_C000
    JMP PRGROM_Change_C000

MP_Call_FastDoSpecial:
    LDA #MP_BANK_FASTTILE
    JSR MP_MapC000_A
    JSR MP_CheckDoSpecialNeeded
    PHP
    JSR MP_MapC000_0
    PLP
    BCC .fds_done
    JMP Player_DoSpecialTiles
.fds_done:
    RTS
