; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 63 ($FE25-$FE98 reclaimed 116B dead block) — MP_Hook_ObjHitTest
; ============================================================================

MP_Hook_ObjHitTest:
    LDA <Temp_Var16
    STA MP_OrigPlayerSaved
    STX <SlotIndexBackup
    JSR MP_Call_FlushObjHit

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
    BCC .mp_miss

    ; Hit occurred!
    ; Temp_Var16 == 0 (Object_HitTestRespond): Object_DoCollision ran -> commit now!
    ; Temp_Var16 == 1 (Object_HitTest: Player_HitEnemy / Platforms / Shells): defer to MP_Call_FlushObjHit!
    LDA MP_OrigPlayerSaved
    STA MP_ObjHitDirty
    BNE .hit_ret
    JSR MP_MapC000_Core
    JSR MP_CommitAfterHit
.hit_ret:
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
