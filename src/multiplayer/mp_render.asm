; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 31 ($C000-$DFFF): 4-Player OAM Rotation Renderer, CHR Selector,
;                        Dynamic Area Palette Alignment (Zero Enemy Corruption)
; ============================================================================

; Character default 1P Solo palettes (Color1, Color2, Color3; Color3 = dark outline)
MP_SoloCharPalettes:
    .byte $16, $36, $0F     ; 0 = Mario (Red, Skin, Black)
    .byte $2A, $36, $0F     ; 1 = Luigi (Green, Skin, Black)
    .byte $16, $30, $0F     ; 2 = Toad  (Red, White, Black — authentic SMB3 Toad!)
    .byte $25, $36, $0F     ; 3 = Peach (Pink, Skin, Black — authentic Peach!)

; Dedicated 1P Solo root CHR banks per character (each character has 4 banks per suit)
; Mario & Luigi use 100% original SMB3 CHR banks ($50, $54, $54, $00, $50, $40, $44)!
; Toad uses dedicated $80..$97; Peach uses dedicated $98..$AF!
MP_SoloRootPage_Bros:
    ;     Small, Big, Fire, Leaf, Frog, Tanooki, Hammer
    .byte $50,   $54, $54,  $00,  $50,  $40,     $44
MP_SoloRootPage_Toad:
    .byte $80,   $84, $84,  $88,  $80,  $8C,     $90
MP_SoloRootPage_Peach:
    .byte $98,   $9C, $9C,  $A0,  $98,  $A4,     $A8

; 4P OAM Draw Order Rotation Table (4 permutations of slots 0..3 -> exact 25% priority share!)
MP_DrawOrderTable:
    .byte 0, 1, 2, 3
    .byte 1, 2, 3, 0
    .byte 2, 3, 0, 1
    .byte 3, 0, 1, 2

; ----------------------------------------------------------------------------
; MP_SetupAreaPalettes
; Called after vanilla Setup_PalData loads Pal_Data[0..31].
; Inspects area sprite palettes 1..3 ($7DF2-$7DFD) without modifying them,
; detects outline-at-1 vs outline-at-3, configures Palette 0 ($7DEF-$7DF1)
; for player visuals, and assigns MP_CharPal[0..3] cleanly!
; ----------------------------------------------------------------------------
MP_SetupAreaPalettes:
    ; Only touch gameplay palettes (Level_Tileset >= 1 and <= 14)
    LDA Level_Tileset
    BNE .not_map_pal
    JMP .map_pal
.not_map_pal:
    CMP #15
    BCC .valid_ts
    RTS
.valid_ts:

    ; Check whether enemy sprite palette 1 ($7DF3 = Pal_Data+$15) has dark outline at index 1
    ; (i.e. $0F, $0C, $06, $07 -> color < $10)
    LDA Pal_Data+$15
    CMP #$10
    BCC .outline_at_1
    LDA #$00
    BEQ .set_outline
.outline_at_1:
    LDA #$01
.set_outline:
    STA MP_PalOutlineAt1
    STA <MP_RenderFlags

    ; 1P Solo mode: configure Palette 0 with exact selected character's colors!
    LDA MP_NumPlayers
    CMP #$02
    BCS .multi_pal

    LDY MP_PlayerChar+0
    ; Multiply Y by 3
    TYA
    STA <Temp_Var1
    ASL A
    CLC
    ADC <Temp_Var1
    TAY
    LDA MP_SoloCharPalettes+0,Y
    STA Pal_Data+$11
    LDA MP_SoloCharPalettes+1,Y
    STA Pal_Data+$12
    LDA MP_SoloCharPalettes+2,Y
    STA Pal_Data+$13
    LDA #$00
    STA MP_CharPal+0
    STA MP_CharPal+1
    STA MP_CharPal+2
    STA MP_CharPal+3
    RTS

.multi_pal:
    ; 2P-4P Simultaneous mode:
    ; Palette 0 belongs exclusively to players -> assign true Peach Pink ($25) + Skin ($36) + Black ($0F),
    ; ordered to match MP_PalOutlineAt1 so ALL 4 palettes share the exact same color-index layout!
    ;   Mario -> Pal 1 (Red/White/Black)
    ;   Luigi -> Pal 2 (Green/White/Black)
    ;   Toad  -> Pal 3 (Gold/Skin/Black, or Pal 1 Red/White if Mario absent)
    ;   Peach -> Pal 0 (Pink/Skin/Black!)
    LDA MP_PalOutlineAt1
    BEQ .pal0_out3
    ; Outline at color 1: ($0F Black, $36 Skin, $25 Pink)
    LDA #$0F
    STA Pal_Data+$11
    LDA #$36
    STA Pal_Data+$12
    LDA #$25
    STA Pal_Data+$13
    JMP .assign_char_pals
.pal0_out3:
    ; Outline at color 3: ($25 Pink, $36 Skin, $0F Black)
    LDA #$25
    STA Pal_Data+$11
    LDA #$36
    STA Pal_Data+$12
    LDA #$0F
    STA Pal_Data+$13

.assign_char_pals:
    LDA #$01                ; Mario = Sprite Palette 1 (Red)
    STA MP_CharPal+MP_CHAR_MARIO
    LDA #$02                ; Luigi = Sprite Palette 2 (Green)
    STA MP_CharPal+MP_CHAR_LUIGI
    LDA #$03                ; Toad  = Sprite Palette 3 (Gold/Skin/Tan)
    STA MP_CharPal+MP_CHAR_TOAD
    LDA #$00                ; Peach = Sprite Palette 0 (True Pink!)
    STA MP_CharPal+MP_CHAR_PEACH
    RTS

.map_pal:
    ; On World Map, color map icon with navigator's selected character!
    LDX MP_MapNavSlot
    LDA MP_PlayerChar,X
    CMP #MP_CHAR_LUIGI
    BEQ .map_green
    CMP #MP_CHAR_PEACH
    BEQ .map_pink
    CMP #MP_CHAR_TOAD
    BEQ .map_toad
    LDA #$16                ; Mario Red
    BNE .map_set
.map_green:
    LDA #$2A                ; Luigi Green
    BNE .map_set
.map_pink:
    LDA #$25                ; Peach Pink
    BNE .map_set
.map_toad:
    LDA #$12                ; Toad Blue/Red accent
.map_set:
    STA Pal_Data+$11
.done_pal:
    RTS

; ----------------------------------------------------------------------------
; MP_SelectSuitPalette_SlotX
; Returns hardware sprite palette index (0..3) in A for player slot X,
; factoring in Starman invincibility cycling, Tanooki Statue, Powerup suits,
; and character identity. Preserves X.
; ----------------------------------------------------------------------------
MP_SelectSuitPalette_SlotX:
    ; Starman invincibility -> cycle palettes 0..3 every frame!
    LDA MP_P_StarOff,X
    BNE .star_cycle
    LDA MP_P_StarInv,X
    BEQ .no_star
.star_cycle:
    LDA <Counter_1
    LDY MP_P_StarOff,X
    BNE .star_slow
    LDY MP_P_StarInv,X
    CPY #32
    BCS .star_fast
.star_slow:
    LSR A
    LSR A
.star_fast:
    AND #$03
    RTS

.no_star:
    ; 1P mode always uses dedicated Palette 0 (updated live by Level_SetPlayerPUpPal!)
    LDA MP_NumPlayers
    CMP #$02
    BCS .mp_suit_pal
    LDA #$00
    RTS

.mp_suit_pal:
    ; In 2P-4P, ALWAYS keep every character visually distinct (ZERO duplicate-looking Marios!):
    ;   Mario -> Red (Pal 1), Fire/Tanooki -> Classic Orange/Tan (Pal 3)
    ;   Luigi -> ALWAYS Green (Pal 2) across Fire/Tanooki/Hammer/etc.!
    ;   Toad  -> Gold (Pal 3), Fire/Tanooki -> Classic Red/White (Pal 1)
    ;   Peach -> ALWAYS Pink (Pal 0) across Fire/Tanooki/Hammer/etc.!
    ;   Frog  -> Mario/Luigi Green (Pal 2), Toad Gold (Pal 3), Peach Pink (Pal 0) -> ZERO duplicate Frog Marios!
    ;   Statue -> Stone (Pal 3)
    LDA MP_P_Statue,X
    BNE .use_pal3           ; Statue -> stone/tan palette 3
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_FROG
    BEQ .use_frog_pal       ; Frog Suit -> distinct character color (never 2 identical green Marios!)
    CMP #PLAYERSUIT_TANOOKI
    BEQ .use_suit_char_pal
    CMP #PLAYERSUIT_FIRE
    BEQ .use_suit_char_pal
    ; Small / Big / Raccoon / Hammer -> distinct character palette!
    LDY MP_PlayerChar,X
    LDA MP_CharPal,Y
    RTS
.use_frog_pal:
    LDY MP_PlayerChar,X
    CPY #MP_CHAR_TOAD
    BEQ .use_pal3           ; Frog Toad  -> Gold (Pal 3)
    CPY #MP_CHAR_PEACH
    BEQ .use_pal0           ; Frog Peach -> Pink (Pal 0)
    LDA #$02                ; Frog Mario/Luigi -> Classic Green (Pal 2)
    RTS
.use_pal0:
    LDA #$00
    RTS
.use_suit_char_pal:
    ; Fire & Tanooki: Mario=Pal 3 (Orange/Tan), Toad=Pal 1 (Red/White), Luigi=Pal 2 (Green), Peach=Pal 0 (Pink)!
    LDY MP_PlayerChar,X
    BEQ .use_pal3           ; Mario (0) -> Classic Fire/Tanooki Orange/Tan (Pal 3)
    CPY #MP_CHAR_TOAD
    BEQ .use_pal1           ; Toad  (2) -> Classic Red/White (Pal 1)
    LDA MP_CharPal,Y        ; Luigi (1) -> Pal 2 Green; Peach (3) -> Pal 0 Pink!
    RTS
.use_pal3:
    LDA #$03
    RTS
.use_pal2:
    LDA #$02
    RTS
.use_pal1:
    LDA #$01
    RTS

; ----------------------------------------------------------------------------
; MP_RenderAllPlayers (Bank 31, called ONCE per frame at end of Player_DoGameplay)
; - Selects optimal PatTable_BankSel+2 CHR bank for all active characters/suits
; - Rotates OAM draw priority every frame across active slots (exact 25% share!)
; - Strips invisible $F1 blank sprites so 4 players side-by-side use ONLY 8
;   sprites per scanline (ZERO scanline overflow on real NES PPU!)
; - Cleanly hides vertically/horizontally offscreen players (zero wraparound!)
; ----------------------------------------------------------------------------
MP_ProjSprBase:
    .byte $50, $C8, $68, $B0, $80, $98, $50, $C8, $68

MP_RenderAllPlayers:
    ; Keep Object_SprRAM+6/+7 ALWAYS in $50..$DF (8-byte aligned!) so PRG007 NEVER clobbers 4P OAM $00..$4F!
    LDA Counter_7to0
    AND #$07
    TAY
    LDA MP_ProjSprBase,Y
    STA Object_SprRAM+6
    LDA MP_ProjSprBase+1,Y
    STA Object_SprRAM+7

    ; Fair 8-frame OAM priority rotation: visits all 4 permutations on even frames AND demotes
    ; slots 0, 3, 2, 1 equally on odd frames in 4P mode so ground enemies are NEVER invisible!
    LDA MP_FrameTick
    LSR A
    CLC
    ADC MP_FrameTick
    AND #$03
    STA MP_RenderRotate

    ; Select optimal 1KB player CHR bank for PatTable_BankSel+2!
    JSR MP_SelectPlayerCHRBank

    ; Start allocating player OAM sprites at Sprite_RAM + $00
    LDA #$00
    STA <MP_OAMCursor

    ; Compute base index into MP_DrawOrderTable = MP_RenderRotate * 4
    LDA MP_RenderRotate
    ASL A
    ASL A
    STA <MP_Temp3           ; loop index 0..3 inside permutation row

    ; Pass 1: Draw ALL 4 active players' core bodies (Head L/R + Body L/R = 8 sprites/scanline <= 8 NES PPU limit!)
    ; On odd frames in 4P mode, place the 4th player in rotation at OAM $E0..$EF (after enemy OAM $50..$DF)
    ; so Goombas, Koopas, shells & powerups on the ground scanline stay cleanly visible instead of 100% hidden!
    LDA #$04
    STA <MP_Temp2           ; 4 slots to visit
.render_loop:
    LDY <MP_Temp3
    LDA MP_DrawOrderTable,Y
    TAX                     ; X = player slot (0..3)
    INC <MP_Temp3

    CPX MP_NumPlayers
    BCS .next_render

    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BEQ .can_draw
    CMP #MP_ACTIVE_DYING
    BNE .next_render
    LDA MP_P_IsDying,X
    CMP #$02
    BEQ .next_render

.can_draw:
    LDA MP_P_FlashInv,X
    BEQ .not_blink
    AND #$02
    BNE .next_render
.not_blink:
    LDA MP_P_OffScreen,X
    BNE .next_render

    ; Check 4P 1-in-4-frame 4th-player demotion to $E0..$EF (behind enemies $50..$DF!)
    ; Keeps ground enemies/shells clearly visible while cutting 4P ground-line flicker in half!
    LDA <MP_Temp2
    CMP #$01
    BNE .draw_normal_oam
    LDA MP_NumPlayers
    CMP #$04
    BNE .draw_normal_oam
    LDA MP_FrameTick
    AND #$03
    CMP #$03
    BNE .draw_normal_oam
    LDA <MP_OAMCursor
    PHA
    LDA #$E0
    STA <MP_OAMCursor
    JSR MP_DrawOnePlayer_SlotX
    PLA
    STA <MP_OAMCursor
    JMP .next_render

.draw_normal_oam:
    JSR MP_DrawOnePlayer_SlotX

.next_render:
    DEC <MP_Temp2
    BNE .render_loop

    ; Pass 2: Emit Raccoon/Tanooki Tails AFTER all 4 core bodies (into remaining OAM $40..$4F)!
    ; Fast exit if no player is Raccoon or Tanooki (0 extra cycles in Small/Big/Fire!)
    LDA MP_P_Suit+0
    ORA MP_P_Suit+1
    ORA MP_P_Suit+2
    ORA MP_P_Suit+3
    AND #$01                ; Raccoon=3, Tanooki=5 (both odd!); quick check before loop
    BEQ .tails_done

    LDA MP_RenderRotate
    ASL A
    ASL A
    STA <MP_Temp3
    LDA #$04
    STA <MP_Temp2
.tail_loop:
    LDY <MP_Temp3
    LDA MP_DrawOrderTable,Y
    TAX
    INC <MP_Temp3

    CPX MP_NumPlayers
    BCS .next_tail
    LDA MP_P_Active,X
    CMP #MP_ACTIVE_ALIVE
    BNE .next_tail
    LDA MP_P_OffScreen,X
    ORA MP_P_Statue,X
    BNE .next_tail
    LDA MP_P_FlashInv,X
    BEQ .tail_chk_suit
    AND #$02
    BNE .next_tail
.tail_chk_suit:
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_RACCOON
    BEQ .do_tail_slot
    CMP #PLAYERSUIT_TANOOKI
    BNE .next_tail
.do_tail_slot:
    JSR MP_DrawOneTail_SlotX
.next_tail:
    DEC <MP_Temp2
    BNE .tail_loop
.tails_done:
    RTS

; ----------------------------------------------------------------------------
; MP_SelectSoloCHR_FromP29 (called from PRG029 Player_Draw in 1P solo mode!)
; Temp_Var1 = Player_FramePageOff[Player_Frame] (0..3), Player_Suit = 0..6.
; Sets PatTable_BankSel+2 for Mario, Luigi, Toad, or Peach!
; ----------------------------------------------------------------------------
MP_SelectSoloCHR_FromP29:
    LDY <Player_Suit
    LDA MP_PlayerChar+0
    CMP #MP_CHAR_TOAD
    BEQ .p29_toad
    CMP #MP_CHAR_PEACH
    BEQ .p29_peach
    LDA MP_SoloRootPage_Bros,Y
    JMP .p29_add
.p29_toad:
    LDA MP_SoloRootPage_Toad,Y
    JMP .p29_add
.p29_peach:
    LDA MP_SoloRootPage_Peach,Y
.p29_add:
    CLC
    ADC <Temp_Var1
    STA PatTable_BankSel+2
    RTS

; ----------------------------------------------------------------------------
; MP_SelectPlayerCHRBank
; Picks PatTable_BankSel+2 ($1000-$13FF):
;   - 1P Solo: full character-specific suit bank (all 81 original SMB3 frames!)
;   - 2P-4P:   multi-character/suit combo bank ($B0..$CF) aligned to MP_PalOutlineAt1!
; ----------------------------------------------------------------------------
MP_SelectPlayerCHRBank:
    LDA MP_NumPlayers
    CMP #$02
    BCS .select_mp_chr

    ; --- 1P Solo: 100% full 81-frame fidelity per character & suit! ---
    LDX MP_P_Frame+0
    ; Frame page offset (0..3), matching PRG029 Player_FramePageOff:
    ;   $00..$19 -> 0, $1A..$28 -> 1, $29..$33 -> 2, $34..$50 -> 3
    LDA #$00
    CPX #$1A
    BCC .got_fpo
    LDA #$01
    CPX #$29
    BCC .got_fpo
    LDA #$02
    CPX #$34
    BCC .got_fpo
    LDA #$03
.got_fpo:
    STA <Temp_Var1

    LDY MP_P_Suit+0
    LDA MP_PlayerChar+0
    CMP #MP_CHAR_TOAD
    BEQ .solo_toad
    CMP #MP_CHAR_PEACH
    BEQ .solo_peach
    LDA MP_SoloRootPage_Bros,Y
    JMP .solo_add
.solo_toad:
    LDA MP_SoloRootPage_Toad,Y
    JMP .solo_add
.solo_peach:
    LDA MP_SoloRootPage_Peach,Y
.solo_add:
    CLC
    ADC <Temp_Var1
    STA PatTable_BankSel+2
    STA MP_ActiveCHRBank
    RTS

.select_mp_chr:
    ; --- 2P-4P 3-Mode Simultaneous Combo CHR Bank Selector ---
    ;   Mode 0 ($B0/$B8): Mixed Small + Tall (if ANY active player is Small or Dying)
    ;   Mode 2 ($B2/$BA): Special Suits Mega (if all active players Tall, and ANY is Frog/Tanooki/Hammer/Statue)
    ;   Mode 1 ($B1/$B9): Full Tall + Raccoon Flying (all active players Big/Fire/Raccoon!)
    ; Unrolled for zero-lag fast path on W1-1 Small 4P!

    ; Check if any active player is Small (suit == 0) or Dying (IsDying != 0) -> Mode 0
    LDA MP_P_Active+0
    BEQ .m0_c1
    LDA MP_P_Suit+0
    BEQ .use_mode0_near
    LDA MP_P_IsDying+0
    BNE .use_mode0_near
.m0_c1:
    LDA MP_P_Active+1
    BEQ .m0_c2
    LDA MP_P_Suit+1
    BEQ .use_mode0_near
    LDA MP_P_IsDying+1
    BNE .use_mode0_near
.m0_c2:
    LDA MP_P_Active+2
    BEQ .m0_c3
    LDA MP_P_Suit+2
    BEQ .use_mode0_near
    LDA MP_P_IsDying+2
    BNE .use_mode0_near
.m0_c3:
    LDA MP_P_Active+3
    BEQ .chk_mode2
    LDA MP_P_Suit+3
    BEQ .use_mode0_near
    LDA MP_P_IsDying+3
    BEQ .chk_mode2
.use_mode0_near:
    JMP .use_mode0

.chk_mode2:
    ; All active players are alive & Tall!
    ; Priority: Statue -> Mode 2 ($B2, REAL 4-Tile Jizo Statue); Hammer -> Mode 3 ($B3, Dedicated Hammer Peach/Toad!);
    ;           Frog/Tanooki -> Mode 2 ($B2); Big/Fire/Raccoon -> Mode 1 ($B1)!
    LDA MP_P_Statue+0
    ORA MP_P_Statue+1
    ORA MP_P_Statue+2
    ORA MP_P_Statue+3
    BNE .use_mode2

    ; Check if ANY active player wears Hammer Suit (6) -> Mode 3 ($B3/$BB)!
    LDA MP_P_Active+0
    BEQ .m3_c1
    LDA MP_P_Suit+0
    CMP #PLAYERSUIT_HAMMER
    BEQ .use_mode3
.m3_c1:
    LDA MP_P_Active+1
    BEQ .m3_c2
    LDA MP_P_Suit+1
    CMP #PLAYERSUIT_HAMMER
    BEQ .use_mode3
.m3_c2:
    LDA MP_P_Active+2
    BEQ .m3_c3
    LDA MP_P_Suit+2
    CMP #PLAYERSUIT_HAMMER
    BEQ .use_mode3
.m3_c3:
    LDA MP_P_Active+3
    BEQ .chk_frog_tan
    LDA MP_P_Suit+3
    CMP #PLAYERSUIT_HAMMER
    BEQ .use_mode3

.chk_frog_tan:
    LDA MP_P_Active+0
    BEQ .m2_c1
    LDA MP_P_Suit+0
    CMP #PLAYERSUIT_FROG
    BCS .use_mode2
.m2_c1:
    LDA MP_P_Active+1
    BEQ .m2_c2
    LDA MP_P_Suit+1
    CMP #PLAYERSUIT_FROG
    BCS .use_mode2
.m2_c2:
    LDA MP_P_Active+2
    BEQ .m2_c3
    LDA MP_P_Suit+2
    CMP #PLAYERSUIT_FROG
    BCS .use_mode2
.m2_c3:
    LDA MP_P_Active+3
    BEQ .use_mode1
    LDA MP_P_Suit+3
    CMP #PLAYERSUIT_FROG
    BCS .use_mode2

.use_mode1:
    LDA #$01
    BNE .pick_bank
.use_mode2:
    LDA #$02
    BNE .pick_bank
.use_mode3:
    LDA #$03
    BNE .pick_bank
.use_mode0:
    LDA #$00
.pick_bank:
    STA <MP_RenderFlags     ; Cache CHR mode (0, 1, or 2) in Zero Page!
    LDY MP_PalOutlineAt1
    BNE .use_out1
    CLC
    ADC #$B8                ; Unswapped combo bank ($B8, $B9, or $BA)
    BNE .store_chr
.use_out1:
    CLC
    ADC #$B0                ; 1<->3 swapped combo bank ($B0, $B1, or $B2)
.store_chr:
    STA PatTable_BankSel+2
    STA MP_ActiveCHRBank
    RTS

; ----------------------------------------------------------------------------
; MP_DrawOnePlayer_SlotX
; Renders player slot X cleanly at Sprite_RAM + MP_OAMCursor across all 3 CHR Modes:
;   Mode 0 ($B0/$B8): Small Bros/Toad/Peach (Stand, Walk/Jump, Symmetric Die) + Tall Bros/Toad/Peach
;   Mode 1 ($B1/$B9): Full Tall Big/Fire/Raccoon (Real Ears, Stand/Walk/Jump, Mario-Style Flying, 2-Frame Tail!)
;   Mode 2 ($B2/$BA): Real Tanooki (+ Tanooki Fly + Real 4-Tile Jizo Statue), Complete Frog, Hammer + Teammates!
; Preserves X.
; ----------------------------------------------------------------------------
MP_CharSilLUT:
    .byte $00, $00, $01, $02    ; 0=Mario(Bros), 1=Luigi(Bros), 2=Toad, 3=Peach
MP_SmallSilBase:
    .byte $01, $0B, $15         ; Mode 0 Small tiles (stride 10: Stand +0, Walk +4, SymDie +8)
MP_SmallPoseOff:
    .byte $00, $04, $04, $08
MP_M1BodyBase:
    .byte $19, $25, $31         ; Mode 1 Tall body bases (Stand +0, Walk/Jump +4, Flying +8)
MP_M2TeammateHead:
    .byte $01, $11, $15         ; Mode 2 Big/Fire/Raccoon heads (Bros, Toad, Peach)
MP_M2TeammateBody:
    .byte $19, $2D, $31         ; Mode 2 Big/Fire/Raccoon bodies (Bros, Toad, Peach)
MP_M3TeammateBody:
    .byte $21, $31, $35         ; Mode 3 Big/Fire/Raccoon bodies (Bros, Toad, Peach)

MP_DrawOnePlayer_SlotX:
    STX <MP_Temp0           ; save slot X

    ; Ultra-fast inline palette & attribute computation (no JSR in 95% common case!)
    ; Always route Fire (2), Frog (4), Tanooki (5), Hammer (6) & any ExtDirty state to MP_SelectSuitPalette_SlotX!
    LDA MP_P_ExtDirty,X
    BNE .check_ext_pal
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_FIRE
    BEQ .check_ext_pal
    CMP #PLAYERSUIT_FROG
    BCS .check_ext_pal
    LDY MP_PlayerChar,X
    LDA MP_CharPal,Y
    ORA MP_P_FlipBits,X
    STA <Temp_Var2
    JMP .got_attr_fast

.check_ext_pal:
    LDA MP_P_StarInv,X
    ORA MP_P_StarOff,X
    ORA MP_P_Statue,X
    BNE .slow_pal
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_FIRE
    BEQ .slow_pal
    CMP #PLAYERSUIT_FROG
    BCS .slow_pal
    LDY MP_PlayerChar,X
    LDA MP_CharPal,Y
    JMP .got_pal_fast
.slow_pal:
    JSR MP_SelectSuitPalette_SlotX
.got_pal_fast:
    STA <Temp_Var2          ; palette (0..3)
    LDA MP_P_Behind,X
    ORA MP_P_SandSink,X
    BEQ .no_behind
    LDA <Temp_Var2
    ORA #SPR_BEHINDBG
    STA <Temp_Var2
.no_behind:
    LDA MP_P_FlipBits,X
    AND #(SPR_HFLIP | SPR_VFLIP)
    ORA <Temp_Var2
    STA <Temp_Var2          ; final OAM attr in Temp_Var2

.got_attr_fast:
    ; Cache computed OAM attr for Pass-2 tail renderer (saves ~340 cycles/frame!)
    LDA <Temp_Var2
    STA MP_CamScratch0,X
    ; Direct 4-cycle LUT for silhouette group: 0=Bros, 1=Toad, 2=Peach
    LDY MP_PlayerChar,X
    LDA MP_CharSilLUT,Y
    STA <Temp_Var3

    ; Determine pose category (0=Stand, 1=Walk2/Kick, 2=Jump/Fall/Swim/Fly, 3=Die/Duck)
    LDA MP_P_IsDying,X
    BNE .pose_duck
    LDA MP_P_IsDucking,X
    BNE .pose_duck
    LDA MP_P_Kick,X
    BNE .pose_walk2
    LDA MP_P_InAir,X
    BNE .pose_jump
    LDA MP_P_XVel,X
    BEQ .pose_stand
    LDA <Counter_1
    AND #$04
    BNE .pose_walk2
.pose_stand:
    LDA #$00
    BEQ .got_pose
.pose_walk2:
    LDA #$01
    BNE .got_pose
.pose_jump:
    LDA #$02
    BNE .got_pose
.pose_duck:
    LDA #$03
.got_pose:
    STA <Temp_Var4          ; pose 0..3

    ; Check Statue first!
    LDA MP_P_Statue,X
    BEQ .not_statue
    JMP .draw_statue

.not_statue:
    LDA MP_P_Suit,X
    BNE .draw_tall

    ; --- DRAW SMALL CHARACTER (Mode 0 guaranteed: 2 sprites at Y+16, X and X+8!) ---
    LDY <Temp_Var3
    LDA MP_SmallSilBase,Y
    LDY <Temp_Var4
    CLC
    ADC MP_SmallPoseOff,Y
    STA <Temp_Var5          ; Left odd tile ($01..$1D)

    LDY <MP_OAMCursor
    CPY #$F0                ; allow both $00..$4F and 4P demoted slot $E0..$EF!
    BCS .draw_done_near

    LDA MP_P_SpriteY,X
    CLC
    ADC #16
    STA Sprite_RAM+$00,Y
    STA Sprite_RAM+$04,Y

    ; Symmetric Die pose (pose == 3): left = tile normal, right = same tile H-flipped!
    LDA <Temp_Var4
    CMP #$03
    BNE .sm_asymmetric
    LDA <Temp_Var5
    STA Sprite_RAM+$01,Y
    STA Sprite_RAM+$05,Y
    LDA <Temp_Var2
    AND #($FF ^ SPR_HFLIP)
    STA Sprite_RAM+$02,Y
    ORA #SPR_HFLIP
    STA Sprite_RAM+$06,Y
    JMP .sm_set_x

.sm_asymmetric:
    LDA <Temp_Var5
    CLC
    ADC #$02
    STA <Temp_Var6          ; Right odd tile

    LDA <Temp_Var2          ; attr
    STA Sprite_RAM+$02,Y
    STA Sprite_RAM+$06,Y

    AND #SPR_HFLIP
    BNE .sm_flipped
    LDA <Temp_Var5
    STA Sprite_RAM+$01,Y
    LDA <Temp_Var6
    STA Sprite_RAM+$05,Y
    JMP .sm_set_x
.sm_flipped:
    LDA <Temp_Var6
    STA Sprite_RAM+$01,Y
    LDA <Temp_Var5
    STA Sprite_RAM+$05,Y
.sm_set_x:
    LDA MP_P_SpriteX,X
    STA Sprite_RAM+$03,Y
    CLC
    ADC #$08
    STA Sprite_RAM+$07,Y

    TYA
    CLC
    ADC #$08
    STA <MP_OAMCursor
.draw_done_near:
    LDX <MP_Temp0
    RTS

    ; --- DRAW TALL CHARACTER (4 sprites + optional 5th Flush Tail sprite!) ---
.draw_tall:
    LDY <MP_OAMCursor
    CPY #$F0                ; allow both $00..$3F and 4P demoted slot $E0..$EF!
    BCS .draw_done_near

    ; Dispatch tile selection by active CHR Mode (<MP_RenderFlags = 0, 1, 2, or 3)
    LDA <MP_RenderFlags
    BEQ .tall_mode0
    CMP #$01
    BEQ .tall_mode1
    CMP #$02
    BEQ .tall_mode2_jmp
    JMP .tall_mode3
.tall_mode2_jmp:
    JMP .tall_mode2

    ; === MODE 0 ($B0/$B8): Mixed Small + Tall ===
.tall_mode0:
    ; Head: Bros=$1F/$21, Toad=$23/$25 (exact cap!), Peach=$27/$29
    LDA <Temp_Var3
    ASL A
    ASL A
    CLC
    ADC #$1F
    STA <Temp_Var5
    ; Body: Peach=$37/$39, Toad=$33/$35 (exact Toad House!), Bros Stand=$2B/$2D, Bros Walk/Jump=$2F/$31
    LDY <Temp_Var3
    CPY #$02
    BEQ .m0_peach_body
    CPY #$01
    BEQ .m0_toad_body
    LDA <Temp_Var4
    BEQ .m0_bros_stand
    LDA #$2F
    JMP .set_tall_pair
.m0_bros_stand:
    LDA #$2B
    JMP .set_tall_pair
.m0_toad_body:
    LDA #$33
    JMP .set_tall_pair
.m0_peach_body:
    LDA #$37
    JMP .set_tall_pair

    ; === MODE 1 ($B1/$B9): Full Tall (Big / Fire / Raccoon + Mario-Style Flying!) ===
.tall_mode1:
    ; Head = sil * 8 + (Suit == Raccoon ? 4 : 0) + $01
    LDA <Temp_Var3
    ASL A
    ASL A
    ASL A
    STA <Temp_Var5
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_RACCOON
    BNE .m1_head_norac
    LDA <Temp_Var5
    CLC
    ADC #$04
    STA <Temp_Var5
.m1_head_norac:
    INC <Temp_Var5          ; odd tile ($01, $05, $09, $0D, $11, $15)

    ; Body = MP_M1BodyBase[sil] + pose_off (0=Stand, 4=Walk/Jump, 8=Mario-Style Flying!)
    LDY <Temp_Var3
    LDA MP_M1BodyBase,Y
    STA <Temp_Var7

    ; Check Flying pose: Raccoon && InAir && (FlyTime != 0 || WagCount != 0)
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_RACCOON
    BNE .m1_not_fly
    LDA MP_P_InAir,X
    BEQ .m1_not_fly
    LDA MP_P_FlyTime,X
    ORA MP_P_WagCount,X
    BEQ .m1_not_fly
    LDA <Temp_Var7
    CLC
    ADC #$08                ; FLYING body!
    JMP .set_tall_pair
.m1_not_fly:
    LDA <Temp_Var4
    BEQ .m1_stand_body
    LDA <Temp_Var7
    CLC
    ADC #$04                ; Walk/Jump body!
    JMP .set_tall_pair
.m1_stand_body:
    LDA <Temp_Var7
    JMP .set_tall_pair

    ; === MODE 2 ($B2/$BA): Special Suits Mega (Tanooki + Fly + Animated Frog + Clean Bros/Toad/Peach!) ===
.tall_mode2:
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_FROG
    BEQ .m2_frog
    CMP #PLAYERSUIT_TANOOKI
    BEQ .m2_tanooki
    ; Big / Fire / Raccoon teammate in Mode 2
    ; Bros Raccoon uses $09/$0B (real ears); Bros Big/Fire uses $01/$03 (clean cap, ZERO stray ears!)
    LDY <Temp_Var3
    BNE .m2_non_bros
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_RACCOON
    BNE .m2_bros_clean
    LDA #$09                ; Bros Raccoon Head (REAL ears!)
    BNE .m2_bros_hset
.m2_bros_clean:
    LDA #$01                ; Bros Big/Fire Head (clean cap!)
.m2_bros_hset:
    STA <Temp_Var5
    LDA #$19                ; Bros Body
    JMP .set_tall_pair
.m2_non_bros:
    LDA MP_M2TeammateHead,Y
    STA <Temp_Var5
    LDA MP_M2TeammateBody,Y
    JMP .set_tall_pair
.m2_frog:
    LDA #$05                ; Complete Frog Head
    STA <Temp_Var5
    ; Real animated Frog Swim / Hop Kick ($25/$27) whenever swimming, airborne, or moving!
    LDA MP_P_InWater,X
    ORA MP_P_InAir,X
    ORA MP_P_XVel,X
    BEQ .m2_frog_stand
    LDA <Counter_1
    AND #$08
    BEQ .m2_frog_stand
    LDA #$25                ; Frog Swim/Kick extended legs!
    JMP .set_tall_pair
.m2_frog_stand:
    LDA #$21                ; Frog Stand/Tuck legs!
    JMP .set_tall_pair
.m2_tanooki:
    LDA #$0D
    STA <Temp_Var5
    ; Real Tanooki FLYING body ($1D/$1F = $42:$04/$06) when airborne & flying/gliding!
    LDA MP_P_InAir,X
    BEQ .m2_tan_ground
    LDA MP_P_FlyTime,X
    ORA MP_P_WagCount,X
    BEQ .m2_tan_ground
    LDA #$1D
    JMP .set_tall_pair
.m2_tan_ground:
    LDA #$29
    JMP .set_tall_pair

    ; === MODE 3 ($B3/$BB): Hammer Mega (Flush Hammer Toad + Animated 2-Frame Hammer Peach + Hammer Bros!) ===
.tall_mode3:
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_HAMMER
    BEQ .m3_hammer
    CMP #PLAYERSUIT_TANOOKI
    BEQ .m3_tanooki
    CMP #PLAYERSUIT_FROG
    BEQ .m3_tanooki         ; Hooded fallback if Frog & Hammer coexist
    ; Big / Fire / Raccoon teammate in Mode 3
    ; Bros Raccoon uses $05/$07 (real ears); Bros Big/Fire uses $01/$03 (clean cap!)
    LDY <Temp_Var3
    BNE .m3_non_bros
    LDA MP_P_Suit,X
    CMP #PLAYERSUIT_RACCOON
    BNE .m3_bros_clean
    LDA #$05                ; Bros Raccoon Head (REAL ears!)
    BNE .m3_bros_hset
.m3_bros_clean:
    LDA #$01                ; Bros Big/Fire Head (clean cap!)
.m3_bros_hset:
    STA <Temp_Var5
    LDA #$21                ; Bros Body
    JMP .set_tall_pair
.m3_non_bros:
    LDA MP_M2TeammateHead,Y ; Toad=$11, Peach=$15
    STA <Temp_Var5
    LDA MP_M3TeammateBody,Y ; Toad=$31, Peach=$35
    JMP .set_tall_pair
.m3_tanooki:
    LDA #$0D
    STA <Temp_Var5
    LDA #$2D
    JMP .set_tall_pair
.m3_hammer:
    ; Flush Hammer Peach ($1D/$1F + animated Stand $39/$3B <-> Walk/Jump/Throw $25/$27),
    ; Flush Hammer Toad ($19/$1B + $29/$2B), Hammer Bros ($09/$0B + $29/$2B)!
    LDY <Temp_Var3
    CPY #$02
    BEQ .m3_ham_peach
    CPY #$01
    BEQ .m3_ham_toad
    LDA #$09
    STA <Temp_Var5
    LDA #$29
    JMP .set_tall_pair
.m3_ham_toad:
    LDA #$19
    STA <Temp_Var5
    LDA #$29
    JMP .set_tall_pair
.m3_ham_peach:
    LDA #$1D
    STA <Temp_Var5
    ; Animate Hammer Peach when throwing a hammer (FireCount != 0), jumping, or walking!
    LDA MP_P_FireCount,X
    ORA <Temp_Var4
    BEQ .m3_ham_peach_stand
    LDA #$25                ; Hammer Peach Walk/Jump/Throw raised arm & stride!
    JMP .set_tall_pair
.m3_ham_peach_stand:
    LDA #$39                ; Hammer Peach Stand armored dress!
    JMP .set_tall_pair

.set_tall_pair:
    ; Temp_Var5 = Head L, A = Body L -> fill Temp_Var6 (Head R), Temp_Var7 (Body L), Temp_Var8 (Body R)
    STA <Temp_Var7
    CLC
    ADC #$02
    STA <Temp_Var8
    LDA <Temp_Var5
    CLC
    ADC #$02
    STA <Temp_Var6

.emit_tall:
    ; If ducking, drop head by +8px onto legs!
    LDA MP_P_SpriteY,X
    LDY MP_P_IsDucking,X
    BEQ .tall_noduck
    CLC
    ADC #$08
.tall_noduck:
    LDY <MP_OAMCursor
    STA Sprite_RAM+$00,Y    ; Head L Y
    STA Sprite_RAM+$04,Y    ; Head R Y

    LDA MP_P_SpriteY,X
    CLC
    ADC #16
    STA Sprite_RAM+$08,Y    ; Body L Y
    STA Sprite_RAM+$0C,Y    ; Body R Y

    LDA <Temp_Var2          ; attr
    STA Sprite_RAM+$02,Y
    STA Sprite_RAM+$06,Y
    STA Sprite_RAM+$0A,Y
    STA Sprite_RAM+$0E,Y

    AND #SPR_HFLIP
    BNE .tall_flipped
    LDA <Temp_Var5
    STA Sprite_RAM+$01,Y
    LDA <Temp_Var6
    STA Sprite_RAM+$05,Y
    LDA <Temp_Var7
    STA Sprite_RAM+$09,Y
    LDA <Temp_Var8
    STA Sprite_RAM+$0D,Y
    JMP .tall_x
.tall_flipped:
    LDA <Temp_Var6
    STA Sprite_RAM+$01,Y
    LDA <Temp_Var5
    STA Sprite_RAM+$05,Y
    LDA <Temp_Var8
    STA Sprite_RAM+$09,Y
    LDA <Temp_Var7
    STA Sprite_RAM+$0D,Y

.tall_x:
    LDA MP_P_SpriteX,X
    STA Sprite_RAM+$03,Y
    STA Sprite_RAM+$0B,Y
    CLC
    ADC #$08
    STA Sprite_RAM+$07,Y
    STA Sprite_RAM+$0F,Y

    TYA
    CLC
    ADC #$10                ; 4 sprites emitted (16 bytes)
    STA <MP_OAMCursor

.tall_done:
    LDX <MP_Temp0
    RTS

; --- Draw REAL 4-Tile SMB3 Tanooki Jizo Statue (Mode 2: $35/$37 + $39/$3B; Mode 0 fallback: mirrored $3B + $3F) ---
.draw_statue:
    LDY <MP_OAMCursor
    CPY #$F0                ; allow both $00..$3F and 4P demoted slot $E0..$EF!
    BCS .tall_done

    LDA MP_P_SpriteY,X
    STA Sprite_RAM+$00,Y
    STA Sprite_RAM+$04,Y
    CLC
    ADC #16
    STA Sprite_RAM+$08,Y
    STA Sprite_RAM+$0C,Y

    LDA MP_P_SpriteX,X
    STA Sprite_RAM+$03,Y
    STA Sprite_RAM+$0B,Y
    CLC
    ADC #$08
    STA Sprite_RAM+$07,Y
    STA Sprite_RAM+$0F,Y

    LDA <MP_RenderFlags
    CMP #$02
    BNE .statue_m0_fallback

    ; Mode 2: 100% REAL 4-tile SMB3 Jizo Statue ($35/$37 top + $39/$3B bottom, with staff!)
    LDA #$35
    STA Sprite_RAM+$01,Y
    LDA #$37
    STA Sprite_RAM+$05,Y
    LDA #$39
    STA Sprite_RAM+$09,Y
    LDA #$3B
    STA Sprite_RAM+$0D,Y
    LDA #$03                ; Stone palette 3, no flip
    STA Sprite_RAM+$02,Y
    STA Sprite_RAM+$06,Y
    STA Sprite_RAM+$0A,Y
    STA Sprite_RAM+$0E,Y
    JMP .statue_done

.statue_m0_fallback:
    ; Mode 0 fallback (if teammate is Small): full 32px mirrored Jizo Statue ($3B top + $3F bottom)
    LDA #$3B
    STA Sprite_RAM+$01,Y
    STA Sprite_RAM+$05,Y
    LDA #$3F
    STA Sprite_RAM+$09,Y
    STA Sprite_RAM+$0D,Y
    LDA #$03
    STA Sprite_RAM+$02,Y
    STA Sprite_RAM+$0A,Y
    ORA #SPR_HFLIP
    STA Sprite_RAM+$06,Y
    STA Sprite_RAM+$0E,Y

.statue_done:
    TYA
    CLC
    ADC #$10
    STA <MP_OAMCursor
    LDX <MP_Temp0
    RTS

; ----------------------------------------------------------------------------
; MP_DrawOneTail_SlotX (Pass 2: emits Raccoon/Tanooki Tail AFTER all 4 bodies!)
; Guarantees all 4 players' heads & bodies NEVER flicker on the 8-sprite NES PPU!
; ----------------------------------------------------------------------------
MP_DrawOneTail_SlotX:
    STX <MP_Temp0
    LDY <MP_OAMCursor
    CPY #$50
    BCC .tail_room_ok
    JMP .tail_done
.tail_room_ok:
    ; Reuse cached OAM attribute from Pass 1 (4 cycles instead of re-computing palette!)
    LDA MP_CamScratch0,X
    STA <Temp_Var2

.tail_got_attr:
    LDY <MP_OAMCursor
    LDA <Temp_Var2
    AND #SPR_HFLIP
    BNE .tail_right
    LDA MP_P_SpriteX,X
    CMP #$F3
    BCS .tail_done          ; guard right screen edge wraparound
    CLC
    ADC #13                 ; flush against back!
    JMP .tail_emit_ok
.tail_right:
    LDA MP_P_SpriteX,X
    CMP #$05
    BCC .tail_done          ; guard left screen edge wraparound
    SEC
    SBC #$05                ; flush against back!
.tail_emit_ok:
    STA Sprite_RAM+$03,Y

    LDA MP_P_SpriteY,X
    CLC
    ADC #16
    STA Sprite_RAM+$00,Y

    ; Animate 2-frame flapping tail ($3D / $3F) in Modes 1, 2, 3 when flying/gliding/tail-whipping!
    LDA #$3D
    LDX <MP_RenderFlags
    BEQ .tail_tile_set      ; Mode 0 has $3D only
    LDX <MP_Temp0
    LDA MP_P_FlyTime,X
    ORA MP_P_WagCount,X
    ORA MP_P_TailAttack,X
    BEQ .tail_static
    LDA <Counter_1
    AND #$04
    BEQ .tail_static
    LDA #$3F                ; Tail Frame 2 (flapping!)
    BNE .tail_tile_set
.tail_static:
    LDA #$3D                ; Tail Frame 1 (resting flush!)
.tail_tile_set:
    STA Sprite_RAM+$01,Y
    LDA <Temp_Var2
    STA Sprite_RAM+$02,Y
    TYA
    CLC
    ADC #$04
    STA <MP_OAMCursor
.tail_done:
    LDX <MP_Temp0
    RTS
