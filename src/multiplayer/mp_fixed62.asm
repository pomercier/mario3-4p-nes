; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 62 ($8000-$9FFF) Fixed-Bank Hot Gameplay & Held-Object Drivers
; ============================================================================

MP_Hook_PlayerUpdate:
    LDA MP_LevelInitFlag
    BNE .inited
    JSR MP_Call_LevelInitPlayers
.inited:
    LDA MP_NumPlayers
    CMP #$02
    BCS .run_multi
    JSR Player_Update
    JMP PRG008_MP_SoloTail

.run_multi:
    ; Map MP_BANK_CORE once up front; every iteration leaves MP_BANK_CORE mapped!
    ; Saves 4 redundant MMC3 bank swaps (~180 cycles/frame) + 3 bytes in Fixed Bank 62!
    JSR MP_MapC000_Core
    LDX MP_NumPlayers
    DEX
.slot_loop:
    STX <MP_CurrentSlot

    JSR MP_PreSlotTick
    BCS .slot_skip

    JSR MP_MapC000_0
    LDA Level_PipeMove
    ORA Level_CoinHeav
    BNE .do_actions29
    LDA Player_EndLevel
    BEQ .do_physics
    LDA <Player_InAir
    BNE .do_physics
.do_actions29:
    JSR MP_Call_DrawAndDoActions29
    JMP .commit_slot

.do_physics:
    JSR Player_ControlJmp
    JSR Player_PowerUpdate
    JSR Player_DetectSolids
    LDA Player_TailAttack
    CMP #$09
    BNE .skip_tailblk
    LDA <MP_CurrentSlot
    STA MP_LastScoreSlot
    JSR Player_TailAttack_HitBlocks
.skip_tailblk:
    JSR MP_Call_FastDoSpecial
    LDA Player_Flip
    ORA Player_Kick
    ORA Player_TwisterSpin
    BEQ .skip_ssf
    JSR Player_SetSpecialFrames
.skip_ssf:

    LDA Level_ChgTileEvent
    BEQ .commit_slot
    LDX <MP_CurrentSlot
    STX MP_LastScoreSlot
    CMP #CHNGTILE_DELETECOIN
    BNE .flush_blk
    LDA Score_Earned
    CLC
    ADC #$05
    STA Score_Earned
    INC Coins_Earned
    INC Coins_ThisLevel
.flush_blk:
    LDA #29
    JSR MP_MapC000_A
    JSR BlockChange_Do

.commit_slot:
    JSR MP_MapC000_Core
    LDX <MP_CurrentSlot
    JSR MP_CommitPlayer

.slot_skip:
    DEC <MP_CurrentSlot
    LDX <MP_CurrentSlot
    BPL .slot_loop

.all_slots_done:
    JSR MP_PostAllPlayersTick

    LDA #MP_BANK_RENDER
    JSR MP_MapC000_A
    JSR MP_RenderAllPlayers

    JSR MP_MapC000_0
    JMP Player_DoVibration

MP_Hook_ObjStateHeld:
    LDA MP_NumPlayers
    CMP #$02
    BCS .mp_held
    JMP ObjState_Held_Vanilla

.mp_held:
    STX <SlotIndexBackup
    JSR MP_MapC000_Core
    JSR MP_BindHeldOwner
    JSR MP_MapC000_0
    LDX <SlotIndexBackup
    JSR ObjState_Held_Vanilla
    JSR MP_MapC000_Core
    JSR MP_CommitAfterHeld
    JSR MP_MapC000_0
    LDX <SlotIndexBackup
    RTS

MP_Call_Fast4Tiles_Sloped:
    LDA #MP_BANK_FASTTILE
    JSR MP_MapC000_A
    JSR MP_Fast4Tiles_Sloped
    JMP MP_MapC000_0

MP_Call_SpecialTile_From35:
    JSR MP_MapC000_0
    JSR Level_DoCommonSpecialTiles
    LDA #MP_BANK_FASTTILE
    JMP MP_MapC000_A

MP_Call_FastHeadTile:
    LDA #MP_BANK_FASTTILE
    JSR MP_MapC000_A
    JSR MP_FastHeadTile
    PHA
    JSR MP_MapC000_0
    PLA
    BCS .fht_ok
    JMP Player_GetTileAndSlope
.fht_ok:
    RTS

MP_Call_ThrowWeapon4P:
    LDA MP_NumPlayers
    CMP #$02
    BCC .tw_solo
    ; Zero-swap fast exit when no player pressed B this frame (~18 cycles total!)
    LDA MP_PadPress+0
    ORA MP_PadPress+1
    ORA MP_PadPress+2
    ORA MP_PadPress+3
    AND #PAD_B
    BEQ .tw_noop
    LDA #MP_BANK_OBJECTS
    JSR MP_MapC000_A
    JSR MP_CheckThrowWeapon_4P
    JSR MP_MapC000_0
.tw_noop:
    SEC
    RTS
.tw_solo:
    CLC
    RTS

MP_Call_WorldIntroBuf:
    LDA #MP_BANK_WORLD
    JSR MP_SwitchA000_Save
    JSR MP_WorldIntro_BuildBuf
    JMP MP_RestoreA000

MP_Call_StatusBarUpdate:
    LDA #MP_BANK_OBJECTS
    JSR MP_SwitchC000_Save
    JSR MP_StatusBar_Update
    JMP MP_RestoreC000

MP_Call_CashInPopup:
    LDA #MP_BANK_OBJECTS
    JSR MP_SwitchC000_Save
    JSR MP_CashInPopup
    JSR MP_RestoreC000
    LDX <SlotIndexBackup
    RTS

MP_Call_ScoreFindFreeSlot:
    LDY #$04
.sffs_lp:
    LDA Scores_Value,Y
    BEQ .sffs_found
    DEY
    BPL .sffs_lp
    LDY #$04
.sffs_found:
    LDA <MP_CurrentSlot
    STA MP_ScorePopupOwner,Y
    RTS

MP_Call_SObjCollide4P:
    LDA #MP_BANK_OBJECTS
    JSR MP_MapC000_A
    JSR MP_SObjPlayerCollide_4P
    JMP MP_MapC000_0

MP_Call_FlushObjHit:
    LDA MP_ObjHitDirty
    BNE .do_flush
    RTS
.do_flush:
    JSR MP_MapC000_Core
    JSR MP_CommitAfterHit
    JSR MP_MapC000_0
    LDX <SlotIndexBackup
    RTS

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



