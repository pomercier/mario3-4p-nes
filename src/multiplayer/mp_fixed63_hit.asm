; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 63 ($FE25-$FE98 reclaimed 116B dead block) — MP_Hook_ObjHitTest
; ============================================================================

MP_Hook_ObjHitTest:
    LDA <Temp_Var16
    STA MP_OrigPlayerSaved
    STX <SlotIndexBackup

    LDA #MP_BANK_OBJECTS
    JSR MP_MapC000_A
    JSR MP_FindNearestCollidingSlot
    BCC .mp_ret_c

.mp_try_candidate:
    LDA MP_HitSlot
    CMP <MP_CurrentSlot
    BEQ .already_bound
    JSR MP_MapC000_Core
    LDX MP_HitSlot
    JSR MP_BindPlayer
.already_bound:
    JSR MP_MapC000_0
    LDX <SlotIndexBackup
    LDY ObjGroupRel_Idx
    LDA MP_OrigPlayerSaved
    JSR PRG000_D83D_Vanilla
    BCC .mp_miss            ; Miss -> player untouched! Skip expensive Commit (~350 cyc saved!)

    ; Hit occurred -> commit updated player state & held ownership cleanly!
    JSR MP_MapC000_Core
    JSR MP_CommitAfterHit
    SEC
    BCS .mp_ret_c

.mp_miss:
    LDA #MP_BANK_OBJECTS
    JSR MP_MapC000_A
    LDX <SlotIndexBackup
    JSR MP_FindNextCollidingSlot
    BCS .mp_try_candidate

.mp_ret_c:
    PHP
    JSR MP_MapC000_0
    LDX <SlotIndexBackup
    LDY ObjGroupRel_Idx
    PLP
    RTS
