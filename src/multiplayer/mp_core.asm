; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 30 ($C000-$DFFF): Core 4-Player Engine, Four Score, Bind/Commit,
;                        Death/Respawn, Player-vs-Player Bounce, Coop Cameras
; ============================================================================

    .include "hardware/controllers.asm"

; ----------------------------------------------------------------------------
; MP_SlotBitMask: Bitmask table for slots 0..3
; ----------------------------------------------------------------------------
MP_SlotBitMask:
    .byte $01, $02, $04, $08

MP_ActiveMaskByCount:
    .byte $00, $01, $03, $07, $0F

; Staggered spawn X offsets relative to Level_XStarts (clamped inside screen)
MP_SpawnXOffsets:
    .byte $00, $10, $F0, $20

; ----------------------------------------------------------------------------
; MP_InitSession
; Called once at cold power-on reset (or new game from Title Screen).
; Sets default 1P Mario session (overridden by Title + Character Select menu).
; ----------------------------------------------------------------------------
MP_InitSession:
    LDA #$01
    STA MP_NumPlayers
    STA MP_ActiveMask
    LDA #$00
    STA MP_TitlePlayers
    STA MP_MapNavSlot
    STA MP_InvViewSlot
    STA MP_MapStarmanMask
    STA MP_MapPWingMask
    STA MP_LevelInitFlag
    STA MP_TeamCleared
    STA MP_InGameplay
    STA MP_MenuActive
    STA MP_DPCM_GlitchCnt
    STA MP_LastScoreSlot

    ; Clear all 4 players' 5-digit BCD scores ($79E8..$79FB) and force initial Status Bar refresh
    LDX #19
.clr_sc_bcd:
    STA MP_ScoreDigits,X
    DEX
    BPL .clr_sc_bcd
    LDA #$01
    STA MP_StatusBarForce

    ; Default distinct character assignment [Mario, Luigi, Toad, Peach]
    LDA #MP_CHAR_MARIO
    STA MP_PlayerChar+0
    LDA #MP_CHAR_LUIGI
    STA MP_PlayerChar+1
    LDA #MP_CHAR_TOAD
    STA MP_PlayerChar+2
    LDA #MP_CHAR_PEACH
    STA MP_PlayerChar+3

    ; Starting lives = 4 (displays as 4 extra lives = 5 total, matching vanilla SMB3)
    LDX #$03
.init_slots:
    LDA #$04
    STA MP_Lives,X
    LDA #$00
    STA MP_MapPower,X
    STA MP_Coins,X
    DEX
    BPL .init_slots

    ; Clear Cards (12B), Score (12B), P3/P4 Inventories (56B)
    LDA #$00
    LDX #23
.clr_cs:
    STA MP_Cards,X
    DEX
    BPL .clr_cs

    LDX #55
.clr_inv34:
    STA MP_InventoryP3,X
    DEX
    BPL .clr_inv34

    LDA #$A5
    STA MP_SessionMagic
    RTS

; ----------------------------------------------------------------------------
; MP_Level_InitPlayers
; Called immediately after vanilla Level_Initialize initializes Player 1's
; world coordinates, scroll, and level state.
; Populates all active players (0..MP_NumPlayers-1) in SoA with staggered
; spawn positions, individual suits, and clears per-level MP state.
; ----------------------------------------------------------------------------
MP_Level_InitPlayers:
    ; Ensure session magic valid (in case of direct savestate/reset)
    LDA MP_SessionMagic
    CMP #$A5
    BEQ .session_ok
    JSR MP_InitSession
.session_ok:
    ; Clear transient gameplay MP state ($0429-$0460, $0400-$041A)
    LDA #$00
    LDX #($60 - $29)
.clr_d:
    STA MP_P_PredYLo,X
    DEX
    BPL .clr_d

    LDX #$1A
.clr_e:
    STA MP_P_PrevYHi,X
    DEX
    BPL .clr_e

    ; Clear Block C ($0463-$04CE)
    LDX #($CE - $63)
.clr_c:
    STA MP_P_TailAttack,X
    DEX
    BPL .clr_c

    ; Clear Block A ($7A73-$7ADE) and Block B ($7BD0-$7C1F)
    LDX #($DE - $73)
.clr_a:
    STA MP_P_XHi,X
    DEX
    BPL .clr_a

    LDX #($1F)
.clr_b1:
    STA MP_P_SwimCnt,X
    DEX
    BPL .clr_b1
    LDX #($2F)
.clr_b2:
    STA MP_P_SwimCnt+$20,X
    DEX
    BPL .clr_b2

    ; Initialize object/projectile/transition ownership to $FF (unowned)
    LDA #$FF
    LDX #$07
.clr_own:
    STA MP_ObjectOwner,X
    DEX
    BPL .clr_own
    STA MP_ProjOwner+0
    STA MP_ProjOwner+1
    STA MP_TransitionOwner

    LDA #$00
    STA MP_TeamCleared
    STA MP_LevelFrame
    STA MP_AnyDying

    ; Save base spawn X/Y set by vanilla Level_Initialize
    LDA <Player_XHi
    STA <MP_Temp0
    LDA <Player_X
    STA <MP_Temp1
    LDA <Player_YHi
    STA <MP_Temp2
    LDA <Player_Y
    STA <MP_Temp3

    ; Populate slots 0..3
    LDX #$00
.init_p_loop:
    CPX MP_NumPlayers
    BCC .slot_in_range
    JMP .slot_inactive
.slot_in_range:
    ; Check if player has lives (or slot 0 always starts alive if team entered)
    LDA MP_Lives,X
    BPL .slot_alive_init
    JMP .slot_out
.slot_alive_init:

    LDA #MP_ACTIVE_ALIVE
    STA MP_P_Active,X

    ; Restore individual suit from persistent MP_MapPower[X]
    LDA MP_MapPower,X
    CMP #$07
    BCC .suit_ok
    LDA #$01                ; Judgem's Cloud / P-Wing map power -> Super/Raccoon handled below
.suit_ok:
    STA MP_P_Suit,X

    ; Apply Map P-Wing if activated from Reserve (applies to ALL active living players!)
    LDA MP_MapPWingMask
    AND MP_SlotBitMask,X
    BNE .give_pwing
    LDA Player_FlyTime
    CMP #$FF
    BNE .no_pwing
.give_pwing:
    LDA #PLAYERSUIT_RACCOON
    STA MP_P_Suit,X
    STA MP_MapPower,X
    LDA #$FF
    STA MP_P_FlyTime,X
    LDA #$7F
    STA MP_P_Power,X
    LDA #$03
    STA MP_P_ExtDirty,X
.no_pwing:
    ; Apply Map Starman if activated from Reserve (applies to ALL active living players!)
    LDA MP_MapStarmanMask
    AND MP_SlotBitMask,X
    BNE .give_star
    LDA Player_StarInv
    BEQ .no_star
.give_star:
    LDA #$E0
    STA MP_P_StarInv,X
    LDA #$03
    STA MP_P_ExtDirty,X
.no_star:

    ; Compute staggered X position around base spawn X (staying safely onscreen!)
    ; For 1P mode, offset is 0 (bit-identical to vanilla SMB3!)
    LDA MP_NumPlayers
    CMP #$02
    BCC .exact_base_x

    ; Check if spawning near right edge (baseX >= $C0) -> shift left instead of right
    LDA <MP_Temp1
    CMP #$C0
    BCS .spawn_leftward

    ; Stagger right: compact slot * 4 (0, 4, 8, 12) in Airships/Tanks (Tileset 10) so no player
    ; spawns inside raised wooden ship hulls, slot * 8 in Fortresses (Tileset 2), slot * 12 in open levels!
    TXA
    ASL A
    ASL A                   ; slot * 4
    STA <Temp_Var1
    LDY Level_Tileset
    CPY #10
    BEQ .got_stagger_r      ; Airship/Tank: ultra-compact 0, 4, 8, 12 on safe deck!
    ASL A                   ; slot * 8
    CPY #$02
    BEQ .got_stagger_r
    CLC
    ADC <Temp_Var1          ; slot * 12
.got_stagger_r:
    CLC
    ADC <MP_Temp1
    STA MP_P_X,X
    LDA <MP_Temp0
    ADC #$00
    STA MP_P_XHi,X
    JMP .set_y

.spawn_leftward:
    ; Stagger left: baseX - slot * 12
    TXA
    ASL A
    ASL A
    STA <Temp_Var1
    ASL A
    CLC
    ADC <Temp_Var1          ; slot * 12
    STA <Temp_Var1
    LDA <MP_Temp1
    SEC
    SBC <Temp_Var1
    STA MP_P_X,X
    LDA <MP_Temp0
    SBC #$00
    STA MP_P_XHi,X
    JMP .set_y

.exact_base_x:
    LDA <MP_Temp1
    STA MP_P_X,X
    LDA <MP_Temp0
    STA MP_P_XHi,X

.set_y:
    LDA <MP_Temp3
    STA MP_P_Y,X
    STA MP_P_PrevYLo,X
    LDA <MP_Temp2
    STA MP_P_YHi,X
    STA MP_P_PrevYHi,X

    LDA <Player_FlipBits
    STA MP_P_FlipBits,X
    LDA <Player_Frame
    STA MP_P_Frame,X
    LDA Player_Slide
    STA MP_P_Slide,X
    LDA Level_PipeMove
    STA MP_P_PipeMove,X
    LDA Event_Countdown
    STA MP_P_EventCnt,X
    LDA Player_InPipe
    STA MP_P_InPipe,X

    ; Compute initial screen coordinates
    LDA MP_P_X,X
    SEC
    SBC <Horz_Scroll
    STA MP_P_SpriteX,X
    LDA MP_P_Y,X
    SEC
    SBC Level_VertScroll
    STA MP_P_SpriteY,X
    LDA #$01
    STA MP_P_ExtDirty,X
    JMP .next_slot

.slot_out:
    LDA #MP_ACTIVE_OUT
    STA MP_P_Active,X
    LDA #$01
    STA MP_P_ExtDirty,X
    JMP .next_slot

.slot_inactive:
    LDA #MP_ACTIVE_NONE
    STA MP_P_Active,X

.next_slot:
    INX
    CPX #$04
    BCS .init_loop_done
    JMP .init_p_loop
.init_loop_done:

    ; Sync slot 0 back to active ZP player window
    LDA #$00
    STA <MP_CurrentSlot
    LDX #$00
    JSR MP_BindPlayer

    ; Clear one-shot map power flags once entered real level (preserve across Airship intro!)
    LDA Level_Objects+1
    CMP #OBJ_AIRSHIPANCHOR
    BEQ .keep_map_buffs
    CMP #OBJ_TOADANDKING
    BEQ .keep_map_buffs
    LDA #$00
    STA MP_MapStarmanMask
    STA MP_MapPWingMask
    LDA Map_Power_Disp
    CMP #$08
    BNE .keep_map_buffs
    LDA #$03
    STA Map_Power_Disp
.keep_map_buffs:
    LDA #$01
    STA MP_StatusBarForce
    STA MP_PrevHadExt
    STA MP_LevelInitFlag
    STA MP_InGameplay
    RTS

; ----------------------------------------------------------------------------
; MP_BindPlayer (OPTIMIZED Hot Core + Lazy Extended Block)
; Loads player slot X (0..3) from SoA into SMB3's ZP/RAM active player window.
; Hot core copies 26 always-active physics fields (~210 cyc).
; Extended block (38 rare/suit/water/pipe/timer fields) ONLY runs if
; MP_P_ExtDirty[X] != 0; if previous slot had extended state and current does
; not, clears the volatile extended ZP/RAM window cleanly (ZERO state bleed!).
; Preserves X.
; ----------------------------------------------------------------------------
MP_BindPlayer:
    LDA MP_P_SpriteX,X
    STA <Player_SpriteX
    LDA MP_P_SpriteY,X
    STA <Player_SpriteY
    LDA MP_P_OffScreen,X
    STA Player_OffScreen
    LDA MP_P_AboveTop,X
    STA Player_AboveTop
MP_BindPlayer_Phys:
    STX <MP_CurrentSlot

    ; Controller inputs for this player slot!
    LDA MP_PadHeld,X
    STA <Pad_Holding
    LDA MP_PadPress,X
    STA <Pad_Input

    ; --- HOT CORE (always bound, ~175 cycles) ---
    LDA MP_P_XHi,X
    STA <Player_XHi
    LDA MP_P_X,X
    STA <Player_X
    LDA MP_P_XVelFrac,X
    STA Player_XVelFrac
    LDA MP_P_YHi,X
    STA <Player_YHi
    LDA MP_P_Y,X
    STA <Player_Y
    LDA MP_P_YVelFrac,X
    STA Player_YVelFrac
    LDA MP_P_XVel,X
    STA <Player_XVel
    LDA MP_P_YVel,X
    STA <Player_YVel
    LDA MP_P_Suit,X
    STA <Player_Suit
    LDA MP_P_Frame,X
    STA <Player_Frame
    LDA MP_P_FlipBits,X
    STA <Player_FlipBits
    LDA MP_P_WalkAnimTicks,X
    STA Player_WalkAnimTicks
    LDA MP_P_InAir,X
    STA <Player_InAir
    LDA MP_P_IsDucking,X
    STA Player_IsDucking
    LDA MP_P_IsHolding,X
    STA Player_IsHolding
    LDA MP_P_IsHoldingOld,X
    STA Player_ISHolding_OLD
    LDA MP_P_RunFlag,X
    STA Player_RunFlag
    LDA MP_P_Power,X
    STA Player_Power
    LDA MP_P_PMeterCnt,X
    STA Player_PMeterCnt
    LDA MP_P_AllowAirJump,X
    STA Player_AllowAirJump
    LDA Level_SlopeEn
    BEQ .bind_no_slope
    LDA MP_P_Slopes,X
    STA <Player_Slopes
    LDA MP_P_NoSlopeStick,X
    STA Player_NoSlopeStick
.bind_no_slope:

    ; --- LAZY 2-TIER EXTENDED BLOCK (bit 0 = fast combat/flight timers, bit 1 = rare level states) ---
    LDA MP_P_ExtDirty,X
    BNE .bind_ext_dispatch
    LDA MP_PrevHadExt
    BNE .clear_ext_zp
    RTS                     ; Fast exit: neither previous nor current slot has extended state!

.bind_ext_dispatch:
    CMP #$01
    BEQ .bind_tier1_only
    JMP .bind_ext

.bind_tier1_only:
    ; Tier 1 ONLY (17 bytes: Combat/Flight/Water/Slope/Ice timers -> ~145 cyc vs 360!)
    LDA MP_PrevHadExt
    AND #$02
    BEQ .bt1_copy
    JSR .clear_tier2_only
.bt1_copy:
    LDA #$01
    STA MP_PrevHadExt
    LDA MP_P_QueueSuit,X
    STA Player_QueueSuit
    LDA MP_P_FlyTime,X
    STA Player_FlyTime
    LDA MP_P_WagCount,X
    STA <Player_WagCount
    LDA MP_P_TailCount,X
    STA Player_TailCount
    LDA MP_P_TailAttack,X
    STA Player_TailAttack
    LDA MP_P_FireCount,X
    STA Player_FireCount
    LDA MP_P_Kick,X
    STA Player_Kick
    LDA MP_P_FlashInv,X
    STA Player_FlashInv
    LDA MP_P_StarInv,X
    STA Player_StarInv
    LDA MP_P_StarOff,X
    STA Player_StarOff
    LDA MP_P_InWater,X
    STA Player_InWater
    LDA MP_P_SwimCnt,X
    STA Player_SwimCnt
    LDA MP_P_Slide,X
    STA Player_Slide
    LDA MP_P_SlideRate,X
    STA Player_SlideRate
    LDA MP_P_UphillFlag,X
    STA Player_UphillFlag
    LDA MP_P_UphillSpdIdx,X
    STA Player_UphillSpeedIdx
    LDA MP_P_Slippery,X
    STA Player_Slippery
    RTS

.clear_ext_zp:
    ; Clear Tier 1 always, and Tier 2 only if MP_PrevHadExt bit 1 was set!
    LDA #$00
    STA Player_QueueSuit
    STA Player_FlyTime
    STA <Player_WagCount
    STA Player_TailCount
    STA Player_TailAttack
    STA Player_FireCount
    STA Player_Kick
    STA Player_FlashInv
    STA Player_StarInv
    STA Player_StarOff
    STA Player_InWater
    STA Player_SwimCnt
    STA Player_Slide
    STA Player_SlideRate
    STA Player_UphillFlag
    STA Player_UphillSpeedIdx
    STA Player_Slippery
    LDA MP_PrevHadExt
    AND #$02
    BEQ .clr_done_t1
    JSR .clear_tier2_only
.clr_done_t1:
    LDA #$00
    STA MP_PrevHadExt
    RTS

.clear_tier2_only:
    LDA #$00
    STA Player_IsClimbing
    STA Player_mGoomba
    STA Player_SandSink
    STA Player_LowClearance
    STA Player_Behind_En
    STA Player_Behind
    STA Player_Kuribo
    STA Player_KuriboDir
    STA Player_Statue
    STA Player_PipeFace
    STA Player_InPipe
    STA Player_WhiteBlkCnt
    STA FloatLevel_PlayerWaterStat
    STA Player_Flip
    STA Player_Grow
    STA Player_SuitLost
    STA <Player_IsDying
    STA Player_EndLevel
    STA Player_VibeDisable
    STA Player_TwisterSpin
    STA Event_Countdown
    STA Level_PipeMove
    STA <Player_HaltGame
    RTS

.bind_ext:
    LDA #$03
    STA MP_PrevHadExt
    LDA MP_P_QueueSuit,X
    STA Player_QueueSuit
    LDA MP_P_IsClimbing,X
    STA Player_IsClimbing
    LDA MP_P_InWater,X
    STA Player_InWater
    LDA MP_P_SwimCnt,X
    STA Player_SwimCnt
    LDA MP_P_Slide,X
    STA Player_Slide
    LDA MP_P_SlideRate,X
    STA Player_SlideRate
    LDA MP_P_UphillFlag,X
    STA Player_UphillFlag
    LDA MP_P_UphillSpdIdx,X
    STA Player_UphillSpeedIdx
    LDA MP_P_mGoomba,X
    STA Player_mGoomba
    LDA MP_P_Slippery,X
    STA Player_Slippery
    LDA MP_P_SandSink,X
    STA Player_SandSink
    LDA MP_P_LowClearance,X
    STA Player_LowClearance
    LDA MP_P_BehindEn,X
    STA Player_Behind_En
    LDA MP_P_Behind,X
    STA Player_Behind
    LDA MP_P_Kuribo,X
    STA Player_Kuribo
    LDA MP_P_KuriboDir,X
    STA Player_KuriboDir
    LDA MP_P_Statue,X
    STA Player_Statue
    LDA MP_P_FlyTime,X
    STA Player_FlyTime
    LDA MP_P_WagCount,X
    STA <Player_WagCount
    LDA MP_P_TailCount,X
    STA Player_TailCount
    LDA MP_P_TailAttack,X
    STA Player_TailAttack
    LDA MP_P_FireCount,X
    STA Player_FireCount
    LDA MP_P_Kick,X
    STA Player_Kick
    LDA MP_P_PipeFace,X
    STA Player_PipeFace
    LDA MP_P_InPipe,X
    STA Player_InPipe
    LDA MP_P_WhiteBlkCnt,X
    STA Player_WhiteBlkCnt
    LDA MP_P_FloatWater,X
    STA FloatLevel_PlayerWaterStat
    LDA MP_P_Flip,X
    STA Player_Flip
    LDA MP_P_Grow,X
    STA Player_Grow
    LDA MP_P_FlashInv,X
    STA Player_FlashInv
    LDA MP_P_StarInv,X
    STA Player_StarInv
    LDA MP_P_StarOff,X
    STA Player_StarOff
    LDA MP_P_SuitLost,X
    STA Player_SuitLost
    LDA MP_P_IsDying,X
    STA <Player_IsDying
    LDA MP_P_EndLevel,X
    STA Player_EndLevel
    LDA MP_P_VibeDisable,X
    STA Player_VibeDisable
    LDA MP_P_TwisterSpin,X
    STA Player_TwisterSpin
    LDA MP_P_EventCnt,X
    STA Event_Countdown
    LDA MP_P_PipeMove,X
    STA Level_PipeMove
    LDA MP_P_HaltGame,X
    STA <Player_HaltGame
    RTS

; ----------------------------------------------------------------------------
; MP_CommitPlayer (OPTIMIZED Hot Core + Lazy Extended Block)
; Saves SMB3's ZP/RAM active player window back into SoA slot X (0..3).
; Preserves X.
; ----------------------------------------------------------------------------
MP_CommitPlayer:
    ; --- HOT CORE ---
    LDA <Player_XHi
    STA MP_P_XHi,X
    LDA <Player_X
    STA MP_P_X,X
    LDA Player_XVelFrac
    STA MP_P_XVelFrac,X
    LDA <Player_YHi
    STA MP_P_YHi,X
    LDA <Player_Y
    STA MP_P_Y,X
    LDA Player_YVelFrac
    STA MP_P_YVelFrac,X
    LDA <Player_XVel
    STA MP_P_XVel,X
    LDA <Player_YVel
    STA MP_P_YVel,X
    LDA #$00
    STA MP_P_XVelAdj,X
    STA Player_XVelAdj
    LDA <Player_Suit
    STA MP_P_Suit,X
    LDA <Player_Frame
    STA MP_P_Frame,X
    LDA <Player_FlipBits
    STA MP_P_FlipBits,X
    LDA Player_WalkAnimTicks
    STA MP_P_WalkAnimTicks,X
    LDA <Player_InAir
    STA MP_P_InAir,X
    LDA Player_IsDucking
    STA MP_P_IsDucking,X
    LDA Player_IsHolding
    STA MP_P_IsHolding,X
    LDA Player_ISHolding_OLD
    STA MP_P_IsHoldingOld,X
    LDA Player_RunFlag
    STA MP_P_RunFlag,X
    LDA Player_Power
    STA MP_P_Power,X
    LDA Player_PMeterCnt
    STA MP_P_PMeterCnt,X
    LDA Player_AllowAirJump
    STA MP_P_AllowAirJump,X
    LDA Level_SlopeEn
    BEQ .com_no_slope
    LDA <Player_Slopes
    STA MP_P_Slopes,X
    LDA Player_NoSlopeStick
    STA MP_P_NoSlopeStick,X
.com_no_slope:

    ; Fast 2-tier extended state detection!
    ; Bit 0 ($01) = Tier 1 (Fly/Wag/Tail/Fire/Kick/FlashInv/Star/QueueSuit -> ~100 cyc!)
    ; Bit 1 ($02) = Tier 2 (rare level/pipe/water/slide/hurt/dying states)
    LDA MP_P_ExtDirty,X
    CMP #$02
    BCS .commit_full_jmp
    ; Check whether any Tier 2 state newly became active during this tick
    LDA Player_IsClimbing
    ORA Player_SandSink
    ORA Player_Behind
    ORA Player_Kuribo
    ORA Player_InPipe
    ORA Player_Grow
    ORA Player_SuitLost
    ORA <Player_IsDying
    ORA Player_EndLevel
    ORA Level_PipeMove
    ORA Event_Countdown
    BNE .commit_full_jmp
    LDA <Player_Suit
    CMP #PLAYERSUIT_TANOOKI
    BNE .no_new_statue
    LDA Player_Statue
    BNE .commit_full_jmp
.no_new_statue:

    ; Tier 2 is 100% clean! Check Tier 1 (17 bytes: Combat/Flight/Water/Slope/Ice!)
    LDA MP_P_ExtDirty,X
    BNE .commit_tier1
    LDA Player_QueueSuit
    ORA Player_Kick
    ORA Player_FlashInv
    ORA Player_StarInv
    ORA Player_InWater
    ORA Player_Slippery
    BNE .commit_tier1
    LDA <Player_Suit
    CMP #PLAYERSUIT_FIRE
    BCC .chk_t1_slope
    LDA Player_FlyTime
    ORA <Player_WagCount
    ORA Player_TailAttack
    ORA Player_FireCount
    BNE .commit_tier1
.chk_t1_slope:
    LDA Level_SlopeEn
    BEQ .t1_fast_rts
    LDA Player_Slide
    ORA Player_UphillFlag
    BNE .commit_tier1
.t1_fast_rts:
    RTS

.commit_full_jmp:
    JMP .commit_ext

.commit_tier1:
    LDA Player_QueueSuit
    STA MP_P_QueueSuit,X
    LDA Player_FlyTime
    STA MP_P_FlyTime,X
    LDA <Player_WagCount
    STA MP_P_WagCount,X
    LDA Player_TailCount
    STA MP_P_TailCount,X
    LDA Player_TailAttack
    STA MP_P_TailAttack,X
    LDA Player_FireCount
    STA MP_P_FireCount,X
    LDA Player_Kick
    STA MP_P_Kick,X
    LDA Player_FlashInv
    STA MP_P_FlashInv,X
    LDA Player_StarInv
    STA MP_P_StarInv,X
    LDA Player_StarOff
    STA MP_P_StarOff,X
    LDA Player_InWater
    STA MP_P_InWater,X
    LDA Player_SwimCnt
    STA MP_P_SwimCnt,X
    LDA Player_Slide
    STA MP_P_Slide,X
    LDA Player_SlideRate
    STA MP_P_SlideRate,X
    LDA Player_UphillFlag
    STA MP_P_UphillFlag,X
    LDA Player_UphillSpeedIdx
    STA MP_P_UphillSpdIdx,X
    LDA Player_Slippery
    STA MP_P_Slippery,X
    ; Re-check if Tier 1 is now clean
    LDA Player_QueueSuit
    ORA Player_FlyTime
    ORA <Player_WagCount
    ORA Player_TailCount
    ORA Player_TailAttack
    ORA Player_FireCount
    ORA Player_Kick
    ORA Player_FlashInv
    ORA Player_StarInv
    ORA Player_StarOff
    ORA Player_InWater
    ORA Player_SwimCnt
    ORA Player_Slide
    ORA Player_UphillFlag
    ORA Player_Slippery
    BEQ .t1_clean
    LDA #$01
    STA MP_P_ExtDirty,X
    STA MP_PrevHadExt
    RTS
.t1_clean:
    STA MP_P_ExtDirty,X
    STA MP_PrevHadExt
    RTS

.commit_ext:
    LDA #$03
    STA MP_PrevHadExt
    ; Save all extended fields & check if slot can return to clean next frame
    LDA Player_QueueSuit
    STA MP_P_QueueSuit,X
    LDA Player_IsClimbing
    STA MP_P_IsClimbing,X
    LDA Player_InWater
    STA MP_P_InWater,X
    LDA Player_SwimCnt
    STA MP_P_SwimCnt,X
    LDA Player_Slide
    STA MP_P_Slide,X
    LDA Player_SlideRate
    STA MP_P_SlideRate,X
    LDA Player_UphillFlag
    STA MP_P_UphillFlag,X
    LDA Player_UphillSpeedIdx
    STA MP_P_UphillSpdIdx,X
    LDA Player_mGoomba
    STA MP_P_mGoomba,X
    LDA Player_Slippery
    STA MP_P_Slippery,X
    LDA Player_SandSink
    STA MP_P_SandSink,X
    LDA Player_LowClearance
    STA MP_P_LowClearance,X
    LDA Player_Behind_En
    STA MP_P_BehindEn,X
    LDA Player_Behind
    STA MP_P_Behind,X
    LDA Player_Kuribo
    STA MP_P_Kuribo,X
    LDA Player_KuriboDir
    STA MP_P_KuriboDir,X
    LDA Player_Statue
    STA MP_P_Statue,X
    LDA Player_FlyTime
    STA MP_P_FlyTime,X
    LDA <Player_WagCount
    STA MP_P_WagCount,X
    LDA Player_TailCount
    STA MP_P_TailCount,X
    LDA Player_TailAttack
    STA MP_P_TailAttack,X
    LDA Player_FireCount
    STA MP_P_FireCount,X
    LDA Player_Kick
    STA MP_P_Kick,X
    LDA Player_PipeFace
    STA MP_P_PipeFace,X
    LDA Player_InPipe
    STA MP_P_InPipe,X
    LDA Player_WhiteBlkCnt
    STA MP_P_WhiteBlkCnt,X
    LDA FloatLevel_PlayerWaterStat
    STA MP_P_FloatWater,X
    LDA Player_Flip
    STA MP_P_Flip,X
    LDA Player_Grow
    STA MP_P_Grow,X
    LDA Player_FlashInv
    STA MP_P_FlashInv,X
    LDA Player_StarInv
    STA MP_P_StarInv,X
    LDA Player_StarOff
    STA MP_P_StarOff,X
    LDA Player_SuitLost
    STA MP_P_SuitLost,X
    LDA <Player_IsDying
    STA MP_P_IsDying,X
    LDA Player_EndLevel
    STA MP_P_EndLevel,X
    LDA Player_VibeDisable
    STA MP_P_VibeDisable,X
    LDA Player_TwisterSpin
    STA MP_P_TwisterSpin,X
    LDA Event_Countdown
    STA MP_P_EventCnt,X
    LDA Level_PipeMove
    STA MP_P_PipeMove,X
    LDA <Player_HaltGame
    STA MP_P_HaltGame,X

    ; Fast-exit: if any primary Tier-2 flag is active (dying/hurt/grow/suitlost/pipe), keep ExtDirty=3 (~120 cyc saved!)
    LDA <Player_IsDying
    ORA Player_FlashInv
    ORA Player_Grow
    ORA Player_SuitLost
    ORA Player_InPipe
    BNE .keep_ext3
    ; Re-evaluate whether slot still needs ExtDirty next frame
    LDA Player_QueueSuit
    ORA Player_IsClimbing
    ORA Player_InWater
    ORA Player_Slide
    ORA Player_UphillFlag
    ORA Player_mGoomba
    ORA Player_Slippery
    ORA Player_SandSink
    ORA Player_Behind
    ORA Player_Behind_En
    ORA Player_Kuribo
    ORA Player_Statue
    ORA Player_FlyTime
    ORA <Player_WagCount
    ORA Player_TailCount
    ORA Player_TailAttack
    ORA Player_FireCount
    ORA Player_Kick
    ORA Player_WhiteBlkCnt
    ORA FloatLevel_PlayerWaterStat
    ORA Player_Flip
    ORA Player_StarInv
    ORA Player_StarOff
    ORA Player_EndLevel
    ORA Player_TwisterSpin
    ORA Event_Countdown
    ORA Level_PipeMove
    ORA <Player_HaltGame
    BEQ .ext_now_clean
.keep_ext3:
    LDA #$03
    STA MP_P_ExtDirty,X
    STA MP_PrevHadExt
    RTS
.ext_now_clean:
    STA MP_P_ExtDirty,X
    STA MP_PrevHadExt
    RTS

; ----------------------------------------------------------------------------
; MP_CommitAfterHit / MP_BindHeldOwner / MP_CommitAfterHeld (Bank 30)
; Offloads object ownership bookkeeping from fixed Bank 63 with zero extra swaps.
; ----------------------------------------------------------------------------
MP_CommitAfterHit:
    LDA #$00
    STA MP_ObjHitDirty
    LDX <SlotIndexBackup
    LDA Objects_State,X
    CMP #OBJSTATE_HELD
    BNE .cah_chk_die
    ; Unconditionally assign shell ownership to MP_HitSlot (even if a prior shell died/woke in this slot!)
    LDA MP_HitSlot
    STA MP_ObjectOwner,X
    LDA #$01
    STA Player_IsHolding
    STA Player_ISHolding_OLD
.cah_chk_die:
    ; If a player died while teammates are still alive, keep stage BGM playing!
    LDA <Player_IsDying
    BEQ .cah_commit
    LDA MP_AliveCount
    CMP #$02
    BCC .cah_commit
    LDA Sound_QMusic1
    AND #($FF ^ MUS1_PLAYERDEATH)
    STA Sound_QMusic1
    LDA Sound_QPlayer
    ORA #SND_PLAYERPIPE
    STA Sound_QPlayer
.cah_commit:
    LDX MP_HitSlot
    STX MP_LastScoreSlot
    JSR MP_CommitPlayer
    ; Clear volatile halt/dying flags in ZP so remaining objects this frame never freeze,
    ; and invalidate MP_CurrentSlot so any subsequent collision binds fresh SoA state!
    LDA #$00
    STA <Player_HaltGame
    STA <Player_IsDying
    LDA #$FF
    STA <MP_CurrentSlot
    RTS

MP_BindHeldOwner:
    LDX <SlotIndexBackup
    LDA MP_ObjectOwner,X
    CMP MP_NumPlayers
    BCC .bho_ok
    LDA #$00
    STA MP_ObjectOwner,X
.bho_ok:
    STA MP_HitSlot
    TAX
    ; If owning player is no longer alive (e.g. finished dying / respawning / out), release shell!
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BEQ .bho_bind
    CMP #MP_ACTIVE_DYING
    BEQ .bho_bind
    LDY <SlotIndexBackup
    LDA #OBJSTATE_SHELLED
    STA Objects_State,Y
    LDA #$FF
    STA MP_ObjectOwner,Y
.bho_bind:
    JMP MP_BindPlayer

MP_CommitAfterHeld:
    LDX <SlotIndexBackup
    LDA Objects_State,X
    CMP #OBJSTATE_HELD
    BEQ .cah2_commit
    LDA #$FF
    STA MP_ObjectOwner,X
.cah2_commit:
    LDX MP_HitSlot
    JSR MP_CommitPlayer
    LDA #$FF
    STA <MP_CurrentSlot
    RTS

; ----------------------------------------------------------------------------
; MP_PreSlotTick (Bank 30)
; Called right before running PRG008 single-player physics for slot X.
; Handles:
;   - Recording previous frame Y for accurate player-on-player top landing
;   - Decrementing bounce cooldown
;   - Handling MP_ACTIVE_RESPAWN timer & safe respawn near living teammate
;   - Handling MP_ACTIVE_DYING animation without halting teammates!
; Returns Carry CLEAR if slot should run normal PRG008 physics,
;         Carry SET   if slot should skip PRG008 physics this frame.
; ----------------------------------------------------------------------------
MP_PreSlotTick:
    ; If Goal Roulette Card / Boss Wand set global Player_EndLevel != 0, latch MP_TeamCleared
    ; and propagate Player_EndLevel to all slots BEFORE MP_BindPlayer overwrites it!
    LDA MP_TeamCleared
    BNE .end_prop_done
    LDA Player_EndLevel
    BEQ .end_prop_done
    STA MP_TeamCleared
    LDY #$03
.end_prop_loop:
    STA MP_P_EndLevel,Y
    LDA #$03
    STA MP_P_ExtDirty,Y
    LDA MP_TeamCleared
    DEY
    BPL .end_prop_loop
.end_prop_done:

    ; Decrement per-player bounce cooldown
    LDA MP_P_BounceCD,X
    BEQ .cd_done
    DEC MP_P_BounceCD,X
.cd_done:

    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BEQ .do_alive
    CMP #MP_ACTIVE_DYING
    BNE .chk_resp
    JMP .do_dying
.chk_resp:
    CMP #MP_ACTIVE_RESPAWN
    BNE .ret_skip
    JMP .do_respawn
.ret_skip:
    SEC                     ; NONE or OUT -> skip completely (zero CPU!)
    RTS

.do_alive:
    ; Record pre-physics world Y for top-landing bounce detection
    LDA MP_P_Y,X
    STA MP_P_PrevYLo,X
    LDA MP_P_YHi,X
    STA MP_P_PrevYHi,X

    ; If player entered dying state (e.g. from enemy collision last frame), transition to DYING
    ; WITHOUT freezing teammates or camera!
    LDA MP_P_IsDying,X
    BEQ .alive_ok
    LDA #MP_ACTIVE_DYING
    STA MP_P_Active,X
    JMP .do_dying

.alive_ok:
    ; Check real bottomless pit death vs temporary vertical offscreen!
    ; (SpriteX/SpriteY/AboveTop are already freshly updated by MP_UpdateAllScreenCoords!)
    ; Horizontal level: real bottom is YHi >= 1 AND Y >= $B0 (or YHi >= 2)
    ; Vertical level: real bottom is YHi >= Level_Width AND Y >= $E0
    LDA Level_7Vertical
    BNE .chk_pit_vert

    LDA MP_P_YHi,X
    BMI .not_pit            ; Above level top (YHi < 0) -> NEVER pit death!
    BEQ .not_pit            ; Upper half of level (YHi == 0) -> NEVER pit death!
    CMP #$02
    BCS .trigger_pit_death  ; YHi >= 2 -> definitely fell into pit!
    LDA MP_P_Y,X
    CMP #$B4                ; Below row 27 ($1B0) -> real pit!
    BCC .not_pit
    JMP .trigger_pit_death

.chk_pit_vert:
    ; Vertical level true geometric bottom = VertLevel_Screen[Level_Width] + $E0 (256px world coords!)
    LDA MP_P_YHi,X
    BMI .not_pit            ; Above top -> never pit death!
    LDY <Level_Width
    LDA VertLevel_ScreenL,Y
    CLC
    ADC #$E0
    STA <Temp_Var1
    LDA VertLevel_ScreenH,Y
    ADC #$00
    CMP MP_P_YHi,X
    BCC .trigger_pit_death  ; bottomHi < YHi -> past real bottom!
    BNE .not_pit            ; bottomHi > YHi -> still inside vertical level!
    LDA MP_P_Y,X
    CMP <Temp_Var1
    BCC .not_pit

.trigger_pit_death:
    ; Individual pit death! Does NOT kill or freeze living teammates!
    LDA #PLAYERSUIT_SMALL
    STA MP_P_Suit,X
    LDA #$02                ; Dropped off screen
    STA MP_P_IsDying,X
    LDA #MP_ACTIVE_DYING
    STA MP_P_Active,X
    LDA #$3C                ; 60 frames before life debit & respawn check
    STA MP_P_EventCnt,X
    LDA #$00
    STA MP_P_XVel,X
    STA MP_P_YVel,X
    STA MP_P_StarInv,X
    STA MP_P_Statue,X
    STA MP_P_Kuribo,X
    LDA Sound_QPlayer
    ORA #SND_PLAYERPIPE
    STA Sound_QPlayer
    SEC
    RTS

.not_pit:
    ; Bind player physics fields to active ZP/RAM window (skips SpriteX/Y/OffScreen/AboveTop ~130 cyc/frame!)
    JSR MP_BindPlayer_Phys
    LDA Player_PMeterCnt
    BEQ .t_ext_chk
    DEC Player_PMeterCnt
.t_ext_chk:
    ; Fast-out when slot has zero active extended timers/suits/states!
    LDA MP_P_ExtDirty,X
    BNE .tick_ext
    CLC
    RTS
.tick_ext:
    ; Tick individual player timers cleanly
    LDA Player_TailCount
    BEQ .t1
    DEC Player_TailCount
.t1:
    LDA Player_FireCount
    BEQ .t2
    DEC Player_FireCount
.t2:
    LDA Player_TailAttack
    BEQ .t4
    DEC Player_TailAttack
.t4:
    LDA Event_Countdown
    BEQ .t5
    DEC Event_Countdown
.t5:
    LDA Player_FlashInv
    BEQ .t6
    DEC Player_FlashInv
.t6:
    LDA Player_StarInv
    BEQ .t7
    LDA <Counter_1
    AND #$01
    BEQ .t7
    DEC Player_StarInv
.t7:
    LDA #$00
    STA Player_LowClearance
    ; Apply queued suit change cleanly without clobbering 2P-4P Pal 0!
    LDA Player_QueueSuit
    BEQ .no_qsuit
    CMP #$0F
    BCC .qs_suit
    CMP #$80
    BNE .qs_not_shoe
    INC Player_Kuribo
    BNE .qs_clr
.qs_not_shoe:
    CMP #$40
    BEQ .qs_splash
    LDA #$C0
    STA Player_Statue
    BNE .qs_clr
.qs_splash:
    INC Player_InWater
    BNE .qs_clr
.qs_suit:
    AND #$0F
    TAY
    DEY
    STY <Player_Suit
.qs_clr:
    LDA #$00
    STA Player_QueueSuit
.no_qsuit:
    ; Individual grow / suit-lost / star-off countdowns (never freeze teammates!)
    LDA Player_StarOff
    BEQ .chk_grow
    DEC Player_StarOff
.chk_grow:
    LDA Player_Grow
    BEQ .chk_slost
    DEC Player_Grow
    LDX <MP_CurrentSlot
    JSR MP_CommitPlayer
    SEC
    RTS
.chk_slost:
    LDA Player_SuitLost
    BEQ .run_phys
    DEC Player_SuitLost
    LDX <MP_CurrentSlot
    JSR MP_CommitPlayer
    SEC
    RTS
.run_phys:
    CLC                     ; Proceed with authentic PRG008 physics!
    RTS

; --- Individual Dying animation (non-blocking for teammates!) ---
.do_dying:
    LDA MP_P_IsDying,X
    CMP #$02                ; Pit drop -> just count down EventCnt
    BEQ .dying_countdown
    ; Standard enemy-hit death hop animation
    LDA MP_P_EventCnt,X
    CMP #$20
    BCS .dying_countdown    ; Initial freeze pause before falling
    ; Apply gravity & Y velocity
    LDA MP_P_YVel,X
    CLC
    ADC #$03
    BPL .dy_cap
    JMP .dy_apply
.dy_cap:
    CMP #$40
    BCC .dy_apply
    LDA #$40
.dy_apply:
    STA MP_P_YVel,X
    ; Shift 4.4FP YVel to integer pixels
    CMP #$80
    ROR A
    CMP #$80
    ROR A
    CMP #$80
    ROR A
    CMP #$80
    ROR A
    BPL .dy_pos
    CLC
    ADC MP_P_Y,X
    STA MP_P_Y,X
    LDA MP_P_YHi,X
    ADC #$FF
    STA MP_P_YHi,X
    JMP .dying_countdown
.dy_pos:
    CLC
    ADC MP_P_Y,X
    STA MP_P_Y,X
    LDA MP_P_YHi,X
    ADC #$00
    STA MP_P_YHi,X

.dying_countdown:
    ; Keep death pose frame
    LDA #PF_DIE
    STA MP_P_Frame,X
    LDA MP_P_EventCnt,X
    BEQ .dying_finished
    DEC MP_P_EventCnt,X
    SEC
    RTS

.dying_finished:
    ; Individual death complete! Debit 1 life ONLY from this player slot and reset to Small.
    LDA #$00
    STA MP_P_IsDying,X
    STA MP_P_Suit,X
    STA MP_MapPower,X
    LDA MP_Lives,X
    BEQ .no_more_lives
    BMI .no_more_lives
    DEC MP_Lives,X
    LDA #MP_ACTIVE_RESPAWN
    STA MP_P_Active,X
    LDA #75                 ; 1.25s respawn delay
    STA MP_P_RespawnTimer,X
    SEC
    RTS

.no_more_lives:
    LDA #$FF                ; 0 lives left -> out until end of level (team continues if others alive!)
    STA MP_Lives,X
    LDA #MP_ACTIVE_OUT
    STA MP_P_Active,X
    SEC
    RTS

; --- Safe Respawn near a living onscreen teammate ---
.do_respawn:
    LDA MP_P_RespawnTimer,X
    BEQ .try_respawn
    DEC MP_P_RespawnTimer,X
    SEC
    RTS

.try_respawn:
    ; Find first living onscreen teammate as safe respawn anchor
    LDY #$00
.find_anchor:
    CPY MP_NumPlayers
    BCS .no_anchor_yet
    LDA MP_P_Active,Y
    CMP #MP_ACTIVE_ALIVE
    BNE .next_anchor
    LDA MP_P_OffScreen,Y
    BNE .next_anchor
    ; Found safe living teammate Y! Spawn 24px above anchor as Small with exact SMB3 damage FlashInv ($71)!
    LDA MP_P_XHi,Y
    STA MP_P_XHi,X
    LDA MP_P_X,Y
    STA MP_P_X,X
    LDA MP_P_Y,Y
    SEC
    SBC #$18                ; 24px above teammate (safe drop)
    STA MP_P_Y,X
    STA MP_P_PrevYLo,X
    LDA MP_P_YHi,Y
    SBC #$00
    STA MP_P_YHi,X
    STA MP_P_PrevYHi,X
    LDA #$00
    STA MP_P_XVel,X
    STA MP_P_YVel,X
    STA MP_P_Suit,X
    STA MP_P_IsDying,X
    STA MP_P_IsDucking,X
    STA MP_P_InPipe,X
    STA MP_P_PipeMove,X
    STA MP_P_OffScreen,X
    STA MP_P_OffscreenF,X
    LDA #$01
    STA MP_P_InAir,X
    LDA #$71                ; Exact SMB3 damage invincibility: 113 frames (~1.88s) from prg000.asm!
    STA MP_P_FlashInv,X
    LDA #$03                ; Force MP_P_ExtDirty != 0 so blink & countdown activate immediately!
    STA MP_P_ExtDirty,X
    STA MP_PrevHadExt
    LDA #MP_ACTIVE_ALIVE
    STA MP_P_Active,X
    LDA Sound_QLevel1
    ORA #SND_LEVELPOWER
    STA Sound_QLevel1
    SEC                     ; Start active physics on next frame cleanly
    RTS

.next_anchor:
    INY
    BNE .find_anchor

.no_anchor_yet:
    SEC
    RTS

; ----------------------------------------------------------------------------
; MP_PostAllPlayersTick (Bank 30)
; Called ONCE per frame AFTER all active players have executed physics & tile collisions.
; Runs:
;   1. Team alive check (if ALL players are dead/out -> trigger vanilla Map return!)
;   2. Player-vs-Player physical interactions (head-stomp bounce + soft separation!)
;   3. Cooperative Horizontal & Extremely Tolerant Predictive Vertical Camera!
;   4. Global timers (Level_NoStopCnt, B10Coin_Timer, Level_PSwitchCnt)
; ----------------------------------------------------------------------------
MP_PostAllPlayersTick:
    INC MP_LevelFrame
    INC MP_FrameTick

    ; 1. Single merged pass: count living/dying/respawning, FreeVertReq, AND world [minX, maxX]!
    LDA #$00
    STA MP_AliveCount
    STA <MP_Temp0           ; count of alive OR respawning OR dying
    STA MP_CamFreeVertReq
    STA MP_CamMaxXHi
    STA MP_CamMaxXLo
    LDA #$FF
    STA MP_CamMinXHi
    STA MP_CamMinXLo

    LDX #$00
.cnt_loop:
    CPX MP_NumPlayers
    BCS .cnt_done
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .cnt_not_alive
    INC MP_AliveCount
    INC <MP_Temp0
    ; Unlock vertical scroll ONLY if a player flies, climbs, or climbs genuinely high (Y < $00B0)!
    ; Prevents normal ground/platform jumps from yanking the vertical camera off the floor.
    LDA MP_P_YHi,X
    BNE .cnt_chk_extv
    LDA MP_P_Y,X
    CMP #$B0
    BCS .cnt_chk_extv
    LDA #$01
    STA MP_CamFreeVertReq
    BNE .cnt_minmax
.cnt_chk_extv:
    LDA MP_P_ExtDirty,X
    BEQ .cnt_minmax
    LDA MP_P_FlyTime,X
    ORA MP_P_IsClimbing,X
    ORA MP_CamFreeVertReq
    STA MP_CamFreeVertReq
.cnt_minmax:
    LDA MP_P_XHi,X
    CMP MP_CamMinXHi
    BCC .cnt_new_minx
    BNE .cnt_chk_maxx
    LDA MP_P_X,X
    CMP MP_CamMinXLo
    BCS .cnt_chk_maxx
.cnt_new_minx:
    LDA MP_P_XHi,X
    STA MP_CamMinXHi
    LDA MP_P_X,X
    STA MP_CamMinXLo
.cnt_chk_maxx:
    LDA MP_P_XHi,X
    CMP MP_CamMaxXHi
    BCC .cnt_next
    BNE .cnt_new_maxx
    LDA MP_P_X,X
    CMP MP_CamMaxXLo
    BCC .cnt_next
.cnt_new_maxx:
    LDA MP_P_XHi,X
    STA MP_CamMaxXHi
    LDA MP_P_X,X
    STA MP_CamMaxXLo
    JMP .cnt_next
.cnt_not_alive:
    CMP #MP_ACTIVE_DYING
    BEQ .cnt_still_in
    CMP #MP_ACTIVE_RESPAWN
    BNE .cnt_next
.cnt_still_in:
    INC <MP_Temp0
.cnt_next:
    INX
    JMP .cnt_loop

.cnt_done:
    ; If at least 1 player is alive or waiting to respawn, level continues!
    ; If 0 players are alive and 0 are dying -> team wipeout -> exit to map with death!
    LDA <MP_Temp0
    BNE .team_still_in
    ; All players exhausted lives or finished dying!
    LDA #$01
    STA Map_ReturnStatus
    STA <Level_ExitToMap
    RTS

.team_still_in:
    ; If 0 alive and some in RESPAWN (e.g. simultaneous death where lives remain),
    ; force quick wipeout just like vanilla SMB3 so nobody waits forever for a dead anchor!
    LDA MP_AliveCount
    BNE .have_living
    ; Check if anyone is still playing death animation
    LDX #$00
.chk_dying_any:
    CPX MP_NumPlayers
    BCS .all_gone_wipe
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_DYING
    BEQ .still_anim_death
    INX
    BNE .chk_dying_any
.all_gone_wipe:
    LDA #$01
    STA Map_ReturnStatus
    STA <Level_ExitToMap
    RTS
.still_anim_death:
    RTS

.have_living:
    ; 2. Player-vs-Player Interactions (skip if < 2 living players!)
    LDA MP_AliveCount
    CMP #$02
    BCC .skip_pvp
    JSR MP_PlayerVsPlayer
.skip_pvp:

    ; 3. Cooperative Horizontal & Extremely Tolerant Predictive Vertical Camera
    ;    (also updates SpriteX / SpriteY / OffScreen cleanly in the same pass!)
    JSR MP_DoScrolling

    ; 4. Global level timers (run ONCE per frame!)
    INC Level_NoStopCnt
    LDA B10Coin_Timer
    BEQ .no_b10
    DEC B10Coin_Timer
.no_b10:
    LDA Level_PSwitchCnt
    BEQ .ps_done
    CMP #$01
    BNE .ps_tick
    LDY Level_MusicQueueRestore
    STY Sound_QMusic2
    BNE .ps_dec
.ps_tick:
    LDA <Counter_1
    AND #$03
    BNE .ps_done
.ps_dec:
    DEC Level_PSwitchCnt
.ps_done:
    ; Precompute 1-byte MP_TailAnyActive flag once per frame (saves ~300 cyc/frame in PRG000 enemy loop!)
    LDA MP_P_TailAttack+0
    ORA MP_P_TailAttack+1
    ORA MP_P_TailAttack+2
    ORA MP_P_TailAttack+3
    STA MP_TailAnyActive

    ; Fast-exit rotate per-player holding flags identically to vanilla PRG000_C948!
    LDA MP_P_IsHolding+0
    ORA MP_P_IsHolding+1
    ORA MP_P_IsHolding+2
    ORA MP_P_IsHolding+3
    ORA MP_P_IsHoldingOld+0
    ORA MP_P_IsHoldingOld+1
    ORA MP_P_IsHoldingOld+2
    ORA MP_P_IsHoldingOld+3
    BEQ .rot_hold_done
    LDX #$03
.rot_hold:
    LDA MP_P_IsHolding,X
    STA MP_P_IsHoldingOld,X
    LDA #$00
    STA MP_P_IsHolding,X
    DEX
    BPL .rot_hold
.rot_hold_done:

    ; Clear global Player_HaltGame & Player_IsDying while >=1 player is alive so enemies & scenery never freeze!
    LDA #$00
    STA <Player_HaltGame
    STA <Player_IsDying
    STA MP_ObjHitDirty
    LDA #$FF
    STA <MP_CurrentSlot

    ; If level is clearing (Goal Card / Boss Wand), keep Player_EndLevel=$FF and expose
    ; a cleared player's SpriteX (preferring SpriteX/2 == $10) so EndLevelCard_MsgAndCard exits cleanly!
    LDA MP_TeamCleared
    BEQ .no_team_clear_sync
    LDA #$FF
    STA Player_EndLevel
    LDX #$00
.tcs_loop:
    CPX MP_NumPlayers
    BCS .tcs_fallback
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .tcs_next
    LDA MP_P_SpriteX,X
    LSR A
    CMP #$10
    BEQ .tcs_store
.tcs_next:
    INX
    BNE .tcs_loop
.tcs_fallback:
    LDX #$00
.tcs_store:
    LDA MP_P_SpriteX,X
    STA <Player_SpriteX
.no_team_clear_sync:
    RTS

; ============================================================================
; SECTION 8: PLAYER-VS-PLAYER PHYSICAL INTERACTIONS (MP_PlayerVsPlayer)
; ============================================================================
; Checks all unordered pairs (i < j) among active living players (max 6 pairs!).
;   - Identical physics/hitboxes regardless of character identity!
;   - Head-stomp bounce: when descending player A (YVel >= 0, InAir != 0) lands on
;     top of player B's head (prev feet <= B's head + 6, horizontal overlap <= 12px):
;       * Snap A's feet cleanly onto B's head (zero hitbox penetration!)
;       * Apply natural SMB3 bounce velocity: -$38 normal, -$48 if holding A!
;       * Zero damage to B, zero crushing, zero friendly-fire!
;       * Set MP_P_BounceCD[A] = 6 frames to prevent double-bounce / infinite loops!
;       * Supports 3P/4P bounce chains & simultaneous cooperative launches!
;   - Soft horizontal separation: gentle 1px nudge ONLY if heavily overlapped
;     (dx < 6px) and neither is bouncing -> never blocks narrow corridors!
; ============================================================================
MP_PvP_PairCnt:
    .byte 0, 0, 0, 2, 5     ; Max pair index (0-based) for MP_NumPlayers = 0..4 (2P->0, 3P->2, 4P->5)
MP_PvP_I:
    .byte 0, 0, 1, 0, 1, 2
MP_PvP_J:
    .byte 1, 2, 2, 3, 3, 3

MP_PlayerVsPlayer:
    LDY MP_NumPlayers
    LDA MP_PvP_PairCnt,Y
    STA <Temp_Var16         ; pair index k (5 down to 0 in 4P; untouched by MP_TryHeadBounce!)
.pair_loop:
    LDY <Temp_Var16
    LDX MP_PvP_I,Y
    LDA MP_PvP_J,Y
    TAY

    ; Ultra-fast 8-bit X reject FIRST (~22 cyc/pair vs ~56 cyc -> saves ~200 cyc/frame!)
    LDA MP_P_X,X
    SEC
    SBC MP_P_X,Y
    STA <MP_Temp0           ; dxLo
    CLC
    ADC #11
    CMP #23
    BCS .next_j_fast

    ; Only when X coordinates are within 11px mod 256, verify both players are alive & not in pipe!
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .next_j_fast
    LDA MP_P_Active,Y
    CMP #MP_ACTIVE_ALIVE
    BNE .next_j_fast
    LDA MP_P_ExtDirty,X
    BEQ .pvp_x_pipe_ok
    LDA MP_P_InPipe,X
    ORA MP_P_PipeMove,X
    BNE .next_j_fast
.pvp_x_pipe_ok:
    LDA MP_P_ExtDirty,Y
    BEQ .dx_near8
    LDA MP_P_InPipe,Y
    ORA MP_P_PipeMove,Y
    BEQ .dx_near8
.next_j_fast:
    DEC <Temp_Var16
    BPL .pair_loop
    RTS

.dx_near8:
    ; Verify 16-bit XHi match (handles screen-boundary wraps cleanly!)
    LDA MP_P_X,X
    SEC
    SBC MP_P_X,Y
    LDA MP_P_XHi,X
    SBC MP_P_XHi,Y
    BEQ .dx_pos
    CMP #$FF
    BEQ .dx_neg_ok
    JMP .next_j
.dx_neg_ok:
    LDA <MP_Temp0
    EOR #$FF
    CLC
    ADC #$01                ; |dx| in 1..11
    JMP .dx_in_range
.dx_pos:
    LDA <MP_Temp0
.dx_in_range:
    STA <MP_Temp2           ; |dx| (0..11)

    ; Compute vertical signed difference: dy = Y_i - Y_j (16-bit)
    ; Note: SMB3 Player_Y is top of 16x32 sprite box; feet are at Y + 30 ($1E) for ALL suits!
    ; Head top is at Y + 16 ($10) when Small/Ducking, or Y + 4 ($04) when Big/Super!
    ; Identical for Mario, Luigi, Toad, and Peach!
    LDA MP_P_Y,X
    SEC
    SBC MP_P_Y,Y
    STA <MP_Temp1           ; dyLo
    LDA MP_P_YHi,X
    SBC MP_P_YHi,Y
    BEQ .dy_pos
    CMP #$FF
    BNE .next_j             ; > 255 px apart vertically -> reject!
    ; dy is negative -> player X (i) is ABOVE player Y (j)!
    LDA <MP_Temp1
    CMP #$DE                ; -34 px max reach
    BCC .next_j
    ; Check if X is landing on Y's head!
    JSR MP_TryHeadBounce_XonY
    BCS .next_j             ; Bounce handled -> skip reciprocal check!
    JMP .soft_sep

.dy_pos:
    ; dy >= 0 -> player Y (j) is ABOVE (or same height as) player X (i)!
    LDA <MP_Temp1
    CMP #$22                ; +34 px max reach
    BCS .next_j
    ; Check if Y is landing on X's head (swap X and Y temporarily)
    STX <MP_Temp0
    STY <MP_Temp1
    LDX <MP_Temp1
    LDY <MP_Temp0
    JSR MP_TryHeadBounce_XonY
    LDX <MP_Temp0
    LDY <MP_Temp1
    BCS .next_j

.soft_sep:
    ; Very gentle 1px horizontal separation ONLY when cores overlap tightly (|dx| < 5)
    ; and vertical distance < 12px so narrow corridors NEVER jam!
    LDA <MP_Temp2
    CMP #$05
    BCS .next_j
    ; Verify vertical overlap < 12px
    LDA MP_P_Y,X
    SEC
    SBC MP_P_Y,Y
    BPL .ss_abs
    EOR #$FF
    CLC
    ADC #$01
.ss_abs:
    CMP #$0C
    BCS .next_j
    ; Gentle 1px X velocity nudge apart (never teleports into walls!)
    LDA MP_P_X,X
    CMP MP_P_X,Y
    BCC .nudge_x_left
    INC MP_P_XVel,X
    LDA MP_P_XVel,Y
    SEC
    SBC #$01
    STA MP_P_XVel,Y
    JMP .next_j
.nudge_x_left:
    DEC MP_P_XVel,X
    LDA MP_P_XVel,Y
    CLC
    ADC #$01
    STA MP_P_XVel,Y

.next_j:
    DEC <Temp_Var16
    BMI .pvp_done
    JMP .pair_loop
.pvp_done:
    RTS

; ----------------------------------------------------------------------------
; MP_TryHeadBounce_XonY
; Tests whether descending player X lands on top of player Y's head.
; Returns Carry SET if bounce occurred, Carry CLEAR otherwise.
; Preserves X and Y.
; ----------------------------------------------------------------------------
MP_TryHeadBounce_XonY:
    ; Must not be on bounce cooldown
    LDA MP_P_BounceCD,X
    BNE .no_bounce
    ; X must be descending (YVel >= 0) and airborne (InAir != 0)
    LDA MP_P_InAir,X
    BEQ .no_bounce
    LDA MP_P_YVel,X
    BMI .no_bounce          ; Moving upward -> never bounce!
    CMP #$04                ; Must actually be falling (prevents standing jitter)
    BCC .no_bounce

    ; Compute target head Y of player Y:
    ; Small or ducking: Y_head = Y_j + 14 ($0E) -> X's Y at contact = Y_j - 16 ($F0)
    ; Tall (Big/Super/etc): Y_head = Y_j + 4 ($04) -> X's Y at contact = Y_j - 26 ($E6)
    LDA MP_P_Suit,Y
    BEQ .small_target
    LDA MP_P_IsDucking,Y
    BNE .small_target
    LDA #$1A                ; 26px above Y's Y (tall head!)
    BNE .got_offset
.small_target:
    LDA #$10                ; 16px above Y's Y (small/ducking head!)
.got_offset:
    STA <MP_Temp3           ; desired_dy = Y_j - Y_i (16 or 26)

    ; Compute actual dy_up = Y_j - Y_i (positive when X is above Y)
    LDA MP_P_Y,Y
    SEC
    SBC MP_P_Y,X
    ; Contact window: desired_dy - 6 <= dy_up <= desired_dy + 6
    STA <Temp_Var1
    LDA <MP_Temp3
    SEC
    SBC #$06
    CMP <Temp_Var1
    BEQ .in_band
    BCS .no_bounce          ; Too far below head -> not a top landing
.in_band:
    LDA <MP_Temp3
    CLC
    ADC #$06
    CMP <Temp_Var1
    BCC .no_bounce          ; Still too high above head

    ; Verified genuine top-of-head landing!
    ; 1. Snap X cleanly on top of Y's head (prevents hitbox penetration!)
    LDA MP_P_Y,Y
    SEC
    SBC <MP_Temp3
    STA MP_P_Y,X
    LDA MP_P_YHi,Y
    SBC #$00
    STA MP_P_YHi,X

    ; 2. Apply natural SMB3 bounce velocity (higher if holding A, identical to enemy stomp!)
    LDA MP_PadHeld,X
    AND #PAD_A
    BNE .high_bounce
    LDA #$C8                ; -$38 standard cooperative hop
    BNE .set_bvel
.high_bounce:
    LDA #$B8                ; -$48 high cooperative launch (holding A!)
.set_bvel:
    STA MP_P_YVel,X
    LDA #$01
    STA MP_P_InAir,X
    LDA #$08                ; 8-frame cooldown prevents double bounce / infinite loops
    STA MP_P_BounceCD,X
    INC MP_BounceCount

    ; Play authentic SMB3 stomp/bounce SFX!
    LDA Sound_QPlayer
    ORA #SND_PLAYERSWIM     ; SMB3 squish/stomp bounce sound
    STA Sound_QPlayer

    SEC
    RTS

.no_bounce:
    CLC
    RTS

; ============================================================================
; SECTIONS 9 & 10: COOPERATIVE HORIZONTAL & EXTREMELY TOLERANT VERTICAL CAMERA
; ============================================================================
; Horizontal Camera (Section 9):
;   - Computes world [minX, maxX] over all living players (zero P1 bias!)
;   - Respects original SMB3 autoscrollers (Level_AScrlConfig != 0) & Big ? Block lock
;   - Elastic zones + directional outbound scroll lock when opposite player sits at margin:
;       * Blocks ONLY outbound scroll that would push opposite player offscreen
;       * Allows 100% inward movement, jumping, attacking, powerups
;       * Smooth progressive auto-unblock as players converge (12px span hysteresis)
;       * Direction-reversal hysteresis prevents camera jitter/ping-pong
;
; Vertical Camera (Section 10 — EXTREMELY TOLERANT):
;   - Radically permissive: accepts players temporarily above OR below screen!
;   - Lightweight fixed-point short-horizon prediction: predY = Y + sign_ext(YVel >> 1)
;   - Follows dominant group / urgent falling trajectory smoothly without oscillation
;   - Full world physics & tile collisions continue uninterrupted offscreen!
;   - Level 4 rare safe invisible emergency reinsertion ONLY if truly stranded offscreen
;     for extended time (>= 180f or >= 240f if actively falling toward screen), placing
;     player safely above an onscreen living teammate with zero duplication or wall clip!
; ============================================================================
MP_CAM_MARGIN_L     = $10   ; 16px left safety margin
MP_CAM_MARGIN_R     = $E0   ; 224px right safety margin (240 - 16)
MP_CAM_SPAN_LOCK    = $CC   ; 204px span engages SpanLocked
MP_CAM_SPAN_UNLOCK  = $C0   ; 192px span unlocks (12px hysteresis)

MP_DoScrolling:
    ; Check Vertical Level vs Horizontal Level (skip vertical prediction when locked at $EF!)
    LDA Level_7Vertical
    BEQ .horiz_level
    JSR MP_UpdateVertPredictions
    JMP MP_DoScrolling_Vertical

.horiz_level:
    ; Preserve Big ? Block horizontal lock
    LDA LevelJctBQ_Flag
    BEQ .chk_autoscroll
    JMP MP_DoVertScroll_InHoriz

.chk_autoscroll:
    ; Section 9.4: Preserve ALL original autoscrollers (Airships, Tanks, Ships, 1-4, 3-6, 5-6, 6-2, etc.)!
    LDY Level_AScrlConfig
    BEQ .coop_horiz
    BMI .coop_horiz

    ; Autoscroll active -> follow original Level_AScrlPosH untouched!
    LDA Level_AScrlPosH
    PHA
    SEC
    SBC <Horz_Scroll
    STA Level_ScrollDiffH
    PLA
    STA <Horz_Scroll
    LDA Level_AScrlPosHHi
    STA <Horz_Scroll_Hi
    LDA Level_AScrlSclLastDir
    STA <Scroll_LastDir
    ; Enforce autoscroll screen bounds & update screen coords after vertical scroll
    JSR MP_DoVertScroll_InHoriz
    JMP MP_ClampAndUpdateScreenCoords

.coop_horiz:
    ; 1. [minX, maxX] across all living players was already computed in MP_PostAllPlayersTick!
    ; 2. Compute horizontal span = maxX - minX and update SpanLocked (bit 2) with 12px hysteresis
    LDA MP_CamLockFlags
    AND #$04
    STA MP_CamScratch4      ; previous bit 2

    LDA MP_CamMaxXLo
    SEC
    SBC MP_CamMinXLo
    STA MP_CamScratch0
    LDA MP_CamMaxXHi
    SBC MP_CamMinXHi
    BNE .set_span_lock
    LDA MP_CamScratch0
    LDY MP_CamScratch4
    BNE .was_span_locked
    CMP #MP_CAM_SPAN_LOCK
    BCC .span_ready
.set_span_lock:
    LDA #$04
    STA MP_CamScratch4
    BNE .span_ready
.was_span_locked:
    CMP #MP_CAM_SPAN_UNLOCK
    BCS .span_ready
    LDA #$00
    STA MP_CamScratch4
    INC MP_CamUnblockCnt

.span_ready:
    ; 3. Midpoint = (minX + maxX) / 2; DesiredLeft = clamp(mid - $78, 0, Level_Width:$00)
    LDA MP_CamMinXLo
    CLC
    ADC MP_CamMaxXLo
    STA <MP_Temp1
    LDA MP_CamMinXHi
    ADC MP_CamMaxXHi
    LSR A
    STA <MP_Temp0
    LDA <MP_Temp1
    ROR A                   ; midLo
    SEC
    SBC #$78
    STA <MP_Temp1
    LDA <MP_Temp0
    SBC #$00
    BPL .des_nonneg
    LDA #$00
    STA <MP_Temp0
    STA <MP_Temp1
    BEQ .des_ok
.des_nonneg:
    STA <MP_Temp0
    ; Clamp against right end of level (Level_Width:$00)
    CMP <Level_Width
    BCC .des_ok
    LDA <Level_Width
    STA <MP_Temp0
    LDA #$00
    STA <MP_Temp1

.des_ok:
    ; 4. Signed 16-bit delta = DesiredLeft - Horz_Scroll
    LDA <MP_Temp1
    SEC
    SBC <Horz_Scroll
    STA <MP_Temp1
    LDA <MP_Temp0
    SBC <Horz_Scroll_Hi
    STA <MP_Temp0
    BPL .want_right
    JMP .want_left

; --- Scroll RIGHT ---
.want_right:
    ; roomRight = (minX - MP_CAM_MARGIN_L) - Horz_Scroll
    LDA MP_CamMinXLo
    SEC
    SBC #MP_CAM_MARGIN_L
    STA MP_CamScratch0
    LDA MP_CamMinXHi
    SBC #$00
    BMI .block_right
    STA MP_CamScratch1

    LDA MP_CamScratch0
    SEC
    SBC <Horz_Scroll
    STA MP_CamScratch0
    LDA MP_CamScratch1
    SBC <Horz_Scroll_Hi
    BMI .block_right
    BNE .room_r_full
    LDA MP_CamScratch0
    BEQ .block_right
    CMP #$03
    BCS .room_r_full
    STA MP_CamScratch2      ; progressive 1..2 px cap!
    BNE .eval_r_delta
.room_r_full:
    LDA #$03                ; smooth 3px/frame max horizontal scroll (matches vanilla SMB3 Scroll_Update rhythm!)
    STA MP_CamScratch2

.eval_r_delta:
    LDA <MP_Temp0
    BNE .use_r_cap
    LDA <MP_Temp1
    ; Deadzone / direction-reversal hysteresis
    LDY MP_CamHystDir
    CPY #$02
    BNE .r_dead2
    CMP #$06
    BCC .zero_r
    BCS .r_clamp
.r_dead2:
    CMP #$03
    BCC .zero_r
.r_clamp:
    CMP MP_CamScratch2
    BCC .commit_r
.use_r_cap:
    LDA MP_CamScratch2
.commit_r:
    STA Level_ScrollDiffH
    CLC
    ADC <Horz_Scroll
    STA <Horz_Scroll
    BCC .r_nocarry
    INC <Horz_Scroll_Hi
.r_nocarry:
    ; Enforce Level_Width cap
    LDA <Horz_Scroll_Hi
    CMP <Level_Width
    BCC .r_cap_ok
    LDA <Level_Width
    STA <Horz_Scroll_Hi
    LDA #$00
    STA <Horz_Scroll
    STA Level_ScrollDiffH
.r_cap_ok:
    LDA #$00
    STA <Scroll_LastDir     ; 0 = moved right
    LDA #$01
    STA MP_CamHystDir
    LDA MP_CamScratch4
    STA MP_CamLockFlags
    JMP .done_hscroll

.block_right:
    LDA <MP_Temp0
    BNE .flag_lock_r
    LDA <MP_Temp1
    CMP #$03
    BCC .zero_r
.flag_lock_r:
    LDA MP_CamScratch4
    ORA #$02
    STA MP_CamLockFlags
    JMP .zero_h_only

.zero_r:
    LDA MP_CamScratch4
    STA MP_CamLockFlags
    JMP .zero_h_only

; --- Scroll LEFT ---
.want_left:
    ; minCamLeft = max(0, maxX - MP_CAM_MARGIN_R)
    LDA MP_CamMaxXLo
    SEC
    SBC #MP_CAM_MARGIN_R
    STA MP_CamScratch0
    LDA MP_CamMaxXHi
    SBC #$00
    BPL .mcl_ok
    LDA #$00
    STA MP_CamScratch0
.mcl_ok:
    STA MP_CamScratch1

    ; roomLeft = Horz_Scroll - minCamLeft
    LDA <Horz_Scroll
    SEC
    SBC MP_CamScratch0
    STA MP_CamScratch0
    LDA <Horz_Scroll_Hi
    SBC MP_CamScratch1
    BMI .block_left
    BNE .room_l_full
    LDA MP_CamScratch0
    BEQ .block_left
    CMP #$03
    BCS .room_l_full
    STA MP_CamScratch2
    BNE .eval_l_delta
.room_l_full:
    LDA #$03
    STA MP_CamScratch2

.eval_l_delta:
    LDA <MP_Temp0
    CMP #$FF
    BNE .use_l_cap
    LDA #$00
    SEC
    SBC <MP_Temp1           ; |delta|
    LDY MP_CamHystDir
    CPY #$01
    BNE .l_dead2
    CMP #$06
    BCC .zero_l
    BCS .l_clamp
.l_dead2:
    CMP #$03
    BCC .zero_l
.l_clamp:
    CMP MP_CamScratch2
    BCC .commit_l
.use_l_cap:
    LDA MP_CamScratch2
.commit_l:
    EOR #$FF
    CLC
    ADC #$01                ; negative step -1..-4
    STA Level_ScrollDiffH
    CLC
    ADC <Horz_Scroll
    STA <Horz_Scroll
    BCS .l_noborrow
    DEC <Horz_Scroll_Hi
.l_noborrow:
    LDA <Horz_Scroll_Hi
    BPL .l_cap_ok
    LDA #$00
    STA <Horz_Scroll_Hi
    STA <Horz_Scroll
    STA Level_ScrollDiffH
.l_cap_ok:
    LDA #$01
    STA <Scroll_LastDir     ; 1 = moved left
    LDA #$02
    STA MP_CamHystDir
    LDA MP_CamScratch4
    STA MP_CamLockFlags
    JMP .done_hscroll

.block_left:
    LDA <MP_Temp0
    CMP #$FF
    BNE .flag_lock_l
    LDA <MP_Temp1
    CMP #$FE
    BCS .zero_l
.flag_lock_l:
    LDA MP_CamScratch4
    ORA #$01
    STA MP_CamLockFlags
    JMP .zero_h_only

.zero_l:
    LDA MP_CamScratch4
    STA MP_CamLockFlags

.zero_h_only:
    LDA #$00
    STA Level_ScrollDiffH

.done_hscroll:
    ; Compute vertical scroll FIRST, then run ONE merged Clamp + ScreenCoords pass (saves ~380 cyc/frame!)
    JSR MP_DoVertScroll_InHoriz
    JMP MP_ClampAndUpdateScreenCoords

; ----------------------------------------------------------------------------
; MP_DoVertScroll_InHoriz
; Tolerant vertical scrolling inside horizontal levels (27-row tall levels,
; flying, climbing vines, jumping high, or autoscroll vertical).
; ----------------------------------------------------------------------------
MP_DoVertScroll_InHoriz:
    LDA Level_FreeVertScroll
    CMP #$02
    BNE .vh_not_locked
    ; Arbitrarily locked
    LDA <Vert_Scroll
    STA Level_VertScroll
    RTS

.vh_not_locked:
    ; Check autoscroll vertical
    LDA Level_AScrlConfig
    BEQ .vh_check_free
    LDA Level_AScrlPosV
    PHA
    SEC
    SBC <Vert_Scroll
    STA Level_ScrollDiffV
    PLA
    STA <Vert_Scroll
    STA Level_VertScroll
    RTS

.vh_check_free:
    LDA Level_FreeVertScroll
    CMP #$01
    BEQ .vh_free_scroll
    ; Level_FreeVertScroll == 0: locked at $EF unless Vert_Scroll < $EF or ANY player flies/climbs!
    LDA <Vert_Scroll
    CMP #$EF
    BNE .vh_free_scroll
    LDA MP_CamFreeVertReq
    BNE .vh_free_scroll
    LDA #$EF
    STA Level_VertScroll
    RTS

.vh_free_scroll:
    ; Compute short-horizon predictions ONLY when vertical scroll is actually active!
    JSR MP_UpdateVertPredictions
    ; Compute group vertical focus across ALL living players using predicted Y!
    ; Extremely tolerant: tracks midpoint/dominant trajectory smoothly [-3..+3 px/frame],
    ; NEVER kills or blocks players temporarily above or below the viewport!
    JSR MP_ComputeVertTarget_HorizLevel
    ; Unsigned compare TargetY vs Level_VertScroll ($00..$EF) -> ZERO signed overflow at |diff|>=128!
    LDA MP_CamTargetYLo
    CMP Level_VertScroll
    BEQ .vh_sync
    BCS .vh_want_down
    ; Target < Level_VertScroll -> move UP by min(3, Level_VertScroll - Target)
    LDA Level_VertScroll
    SEC
    SBC MP_CamTargetYLo
    CMP #$04
    BCC .vh_up_amt
    LDA #$03
.vh_up_amt:
    STA <Temp_Var1
    EOR #$FF
    CLC
    ADC #$01                ; negative diff (-1..-3)
    STA Level_ScrollDiffV
    LDA Level_VertScroll
    SEC
    SBC <Temp_Var1
    BCS .vh_store
    LDA #$00
    STA Level_ScrollDiffV
    BEQ .vh_store
.vh_want_down:
    ; Target > Level_VertScroll -> move DOWN by min(3, Target - Level_VertScroll)
    SEC
    SBC Level_VertScroll
    CMP #$04
    BCC .vh_dn_amt
    LDA #$03
.vh_dn_amt:
    STA Level_ScrollDiffV
    CLC
    ADC Level_VertScroll
    BCS .vh_clamp_bot
    CMP #$EF
    BCC .vh_store
.vh_clamp_bot:
    LDA #$EF
    STA Level_ScrollDiffV
.vh_store:
    STA Level_VertScroll
    STA <Vert_Scroll
.vh_sync:
    ; Run offscreen tolerance & rare Level 4 emergency check (MP_ClampAndUpdateScreenCoords follows!)
    JMP MP_ManageVerticalOffscreen

; ----------------------------------------------------------------------------
; MP_DoScrolling_Vertical
; Extremely tolerant predictive vertical camera for vertical SMB3 levels
; (World 1-Fort, World 3-Tower, World 5 Tower, World 6-6, World 7 vertical mazes, etc.)
; Maintains exact 256px world scroll (Level_VertScrollH:Level_VertScroll) and
; converts to 240px PPU scroll (Vert_Scroll_Hi:Vert_Scroll) via LevelJct_GetVScreenH!
; ----------------------------------------------------------------------------
MP_DoScrolling_Vertical:
    ; In vertical levels, XHi is always 0 (1-screen wide, matching PRG008_B2AB)
    LDA #$00
    STA <Player_XHi
    ; Compute target 16-bit world scroll Y from living players' predicted Y trajectories
    JSR MP_ComputeVertTarget_VertLevel

    ; Signed 16-bit delta = TargetY - (Level_VertScrollH : Level_VertScroll)
    LDA MP_CamTargetYLo
    SEC
    SBC Level_VertScroll
    STA <MP_Temp1
    LDA MP_CamTargetYHi
    SBC Level_VertScrollH
    STA <MP_Temp0
    BPL .vv_want_down

    ; --- Want to scroll UP (negative delta) ---
    ; Anti-oscillation deadzone: 8px normally, 16px if reversing from DOWN
    LDA <MP_Temp0
    CMP #$FF
    BNE .vv_step_up
    LDA #$00
    SEC
    SBC <MP_Temp1           ; |delta|
    LDY MP_CamVertDirHold
    BEQ .vv_up_d8
    LDY MP_CamLastVertDir
    CPY #$02
    BNE .vv_up_d8
    CMP #$10
    BCS .vv_step_up
    JMP .vv_no_move
.vv_up_d8:
    CMP #$08
    BCS .vv_step_up
    JMP .vv_no_move
.vv_step_up:
    ; Clamp speed to -3 px/frame (matches SMB3 PRG008_B2AB max upward speed!)
    LDA <MP_Temp0
    CMP #$FF
    BNE .vv_up_max
    LDA <MP_Temp1
    CMP #$FD
    BCS .vv_up_apply
.vv_up_max:
    LDA #$FD                ; -3
.vv_up_apply:
    STA Level_ScrollDiffV
    CLC
    ADC Level_VertScroll
    STA Level_VertScroll
    LDA Level_VertScrollH
    ADC #$FF                ; sign-extended carry for negative step
    BPL .vv_up_ok
    LDA #$00
    STA Level_VertScroll
    STA Level_ScrollDiffV
.vv_up_ok:
    STA Level_VertScrollH
    LDA #$00
    STA <Scroll_LastDir     ; 0 = moving up in vertical levels!
    LDA MP_CamLastVertDir
    CMP #$02
    BNE .vv_up_dir
    INC MP_VertOscCount
.vv_up_dir:
    LDA #$01
    STA MP_CamLastVertDir
    LDA #$18
    STA MP_CamVertDirHold
    JMP .vv_convert_ppu

.vv_want_down:
    LDA <MP_Temp0
    BNE .vv_step_down
    LDA <MP_Temp1
    LDY MP_CamVertDirHold
    BEQ .vv_dn_d8
    LDY MP_CamLastVertDir
    CPY #$01
    BNE .vv_dn_d8
    CMP #$10
    BCC .vv_no_move
    BCS .vv_step_down
.vv_dn_d8:
    CMP #$08
    BCC .vv_no_move
.vv_step_down:
    ; Clamp speed to +4 px/frame (matches SMB3 PRG008_B2AB max downward speed for fast falls!)
    LDA <MP_Temp0
    BNE .vv_dn_max
    LDA <MP_Temp1
    CMP #$04
    BCC .vv_dn_apply
.vv_dn_max:
    LDA #$04                ; +4
.vv_dn_apply:
    STA Level_ScrollDiffV
    CLC
    ADC Level_VertScroll
    STA Level_VertScroll
    LDA Level_VertScrollH
    ADC #$00
    STA Level_VertScrollH
    ; Clamp against exact geometric bottom VertLevel_ScreenH/L[Level_Width]!
    LDY <Level_Width
    CMP VertLevel_ScreenH,Y
    BCC .vv_dn_ok
    BNE .vv_dn_clamp
    LDA Level_VertScroll
    CMP VertLevel_ScreenL,Y
    BCC .vv_dn_ok
.vv_dn_clamp:
    LDA VertLevel_ScreenH,Y
    STA Level_VertScrollH
    LDA VertLevel_ScreenL,Y
    STA Level_VertScroll
    LDA #$00
    STA Level_ScrollDiffV
.vv_dn_ok:
    LDA #$01
    STA <Scroll_LastDir     ; 1 = moving down in vertical levels!
    LDA MP_CamLastVertDir
    CMP #$01
    BNE .vv_dn_dir
    INC MP_VertOscCount
.vv_dn_dir:
    LDA #$02
    STA MP_CamLastVertDir
    LDA #$18
    STA MP_CamVertDirHold

.vv_convert_ppu:
    ; Exact SMB3 256px world -> 240px PPU scroll conversion!
    LDA Level_VertScroll
    LDY Level_VertScrollH
    JSR LevelJct_GetVScreenH
    STA <Vert_Scroll
    STY <Vert_Scroll_Hi
    JMP .vv_finish

.vv_no_move:
    LDA #$00
    STA Level_ScrollDiffV
    LDA MP_CamVertDirHold
    BEQ .vv_finish
    DEC MP_CamVertDirHold

.vv_finish:
    JSR MP_ManageVerticalOffscreen
    JSR MP_UpdateAllScreenCoords
    RTS

; ----------------------------------------------------------------------------
; MP_UpdateVertPredictions
; Fixed-point short-horizon prediction: predY = worldY + sign_ext(YVel >> 1)
; (~8-frame horizon, pure camera guidance, NEVER modifies real player physics!)
; ----------------------------------------------------------------------------
MP_UpdateVertPredictions:
    LDX #$00
.uvp_loop:
    CPX MP_NumPlayers
    BCS .uvp_done
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .uvp_next
    LDA MP_P_YVel,X
    CMP #$80                ; arithmetic shift right 1
    ROR A
    BPL .uvp_pos
    CLC
    ADC MP_P_Y,X
    STA MP_P_PredYLo,X
    LDA MP_P_YHi,X
    ADC #$FF
    STA MP_P_PredYHi,X
    JMP .uvp_next
.uvp_pos:
    CLC
    ADC MP_P_Y,X
    STA MP_P_PredYLo,X
    LDA MP_P_YHi,X
    ADC #$00
    STA MP_P_PredYHi,X
.uvp_next:
    INX
    BNE .uvp_loop
.uvp_done:
    RTS

; ----------------------------------------------------------------------------
; MP_ComputeVertTarget_HorizLevel
; Computes desired Level_VertScroll ($00..$EF) in a horizontal level.
; Uses weighted average of living players' predicted Y (biasing toward active
; climbers/fliers or lowest falling group so nobody gets trapped off-bottom!).
; ----------------------------------------------------------------------------
MP_ComputeVertTarget_HorizLevel:
    LDA #$FF
    STA MP_CamMinYLo
    LDA #$00
    STA MP_CamMaxYLo
    LDX #$00
.hl_scan:
    CPX MP_NumPlayers
    BCS .hl_done
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .hl_next
    ; Map 16-bit PredY (in $0000..$01EF) to clamped 8-bit scroll target [0..$EF]:
    ; desired_scroll = clamp(PredY - $58, 0, $EF)
    LDA MP_P_PredYLo,X
    SEC
    SBC #$58
    STA <Temp_Var1
    LDA MP_P_PredYHi,X
    SBC #$00
    BMI .hl_clamp0
    BNE .hl_clampEF
    LDA <Temp_Var1
    CMP #$EF
    BCC .hl_got_t
.hl_clampEF:
    LDA #$EF
    BNE .hl_got_t
.hl_clamp0:
    LDA #$00
.hl_got_t:
    CMP MP_CamMinYLo
    BCS .hl_chk_max
    STA MP_CamMinYLo
.hl_chk_max:
    CMP MP_CamMaxYLo
    BCC .hl_next
    STA MP_CamMaxYLo
.hl_next:
    INX
    BNE .hl_scan
.hl_done:
    ; If vertical spread fits onscreen (max - min <= $78), track midpoint cleanly;
    ; if split wider than viewport (e.g. genuine Raccoon flyers/climbers above $B0),
    ; follow the high group when MP_CamFreeVertReq != 0, else keep ground visible!
    LDA MP_CamMaxYLo
    SEC
    SBC MP_CamMinYLo
    CMP #$79
    BCC .hl_midpoint
    LDA MP_CamFreeVertReq
    BEQ .hl_keep_low
    LDA MP_CamMinYLo
    STA MP_CamTargetYLo
    RTS
.hl_keep_low:
    LDA MP_CamMaxYLo
    SEC
    SBC #$38
    BCS .hl_chk_min_bound
    LDA #$00
.hl_chk_min_bound:
    CMP MP_CamMinYLo
    BCS .hl_set_target
    LDA MP_CamMinYLo
.hl_set_target:
    STA MP_CamTargetYLo
    RTS
.hl_midpoint:
    LDA MP_CamMinYLo
    CLC
    ADC MP_CamMaxYLo
    ROR A
    STA MP_CamTargetYLo
    RTS

; ----------------------------------------------------------------------------
; MP_ComputeVertTarget_VertLevel
; Computes 16-bit target vertical scroll in vertical levels.
; Follows the dominant vertical group using predicted Y (prioritizing fast
; downward descent during collective falls so players fall smoothly together!).
; ----------------------------------------------------------------------------
MP_ComputeVertTarget_VertLevel:
    ; Find leading downward player (max PredY) & highest player (min PredY) + falling vote
    LDA #$FF
    STA MP_CamMinYHi
    STA MP_CamMinYLo
    LDA #$00
    STA MP_CamMaxYHi
    STA MP_CamMaxYLo
    STA MP_CamScratch0      ; count of actively fast-falling players (YVel >= $18)

    LDX #$00
.vl_scan:
    CPX MP_NumPlayers
    BCS .vl_done
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .vl_next

    LDA MP_P_YVel,X
    BMI .vl_not_ff
    CMP #$18
    BCC .vl_not_ff
    INC MP_CamScratch0
.vl_not_ff:
    ; Min PredY
    LDA MP_P_PredYHi,X
    BMI .vl_chk_max         ; ignore negative above-top outliers
    CMP MP_CamMinYHi
    BCC .vl_new_min
    BNE .vl_chk_max
    LDA MP_P_PredYLo,X
    CMP MP_CamMinYLo
    BCS .vl_chk_max
.vl_new_min:
    LDA MP_P_PredYHi,X
    STA MP_CamMinYHi
    LDA MP_P_PredYLo,X
    STA MP_CamMinYLo

.vl_chk_max:
    LDA MP_P_PredYHi,X
    BMI .vl_next
    CMP MP_CamMaxYHi
    BCC .vl_next
    BNE .vl_new_max
    LDA MP_P_PredYLo,X
    CMP MP_CamMaxYLo
    BCC .vl_next
.vl_new_max:
    LDA MP_P_PredYHi,X
    STA MP_CamMaxYHi
    LDA MP_P_PredYLo,X
    STA MP_CamMaxYLo

.vl_next:
    INX
    BNE .vl_scan

.vl_done:
    ; If players are actively diving downward (collective fall!), follow maxY - $60
    ; so fast-falling leaders stay comfortably visible while trailing players fall in naturally!
    LDA MP_CamScratch0
    BEQ .vl_midpoint
    LDA MP_CamMaxYLo
    SEC
    SBC #$60
    STA MP_CamTargetYLo
    LDA MP_CamMaxYHi
    SBC #$00
    BPL .vl_store_t
    LDA #$00
    STA MP_CamTargetYLo
.vl_store_t:
    STA MP_CamTargetYHi
    RTS

.vl_midpoint:
    ; Otherwise average (minY + maxY) / 2 - $58
    LDA MP_CamMinYLo
    CLC
    ADC MP_CamMaxYLo
    STA <MP_Temp1
    LDA MP_CamMinYHi
    ADC MP_CamMaxYHi
    LSR A
    STA <MP_Temp0
    LDA <MP_Temp1
    ROR A
    SEC
    SBC #$58
    STA MP_CamTargetYLo
    LDA <MP_Temp0
    SBC #$00
    BPL .vl_store_t
    LDA #$00
    STA MP_CamTargetYLo
    STA MP_CamTargetYHi
    RTS

; ----------------------------------------------------------------------------
; MP_ManageVerticalOffscreen
; Tracks vertically offscreen living players (MP_CamOffscreenMask, MP_CamVertLevel),
; allows them to continue full world physics uninterrupted, and performs rare
; Level 4 invisible safe reinsertion ONLY when a player is truly stranded offscreen!
; ----------------------------------------------------------------------------
MP_ManageVerticalOffscreen:
    LDA #$00
    STA MP_CamOffscreenMask
    STA MP_CamVertLevel
    LDA #$FF
    STA MP_CamScratch4      ; first onscreen living anchor slot

    LDX #$00
.mvo_loop:
    CPX MP_NumPlayers
    BCS .mvo_after
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .mvo_clr

    ; Check vertical screen delta: (Y - Level_VertScroll)
    LDA MP_P_Y,X
    SEC
    SBC Level_VertScroll
    STA <Temp_Var1
    LDA MP_P_YHi,X
    SBC Level_VertScrollH
    BNE .mvo_offscreen      ; YHi != scrollHi -> offscreen above (<0) or below (>0)!
    LDA <Temp_Var1
    CMP #$C0                ; Status bar starts at Y = 192 ($C0)
    BCS .mvo_offscreen

    ; Onscreen!
    LDA MP_CamScratch4
    BPL .mvo_clr
    STX MP_CamScratch4
.mvo_clr:
    LDA #$00
    STA MP_P_OffscreenF,X
    JMP .mvo_next

.mvo_offscreen:
    LDA MP_CamOffscreenMask
    ORA MP_SlotBitMask,X
    STA MP_CamOffscreenMask
    LDA MP_P_OffscreenF,X
    CMP #$FF
    BEQ .mvo_sat
    INC MP_P_OffscreenF,X
.mvo_sat:
    LDA #$01
    LDY MP_P_OffscreenF,X
    CPY #$78                ; >= 120f -> Level 3 extended separation
    BCC .mvo_lvl
    LDA #$03
.mvo_lvl:
    CMP MP_CamVertLevel
    BCC .mvo_next
    STA MP_CamVertLevel

.mvo_next:
    INX
    BNE .mvo_loop

.mvo_after:
    ; Level 4 Rare Invisible Emergency Reinsertion (checked every 8 frames, only if truly stranded!)
    LDA MP_CamOffscreenMask
    BNE .mvo_has_off
    RTS
.mvo_has_off:
    LDA MP_CamScratch4
    BPL .mvo_has_anc        ; Need onscreen living anchor
    RTS
.mvo_has_anc:
    LDA MP_FrameTick
    AND #$07
    BEQ .mvo_run_emerg
    RTS
.mvo_run_emerg:

    LDX #$00
.mvo_emerg:
    CPX MP_NumPlayers
    BCS .mvo_rts
    LDA MP_CamOffscreenMask
    AND MP_SlotBitMask,X
    BEQ .mvo_enext
    ; Never interrupt pipes/climbing/flying players!
    LDA MP_P_InPipe,X
    ORA MP_P_PipeMove,X
    ORA MP_P_IsClimbing,X
    BNE .mvo_enext

    ; Generous timeout: 240f (4.0s) if falling downward toward screen, 180f (3.0s) if stranded!
    LDA MP_P_YVel,X
    BMI .mvo_chk180
    BEQ .mvo_chk180
    LDA MP_P_OffscreenF,X
    CMP #$F0
    BCC .mvo_enext
    BCS .mvo_reinsert
.mvo_chk180:
    LDA MP_P_OffscreenF,X
    CMP #$B4                ; 180 frames (3.0s)
    BCC .mvo_enext

.mvo_reinsert:
    ; Safe invisible edge reinsertion just above the top edge aligned to anchor X!
    LDY MP_CamScratch4
    LDA MP_P_XHi,Y
    STA MP_P_XHi,X
    LDA MP_P_X,Y
    STA MP_P_X,X
    ; Place at Level_VertScroll - 16 (just above visible top edge -> drops in naturally!)
    LDA Level_VertScroll
    SEC
    SBC #$10
    STA MP_P_Y,X
    STA MP_P_PrevYLo,X
    LDA Level_VertScrollH
    SBC #$00
    STA MP_P_YHi,X
    STA MP_P_PrevYHi,X
    LDA #$00
    STA MP_P_XVel,X
    STA MP_P_YVel,X
    STA MP_P_OffscreenF,X
    LDA #$01
    STA MP_P_InAir,X
    LDA #$30                ; brief grace flash
    STA MP_P_FlashInv,X
    LDA #$04
    STA MP_CamVertLevel
    INC MP_CamEmergCount
    STX MP_CamEmergSlot
    LDA #$01
    STA MP_CamEmergCause
    RTS                     ; max 1 reinsertion per 8-frame tick!

.mvo_enext:
    INX
    BNE .mvo_emerg
.mvo_rts:
    RTS

; ----------------------------------------------------------------------------
; MP_ClampAndUpdateScreenCoords (MERGED single pass -> saves ~450 cycles/frame!)
; 1. Softly clamps living players within horizontal screen bounds [12..232]
;    ONLY stopping outbound velocity; inward motion, jumps, attacks 100% free!
; 2. Computes final SpriteX, SpriteY, AboveTop, and OffScreen in the exact same loop!
; ----------------------------------------------------------------------------
MP_ClampAndUpdateScreenCoords:
    LDX #$00
.cl_loop:
    CPX MP_NumPlayers
    BCC .cl_in_range
    RTS
.cl_in_range:
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BEQ .cl_alive
    CMP #MP_ACTIVE_DYING
    BNE .cl_inactive
    JMP .cl_dying
.cl_inactive:
    LDA #$01
    STA MP_P_OffScreen,X
    JMP .cl_next

.cl_alive:
    ; Compute signed 16-bit screen X = Player_X - Horz_Scroll
    LDA MP_P_X,X
    SEC
    SBC <Horz_Scroll
    STA <Temp_Var1          ; sxLo
    LDA MP_P_XHi,X
    SBC <Horz_Scroll_Hi
    BNE .cl_oob_x           ; sx < 0 or sx >= 256!

    LDA <Temp_Var1
    CMP #$0C                ; 12px left edge
    BCC .cl_left_chk
    CMP #$E8                ; 232px right edge
    BCS .cl_right_chk
    ; Onscreen horizontally! Store SpriteX directly!
    STA MP_P_SpriteX,X
    JMP .cl_do_y

.cl_oob_x:
    BPL .cl_right_chk
.cl_left_chk:
    LDA MP_P_ExtDirty,X
    BEQ .do_clamp_l
    LDA MP_P_EndLevel,X
    ORA MP_P_InPipe,X
    BEQ .do_clamp_l
    JMP .cl_store_sx_off
.do_clamp_l:
    ; In active autoscroll levels (Airships, Tanks, 1-4), NEVER teleport a player through a solid wall!
    ; If autoscroll pushes the left edge > 8px past a blocked player (sx < $F8), trigger clean crush death!
    LDA Level_AScrlConfig
    BEQ .do_clamp_l_normal
    BMI .do_clamp_l_normal
    ; Check if player was pushed off-left (MP_P_XHi:Lo < Horz_Scroll - 8)
    LDA MP_P_X,X
    SEC
    SBC <Horz_Scroll
    STA <Temp_Var2
    LDA MP_P_XHi,X
    SBC <Horz_Scroll_Hi
    BPL .do_clamp_l_normal  ; still >= Horz_Scroll (0..11px from left edge -> gentle nudge ok)
    LDA <Temp_Var2
    CMP #$F4                ; >= 12px behind scrolling left edge -> crushed against solid hull/wall!
    BCS .do_clamp_l_normal
    ; Trigger individual autoscroll crush death (prevents walking inside Airship hulls!)
    LDA #MP_ACTIVE_DYING
    STA MP_P_Active,X
    LDA #$01
    STA MP_P_IsDying,X
    STA MP_AnyDying
    LDA #$C8
    STA MP_P_YVel,X
    LDA #$00
    STA MP_P_XVel,X
    STA MP_P_FlashInv,X
    LDA #$03
    STA MP_P_ExtDirty,X
    LDA Sound_QPlayer
    ORA #SND_PLAYERPIPE
    STA Sound_QPlayer
    JMP .cl_store_sx_off
.do_clamp_l_normal:
    LDA <Horz_Scroll
    CLC
    ADC #$0C
    STA MP_P_X,X
    LDA <Horz_Scroll_Hi
    ADC #$00
    STA MP_P_XHi,X
    LDA #$0C
    STA MP_P_SpriteX,X
    LDA MP_P_XVel,X
    BPL .cl_do_y
    LDA #$00
    STA MP_P_XVel,X
    JMP .cl_do_y

.cl_right_chk:
    LDA MP_P_ExtDirty,X
    BEQ .do_clamp_r
    LDA MP_P_EndLevel,X
    ORA MP_P_InPipe,X
    BEQ .do_clamp_r
    LDA <Temp_Var1
    STA MP_P_SpriteX,X
    JMP .cl_store_sx_off
.do_clamp_r:
    LDA <Horz_Scroll
    CLC
    ADC #$E8
    STA MP_P_X,X
    LDA <Horz_Scroll_Hi
    ADC #$00
    STA MP_P_XHi,X
    LDA #$E8
    STA MP_P_SpriteX,X
    LDA MP_P_XVel,X
    BMI .cl_do_y
    LDA #$00
    STA MP_P_XVel,X
    JMP .cl_do_y

.cl_dying:
    LDA MP_P_X,X
    SEC
    SBC <Horz_Scroll
    STA MP_P_SpriteX,X
    LDA MP_P_XHi,X
    SBC <Horz_Scroll_Hi
    BNE .cl_store_sx_off

.cl_do_y:
    LDA MP_P_Y,X
    SEC
    SBC Level_VertScroll
    STA MP_P_SpriteY,X
    LDA MP_P_YHi,X
    SBC Level_VertScrollH
    STA MP_P_AboveTop,X
    BNE .cl_store_sx_off
    LDA MP_P_SpriteY,X
    CMP #$BF
    BCS .cl_store_sx_off
    LDA #$00
    STA MP_P_OffScreen,X
    JMP .cl_next

.cl_store_sx_off:
    LDA #$01
    STA MP_P_OffScreen,X

.cl_next:
    INX
    JMP .cl_loop
.cl_done:
    RTS

; Keep legacy label for vertical-level path
MP_ClampPlayersToScreenX:
    JMP MP_ClampAndUpdateScreenCoords

; ----------------------------------------------------------------------------
; MP_UpdateAllScreenCoords
; Computes final screen-relative SpriteX, SpriteY, AboveTop, and OffScreen
; for every player slot after camera scrolling completes.
; ----------------------------------------------------------------------------
MP_UpdateAllScreenCoords:
    LDX #$00
.usc_loop:
    CPX MP_NumPlayers
    BCS .usc_done
    LDA MP_P_Active,X
    BEQ .usc_next

    LDA MP_P_X,X
    SEC
    SBC <Horz_Scroll
    STA MP_P_SpriteX,X
    LDA MP_P_XHi,X
    SBC <Horz_Scroll_Hi
    STA <Temp_Var1          ; 0 if horizontally onscreen

    LDA MP_P_Y,X
    SEC
    SBC Level_VertScroll
    STA MP_P_SpriteY,X
    LDA MP_P_YHi,X
    SBC Level_VertScrollH
    STA MP_P_AboveTop,X

    ; OffScreen = 1 if horizontally offscreen OR vertically offscreen (YHi != scrollHi or Y >= $C0)
    ORA <Temp_Var1
    BNE .mark_off
    LDA MP_P_SpriteY,X
    CMP #$C0
    BCS .mark_off
    LDA #$00
    BEQ .set_off
.mark_off:
    LDA #$01
.set_off:
    STA MP_P_OffScreen,X
.usc_next:
    INX
    BNE .usc_loop
.usc_done:
    RTS
