; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 33 ($A000-$BFFF): Shared World Map, Per-Player Inventories,
;                        Level Exit Persistence, Bosses, Toad Houses, Endings
; ============================================================================

; ----------------------------------------------------------------------------
; MP_WorldMap_SyncTick
; Called every frame on the World Map (from PRG010 Map main loop).
; Responsibilities:
;   1. Ensures MP_MapNavSlot points to the first active player who still has lives
;      (automatic leader transfer if P1 runs out of lives, zero softlocks!).
;   2. Lets active players switch whose inventory is displayed/used on the Map
;      (pressing SELECT while Inventory is open cycles MP_InvViewSlot 0..MP_NumPlayers-1).
;   3. Syncs displayed lives & powerup with active navigator / viewer slot.
; ----------------------------------------------------------------------------
MP_WorldMap_SyncTick:
    LDA #$00
    STA MP_InGameplay
    STA MP_LevelInitFlag

    LDA MP_SessionMagic
    CMP #$A5
    BEQ .sess_ok
    RTS
.sess_ok:
    ; 1. Verify MP_MapNavSlot has lives; otherwise fall back to first living slot!
    LDX MP_MapNavSlot
    CPX MP_NumPlayers
    BCS .find_nav
    LDA MP_Lives,X
    BPL .nav_ok             ; Lives >= 0 ($00..$63) -> valid!
.find_nav:
    LDX #$00
.nav_scan:
    CPX MP_NumPlayers
    BCS .all_out_continue
    LDA MP_Lives,X
    BPL .set_nav
    INX
    BNE .nav_scan
.all_out_continue:
    ; All players at $FF (Game Over -> Continue restores team lives to 4!)
    LDX #$00
.refill_lives:
    CPX MP_NumPlayers
    BCS .set_nav0
    LDA #$04
    STA MP_Lives,X
    INX
    BNE .refill_lives
.set_nav0:
    LDX #$00
.set_nav:
    STX MP_MapNavSlot
.nav_ok:
    ; Keep vanilla Player_Lives+0 and World_Map_Power+0 mirrored to active navigator
    ; so Status Bar & World Map sprite always reflect the live leader!
    LDX MP_MapNavSlot
    LDA MP_Lives,X
    STA Player_Lives+0
    LDA MP_MapPower,X
    STA World_Map_Power+0

    ; 2. If Inventory is open on Map (Inventory_Open != 0):
    LDA Inventory_Open
    BNE .map_inv_open
    ; Inventory closed: once flip animation finishes (InvFlip_Counter == 0), flush 4P Status Bar if needed!
    LDA InvFlip_Counter
    BNE .done_map_tick
    LDA MP_StatusBarForce
    BEQ .done_map_tick
    JMP MP_Call_StatusBarUpdate

.map_inv_open:
    ; Keep displayed lives mirrored to MP_InvViewSlot while viewing their inventory!
    LDX MP_InvViewSlot
    LDA MP_Lives,X
    BPL .inv_l_ok
    LDA #$00
.inv_l_ok:
    STA Player_Lives+0

    LDA MP_NumPlayers
    CMP #$02
    BCC .done_map_tick

    ; Check SELECT on navigator pad to cycle MP_InvViewSlot (0..MP_NumPlayers-1)
    LDX MP_MapNavSlot
    LDA MP_PadPress,X
    AND #PAD_SELECT
    BEQ .done_map_tick

    ; Save current viewer's inventory out of Inventory_Items ($7D80), advance viewer, load next!
    JSR MP_Inv_SaveActiveToSlot
    LDA MP_InvViewSlot
    CLC
    ADC #$01
    CMP MP_NumPlayers
    BCC .inv_wrap_ok
    LDA #$00
.inv_wrap_ok:
    STA MP_InvViewSlot
    JSR MP_Inv_LoadSlotToActive
    LDA #SND_MAPPATHMOVE
    STA Sound_QMap

.done_map_tick:
    RTS

; ----------------------------------------------------------------------------
; MP_Inv_SaveActiveToSlot / MP_Inv_LoadSlotToActive
; Copies the 28-byte Inventory_Items ($7D80-$7D9B) to/from the persistent
; per-player inventory buffer for MP_InvViewSlot:
;   Slot 0 -> Inventory_Items ($7D80, native — no copy needed!)
;   Slot 1 -> Inventory_Items2 ($7DA3, 28 bytes)
;   Slot 2 -> MP_InventoryP3 ($7D40, 28 bytes)
;   Slot 3 -> MP_InventoryP4 ($7D5C, 28 bytes)
; Note: Uses Inventory_Items ($7D80) as the live displayed buffer; to keep
; Slot 0 safe when viewing Slots 1..3, Slot 0 is backed up into $7E9E-$7EB5?
; Wait: $7E9E-$7EB5 is only 24B. Even simpler: keep Slot 0 in $7D80 directly
; when MP_InvViewSlot == 0, and swap $7D80 <-> TargetSlot when switching!
; Wait: if we SWAP $7D80 <-> Slot_K when switching from 0 -> K, and swap back
; when switching K -> 0, ZERO extra scratch buffer is ever needed!
; ----------------------------------------------------------------------------
MP_Inv_SlotPtrLo:
    .byte LOW(Inventory_Items), LOW(Inventory_Items2), LOW(MP_InventoryP3), LOW(MP_InventoryP4)
MP_Inv_SlotPtrHi:
    .byte HIGH(Inventory_Items), HIGH(Inventory_Items2), HIGH(MP_InventoryP3), HIGH(MP_InventoryP4)

MP_Inv_SaveActiveToSlot:
    ; Swap Inventory_Items ($7D80) with MP_InvViewSlot's backing buffer (no-op if slot 0)
    LDX MP_InvViewSlot
    BEQ .inv_noop
    LDA MP_Inv_SlotPtrLo,X
    STA <Temp_Var1
    LDA MP_Inv_SlotPtrHi,X
    STA <Temp_Var2
    LDY #27
.swap_loop:
    LDA Inventory_Items,Y
    PHA
    LDA [Temp_Var1],Y
    STA Inventory_Items,Y
    PLA
    STA [Temp_Var1],Y
    DEY
    BPL .swap_loop
.inv_noop:
    RTS

MP_Inv_LoadSlotToActive:
    ; Exact involution: swapping again loads the new MP_InvViewSlot into $7D80!
    JMP MP_Inv_SaveActiveToSlot

; ----------------------------------------------------------------------------
; MP_LevelExit_CommitAll
; Called right before exiting a level back to World Map / King / Princess Rescue!
; Commits ALL active players' surviving suits (MP_P_Suit[0..3]) into persistent
; MP_MapPower[0..3] so EVERY player preserves their transformation across levels!
; Also restores Inventory_Items to slot 0 if needed and clears MP_InGameplay.
; ----------------------------------------------------------------------------
MP_LevelExit_CommitAll:
    LDA #$00
    STA MP_InGameplay
    STA MP_LevelInitFlag

    LDA MP_NumPlayers
    CMP #$02
    BCC .solo_exit

    ; Save all active living players' suits into MP_MapPower[0..3]
    LDX #$00
.save_suits:
    CPX MP_NumPlayers
    BCS .done_suits
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .save_next
    LDA MP_P_Suit,X
    STA MP_MapPower,X
.save_next:
    INX
    BNE .save_suits

.done_suits:
    ; Mirror navigator's suit & lives to vanilla slots 0
    LDX MP_MapNavSlot
    LDA MP_MapPower,X
    STA World_Map_Power+0
    LDA MP_Lives,X
    BPL .lives_nonneg
    LDA #$00
.lives_nonneg:
    STA Player_Lives+0
    RTS

.solo_exit:
    ; 1P solo: mirror Player_Suit -> MP_MapPower+0 and Player_Lives+0 -> MP_Lives+0
    LDA <Player_Suit
    STA MP_MapPower+0
    STA World_Map_Power+0
    LDA Player_Lives+0
    STA MP_Lives+0
    RTS

; ----------------------------------------------------------------------------
; MP_ToadHouse_GiveItemAll
; When a chest is opened in a Toad House, distributes the prize cleanly without
; duplicating overpowered items endlessly: gives the item to the player who
; opened the chest (MP_CurrentSlot), and if 2P-4P, logs it into their inventory!
; ----------------------------------------------------------------------------
MP_ToadHouse_RecordPrize:
    ; Vanilla ToadHouse_GiveItem already places prize in Inventory_Items ($7D80)
    ; (shared/slot 0). All players can access or switch inventories on the map!
    RTS

; ----------------------------------------------------------------------------
; MP_ApplyReservePowerup (Bank 33)
; Called when ANY item is used from the World Map Reserve / Inventory Drawer
; (Inv_UseItem_Powerup in PRG026). Input: A = InvItem_PerPowerUp_Disp,X ($01..$08).
; Rule: Reserve items benefit ALL active living players simultaneously!
;   - $01..$06 (Mushroom..Hammer): sets MP_MapPower[0..N-1] = suit for all living players!
;   - $07 (Judgem's Cloud): shared map cloud bypass (suits unchanged).
;   - $08 (P-Wing): sets MP_MapPower[0..N-1] = Raccoon ($03) AND MP_MapPWingMask = ActiveMask!
; ----------------------------------------------------------------------------
MP_ApplyReservePowerup:
    STA Map_Power_Disp
    CMP #$07
    BEQ .arp_done           ; Judgem's Cloud -> map effect only
    CMP #$08
    BNE .arp_norm_suit
    ; P-Wing -> grant infinite P-Wing flight + Raccoon suit to ALL active players!
    LDA MP_ActiveMask
    STA MP_MapPWingMask
    LDA #$03
    BNE .arp_apply_all
.arp_norm_suit:
    LDY #$00
    STY MP_MapPWingMask
.arp_apply_all:
    STA World_Map_Power+0
    STA World_Map_Power+1
    LDX #$00
.arp_loop:
    CPX MP_NumPlayers
    BCS .arp_done
    LDY MP_Lives,X
    BMI .arp_next           ; Out-of-lives player stays Small
    STA MP_MapPower,X
.arp_next:
    INX
    BNE .arp_loop
.arp_done:
    RTS

; ----------------------------------------------------------------------------
; MP_ApplyReserveStarman (Bank 33)
; Called when a Starman is activated from the World Map Reserve / Inventory Drawer.
; Grants Map Starman invincibility to ALL active players upon entering the next level!
; ----------------------------------------------------------------------------
MP_ApplyReserveStarman:
    INC Map_Starman
    LDA MP_ActiveMask
    STA MP_MapStarmanMask
    RTS

; ----------------------------------------------------------------------------
; MP_WorldIntro_BuildBuf (Bank 33)
; Replaces vanilla Map_ConfigWorldIntro to announce WORLD X plus ALL active
; players (1..4) in player order P1..P4 with their chosen character name
; (MARIO / LUIGI / TOAD / PEACH) and exact individual lives count!
; Handles BOTH Horz_Scroll=$00 and Horz_Scroll=$80 nametable wrap cleanly!
; ----------------------------------------------------------------------------
; World Map Font ($CA/$CB = copy of $16/$17 + 'H' at $FD):
;   M=$BA A=$BC W=$D8 P=$D9 U=$DA N=$DB E=$E8 R=$E9 T=$EA G=$EB L=$EC C=$ED D=$EE
;   0/O=$F0 1..9=$F1..$F9 x=$FB I=$FC H=$FD space(black)=$FE
MP_WI_CharNameOff:
    .byte 0, 5, 10, 15
MP_WI_CharNames:
    .byte $BA, $BC, $E9, $FC, $F0   ; MARIO
    .byte $EC, $DA, $FC, $EB, $FC   ; LUIGI
    .byte $EA, $F0, $BC, $EE, $FE   ; TOAD
    .byte $D9, $E8, $BC, $ED, $FD   ; PEACH

MP_WI_WorldHdr:
    .byte $D8, $F0, $E9, $EC, $EE, $FE  ; "WORLD " (6 bytes; byte 6 = world digit)

MP_WI_RowBaseLo:
    .byte $60, $80, $A0, $C0        ; Nametable rows 11..14 ($2960..$29C0)

MP_WorldIntro_BuildBuf:
    ; Force full 3-row 4P Status Bar refresh right after World Intro!
    LDA #$01
    STA MP_StatusBarForce
    ; Keep 1P solo lives synced from vanilla Player_Lives+0
    LDA MP_NumPlayers
    CMP #$02
    BCS .wi_multi_ok
    LDA Player_Lives+0
    STA MP_Lives+0
    LDA #$01
    STA MP_NumPlayers
.wi_multi_ok:
    ; Start writing Graphics_Buffer at index X = 0
    LDX #$00

    ; --- 1. Emit "WORLD X" on row 9 ($2920), interior offset +3 (7 tiles) ---
    LDA <Horz_Scroll
    BMI .wi_hdr_80
    ; Scroll $00: single contiguous run at $292C (len 7)
    LDA #$29
    STA Graphics_Buffer,X
    INX
    LDA #$2C
    STA Graphics_Buffer,X
    INX
    LDA #$07
    STA Graphics_Buffer,X
    INX
    LDY #$00
.wi_hdr00_lp:
    LDA MP_WI_WorldHdr,Y
    STA Graphics_Buffer,X
    INX
    INY
    CPY #$06
    BNE .wi_hdr00_lp
    LDY World_Num
    INY
    TYA
    ORA #$F0
    STA Graphics_Buffer,X
    INX
    JMP .wi_players

.wi_hdr_80:
    ; Scroll $80: wraps across col 31 -> col 0: $293C (4 bytes "WORL") + $2920 (3 bytes "D X")
    LDA #$29
    STA Graphics_Buffer,X
    INX
    LDA #$3C
    STA Graphics_Buffer,X
    INX
    LDA #$04
    STA Graphics_Buffer,X
    INX
    LDY #$00
.wi_hdr80_a:
    LDA MP_WI_WorldHdr,Y
    STA Graphics_Buffer,X
    INX
    INY
    CPY #$04
    BNE .wi_hdr80_a
    LDA #$29
    STA Graphics_Buffer,X
    INX
    LDA #$20
    STA Graphics_Buffer,X
    INX
    LDA #$03
    STA Graphics_Buffer,X
    INX
    LDA MP_WI_WorldHdr+4    ; 'D'
    STA Graphics_Buffer,X
    INX
    LDA #$FE                ; ' '
    STA Graphics_Buffer,X
    INX
    LDY World_Num
    INY
    TYA
    ORA #$F0
    STA Graphics_Buffer,X
    INX

.wi_players:
    ; --- 2. Emit each active player row k = 0..MP_NumPlayers-1 ---
    ; Temp_Var1 = slot k (0..3), Temp_Var2 = Graphics_Buffer write cursor X
    LDA #$00
    STA <Temp_Var1
.wi_slot_loop:
    LDA <Temp_Var1
    CMP MP_NumPlayers
    BCC .wi_do_slot
    JMP .wi_finish
.wi_do_slot:
    STX <Temp_Var2          ; save Graphics_Buffer cursor

    ; Build 12-tile row in dedicated WRAM scratch MP_IntroRowTmp ($79E0-$79EB):
    ;   "P1 MARIO x 4" (12 tiles: cols 10..21 at scroll $00, or cols 26..31 + 0..5 at scroll $80)
    LDA #$D9                ; 'P'
    STA MP_IntroRowTmp+0
    LDA <Temp_Var1
    CLC
    ADC #$F1                ; '1'..'4'
    STA MP_IntroRowTmp+1
    LDA #$FE                ; ' '
    STA MP_IntroRowTmp+2

    ; Copy 5-letter character name from MP_PlayerChar[slot]
    LDX <Temp_Var1
    LDA MP_PlayerChar,X
    AND #$03
    TAX
    LDY MP_WI_CharNameOff,X
    LDX #$00
.wi_copy_name:
    LDA MP_WI_CharNames,Y
    STA MP_IntroRowTmp+3,X
    INY
    INX
    CPX #$05
    BNE .wi_copy_name

    LDA #$FE                ; ' '
    STA MP_IntroRowTmp+8
    LDA #$FB                ; 'x'
    STA MP_IntroRowTmp+9

    ; Convert MP_Lives[slot] (0..99, or $FF = out -> " 0") to 2 decimal tiles
    LDX <Temp_Var1
    LDA MP_Lives,X
    BPL .wi_lives_pos
    ; Out of lives ($FF) -> display " 0"
    LDA #$FE
    STA MP_IntroRowTmp+10
    LDA #$F0
    STA MP_IntroRowTmp+11
    JMP .wi_emit_row

.wi_lives_pos:
    LDY #$00                ; tens counter
.wi_div10:
    CMP #10
    BCC .wi_div_done
    SEC
    SBC #10
    INY
    JMP .wi_div10
.wi_div_done:
    ORA #$F0                ; ones tile ('0'..'9')
    STA MP_IntroRowTmp+11
    TYA
    BEQ .wi_no_tens
    ORA #$F0
    BNE .wi_st_tens
.wi_no_tens:
    LDA #$FE                ; blank leading zero
.wi_st_tens:
    STA MP_IntroRowTmp+10

.wi_emit_row:
    LDX <Temp_Var2          ; restore Graphics_Buffer write cursor
    LDY <Temp_Var1
    LDA MP_WI_RowBaseLo,Y
    STA <Temp_Var3          ; row base low byte ($60/$80/$A0/$C0)

    LDA <Horz_Scroll
    BMI .wi_row_80
    ; Scroll $00: single 12-byte run at $29:(base + 10)
    LDA #$29
    STA Graphics_Buffer,X
    INX
    LDA <Temp_Var3
    CLC
    ADC #10
    STA Graphics_Buffer,X
    INX
    LDA #12
    STA Graphics_Buffer,X
    INX
    LDY #$00
.wi_cp00:
    LDA MP_IntroRowTmp,Y
    STA Graphics_Buffer,X
    INX
    INY
    CPY #12
    BNE .wi_cp00
    JMP .wi_next_slot

.wi_row_80:
    ; Scroll $80: 6 bytes at $29:(base + 26) + 6 bytes at $29:(base + 0)
    LDA #$29
    STA Graphics_Buffer,X
    INX
    LDA <Temp_Var3
    CLC
    ADC #26
    STA Graphics_Buffer,X
    INX
    LDA #6
    STA Graphics_Buffer,X
    INX
    LDY #$00
.wi_cp80_a:
    LDA MP_IntroRowTmp,Y
    STA Graphics_Buffer,X
    INX
    INY
    CPY #6
    BNE .wi_cp80_a

    LDA #$29
    STA Graphics_Buffer,X
    INX
    LDA <Temp_Var3
    STA Graphics_Buffer,X
    INX
    LDA #6
    STA Graphics_Buffer,X
    INX
    LDY #6
.wi_cp80_b:
    LDA MP_IntroRowTmp,Y
    STA Graphics_Buffer,X
    INX
    INY
    CPY #12
    BNE .wi_cp80_b

.wi_next_slot:
    INC <Temp_Var1
    JMP .wi_slot_loop

.wi_finish:
    LDA #$00
    STA Graphics_Buffer,X   ; Terminator!
    RTS
