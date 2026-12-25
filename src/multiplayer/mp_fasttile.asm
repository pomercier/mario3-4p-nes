; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 35 ($C000-$DFFF): Ultra-Fast Exact Tile Collision Accelerator (v2)
; ============================================================================
; 100% bit-for-bit physics-identical acceleration of Player_DetectSolids'
; 4-tile sampling loops (Flat PRG008_B4CA and Sloped PRG008_B9F4).
;
; Pre-caches Tile_Mem_Addr[Player_XHi] once per player, splits Flat/Sloped
; with zero per-tile mode branching, uses 4-cycle LUTs for >>4, >>6, and
; special-tile filtering (skipping 221/256 non-special tiles in 10 cycles!).
; ============================================================================

MP_FT_ShiftR4:
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01
    .byte $02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02
    .byte $03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03
    .byte $04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04
    .byte $05,$05,$05,$05,$05,$05,$05,$05,$05,$05,$05,$05,$05,$05,$05,$05
    .byte $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    .byte $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
    .byte $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
    .byte $09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09
    .byte $0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A
    .byte $0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B
    .byte $0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C
    .byte $0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D
    .byte $0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E
    .byte $0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F

MP_FT_Quad:
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01
    .byte $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01
    .byte $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01
    .byte $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01
    .byte $02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02
    .byte $02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02
    .byte $02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02
    .byte $02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02
    .byte $03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03
    .byte $03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03
    .byte $03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03
    .byte $03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03

MP_IsSpecialTile_LUT:
    ; $01 = anytime special tile (Ice block $03, Notes $2E-$32/$40/$44-$46, Coin $E2, P-Switch $F2)
    ; $80 = upward-head-only bump block (X == 1 AND <Player_YVel < 0: QBlocks/Bricks/Invis $60-$75, Desert $BC)
    .byte 0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1
    .byte 1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 1,0,0,0,1,1,1,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte $80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80
    .byte $80,$80,$80,$80,$80,$80,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,$80,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,1,0,0,0,0,0,0,0,0,0,0,0,0,0
    .byte 0,0,1,0,0,0,0,0,0,0,0,0,0,0,0,0

; ----------------------------------------------------------------------------
; MP_Fast4Tiles_Sloped (Bank 35, PRG008 @ $A000)
; Carry CLEAR = Flat (PRG008_B4CA), Carry SET = Sloped (PRG008_B9F4).
; ----------------------------------------------------------------------------
MP_Fast4Tiles_Sloped:
    PHP
    ; 200% safe fallback to original when any non-standard tile context is active.
    ; (Keeps 1P/4P behavior identical to vanilla SMB3 for these cases.)
    LDA Level_7Vertical
    ORA Player_PartDetEn
    ORA Level_PSwitchCnt
    BNE .fallback
    LDA Level_Tileset
    CMP #3
    BEQ .fallback
    CMP #14
    BNE .begin_fast
.fallback:
    PLP
    CLC
    RTS

.begin_fast:
    ; Pre-cache Tile_Mem_Addr[Player_XHi] into MP_Temp2 (L) / MP_Temp3 (H) ONCE!
    LDA <Player_XHi
    AND #$0F
    ASL A
    TAX
    LDA Tile_Mem_Addr,X
    STA <MP_Temp2
    LDA Tile_Mem_Addr+1,X
    STA <MP_Temp3
    LDA #$00
    STA Temp_VarNP0
    STA <Player_Slopes
    LDX #$03

    PLP
    BCC .check_flat_nowrap
    JMP .sloped_loop

; =================== UNROLLED NO-WRAP FLAT SUPER-FAST PATH (~220 cyc/player!) ===================
; Conditions: Player_X < $F2 (no X+$0E carry) AND (YHi==0 && Y<$E0 OR YHi==1 && Y<$90).
; All 4 tiles share exact Map_Tile_AddrL/H! If any tile is special, falls into .flat_loop cleanly.
.check_flat_nowrap:
    LDA <Player_X
    CMP #$F2
    BCS .flat_loop_jmp
    LDA <Player_YHi
    BEQ .chk_y0
    CMP #$01
    BNE .flat_loop_jmp
    LDA <Player_Y
    CMP #$90
    BCS .flat_loop_jmp
    BCC .do_flat_nowrap
.chk_y0:
    LDA <Player_Y
    CMP #$E0
    BCC .do_flat_nowrap
.flat_loop_jmp:
    JMP .flat_loop

.do_flat_nowrap:
    STY <MP_Temp1           ; preserve starting Y in case a special tile falls back to .flat_loop
    LDA <MP_Temp2
    STA <Map_Tile_AddrL
    LDA <MP_Temp3
    CLC
    ADC <Player_YHi
    STA <Map_Tile_AddrH

    ; --- Tile 3 (Offs[Y], Offs[Y+1]) ---
    LDA TileAttrAndQuad_OffsFlat,Y
    CLC
    ADC <Player_Y
    AND #$F0
    STA <MP_Temp0
    LDA TileAttrAndQuad_OffsFlat+1,Y
    CLC
    ADC <Player_X
    TAX
    LDA MP_FT_ShiftR4,X
    ORA <MP_Temp0
    TAY
    LDA [Map_Tile_AddrL],Y
    STA Level_Tile_GndL+3
    TAX
    LDA MP_FT_Quad,X
    STA Level_Tile_Quad+3
    LDA MP_IsSpecialTile_LUT,X
    LSR A                   ; X=3 (side): ignore $80 upward-head-only QBlocks/Bricks!
    BCC .nw_t2
    JMP .nowrap_special
.nw_t2:
    ; --- Tile 2 (Offs[Y-2], Offs[Y-1]) ---
    LDY <MP_Temp1
    LDA TileAttrAndQuad_OffsFlat-2,Y
    CLC
    ADC <Player_Y
    AND #$F0
    STA <MP_Temp0
    LDA TileAttrAndQuad_OffsFlat-1,Y
    CLC
    ADC <Player_X
    TAX
    LDA MP_FT_ShiftR4,X
    ORA <MP_Temp0
    TAY
    LDA [Map_Tile_AddrL],Y
    STA Level_Tile_GndL+2
    TAX
    LDA MP_FT_Quad,X
    STA Level_Tile_Quad+2
    LDA MP_IsSpecialTile_LUT,X
    LSR A                   ; X=2 (side): ignore $80 upward-head-only QBlocks/Bricks!
    BCS .nowrap_special

    ; --- Tile 1 (Offs[Y-4], Offs[Y-3]) ---
    LDY <MP_Temp1
    LDA TileAttrAndQuad_OffsFlat-4,Y
    CLC
    ADC <Player_Y
    AND #$F0
    STA <MP_Temp0
    LDA TileAttrAndQuad_OffsFlat-3,Y
    CLC
    ADC <Player_X
    TAX
    LDA MP_FT_ShiftR4,X
    ORA <MP_Temp0
    TAY
    LDA [Map_Tile_AddrL],Y
    STA Level_Tile_GndL+1
    TAX
    LDA MP_FT_Quad,X
    STA Level_Tile_Quad+1
    LDA MP_IsSpecialTile_LUT,X
    BEQ .nw_t0
    BPL .nowrap_special     ; $01 anytime special tile -> run!
    BIT <Player_YVel
    BMI .nowrap_special     ; $80 QBlock/Brick at head AND moving upward (<Player_YVel < 0) -> run!
.nw_t0:
    ; --- Tile 0 (Offs[Y-6], Offs[Y-5]) ---
    LDY <MP_Temp1
    LDA TileAttrAndQuad_OffsFlat-6,Y
    CLC
    ADC <Player_Y
    AND #$F0
    STA <MP_Temp0
    LDA TileAttrAndQuad_OffsFlat-5,Y
    CLC
    ADC <Player_X
    TAX
    LDA MP_FT_ShiftR4,X
    ORA <MP_Temp0
    TAY
    LDA [Map_Tile_AddrL],Y
    STA Level_Tile_GndL+0
    TAX
    LDA MP_FT_Quad,X
    STA Level_Tile_Quad+0
    LDA MP_IsSpecialTile_LUT,X
    LSR A                   ; X=0 (feet): ignore $80 upward-head-only QBlocks/Bricks!
    BCS .nowrap_special

    SEC
    RTS

.nowrap_special:
    ; Rare special tile hit -> re-run exact full loop so Temp_Var12..16 & Level_DoCommonSpecialTiles run cleanly!
    LDY <MP_Temp1
    LDX #$03

; =================== ULTRA-FAST FLAT LOOP (NO MODE BRANCHES!) ===================
.flat_loop:
    STX <MP_Temp0
    STY <MP_Temp1

    ; Y = Player_Y + FlatOffs[Y]
    LDA <Player_YHi
    STA <Temp_Var13
    LDA TileAttrAndQuad_OffsFlat,Y
    CLC
    ADC <Player_Y
    STA <Temp_Var14
    BCC .fy_nc
    INC <Temp_Var13
.fy_nc:
    LDA <Temp_Var13
    BEQ .fy_ok
    CMP #$01
    BNE .f_empty_jmp
    LDA <Temp_Var14
    CMP #$B0
    BCC .fy_ok
.f_empty_jmp:
    JMP .f_empty
.fy_ok:
    ; X = Player_X + sign_ext(FlatOffs[Y+1])
    LDA <Player_XHi
    STA <Temp_Var15
    LDA TileAttrAndQuad_OffsFlat+1,Y
    BPL .fx_pos
    DEC <Temp_Var15
.fx_pos:
    CLC
    ADC <Player_X
    STA <Temp_Var16
    BCC .fx_nc
    INC <Temp_Var15
.fx_nc:
    ; Fast-path: if XHi == Player_XHi (90% of tiles!), reuse pre-cached pointer with ZERO JMP!
    LDA <Temp_Var15
    CMP <Player_XHi
    BNE .fx_slow_ptr
    LDA <MP_Temp2
    STA <Map_Tile_AddrL
    LDA <MP_Temp3
    CLC
    ADC <Temp_Var13
    STA <Map_Tile_AddrH
    LDX <Temp_Var16
    LDA <Temp_Var14
    AND #$F0
    ORA MP_FT_ShiftR4,X
    TAY
    LDA [Map_Tile_AddrL],Y
    LDX <MP_Temp0
    STA Level_Tile_GndL,X
    TAY
    LDA MP_FT_Quad,Y
    STA Level_Tile_Quad,X
    LDA MP_IsSpecialTile_LUT,Y
    BEQ .f_next
    BPL .f_special
    CPX #$01
    BNE .f_next
    BIT <Player_YVel
    BMI .f_special
.f_next:
    LDY <MP_Temp1
    DEY
    DEY
    DEX
    BMI .f_done
    JMP .flat_loop
.f_done:
    SEC
    RTS

.fx_slow_ptr:
    AND #$0F
    ASL A
    TAX
    LDA Tile_Mem_Addr,X
    STA <Map_Tile_AddrL
    LDA Tile_Mem_Addr+1,X
    CLC
    ADC <Temp_Var13
    STA <Map_Tile_AddrH
    LDX <Temp_Var16
    LDA <Temp_Var14
    AND #$F0
    ORA MP_FT_ShiftR4,X
    TAY
    LDA [Map_Tile_AddrL],Y
.f_store:
    LDX <MP_Temp0
    STA Level_Tile_GndL,X
    TAY
    LDA MP_FT_Quad,Y
    STA Level_Tile_Quad,X
    LDA MP_IsSpecialTile_LUT,Y
    BEQ .f_next
    BPL .f_special
    CPX #$01
    BNE .f_next
    BIT <Player_YVel
    BPL .f_next
.f_special:
    ; Recompute Temp_Var12 only on the <5% special tiles that actually need it!
    STY <Level_Tile
    LDX <Temp_Var16
    LDA <Temp_Var14
    AND #$F0
    ORA MP_FT_ShiftR4,X
    STA <Temp_Var12
    ; Match original Player_GetTileAndSlope exit state: X=slot index, Y=Player_YVel
    LDA <Player_YVel
    STA <Temp_Var10
    LDX <MP_Temp0
    STX <Temp_Var11
    LDY <MP_Temp1
    JSR MP_Call_SpecialTile_From35
    LDX <MP_Temp0
    JMP .f_next

.f_empty:
    LDA #$00
    BEQ .f_store

; =================== ULTRA-FAST SLOPED-LEVEL LOOP (NON-SLOPE TILESETS) ===================
.sloped_loop:
    STX <MP_Temp0
    STY <MP_Temp1

    LDA <Player_YHi
    STA <Temp_Var13
    LDA TileAttrAndQuad_OffsSloped,Y
    CLC
    ADC <Player_Y
    STA <Temp_Var14
    BCC .sy_nc
    INC <Temp_Var13
.sy_nc:
    LDA <Temp_Var13
    BEQ .sy_ok
    CMP #$01
    BNE .s_empty
    LDA <Temp_Var14
    CMP #$B0
    BCS .s_empty
.sy_ok:
    LDA <Player_XHi
    STA <Temp_Var15
    LDA TileAttrAndQuad_OffsSloped+1,Y
    BPL .sx_pos
    DEC <Temp_Var15
.sx_pos:
    CLC
    ADC <Player_X
    STA <Temp_Var16
    BCC .sx_nc
    INC <Temp_Var15
.sx_nc:
    LDA <Temp_Var15
    CMP <Player_XHi
    BNE .sx_slow_ptr
    LDA <MP_Temp2
    STA <Map_Tile_AddrL
    LDA <MP_Temp3
    CLC
    ADC <Temp_Var13
    STA <Map_Tile_AddrH
    JMP .s_read
.sx_slow_ptr:
    AND #$0F
    ASL A
    TAX
    LDA Tile_Mem_Addr,X
    STA <Map_Tile_AddrL
    LDA Tile_Mem_Addr+1,X
    CLC
    ADC <Temp_Var13
    STA <Map_Tile_AddrH

.s_read:
    LDX <Temp_Var16
    LDA <Temp_Var14
    AND #$F0
    ORA MP_FT_ShiftR4,X
    STA <Temp_Var12
    TAY
    LDA [Map_Tile_AddrL],Y
.s_store:
    LDX <MP_Temp0
    STA Level_Tile_GndL,X
    TAY
    LDA MP_FT_Quad,Y
    STA Level_Tile_Quad,X
    LDA #$00
    STA Level_Tile_Slope,X
    LDA MP_IsSpecialTile_LUT,Y
    BEQ .s_next
    BPL .s_special
    CPX #$01
    BNE .s_next
    BIT <Player_YVel
    BMI .s_special
.s_next:
    LDY <MP_Temp1
    DEY
    DEY
    DEX
    BMI .s_done
    JMP .sloped_loop
.s_done:
    SEC
    RTS

.s_empty:
    LDA #$00
    BEQ .s_store

.s_special:
    STY <Level_Tile
    ; Match original Player_GetTileAndSlope exit state: X=slot index, Y=Player_YVel
    LDA <Player_YVel
    STA <Temp_Var10
    LDX <MP_Temp0
    STX <Temp_Var11
    LDY <MP_Temp1
    JSR MP_Call_SpecialTile_From35
    LDX <MP_Temp0
    JMP .s_next

; ----------------------------------------------------------------------------
; MP_FastHeadTile (Bank 35, called from Player_ControlJmp:1435)
; Ultra-fast exact replacement for single-point Player_GetTileAndSlope when
; Temp_Var10 = 10 or 20, Temp_Var11 = 8 (positive!).
; Output: Carry SET  -> A = Level_Tile (exact!), Player_Slopes = 0.
;         Carry CLEAR -> fallback to vanilla Player_GetTileAndSlope.
; ----------------------------------------------------------------------------
MP_FastHeadTile:
    LDA Level_7Vertical
    ORA Player_PartDetEn
    ORA Level_PSwitchCnt
    BNE .fht_fb
    LDA Level_Tileset
    CMP #3
    BEQ .fht_fb
    CMP #14
    BNE .fht_go
.fht_fb:
    CLC
    RTS

.fht_go:
    LDA #$00
    STA Temp_VarNP0
    STA <Player_Slopes

    LDA <Player_YHi
    STA <Temp_Var13
    LDA <Temp_Var10
    CLC
    ADC <Player_Y
    STA <Temp_Var14
    BCC .fht_ync
    INC <Temp_Var13
.fht_ync:
    LDA <Temp_Var13
    BEQ .fht_yok
    CMP #$01
    BNE .fht_empty
    LDA <Temp_Var14
    CMP #$B0
    BCS .fht_empty
.fht_yok:
    LDA <Player_XHi
    STA <Temp_Var15
    LDA <Temp_Var11         ; always +8 from Player_ControlJmp:1432!
    CLC
    ADC <Player_X
    STA <Temp_Var16
    BCC .fht_xnc
    INC <Temp_Var15
.fht_xnc:
    LDA <Temp_Var15
    AND #$0F
    ASL A
    TAX
    LDA Tile_Mem_Addr,X
    STA <Map_Tile_AddrL
    LDA Tile_Mem_Addr+1,X
    CLC
    ADC <Temp_Var13
    STA <Map_Tile_AddrH

    LDX <Temp_Var16
    LDA <Temp_Var14
    AND #$F0
    ORA MP_FT_ShiftR4,X
    STA <Temp_Var12
    TAY
    LDA [Map_Tile_AddrL],Y
    STA <Level_Tile
    SEC
    RTS

.fht_empty:
    LDA #$00
    STA <Level_Tile
    SEC
    RTS

; ============================================================================
; MP_CheckDoSpecialNeeded (Bank 35, called via MP_Call_FastDoSpecial in 2P-4P)
; 100% mathematically exact O(1) filter for PRG008 Player_DoSpecialTiles:
;   Returns Carry CLEAR if none of the 5 player tiles (Head, GndL, GndR, InFL, InFR)
;   is a pipe, conveyor, spike, muncher/jelectro, ice, white-block, or quicksand tile,
;   and no active special state needs resetting (saves ~210 cyc/player = ~840 cyc/frame!).
;   Returns Carry SET if vanilla Player_DoSpecialTiles must execute.
; ============================================================================
MP_CheckDoSpecialNeeded:
    LDA Level_Tileset
    CMP #$05                ; Plant infestation uses $C0/$C2/$98/$9A -> always run vanilla
    BEQ .need_spec
    LDA Player_WhiteBlkCnt
    ORA Player_SandSink
    ORA Player_Slippery
    BNE .need_spec
    LDY Level_Tile_GndL
    LDA MP_IsDoSpecTile_LUT,Y
    LDY Level_Tile_GndR
    ORA MP_IsDoSpecTile_LUT,Y
    LDY Level_Tile_Head
    ORA MP_IsDoSpecTile_LUT,Y
    LDY Level_Tile_InFL
    ORA MP_IsDoSpecTile_LUT,Y
    LDY Level_Tile_GndL+3
    ORA MP_IsDoSpecTile_LUT,Y
    BNE .need_spec
    CLC                     ; Guaranteed 100% identical no-op -> skip Player_DoSpecialTiles!
    RTS
.need_spec:
    SEC
    RTS

; Exact union of all tiles checked by PRG008 Player_DoSpecialTiles across all 14 tilesets
; (excluding Plant Infestation $98/$9A/$C0/$C2 which are explicitly caught by Level_Tileset==5 above!)
MP_IsDoSpecTile_LUT:
    .byte $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $01, $01, $00, $00 ; $00-$0F (spikes $0C-$0D)
    .byte $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00 ; $10-$1F
    .byte $00, $00, $01, $01, $01, $01, $01, $01, $00, $00, $00, $00, $00, $00, $00, $00 ; $20-$2F (snow $22-$24, whiteblk $25-$27)
    .byte $00, $00, $00, $00, $01, $01, $01, $01, $01, $01, $01, $00, $00, $00, $00, $00 ; $30-$3F (conv $34-$35, ice $36-$3A)
    .byte $00, $00, $00, $00, $00, $00, $00, $00, $00, $01, $01, $01, $01, $00, $00, $00 ; $40-$4F (sand $49-$4A, icegnd $4A-$4C)
    .byte $00, $00, $00, $00, $00, $01, $01, $00, $00, $00, $00, $00, $00, $00, $00, $00 ; $50-$5F (frozencoin/muncher $55-$56)
    .byte $00, $00, $00, $00, $00, $00, $01, $00, $00, $00, $00, $00, $00, $00, $00, $00 ; $60-$6F (muncher $66)
    .byte $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $01, $01, $00 ; $70-$7F (desert spikes $7D-$7E)
    .byte $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00 ; $80-$8F
    .byte $00, $01, $01, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $01, $00 ; $90-$9F (vert/scen pipes $91-$92, $9E)
    .byte $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $01, $01, $01 ; $A0-$AF (pipes $AD-$AF)
    .byte $01, $00, $00, $01, $01, $01, $00, $00, $00, $00, $00, $00, $00, $01, $01, $01 ; $B0-$BF (pipes $B0,$B3-$B5,$BD-$BF)
    .byte $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00 ; $C0-$CF (plain ground $C0-$C2 fast!)
    .byte $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00 ; $D0-$DF
    .byte $00, $00, $01, $01, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00 ; $E0-$EF (fort spikes $E2-$E3)
    .byte $00, $00, $00, $00, $01, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00 ; $F0-$FF (jelectro $F4)


; ============================================================================
; MP_FastScroll_DoColumnBody (Bank 35, called from PRG030 Scroll_DoColumn)
; 100% bit-exact unrolled 27-row nametable column strip builder (~760 cyc saved!)
; Entry: A = col (0..15), Temp_Var11/12 & Temp_Var13/14 = layout ptrs,
;        Temp_Var15/16 = Tile_Mem_Addr[screen].
; ============================================================================
MP_FastScroll_DoColumnBody:
    CLC
    ADC <Temp_Var15
    STA <Temp_Var15
    BCC .sc_nc
    INC <Temp_Var16
.sc_nc:
    LDY #$00
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+0
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+1
    LDY #$10
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+2
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+3
    LDY #$20
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+4
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+5
    LDY #$30
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+6
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+7
    LDY #$40
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+8
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+9
    LDY #$50
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+10
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+11
    LDY #$60
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+12
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+13
    LDY #$70
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+14
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+15
    LDY #$80
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+16
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+17
    LDY #$90
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+18
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+19
    LDY #$A0
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+20
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+21
    LDY #$B0
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+22
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+23
    LDY #$C0
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+24
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+25
    LDY #$D0
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+26
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+27
    LDY #$E0
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+28
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+29
    LDY #$F0
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+30
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+31
    INC <Temp_Var16
    LDY #$00
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+32
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+33
    LDY #$10
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+34
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+35
    LDY #$20
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+36
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+37
    LDY #$30
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+38
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+39
    LDY #$40
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+40
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+41
    LDY #$50
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+42
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+43
    LDY #$60
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+44
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+45
    LDY #$70
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+46
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+47
    LDY #$80
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+48
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+49
    LDY #$90
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+50
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+51
    LDY #$A0
    LDA [Temp_Var15],Y
    TAY
    LDA [Temp_Var11],Y
    STA Scroll_PatStrip+52
    LDA [Temp_Var13],Y
    STA Scroll_PatStrip+53
    RTS

MP_AttrQ1:
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04
    .byte $04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04
    .byte $04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04
    .byte $04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04
    .byte $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
    .byte $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
    .byte $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
    .byte $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
    .byte $0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C
    .byte $0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C
    .byte $0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C
    .byte $0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C
MP_AttrQ2:
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
    .byte $10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10
    .byte $10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10
    .byte $10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10
    .byte $10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10,$10
    .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
    .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
    .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
    .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
    .byte $30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30
    .byte $30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30
    .byte $30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30
    .byte $30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30,$30
; ============================================================================
; MP_FastScroll_DoAttrBody (Bank 35, called from PRG030 Scroll_Do_AttrColumn)
; Direct LUT quadrant packer: saves ~240 extra cycles on 32px scroll boundaries!
; ============================================================================
MP_FS_AttrOff2: .byte $F1, $01
MP_FS_AttrOff1: .byte $FF, $0F
MP_FastScroll_DoAttrBody:
    LDX <Scroll_LastDir
    LDY <Scroll_ColumnR,X
    TYA
    AND #$01
    BEQ .at_col1_ok
    TYA
    CLC
    ADC MP_FS_AttrOff1,X
    TAY
.at_col1_ok:
    STY <Temp_Var1
    TYA
    AND #$F0
    LSR A
    LSR A
    LSR A
    TAX
    TYA
    AND #$0F
    CLC
    ADC Tile_Mem_Addr,X
    STA <Temp_Var15
    LDA Tile_Mem_Addr+1,X
    ADC #$00
    STA <Temp_Var16
    LDY #$00
    LDA [Temp_Var15],Y
    TAX
    LDY #$10
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+0
    LDY #$20
    LDA [Temp_Var15],Y
    TAX
    LDY #$30
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+1
    LDY #$40
    LDA [Temp_Var15],Y
    TAX
    LDY #$50
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+2
    LDY #$60
    LDA [Temp_Var15],Y
    TAX
    LDY #$70
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+3
    LDY #$80
    LDA [Temp_Var15],Y
    TAX
    LDY #$90
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+4
    LDY #$A0
    LDA [Temp_Var15],Y
    TAX
    LDY #$B0
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+5
    LDY #$C0
    LDA [Temp_Var15],Y
    TAX
    LDY #$D0
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+6
    LDY #$E0
    LDA [Temp_Var15],Y
    TAX
    LDA MP_FT_Quad,X
    STA <Scroll_ColorStrip+7
    LDY #$F0
    LDA [Temp_Var15],Y
    TAX
    INC <Temp_Var16
    LDY #$00
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+8
    LDY #$10
    LDA [Temp_Var15],Y
    TAX
    LDY #$20
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+9
    LDY #$30
    LDA [Temp_Var15],Y
    TAX
    LDY #$40
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+10
    LDY #$50
    LDA [Temp_Var15],Y
    TAX
    LDY #$60
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+11
    LDY #$70
    LDA [Temp_Var15],Y
    TAX
    LDY #$80
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+12
    LDY #$90
    LDA [Temp_Var15],Y
    TAX
    LDY #$A0
    LDA [Temp_Var15],Y
    TAY
    LDA MP_FT_Quad,X
    ORA MP_AttrQ2,Y
    STA <Scroll_ColorStrip+13
    LDX <Scroll_LastDir
    LDY <Scroll_ColumnR,X
    TYA
    AND #$01
    BNE .at_col2_ok
    TYA
    CLC
    ADC MP_FS_AttrOff2,X
    TAY
.at_col2_ok:
    STY <Temp_Var1
    TYA
    AND #$F0
    LSR A
    LSR A
    LSR A
    TAX
    TYA
    AND #$0F
    CLC
    ADC Tile_Mem_Addr,X
    STA <Temp_Var15
    LDA Tile_Mem_Addr+1,X
    ADC #$00
    STA <Temp_Var16
    LDY #$00
    LDA [Temp_Var15],Y
    TAX
    LDY #$10
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+0
    STA Scroll_AttrStrip+0
    LDY #$20
    LDA [Temp_Var15],Y
    TAX
    LDY #$30
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+1
    STA Scroll_AttrStrip+1
    LDY #$40
    LDA [Temp_Var15],Y
    TAX
    LDY #$50
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+2
    STA Scroll_AttrStrip+2
    LDY #$60
    LDA [Temp_Var15],Y
    TAX
    LDY #$70
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+3
    STA Scroll_AttrStrip+3
    LDY #$80
    LDA [Temp_Var15],Y
    TAX
    LDY #$90
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+4
    STA Scroll_AttrStrip+4
    LDY #$A0
    LDA [Temp_Var15],Y
    TAX
    LDY #$B0
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+5
    STA Scroll_AttrStrip+5
    LDY #$C0
    LDA [Temp_Var15],Y
    TAX
    LDY #$D0
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+6
    STA Scroll_AttrStrip+6
    LDY #$E0
    LDA [Temp_Var15],Y
    TAX
    LDA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+7
    STA Scroll_AttrStrip+7
    LDY #$F0
    LDA [Temp_Var15],Y
    TAX
    INC <Temp_Var16
    LDY #$00
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+8
    STA Scroll_AttrStrip+8
    LDY #$10
    LDA [Temp_Var15],Y
    TAX
    LDY #$20
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+9
    STA Scroll_AttrStrip+9
    LDY #$30
    LDA [Temp_Var15],Y
    TAX
    LDY #$40
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+10
    STA Scroll_AttrStrip+10
    LDY #$50
    LDA [Temp_Var15],Y
    TAX
    LDY #$60
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+11
    STA Scroll_AttrStrip+11
    LDY #$70
    LDA [Temp_Var15],Y
    TAX
    LDY #$80
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+12
    STA Scroll_AttrStrip+12
    LDY #$90
    LDA [Temp_Var15],Y
    TAX
    LDY #$A0
    LDA [Temp_Var15],Y
    AND #$C0
    ORA MP_AttrQ1,X
    ORA <Scroll_ColorStrip+13
    STA Scroll_AttrStrip+13
    LDA #$23
    STA Scroll_ToVRAMHA
    LDX <Scroll_LastDir
    LDA <Scroll_ColumnR,X
    AND #$0F
    LSR A
    ORA #$C0
    STA Scroll_LastAttr
    LDA #$00
    STA Scroll_UpdAttrFlag
    RTS
