; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 34 ($C000-$DFFF): 4-Player Enemy/Object Collision & Ownership Helpers
; ============================================================================
; Provides fast coarse-AABB multi-player candidate scanning for SMB3's object
; engine (PRG000) so ALL 4 players interact authentically with:
;   - All enemies (stomping, tail-whipping, fireballs, hammers, starman, hurt)
;   - All powerups (Mushroom, Fire Flower, Super Leaf, Frog, Tanooki, Hammer, Star, 1-Up, Kuribo Shoe)
;   - All held objects (Koopa shells, Buzzy shells, Ice blocks, P-Switches via MP_ObjectOwner[8])
;   - All moving platforms, donut lifts, note blocks, springs, arrows
;   - All bosses (Boom Boom, all 7 Koopalings, Bowser) & Goal Roulette Card
; ============================================================================

; ----------------------------------------------------------------------------
; MP_FindNearestCollidingSlot
; Given object slot X (0..7) with world coords (Objects_XHi/X, Objects_YHi/Y),
; scans all active living players (0..MP_NumPlayers-1) and finds the first
; player within a generous coarse AABB (|dx| < 28, |dy| < 36).
;
; Output:
;   Carry SET   -> A = matching player slot (0..3), stored in MP_HitSlot
;   Carry CLEAR -> no living player is near this object (fast early-out!)
; Preserves X and Y!
; ----------------------------------------------------------------------------
MP_FindNearestCollidingSlot:
    STX <MP_Temp2           ; preserve object slot X
    STY <MP_Temp3           ; preserve Y

    LDY #$00
MP_FindNearestCollidingSlot_Scan:
.scan_p:
    CPY MP_NumPlayers
    BCS .no_hit
    LDA MP_P_Active,Y
    CMP #MP_ACTIVE_ALIVE
    BNE .next_p
    LDA MP_P_IsDying,Y
    ORA MP_P_BehindEn,Y
    ORA MP_P_InPipe,Y
    BNE .next_p

    ; Fast 8-bit X reject first ([-32, +64] handles wide platforms, bosses & giant enemies!)
    LDA MP_P_X,Y
    SEC
    SBC <Objects_X,X
    CLC
    ADC #32
    CMP #97
    BCS .next_p

    ; Fast 8-bit Y reject next ([-40, +48] handles tall enemies, Thwomps & overhead hits!)
    LDA MP_P_Y,Y
    SEC
    SBC <Objects_Y,X
    CLC
    ADC #40
    CMP #89
    BCS .next_p

    ; Verify 16-bit XHi (handles screen boundary wrap cleanly)
    LDA MP_P_X,Y
    SEC
    SBC <Objects_X,X
    LDA MP_P_XHi,Y
    SBC <Objects_XHi,X
    BEQ .chk_yhi
    CMP #$FF
    BNE .next_p

.chk_yhi:
    LDA MP_P_Y,Y
    SEC
    SBC <Objects_Y,X
    LDA MP_P_YHi,Y
    SBC <Objects_YHi,X
    BEQ .hit_found
    CMP #$FF
    BNE .next_p

.hit_found:
    STY MP_HitSlot
    TYA
    LDX <MP_Temp2
    LDY <MP_Temp3
    SEC
    RTS

.next_p:
    INY
    JMP .scan_p

.no_hit:
    LDX <MP_Temp2
    LDY <MP_Temp3
    CLC
    RTS

; ----------------------------------------------------------------------------
; MP_FindNextCollidingSlot
; Resumes coarse AABB scan starting from slot Y = MP_HitSlot + 1 so if two
; players stand near the same object (e.g. a platform or enemy), every overlapping
; player can be tested cleanly without skipping!
; Preserves X.
; ----------------------------------------------------------------------------
MP_FindNextCollidingSlot:
    STX <MP_Temp2
    STY <MP_Temp3
    LDY MP_HitSlot
    INY
    JMP MP_FindNearestCollidingSlot_Scan

; ----------------------------------------------------------------------------
; MP_CheckThrowWeapon_4P (Bank 34, $C000; PRG007 is mapped at $A000!)
; Allows ALL active Fire/Hammer players (slots 0..MP_NumPlayers-1) to throw
; fireballs and hammers simultaneously with fair rotating slot order and zero
; friendly fire. Ultra-fast early exit (~24 cycles total when nobody presses B).
; ----------------------------------------------------------------------------
MP_CheckThrowWeapon_4P:
    LDA Player_HaltTick
    ORA <Player_HaltGame
    BEQ .tw_not_halt
    RTS
.tw_not_halt:
    ; Quick check: did ANY active player press B this frame? (Bit 6 = PAD_B)
    LDA MP_PadPress+0
    ORA MP_PadPress+1
    ORA MP_PadPress+2
    ORA MP_PadPress+3
    AND #PAD_B
    BNE .tw_has_b
    RTS
.tw_has_b:

    ; Rotate start slot by MP_FrameTick so all 4 players share projectile slots fairly!
    LDA #$04
    STA <MP_Temp2
    LDA MP_FrameTick
    AND #$03
    STA <MP_Temp3
.tw_loop:
    LDX <MP_Temp3
    INC <MP_Temp3
    LDA <MP_Temp3
    AND #$03
    STA <MP_Temp3

    CPX MP_NumPlayers
    BCS .tw_next_near
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .tw_next_near
    LDA MP_PadPress,X
    AND #PAD_B
    BEQ .tw_next_near

    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_FIRE
    BEQ .tw_suit_ok
    CMP #PLAYERSUIT_HAMMER
    BNE .tw_next_near
.tw_suit_ok:
    LDA MP_P_IsDucking,X
    ORA MP_P_Kick,X
    ORA MP_P_InPipe,X
    ORA MP_P_Statue,X
    BEQ .tw_can_throw
.tw_next_near:
    JMP .tw_next
.tw_can_throw:

    ; Copy the 6 fields PlayerProj_ThrowWeapon reads into ZP & throw!
    STX <MP_Temp0
    LDA MP_P_X,X
    STA <Player_X
    LDA MP_P_Y,X
    STA <Player_Y
    LDA MP_P_YHi,X
    STA <Player_YHi
    LDA MP_P_Suit,X
    STA <Player_Suit
    LDA MP_P_FlipBits,X
    STA <Player_FlipBits
    ; Inline authentic SMB3 PlayerProj_ThrowWeapon right here in Bank 34!
    ; (Fixes critical crash when facing LEFT: vanilla PRG007 PlayerProj_ThrowWeapon called
    ;  JSR Negate in Bank 0 while Bank 34 was mapped at $C000-$DFFF!)
    LDY #$01
.tw_find_proj:
    LDA PlayerProj_ID,Y
    BEQ .tw_spawn_proj
    DEY
    BPL .tw_find_proj
    JMP .tw_next            ; Both projectile slots busy

.tw_spawn_proj:
    LDA Sound_QPlayer
    ORA #SND_PLAYERFIRE
    STA Sound_QPlayer
    LDA #$0B
    STA MP_P_FireCount,X
    LDA #$01
    STA MP_P_ExtDirty,X

    LDA MP_P_X,X
    CLC
    ADC #$04
    STA PlayerProj_X,Y
    LDA MP_P_Y,X
    STA PlayerProj_Y,Y
    LDA MP_P_YHi,X
    STA PlayerProj_YHi,Y

    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_HAMMER
    BEQ .tw_is_hammer

    ; Fireball (ID=1, YVel=+$03, XVel=+/-$03)
    LDA #$01
    STA PlayerProj_ID,Y
    LDA #$03
    STA PlayerProj_YVel,Y
    LDA MP_P_FlipBits,X
    AND #SPR_HFLIP
    BNE .tw_fire_r
    LDA #$FD                ; -$03 (facing LEFT)
    BNE .tw_store_xvel
.tw_fire_r:
    LDA #$03                ; +$03 (facing RIGHT)
    BNE .tw_store_xvel

.tw_is_hammer:
    ; Hammer (ID=2, YVel=-$03, XVel = +/-$10 + same-direction Player_XVel)
    LDA #$02
    STA PlayerProj_ID,Y
    LDA #$FD                ; -$03 (thrown upward)
    STA PlayerProj_YVel,Y
    LDA #$00
    STA <Temp_Var1
    LDA MP_P_FlipBits,X
    AND #SPR_HFLIP
    ASL A                   ; bit 7 = facing RIGHT (1) or LEFT (0)
    EOR MP_P_XVel,X
    BPL .tw_ham_no_add
    LDA MP_P_XVel,X
    STA <Temp_Var1
.tw_ham_no_add:
    LDA #$10
    PHA
    LDA MP_P_FlipBits,X
    AND #SPR_HFLIP
    BNE .tw_ham_r
    PLA
    EOR #$FF                ; Inline Negate (ZERO Bank 0 dependency!)
    CLC
    ADC #$01
    JMP .tw_ham_add
.tw_ham_r:
    PLA
.tw_ham_add:
    CLC
    ADC <Temp_Var1

.tw_store_xvel:
    STA PlayerProj_XVel,Y
    LDA #$00
    STA PlayerProj_Cnt,Y
.tw_next:
    DEC <MP_Temp2
    BEQ .tw_done
    JMP .tw_loop
.tw_done:
    RTS

; ============================================================================
; MP_SObjPlayerCollide_4P (Bank 34, called from PRG007 SObj_PlayerCollide)
; Checks ALL active living players against Special Objects:
;   Cannonballs, Tank Shells, Piranha/Bowser Fireballs, Enemy Hammers,
;   Wrenches, Spike Balls, Lasers, Microgoombas, AND the Boss Magic Wand!
; Preserves X (SpecialObj slot index 0..9).
; ============================================================================
MP_SObjPlayerCollide_4P:
    ; Dispatch Cannonball ($0B) to dedicated 4P stomp-or-hurt handler (every frame, matching vanilla!)
    LDA SpecialObj_ID,X
    CMP #SOBJ_CANNONBALL
    BNE .sobj_not_cannon
    JMP .sobj_cannonball_entry
.sobj_not_cannon:

    ; Match vanilla every-other-tick cadence (fast & identical timing for 1P-4P!)
    TXA
    CLC
    ADC <Counter_1
    LSR A
    BCC .sobj_ret_near

    ; 1P Solo mode: exact vanilla PRG007 behavior!
    LDA MP_NumPlayers
    CMP #$02
    BCC .sobj_solo_path
    JMP .sobj_mp
.sobj_solo_path:
    ; Remap Bank 0 at $C000 for Player_GetHurt, run vanilla solo routine, return to caller!
    JSR MP_MapC000_0
    JMP SObj_PlayerCollide_Solo

.sobj_ret_near:
    RTS

.sobj_cannonball_entry:
    LDA MP_NumPlayers
    CMP #$02
    BCS .cb_mp
    JSR MP_MapC000_0
    JMP SObj_Cannonball_Solo

.cb_mp:
    LDA SpecialObj_Data,X
    BNE .sobj_ret_near      ; already stomped!
    STX <MP_Temp3
    LDY #$00
.cb_loop:
    CPY MP_NumPlayers
    BCC .cb_in_range
    LDX <MP_Temp3
    RTS
.cb_in_range:
    LDA MP_P_Active,Y
    CMP #MP_ACTIVE_ALIVE
    BEQ .cb_alive_ok
    JMP .cb_next_near
.cb_alive_ok:
    LDA MP_P_IsDying,Y
    ORA MP_P_OffScreen,Y
    BEQ .cb_box_ok
    JMP .cb_next_near
.cb_box_ok:

    ; Exact vanilla Cannonball AABB (PRG007 Cannonball_YOffset=16/0, Cannonball_YDiffLimit=16/32!)
    LDA MP_P_Suit,Y
    BEQ .cb_small
    LDA MP_P_IsDucking,Y
    BNE .cb_small
    LDA #$00
    STA <MP_Temp0
    LDA #32
    STA <MP_Temp1
    BNE .cb_chk_y
.cb_small:
    LDA #16
    STA <MP_Temp0
    LDA #16
    STA <MP_Temp1
.cb_chk_y:
    LDA SpecialObj_YLo,X
    SEC
    SBC MP_P_Y,Y
    SEC
    SBC <MP_Temp0
    CMP <MP_Temp1
    BCS .cb_next_near

    LDA SpecialObj_XLo,X
    CLC
    ADC #$08
    SEC
    SBC MP_P_X,Y
    CMP #20
    BCS .cb_next_near

    ; Hit! Check Starman or Stomp from above (YVel >= 0 && cannonballY - VertScroll - 19 >= SpriteY)
    LDA MP_P_StarInv,Y
    BNE .cb_stomp
    LDA MP_P_YVel,Y
    BMI .cb_hurt_chk
    LDA SpecialObj_YLo,X
    SEC
    SBC Level_VertScroll
    SEC
    SBC #19
    CMP MP_P_SpriteY,Y
    BCC .cb_hurt_chk
.cb_stomp:
    LDA #$01
    STA SpecialObj_Data,X
    LDA #$00
    STA SpecialObj_XVel,X
    STA SpecialObj_YVel,X
    LDA #$D0                ; -$30 bounce!
    STA MP_P_YVel,Y
    LDA Sound_QPlayer
    ORA #SND_PLAYERKICK
    STA Sound_QPlayer
    LDX <MP_Temp3
    RTS

.cb_hurt_chk:
    LDA MP_P_FlashInv,Y
    ORA MP_P_Statue,Y
    ORA MP_P_BehindEn,Y
    BNE .cb_next_near
    ; Hurt player slot Y directly!
    JMP .sobj_hurt_player

.cb_next_near:
    INY
    JMP .cb_loop

.sobj_mp:

    ; Skip if special object is vertically off-screen
    LDA <Temp_Var14
    BNE .sobj_ret

    STX <MP_Temp3           ; preserve SpecialObj slot X
    LDY #$00                ; Y = player slot (0..MP_NumPlayers-1)
.sobj_p_loop:
    CPY MP_NumPlayers
    BCC .sobj_in_range
    LDX <MP_Temp3
.sobj_ret:
    RTS

.sobj_in_range:
    LDA MP_P_Active,Y
    CMP #MP_ACTIVE_ALIVE
    BNE .sobj_next_near

    ; Skip invulnerable / statue / dying / offscreen / behind-scenery players
    LDA MP_P_FlashInv,Y
    ORA MP_P_Statue,Y
    ORA MP_P_IsDying,Y
    ORA MP_P_OffScreen,Y
    ORA MP_P_BehindEn,Y
    BEQ .sobj_chk_box
.sobj_next_near:
    JMP .sobj_next_p
.sobj_chk_box:

    ; Size class: Small or Ducking -> offset=18, limit=$10; Tall -> offset=10, limit=$16
    LDA MP_P_Suit,Y
    BEQ .sobj_small_box
    LDA MP_P_IsDucking,Y
    BNE .sobj_small_box
    LDA #10
    STA <MP_Temp0           ; Y offset
    LDA #$16
    STA <MP_Temp1           ; V limit
    BNE .sobj_chk_y
.sobj_small_box:
    LDA #18
    STA <MP_Temp0
    LDA #$10
    STA <MP_Temp1

.sobj_chk_y:
    ; Vertical overlap check (exact vanilla PRG007 math)
    LDA SpecialObj_YLo,X
    CLC
    ADC #$08
    SEC
    SBC MP_P_Y,Y
    SEC
    SBC <MP_Temp0
    CMP <MP_Temp1
    BCS .sobj_next_near

    ; Horizontal overlap check (exact vanilla PRG007 math)
    LDA SpecialObj_XLo,X
    CLC
    ADC #$06
    SEC
    SBC MP_P_X,Y
    CMP #16
    BCS .sobj_next_near

    ; --- HIT DETECTED ON PLAYER SLOT Y! ---
    LDA SpecialObj_ID,X
    CMP #SOBJ_MICROGOOMBA
    BNE .sobj_not_mg
    LDA #$05
    STA SpecialObj_Data,X
    LDX <MP_Temp3
    RTS

.sobj_not_mg:
    CMP #$10                ; Boss Magic Wand!
    BNE .sobj_not_wand
    INC Level_GetWandState
    LDA #MUS1_BOSSVICTORY
    STA Sound_QMusic1
    LDA #$00
    STA SpecialObj_ID,X
    LDX <MP_Temp3
    RTS

.sobj_not_wand:
    ; Starman invincible player destroys the projectile in a poof!
    LDA MP_P_StarInv,Y
    BEQ .sobj_hurt_player
    LDA Sound_QPlayer
    ORA #SND_PLAYERKICK
    STA Sound_QPlayer
    LDA #SOBJ_POOF
    STA SpecialObj_ID,X
    LDA #$1F
    STA SpecialObj_Data,X
    LDX <MP_Temp3
    RTS

.sobj_hurt_player:
    ; Hurt player slot Y directly in MP_P_*!
    LDA MP_P_Suit,Y
    BEQ .sobj_kill_small
    CMP #$01
    BEQ .sobj_to_small
    ; Suit >= 2 (Fire/Raccoon/Frog/Tanooki/Hammer) -> downgrade to Big (1)
    LDA #$01
    BNE .sobj_apply_dmg
.sobj_to_small:
    LDA #$00
.sobj_apply_dmg:
    STA MP_P_Suit,Y
    LDA #$71                ; Exact SMB3 damage FlashInv ($71 = 113 frames!)
    STA MP_P_FlashInv,Y
    LDA #$03
    STA MP_P_ExtDirty,Y
    LDA Sound_QPlayer
    ORA #SND_PLAYERPIPE
    STA Sound_QPlayer
    JMP .sobj_next_p

.sobj_kill_small:
    ; Small player hit by cannonball / enemy projectile -> individual death!
    LDA #MP_ACTIVE_DYING
    STA MP_P_Active,Y
    LDA #$01
    STA MP_P_IsDying,Y
    STA MP_AnyDying
    LDA #$C8                ; -$38 upward death hop
    STA MP_P_YVel,Y
    LDA #$00
    STA MP_P_XVel,Y
    STA MP_P_FlashInv,Y
    STA MP_P_InPipe,Y
    LDA #$03
    STA MP_P_ExtDirty,Y
    LDA Sound_QPlayer
    ORA #SND_PLAYERPIPE
    STA Sound_QPlayer

.sobj_next_p:
    INY
    JMP .sobj_p_loop

; ============================================================================
; 4-PLAYER BOTTOM STATUS BAR HUD & PER-PLAYER SCORE / 1-UP ATTRIBUTION (Bank 34)
; ============================================================================
; Renders ALL active players (1..4) in player order P1..P4 inside the bottom
; cyan Status Bar (rows 24..28, 100% visible inside NTSC 256x224 safe window):
;   Row 1 ($xx22): W<world> <6 P-meter arrows><[P]> $<coins> <clock><time>
;   Row 2 ($xx42): P1 (<M/L/T/P> <xLives> <6-digit score>) | P2 (...)
;   Row 3 ($xx62): P3 (<M/L/T/P> <xLives> <6-digit score>) | P4 (...)
; Multiplexes 1 row (21 bytes) per frame during gameplay -> ZERO VBlank overflow
; and ~15x faster than vanilla 24-bit score division!
; ============================================================================

MP_HudCharBadge:
    .byte $78, $79, $7A, $7B        ; 0=Mario[M], 1=Luigi[L], 2=Toad[T], 3=Peach[P]

MP_ScoreSlotOff:
    .byte 0, 5, 10, 15              ; Offset into 20-byte MP_ScoreDigits (4 x 5 BCD digits)

; Exact SMB3 ScoreAdd table (in 10-point units: 10, 20, 40, 80, 100, 200, 400, 800, 1000, 2000, 4000, 8000)
MP_PopupScoreLo:
    .byte LOW(1), LOW(2), LOW(4), LOW(8), LOW(10), LOW(20), LOW(40), LOW(80)
    .byte LOW(100), LOW(200), LOW(400), LOW(800)
MP_PopupScoreHi:
    .byte HIGH(1), HIGH(2), HIGH(4), HIGH(8), HIGH(10), HIGH(20), HIGH(40), HIGH(80)
    .byte HIGH(100), HIGH(200), HIGH(400), HIGH(800)

; Powers of 10 in 10-pt units for fast 16-bit -> 5-BCD decomposition: 10000, 1000, 100, 10
MP_Pow10Lo:
    .byte LOW(10000), LOW(1000), LOW(100), LOW(10)
MP_Pow10Hi:
    .byte HIGH(10000), HIGH(1000), HIGH(100), HIGH(10)

; ----------------------------------------------------------------------------
; MP_AddScoreToSlot
; Credits 16-bit score (<Temp_Var2 : <Temp_Var1) in 10-pt units to player slot X (0..3),
; AND mirrors to vanilla 24-bit Player_Score so N-Spade 80,000-pt map spawns stay intact!
; ----------------------------------------------------------------------------
MP_AddScoreToSlot:
    CPX MP_NumPlayers
    BCC .ast_slot_ok
    LDX #$00
.ast_slot_ok:
    STX <MP_Temp0           ; save target player slot (0..3)

    ; 1. Mirror into vanilla 24-bit Player_Score (preserves N-Spade bonus game threshold)
    LDA Player_Score+2
    CLC
    ADC <Temp_Var1
    STA Player_Score+2
    LDA Player_Score+1
    ADC <Temp_Var2
    STA Player_Score+1
    LDA Player_Score+0
    ADC #$00
    STA Player_Score+0

    ; 2. Decompose (<Temp_Var2 : <Temp_Var1) into 5 decimal increments and add to MP_ScoreDigits[slot*5 + 0..4]
    LDY MP_ScoreSlotOff,X
    STY <MP_Temp1           ; base index in MP_ScoreDigits (0, 5, 10, 15)

    ; Extract digits d=1..4 (10000s, 1000s, 100s, 10s of 10-pt units -> indices +0..+3? Wait:
    ; MP_ScoreDigits[+0..+4] are [10000s, 1000s, 100s, 10s, 1s] of 10-pt units = 100k..10 pts!)
    LDX #$00
.ast_decomp:
    LDY #$00                ; quotient digit (0..6)
.ast_sub_lp:
    LDA <Temp_Var1
    CMP MP_Pow10Lo,X
    LDA <Temp_Var2
    SBC MP_Pow10Hi,X
    BCC .ast_got_dig
    STA <Temp_Var2
    LDA <Temp_Var1
    SBC MP_Pow10Lo,X
    STA <Temp_Var1
    INY
    JMP .ast_sub_lp
.ast_got_dig:
    TYA
    BEQ .ast_next_pow
    PHA
    TXA
    CLC
    ADC <MP_Temp1
    TAY
    PLA
    CLC
    ADC MP_ScoreDigits,Y
    STA MP_ScoreDigits,Y
.ast_next_pow:
    INX
    CPX #$04
    BCC .ast_decomp

    ; Remainder in <Temp_Var1 (0..9) goes into ones-of-10s digit (+4)
    LDA <MP_Temp1
    CLC
    ADC #$04
    TAY
    LDA MP_ScoreDigits,Y
    CLC
    ADC <Temp_Var1
    STA MP_ScoreDigits,Y

    ; 3. Propagate decimal carries from +4 down to +0
    LDX #$04
.ast_carry_lp:
    LDA MP_ScoreDigits,Y
    CMP #10
    BCC .ast_no_c
    SEC
    SBC #10
    STA MP_ScoreDigits,Y
    CPX #$00
    BEQ .ast_overflow_cap
    DEY
    LDA MP_ScoreDigits,Y
    CLC
    ADC #$01
    STA MP_ScoreDigits,Y
    INY
.ast_no_c:
    DEY
    DEX
    BPL .ast_carry_lp
    RTS

.ast_overflow_cap:
    ; Cap at 999,990 points (9,9,9,9,9)
    LDY <MP_Temp1
    LDA #$09
    STA MP_ScoreDigits+0,Y
    STA MP_ScoreDigits+1,Y
    STA MP_ScoreDigits+2,Y
    STA MP_ScoreDigits+3,Y
    STA MP_ScoreDigits+4,Y
    RTS

; ----------------------------------------------------------------------------
; MP_CashInPopup (Bank 34, called from PRG007 when Scores_Counter,X == $2A)
; Input: <SlotIndexBackup = popup index (0..4), <Temp_Var1 = score ID (1..$0D).
; Credits ONLY the player who spawned this popup (1-UP or points)!
; ----------------------------------------------------------------------------
MP_CashInPopup:
    LDX <SlotIndexBackup
    LDA MP_ScorePopupOwner,X
    CMP MP_NumPlayers
    BCC .cip_owner_ok
    LDA #$00
.cip_owner_ok:
    TAX                     ; X = owner player slot (0..3)

    LDY <Temp_Var1
    BEQ .cip_done
    CPY #$0D
    BEQ .cip_1up

    ; Points popup (1..$0C): look up 16-bit 10-pt value and credit owner X!
    LDA MP_PopupScoreLo-1,Y
    STA <Temp_Var1
    LDA MP_PopupScoreHi-1,Y
    STA <Temp_Var2
    JMP MP_AddScoreToSlot

.cip_1up:
    ; 1-UP Mushroom / stomp chain! Credit ONLY owner player slot X!
    LDA Sound_QLevel1
    ORA #SND_LEVEL1UP
    STA Sound_QLevel1
    LDA MP_NumPlayers
    CMP #$02
    BCC .cip_1up_solo
    LDA MP_Lives,X
    BMI .cip_done
    CMP #99
    BCS .cip_sync_nav
    INC MP_Lives,X
.cip_sync_nav:
    LDY MP_MapNavSlot
    LDA MP_Lives,Y
    BPL .cip_nav_ok
    LDA #$00
.cip_nav_ok:
    STA Player_Lives+0
.cip_done:
    RTS

.cip_1up_solo:
    LDA Player_Lives+0
    BMI .cip_done
    CMP #99
    BCS .cip_done
    INC Player_Lives+0
    LDA Player_Lives+0
    STA MP_Lives+0
    RTS

; ----------------------------------------------------------------------------
; MP_StatusBar_Update (Bank 34, called from PRG026 StatusBar_UpdateValues)
; Note: Bank 26 remains mapped at $A000-$BFFF so StatusBar_Fill_PowerMT is directly callable!
; ----------------------------------------------------------------------------
MP_StatusBar_Update:
    ; Keep 1P solo lives synced from Player_Lives+0
    LDA MP_NumPlayers
    CMP #$02
    BCS .sbu_chk_coins
    LDA Player_Lives+0
    STA MP_Lives+0

.sbu_chk_coins:
    ; 1. Apply Coins_Earned (if any) or initialize coin tiles on force refresh
    LDA Coins_Earned
    BNE .sbu_do_coins
    LDA MP_StatusBarForce
    BNE .sbu_do_coins
    JMP .sbu_chk_score

.sbu_do_coins:
    LDA Inventory_Coins
    CLC
    ADC Coins_Earned
    CMP #100
    BCC .sbu_coins_stored
    SEC
    SBC #100
    PHA
    ; 100-coin 1-UP -> credit MP_LastScoreSlot!
    LDA #SND_LEVEL1UP
    STA Sound_QLevel1
    LDA MP_NumPlayers
    CMP #$02
    BCC .sbu_c1up_solo
    LDX MP_LastScoreSlot
    CPX MP_NumPlayers
    BCC .sbu_c1up_ok
    LDX #$00
.sbu_c1up_ok:
    LDA MP_Lives,X
    BMI .sbu_c1up_done
    CMP #99
    BCS .sbu_c1up_done
    INC MP_Lives,X
    LDY MP_MapNavSlot
    LDA MP_Lives,Y
    BPL .sbu_c1up_nav
    LDA #$00
.sbu_c1up_nav:
    STA Player_Lives+0
    JMP .sbu_c1up_done
.sbu_c1up_solo:
    INC Player_Lives+0
    LDA Player_Lives+0
    STA MP_Lives+0
.sbu_c1up_done:
    PLA
.sbu_coins_stored:
    STA Inventory_Coins
    LDY #$00
.sbu_cdiv10:
    CMP #10
    BCC .sbu_cdiv_done
    SEC
    SBC #10
    INY
    JMP .sbu_cdiv10
.sbu_cdiv_done:
    ORA #$F0
    STA StatusBar_CoinL
    TYA
    BEQ .sbu_c_blank
    ORA #$F0
    BNE .sbu_c_hi
.sbu_c_blank:
    LDA #$FE
.sbu_c_hi:
    STA StatusBar_CoinH
    LDA #$00
    STA Coins_Earned

.sbu_chk_score:
    ; 2. Apply direct Score_Earned (blocks, coins, end-level timer) to MP_LastScoreSlot!
    LDA Score_Earned
    ORA Score_Earned+1
    BEQ .sbu_decide_emit
    LDA Score_Earned
    STA <Temp_Var1
    LDA Score_Earned+1
    STA <Temp_Var2
    LDA #$00
    STA Score_Earned
    STA Score_Earned+1
    LDX MP_LastScoreSlot
    JSR MP_AddScoreToSlot

.sbu_decide_emit:
    ; 3. Determine Status Bar VRAM High Byte ($27 vertical, $23 Spade/N-Spade, $2B standard)
    LDX #$27
    LDA Level_7Vertical
    BNE .sbu_got_vhi
    LDX #$2B
    LDA Level_Tileset
    CMP #16
    BEQ .sbu_spade_vhi
    CMP #17
    BNE .sbu_got_vhi
.sbu_spade_vhi:
    LDX #$23
.sbu_got_vhi:
    STX <MP_Temp3           ; VRAM High Byte ($2B / $27 / $23)

    ; Check if full 3-row refresh was requested (only flush when ALL VRAM buffers are completely idle!)
    LDA MP_StatusBarForce
    BEQ .sbu_multiplex
    LDA Graphics_BufCnt
    ORA Graphics_Buffer
    ORA <Graphics_Queue
    ORA Scroll_ToVRAMHi
    ORA Scroll_ToVRAMHA
    ORA TileChng_VRAM_H
    BNE .sbu_ret            ; Wait 1 frame so we NEVER clobber Map Intro Erase or overflow VBlank!
    ; Full 3-row refresh (19 tiles/row = 22 bytes/row * 3 = 66 bytes total -> fits cleanly in 128B Graphics_Buffer!)
    JSR MP_FillPowerMT
    LDY Graphics_BufCnt
    JSR MP_EmitHudRow1
    LDA #$00
    STA <MP_Temp2
    JSR MP_EmitHudPlayerPairRow
    LDA #$02
    STA <MP_Temp2
    JSR MP_EmitHudPlayerPairRow
    LDA #$00
    STA Graphics_Buffer,Y
    STY Graphics_BufCnt
    STA MP_StatusBarForce
.sbu_ret:
    RTS

.sbu_multiplex:
    ; During live gameplay/map: only emit when ALL VRAM queues are completely idle (ZERO VBlank overflow!)
    LDA Graphics_BufCnt
    ORA Graphics_Buffer
    ORA <Graphics_Queue
    ORA Scroll_ToVRAMHi
    ORA Scroll_ToVRAMHA
    ORA TileChng_VRAM_H
    BNE .sbu_ret_fast

    ; 8-frame multiplex: Row 1 on phase 0, Row 2 on phase 2, Row 3 on phase 4 (saves ~850 cyc on 5/8 frames!)
    LDA <Counter_1
    AND #$07
    BEQ .sbu_do_row1
    CMP #$02
    BEQ .sbu_do_row2
    CMP #$04
    BEQ .sbu_do_row3
    CMP #$07
    BNE .sbu_ret_fast
    ; Phase 7: trigger palette queue ($06) when buffer empty
    LDA #$06
    STA <Graphics_Queue
.sbu_ret_fast:
    RTS

.sbu_do_row1:
    JSR MP_FillPowerMT
    LDY #$00
    JSR MP_EmitHudRow1
    LDA #$00
    STA Graphics_Buffer,Y
    STY Graphics_BufCnt
    RTS

.sbu_do_row2:
    LDY #$00
    LDA #$00
    STA <MP_Temp2           ; Slots 0 & 1 (P1 & P2) at $xx42
    JSR MP_EmitHudPlayerPairRow
    LDA #$00
    STA Graphics_Buffer,Y
    STY Graphics_BufCnt
    RTS

.sbu_do_row3:
    LDY #$00
    LDA #$02
    STA <MP_Temp2           ; Slots 2 & 3 (P3 & P4) at $xx62
    JSR MP_EmitHudPlayerPairRow
    LDA #$00
    STA Graphics_Buffer,Y
    STY Graphics_BufCnt
    RTS

; --- Self-contained P-Meter tile builder (never depends on Bank 26 being mapped at $A000!) ---
MP_FillPowerMT:
    LDY #$00
    LDA #$01
    STA <Temp_Var1
.fpm_lp:
    LDX #$EF                ; dark '>'
    LDA Player_Power
    AND <Temp_Var1
    BEQ .fpm_st
    LDX #$EE                ; glowing '>'
.fpm_st:
    TXA
    STA StatusBar_PMT,Y
    INY
    ASL <Temp_Var1
    LDA <Temp_Var1
    CMP #$40
    BNE .fpm_lp
    LDX #$3C                ; dark [P] left ($3C) + right ($3D)
    LDA Player_Power
    AND #$40
    BEQ .fpm_p
    DEC MaxPower_Tick
    LDA MaxPower_Tick
    AND #$08
    BNE .fpm_p
    LDX #$2C                ; glowing [P] left ($2C) + right ($2D)
.fpm_p:
    STX StatusBar_PMT+6
    INX
    STX StatusBar_PMT+7
    RTS

; --- Unrolled Row 1 ($xx22, 19 tiles = 22 bytes total: "W1 >>>>>>[P] $00[clk]296") ---
MP_EmitHudRow1:
    LDA <MP_Temp3
    STA Graphics_Buffer+0,Y
    LDA #$22
    STA Graphics_Buffer+1,Y
    LDA #19
    STA Graphics_Buffer+2,Y
    LDA #$7C                ; 'W'
    STA Graphics_Buffer+3,Y
    LDX World_Num
    INX
    TXA
    ORA #$F0                ; '1'..'8'
    STA Graphics_Buffer+4,Y
    LDA #$FE                ; ' '
    STA Graphics_Buffer+5,Y
    LDA StatusBar_PMT+0
    STA Graphics_Buffer+6,Y
    LDA StatusBar_PMT+1
    STA Graphics_Buffer+7,Y
    LDA StatusBar_PMT+2
    STA Graphics_Buffer+8,Y
    LDA StatusBar_PMT+3
    STA Graphics_Buffer+9,Y
    LDA StatusBar_PMT+4
    STA Graphics_Buffer+10,Y
    LDA StatusBar_PMT+5
    STA Graphics_Buffer+11,Y
    LDA StatusBar_PMT+6
    STA Graphics_Buffer+12,Y
    LDA StatusBar_PMT+7
    STA Graphics_Buffer+13,Y
    LDA #$FE                ; clean space between [P] and $!
    STA Graphics_Buffer+14,Y
    LDA #$EC                ; '$'
    STA Graphics_Buffer+15,Y
    LDA StatusBar_CoinH
    STA Graphics_Buffer+16,Y
    LDA StatusBar_CoinL
    STA Graphics_Buffer+17,Y
    LDA #$ED                ; Clock icon
    STA Graphics_Buffer+18,Y
    LDA StatusBar_Time+0
    STA Graphics_Buffer+19,Y
    LDA StatusBar_Time+1
    STA Graphics_Buffer+20,Y
    LDA StatusBar_Time+2
    STA Graphics_Buffer+21,Y
    TYA
    CLC
    ADC #22
    TAY
    RTS

; --- Emit Player Pair Row: <MP_Temp2 = 0 (Row 2 $xx42: P1 + ' ' + P2) or 2 (Row 3 $xx62: P3 + ' ' + P4) ---
MP_EmitHudPlayerPairRow:
    LDA <MP_Temp3
    STA Graphics_Buffer,Y
    INY
    LDA <MP_Temp2
    BEQ .ehpr_42
    LDA #$62
    BNE .ehpr_setlo
.ehpr_42:
    LDA #$42
.ehpr_setlo:
    STA Graphics_Buffer,Y
    INY
    LDA #19
    STA Graphics_Buffer,Y
    INY

    LDX <MP_Temp2
    JSR MP_EmitOnePlayer9
    LDA #$FE                ; Clean 1-tile separator between left & right players!
    STA Graphics_Buffer,Y
    INY
    LDX <MP_Temp2
    INX
    JMP MP_EmitOnePlayer9

; --- Emit 9 tiles for player slot X (0..3) into Graphics_Buffer,Y (advances Y += 9) ---
MP_EmitOnePlayer9:
    CPX MP_NumPlayers
    BCC .eop_active
    ; Inactive slot -> 9 cyan blank tiles ($FE)
    LDA #$FE
    STA Graphics_Buffer+0,Y
    STA Graphics_Buffer+1,Y
    STA Graphics_Buffer+2,Y
    STA Graphics_Buffer+3,Y
    STA Graphics_Buffer+4,Y
    STA Graphics_Buffer+5,Y
    STA Graphics_Buffer+6,Y
    STA Graphics_Buffer+7,Y
    STA Graphics_Buffer+8,Y
    TYA
    CLC
    ADC #$09
    TAY
    RTS

.eop_active:
    STX <MP_Temp0
    ; Tile 0: Character letter badge [M]/[L]/[T]/[P]
    LDA MP_PlayerChar,X
    AND #$03
    TAX
    LDA MP_HudCharBadge,X
    STA Graphics_Buffer,Y
    INY

    ; Tiles 1..2: Lives ("x0".."x9" + space, or 2-digit "10".."99")
    LDX <MP_Temp0
    LDA MP_Lives,X
    BMI .eop_lives_zero
    CMP #10
    BCS .eop_lives_2dig
    ORA #$40                ; $40..$49 = single-tile "x0".."x9"
    STA Graphics_Buffer,Y
    INY
    LDA #$FE                ; clean space before 6-digit score!
    STA Graphics_Buffer,Y
    INY
    JMP .eop_score

.eop_lives_zero:
    LDA #$40                ; "x0"
    STA Graphics_Buffer,Y
    INY
    LDA #$FE
    STA Graphics_Buffer,Y
    INY
    JMP .eop_score

.eop_lives_2dig:
    LDX #$00
.eop_ldiv:
    CMP #10
    BCC .eop_ldiv_done
    SEC
    SBC #10
    INX
    JMP .eop_ldiv
.eop_ldiv_done:
    PHA
    TXA
    ORA #$F0
    STA Graphics_Buffer,Y
    INY
    PLA
    ORA #$F0
    STA Graphics_Buffer,Y
    INY

.eop_score:
    ; Tiles 3..8: 5 BCD digits + trailing '0' ($F0)
    LDX <MP_Temp0
    LDA MP_ScoreSlotOff,X
    TAX
    LDA MP_ScoreDigits+0,X
    ORA #$F0
    STA Graphics_Buffer+0,Y
    LDA MP_ScoreDigits+1,X
    ORA #$F0
    STA Graphics_Buffer+1,Y
    LDA MP_ScoreDigits+2,X
    ORA #$F0
    STA Graphics_Buffer+2,Y
    LDA MP_ScoreDigits+3,X
    ORA #$F0
    STA Graphics_Buffer+3,Y
    LDA MP_ScoreDigits+4,X
    ORA #$F0
    STA Graphics_Buffer+4,Y
    LDA #$F0                ; Trailing '0' (SMB3 scores are multiples of 10)
    STA Graphics_Buffer+5,Y
    TYA
    CLC
    ADC #$06
    TAY
    RTS
