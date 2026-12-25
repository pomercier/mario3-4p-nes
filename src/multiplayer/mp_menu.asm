; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Bank 32 ($A000-$BFFF): 1-4P Title Menu Extension & Character Select Screen
; ============================================================================
; Provides:
;   - MP_Title_UpdatePlayerSelect: 1 PLAYER / 2 PLAYERS / 3 PLAYERS / 4 PLAYERS
;     selection on the SMB3 Title Screen (UP/DOWN or SELECT cycles 1..4;
;     1P/2P work without Four Score; 3P/4P require Four Score $10/$20 signature!)
;   - MP_RunCharSelect: Full SMB3-styled 1-4P Character Select screen between
;     Title Screen and World 1 Map:
;       * 4 selectable characters: MARIO (0), LUIGI (1), TOAD (2), PEACH (3)
;       * Independent cursors per active player slot (0..MP_NumPlayers-1)
;       * D-pad: move cursor; A: confirm; B: cancel; START: launch when all READY
;       * Strict duplicate prevention (including same-frame conflict resolution!)
;       * Clean SMB3 visuals using authentic sprites, palettes, and nametable UI
; ============================================================================

; Title screen player-count sprite indicator ("1", "2", "3", "4" + cursor)
MP_TitleCursorY:
    .byte 151, 159, 167, 175

; Character Select layout X coordinates for the 4 characters (centered over cols 3..28):
; Mario=$24, Luigi=$5C, Toad=$98, Peach=$CC
MP_CS_CharX:
    .byte $24, $5C, $98, $CC

; Character Select cursor Y offset per player slot P1..P4 (stacked cleanly above/below)
MP_CS_CursorY:
    .byte $52, $5C, $9C, $A6

; Sprite palettes for the 4 characters in Character Select (outline-at-1 layout!)
; Pal0 = Peach Pink ($0F,$36,$25), Pal1 = Mario Red ($0F,$30,$16),
; Pal2 = Luigi Green ($0F,$30,$2A), Pal3 = Toad Gold/Red ($0F,$36,$27)
MP_CS_CharPal:
    .byte $01, $02, $03, $00

; Character Select Palette (32 bytes: 16 BG + 16 SPR)
MP_CS_Palette:
    ; BG palettes (classic SMB3 crisp blue/gold/white UI box)
    .byte $0F, $30, $21, $11    ; BG 0: Black BG, White text, Light Blue, Blue border
    .byte $0F, $30, $27, $16    ; BG 1: White, Gold highlight, Red accent
    .byte $0F, $30, $2A, $1A    ; BG 2: White, Green READY, Dark Green
    .byte $0F, $30, $25, $15    ; BG 3: White, Pink accent, Dark Pink
    ; SPR palettes (outline-at-1 matching Combo CHR Bank $B0!)
    .byte $0F, $0F, $36, $25    ; SPR 0: Peach (Black, Skin, Pink)
    .byte $0F, $0F, $30, $16    ; SPR 1: Mario (Black, White, Red)
    .byte $0F, $0F, $30, $2A    ; SPR 2: Luigi (Black, White, Green)
    .byte $0F, $0F, $36, $27    ; SPR 3: Toad  (Black, Skin, Gold/Orange)

; ASCII-to-SMB3-StatusBar-Font ($5C/$5E CHR) tiles:
; Digits '0'-'9' = $D0..$D9, 'A'-'Z' = $DA..$F3, space = $FE, '!' = $EA, '-' = $E5?
; Wait: Let's use exact verified SMB3 Status Bar font ($5C/$5E) tile indices!
; In SMB3 Bank $5C-$5F: '0'-'9' = $D0-$D9, 'A'-'Z' = $B0-$C9 (Wait: let's verify exact tile IDs in chr092/094!).
; We also include crisp custom UI tiles in our dedicated CharSelect BG bank $C0 so EVERY letter/border/badge
; (A-Z, 0-9, P1..P4, READY, SELECT CHARACTER, box frame) is 100% crisp, exact, and aligned!

; Character Select Bank $C0 BG Tile Map constants (generated cleanly in chr_packer.py):
;   $00 = Space (solid black)
;   $01..$1A = 'A'..'Z'
;   $1B..$24 = '0'..'9'
;   $25 = '!'   $26 = '-'   $27 = ':'   $28 = '/'   $29 = '>' (cursor arrow)
;   $2A = Box TL  $2B = Box Top  $2C = Box TR
;   $2D = Box L   $2E = Box R
;   $2F = Box BL  $30 = Box Bot  $31 = Box BR
;   $32 = Solid highlight fill / checkmark

MP_CS_Str_Title:
    ; "SELECT CHARACTER" (16 chars)
    .byte 19, 5, 12, 5, 3, 20, 0, 3, 8, 1, 18, 1, 3, 20, 5, 18
MP_CS_Str_Names:
    ; "MARIO  LUIGI   TOAD  PEACH" (26 chars, cols 3..28 inside 2..29 box!)
    .byte 13, 1, 18, 9, 15, 0, 0, 12, 21, 9, 7, 9, 0, 0, 0, 20, 15, 1, 4, 0, 0, 16, 5, 1, 3, 8
MP_CS_Str_Help:
    ; "A:OK  B:CANCEL  START:GO" (24 chars)
    .byte 1, $27, 15, 11, 0, 0, 2, $27, 3, 1, 14, 3, 5, 12, 0, 0, 19, 20, 1, 18, 20, $27, 7, 15
MP_CS_Str_Ready:
    ; "READY" (5 chars)
    .byte 18, 5, 1, 4, 25
MP_CS_Str_ModeLabel:
    ; "P1".."P4" slot labels
    .byte 16, $1C, 0, 16, $1D, 0, 16, $1E, 0, 16, $1F

; ----------------------------------------------------------------------------
; MP_Title_HandleInput
; Called from Title_Do1P2PMenu (PRG024) every frame during the Title Menu.
; Allows selecting 1P / 2P / 3P / 4P with SELECT or UP/DOWN, enforces
; Four Score check for 3P/4P, draws crisp player-count cursor sprite, and
; returns Carry SET when START is confirmed to launch Character Select!
; ----------------------------------------------------------------------------
MP_Title_HandleInput:
    ; Cycle player count (0=1P, 1=2P, 2=3P, 3=4P) on SELECT, DOWN, or UP!
    LDA <Pad_Input
    AND #(PAD_SELECT | PAD_DOWN)
    BEQ .chk_up
    LDA #SND_MAPPATHMOVE
    STA Sound_QMap
    INC MP_TitlePlayers
    LDA MP_TitlePlayers
    AND #$03
    STA MP_TitlePlayers
    JMP .draw_title_cursor

.chk_up:
    LDA <Pad_Input
    AND #PAD_UP
    BEQ .draw_title_cursor
    LDA #SND_MAPPATHMOVE
    STA Sound_QMap
    DEC MP_TitlePlayers
    LDA MP_TitlePlayers
    AND #$03
    STA MP_TitlePlayers

.draw_title_cursor:
    ; Keep vanilla Total_Players in 0..1 for safe Title cursor fallback
    LDA MP_TitlePlayers
    AND #$01
    STA Total_Players

    ; Decrement "Need Four Score" warning timer (explicit feedback state)
    LDA MP_MenuNeedFSWarn
    BEQ .warn_dec_done
    DEC MP_MenuNeedFSWarn
.warn_dec_done:

    ; Single authentic SMB3 cursor aligned with 1/2/3/4 PLAYER GAME rows (Y=151, 159, 167, 175)
    LDY MP_TitlePlayers
    LDA MP_TitleCursorY,Y
    STA Sprite_RAM+$F0      ; Authentic SMB3 cursor Y
    LDA #$DF
    STA Sprite_RAM+$F1      ; Cursor arrow sprite
    ; Tint/blink cursor warning palette if 3P/4P selected without Four Score
    LDA #$00
    CPY #$02
    BCC .cur_attr_ok
    LDX MP_FourScoreDetected
    BNE .cur_attr_ok
    LDA #$03                ; red/warn palette
    ; Blink cursor while warning is active to make "Four Score required" explicit
    LDX MP_MenuNeedFSWarn
    BEQ .cur_attr_ok
    TXA
    AND #$04
    BNE .cur_attr_ok
    LDA #$F8
    STA Sprite_RAM+$F0      ; hide cursor briefly (blink)
    LDA #$03
.cur_attr_ok:
    STA Sprite_RAM+$F2
    LDA #72
    STA Sprite_RAM+$F3

    ; Ensure no extra cursor pips occupy Sprite_RAM+$E0..$EF
    LDA #$F8
    STA Sprite_RAM+$E0
    STA Sprite_RAM+$E4
    STA Sprite_RAM+$E8
    STA Sprite_RAM+$EC

    ; Check START button to confirm player count & enter Character Select!
    LDA <Pad_Input
    AND #PAD_START
    BEQ .not_start

    ; Enforce hardware Four Score requirement for 3P and 4P!
    LDA MP_TitlePlayers
    CMP #$02
    BCC .allow_start        ; 1P and 2P ALWAYS work without Four Score!
    LDA MP_FourScoreDetected
    BNE .allow_start        ; Four Score verified ($10/$20) -> allow 3P/4P!

    ; Four Score required for 3P/4P -> deny sound, flash warning timer, stay on Title Screen!
    LDA #$78
    STA MP_MenuNeedFSWarn
    LDA #SND_MAPDENY
    STA Sound_QMap
    CLC
    RTS

.allow_start:
    ; Commit MP_NumPlayers = MP_TitlePlayers + 1 (1..4) and ActiveMask
    LDA MP_TitlePlayers
    CLC
    ADC #$01
    STA MP_NumPlayers
    ; Set ActiveMask: 1->$01, 2->$03, 3->$07, 4->$0F
    TAY
    LDA #$00
.mk_mask:
    SEC
    ROL A
    DEY
    BNE .mk_mask
    STA MP_ActiveMask

    ; Play confirmation coin sound
    LDA #SND_LEVELCOIN
    STA Sound_QLevel1
    SEC                     ; Signal START confirmed -> proceed to Character Select!
    RTS

.not_start:
    CLC
    RTS

; ----------------------------------------------------------------------------
; MP_RunCharSelect (Bank 32, called from IntReset_Part2 right after Do_Title_Screen)
; Standalone interactive 1-4P Character Select screen.
; Runs at 60 FPS with full Four Score 4-controller independent input, duplicate
; character refusal, B-cancel liberation, START launch when all active players
; are READY, and clean transition into World 1 Map!
; ----------------------------------------------------------------------------
MP_RunCharSelect:
    ; Ensure MP_NumPlayers is in 1..4
    LDA MP_NumPlayers
    BEQ .fix_1p
    CMP #$05
    BCC .num_ok
.fix_1p:
    LDA #$01
    STA MP_NumPlayers
    STA MP_ActiveMask
.num_ok:
    LDA #$00
    STA MP_InGameplay
    LDA #$01
    STA MP_MenuActive

    ; Disable NMI/PPU rendering cleanly while uploading Character Select nametable & palette
    LDA #$00
    STA PPU_CTL2
    STA <PPU_CTL2_Copy
    STA PPU_CTL1
    STA <PPU_CTL1_Copy
    STA <PPU_CTL1_Mod       ; Critical: clear BG=$1000 bit left by Title Screen!
    STA <Horz_Scroll
    STA <Vert_Scroll
    STA Vert_Scroll_Off
    STA <Horz_Scroll_Hi
    STA <Vert_Scroll_Hi
    STA Update_Request
    STA <Ending2_IntCmd
    STA <Graphics_Queue
    STA Graphics_BufCnt
    STA Graphics_Buffer

    ; Clear sprites & nametables cleanly
    JSR Sprite_RAM_Clear
    JSR Reset_PPU_Clear_Nametables

    ; Set CHR banks for Character Select:
    ;   BG 0 ($0000-$07FF) = Bank $C0 (Crisp Character Select UI font & box tiles!)
    ;   BG 1 ($0800-$0FFF) = Bank $C2 (UI extras / badges)
    ;   SPR 0 ($1000-$13FF) = Bank $B0 (All 4 characters: Mario, Luigi, Toad, Peach!)
    ;   SPR 1 ($1400-$17FF) = Bank $C4 (P1/P2/P3/P4 cursor badges + READY icon sprites!)
    LDA #$C0
    STA PatTable_BankSel+0
    LDA #$C2
    STA PatTable_BankSel+1
    LDA #$B0
    STA PatTable_BankSel+2
    LDA #$C4
    STA PatTable_BankSel+3
    LDA #$04
    STA PatTable_BankSel+4
    LDA #$7E
    STA PatTable_BankSel+5
    JSR PT2_Full_CHRROM_Switch

    ; Upload Character Select Palette directly to $3F00-$3F1F
    LDA PPU_STAT
    LDA #$3F
    STA PPU_VRAM_ADDR
    LDA #$00
    STA PPU_VRAM_ADDR
    LDX #$00
.load_pal:
    LDA MP_CS_Palette,X
    STA PPU_VRAM_DATA
    STA Pal_Data,X
    INX
    CPX #32
    BNE .load_pal

    ; Draw crisp Character Select Screen Background Nametable ($2000)
    JSR MP_CS_DrawNametable

    ; Initialize menu cursor state:
    ; Default cursors spread across 0, 1, 2, 3 so players see all 4 immediately
    LDX #$03
.init_cs:
    TXA
    STA MP_MenuCursor,X
    LDA #$00
    STA MP_MenuLocked,X
    LDA #$FF
    STA MP_MenuCharTaken,X
    DEX
    BPL .init_cs
    LDA #$00
    STA MP_MenuAllReady
    STA MP_MenuTimer

    ; Configure Title-mode NMI (Update_Select=$20) with IRQ disabled (Raster_Effect=$80)!
    LDA #$20
    STA Update_Select
    LDA #$80
    STA Raster_Effect
    LDA #$00
    STA UpdSel_Disable
    STA <Graphics_Queue
    LDA #%10101000          ; NMI enable, 8x16 sprites, BG=$0000, SPR=$1000
    STA <PPU_CTL1_Copy
    STA PPU_CTL1
    LDA #$1E
    STA <PPU_CTL2_Copy
    STA PPU_CTL2

    ; --- Main 60 FPS Character Select Loop ---
.cs_loop:
    ; Use official SMB3 VSync helper (sets Video_Upd_Addr safely, runs Read_Joypads & Sound!)
    LDA #$00
    STA <Graphics_Queue
    JSR GraphicsBuf_Prep_And_WaitVSync

    INC MP_MenuTimer
    INC MP_FrameTick

    ; Process independent controller inputs for slots 0..MP_NumPlayers-1
    LDX #$00
.input_slot:
    CPX MP_NumPlayers
    BCS .check_all_ready

    ; If slot X is already locked, ONLY check B (cancel)
    LDA MP_MenuLocked,X
    BNE .slot_is_locked

    ; --- Unlocked: Left / Right / Up / Down moves cursor, A confirms ---
    LDA MP_PadPress,X
    AND #(PAD_RIGHT | PAD_DOWN)
    BEQ .chk_left
    LDA MP_MenuCursor,X
    CLC
    ADC #$01
    AND #$03
    STA MP_MenuCursor,X
    LDA #SND_MAPPATHMOVE
    STA Sound_QMap
    JMP .chk_confirm

.chk_left:
    LDA MP_PadPress,X
    AND #(PAD_LEFT | PAD_UP)
    BEQ .chk_confirm
    LDA MP_MenuCursor,X
    SEC
    SBC #$01
    AND #$03
    STA MP_MenuCursor,X
    LDA #SND_MAPPATHMOVE
    STA Sound_QMap

.chk_confirm:
    LDA MP_PadPress,X
    AND #PAD_A
    BEQ .next_input_slot

    ; Check if desired character is free! (Strict duplicate refusal!)
    LDY MP_MenuCursor,X
    LDA MP_MenuCharTaken,Y
    CMP #$FF
    BNE .char_taken_deny

    ; Claim character Y atomically for slot X!
    TXA
    STA MP_MenuCharTaken,Y
    LDA #$01
    STA MP_MenuLocked,X
    LDA #SND_LEVELCOIN
    STA Sound_QLevel1
    JMP .next_input_slot

.char_taken_deny:
    LDA #SND_MAPDENY
    STA Sound_QMap
    JMP .next_input_slot

.slot_is_locked:
    ; B button cancels confirmation & immediately frees character!
    LDA MP_PadPress,X
    AND #PAD_B
    BEQ .next_input_slot
    LDY MP_MenuCursor,X
    LDA #$FF
    STA MP_MenuCharTaken,Y
    LDA #$00
    STA MP_MenuLocked,X
    LDA #SND_MAPPATHMOVE
    STA Sound_QMap

.next_input_slot:
    INX
    JMP .input_slot

    ; --- Check if ALL active slots (0..MP_NumPlayers-1) are READY ---
.check_all_ready:
    LDA #$01
    STA MP_MenuAllReady
    LDX #$00
.ready_chk:
    CPX MP_NumPlayers
    BCS .ready_done
    LDA MP_MenuLocked,X
    BNE .ready_next
    LDA #$00
    STA MP_MenuAllReady
    BEQ .ready_done
.ready_next:
    INX
    BNE .ready_chk

.ready_done:
    ; Draw all 4 characters, cursors, READY badges, and "PRESS START" banner in OAM!
    JSR MP_CS_DrawSprites

    ; If ALL active players are READY, check START from ANY active controller!
    LDA MP_MenuAllReady
    BEQ .cs_loop_jmp

    LDX #$00
.chk_start_any:
    CPX MP_NumPlayers
    BCS .cs_loop_jmp
    LDA MP_PadPress,X
    AND #PAD_START
    BNE .launch_game
    INX
    BNE .chk_start_any

.cs_loop_jmp:
    JMP .cs_loop

    ; --- Commit selected characters and launch into World 1 Map! ---
.launch_game:
    LDX #$00
.commit_chars:
    CPX MP_NumPlayers
    BCS .commit_rest
    LDA MP_MenuCursor,X
    STA MP_PlayerChar,X
    LDA #$04                ; Starting lives = 4
    STA MP_Lives,X
    LDA #$00
    STA MP_MapPower,X
    STA MP_Coins,X
    INX
    BNE .commit_chars
.commit_rest:
    ; Clear unused slots cleanly
    CPX #$04
    BCS .commit_done
    LDA #$FF
    STA MP_Lives,X
    LDA #$00
    STA MP_MapPower,X
    INX
    BNE .commit_rest

.commit_done:
    ; Shared team World Map uses vanilla Total_Players = 1, Player_Current = 0!
    LDA #$01
    STA Total_Players
    LDA #$00
    STA Player_Current
    STA MP_MapNavSlot
    STA MP_InvViewSlot
    STA MP_MenuActive
    STA World_Num
    STA World_Map_Power+0
    STA World_Map_Power+1
    LDA #$04
    STA Player_Lives+0
    STA Player_Lives+1
    LDA #$A5
    STA MP_SessionMagic

    ; Confirmation SFX & clean screen blank before World Map init
    LDA #SND_MAPENTERLEVEL
    STA Sound_QMap
    JSR Sprite_RAM_Clear
    LDA #$00
    STA PPU_CTL2
    STA <PPU_CTL2_Copy
    RTS

; ----------------------------------------------------------------------------
; MP_CS_DrawNametable
; Uploads clean SMB3-styled Character Select BG layout to $2000-$23FF.
; ----------------------------------------------------------------------------
MP_CS_DrawNametable:
    ; 0. Clear all 960 tiles of Nametable 0 ($2000-$23BF) to $00 (solid black space in Bank $C0!)
    LDA PPU_STAT
    LDA #$20
    STA PPU_VRAM_ADDR
    LDA #$00
    STA PPU_VRAM_ADDR
    LDX #$04
    LDY #$C0
    LDA #$00
.clr_nt0:
    STA PPU_VRAM_DATA
    DEY
    BNE .clr_nt0
    DEX
    BNE .clr_nt0

    ; 1. Title banner at row 4, col 8 ($2088): "SELECT CHARACTER"
    LDA #$20
    STA PPU_VRAM_ADDR
    LDA #$88
    STA PPU_VRAM_ADDR
    LDX #$00
.wr_title:
    LDA MP_CS_Str_Title,X
    STA PPU_VRAM_DATA
    INX
    CPX #16
    BNE .wr_title

    ; 2. Outer frame top (row 8, col 2 = $2102..$211D, 26 interior cols!)
    LDA #$21
    STA PPU_VRAM_ADDR
    LDA #$02
    STA PPU_VRAM_ADDR
    LDA #$2A                ; Box TL
    STA PPU_VRAM_DATA
    LDX #26
    LDA #$2B                ; Box Top
.wr_top:
    STA PPU_VRAM_DATA
    DEX
    BNE .wr_top
    LDA #$2C                ; Box TR
    STA PPU_VRAM_DATA

    ; 3. Outer frame bottom (row 22, col 2 = $22C2..$22DD)
    LDA #$22
    STA PPU_VRAM_ADDR
    LDA #$C2
    STA PPU_VRAM_ADDR
    LDA #$2F                ; Box BL
    STA PPU_VRAM_DATA
    LDX #26
    LDA #$30                ; Box Bot
.wr_bot:
    STA PPU_VRAM_DATA
    DEX
    BNE .wr_bot
    LDA #$31                ; Box BR
    STA PPU_VRAM_DATA

    ; 4. Character names at row 18, col 3 ($2243..$225C): "MARIO  LUIGI   TOAD  PEACH"
    LDA #$22
    STA PPU_VRAM_ADDR
    LDA #$43
    STA PPU_VRAM_ADDR
    LDX #$00
.wr_names:
    LDA MP_CS_Str_Names,X
    STA PPU_VRAM_DATA
    INX
    CPX #26
    BNE .wr_names

    ; 5. Help bar at row 25, col 4 ($2324): "A:OK  B:CANCEL  START:GO"
    LDA #$23
    STA PPU_VRAM_ADDR
    LDA #$24
    STA PPU_VRAM_ADDR
    LDX #$00
.wr_help:
    LDA MP_CS_Str_Help,X
    STA PPU_VRAM_DATA
    INX
    CPX #24
    BNE .wr_help

    ; 6. Set clean attribute table ($23C0..$23FF): row 4 gold (pal 1), names white/blue (pal 0), help green (pal 2)
    LDA #$23
    STA PPU_VRAM_ADDR
    LDA #$C0
    STA PPU_VRAM_ADDR
    LDX #$00
.wr_attr:
    LDA #$00
    CPX #$08
    BCC .attr_put
    CPX #$10
    BCS .attr_chk_bot
    LDA #$55                ; Palette 1 (Gold) on title row
    BNE .attr_put
.attr_chk_bot:
    CPX #$30
    BCC .attr_put
    LDA #$AA                ; Palette 2 (Green) on bottom help bar
.attr_put:
    STA PPU_VRAM_DATA
    INX
    CPX #64
    BNE .wr_attr
    RTS

; ----------------------------------------------------------------------------
; MP_CS_DrawSprites
; Renders the 4 playable characters (Super form, animated when selected!),
; P1..P4 independent cursor badges, and READY / START indicators in Sprite_RAM.
; ----------------------------------------------------------------------------
MP_CS_DrawSprites:
    JSR Sprite_RAM_Clear
    LDY #$00                ; OAM write cursor

    ; 1. Draw the 4 playable character portraits (Mario=0, Luigi=1, Toad=2, Peach=3)
    ;    Uses Bank $B0 Tall tiles (Head + Body = 4 sprites/char = 16 sprites total!)
    LDX #$00
.draw_char:
    ; Y position: $6C so feet sit cleanly above row 18 character names; bounce up 4px if claimed!
    LDA #$6C
    STA <Temp_Var1
    LDA MP_MenuCharTaken,X
    CMP #$FF
    BEQ .char_idle
    ; Claimed -> gentle celebratory hop!
    LDA MP_MenuTimer
    AND #$10
    BEQ .char_idle
    LDA #$68
    STA <Temp_Var1
.char_idle:
    ; Head Left & Right tiles (Mode 0 Bank $B0 + Bank $C4 exact Toad House Toad):
    ;   Bros=$1F/$21, Toad=$51/$53 (Bank $C4), Peach=$27/$29
    CPX #$02
    BCC .head_bros
    BEQ .head_toad
    LDA #$27                ; Peach head (Bank $B0)
    BNE .got_head
.head_toad:
    LDA #$51                ; Bank $C4 EXACT unstretched Toad House Cap ($05:$38/$3A)!
    BNE .got_head
.head_bros:
    LDA #$1F                ; Mario / Luigi head (Bank $B0)
.got_head:
    STA <Temp_Var2          ; Head L
    CLC
    ADC #$02
    STA <Temp_Var3          ; Head R

    ; Body Left & Right tiles: Bros=$2B/$2D (PF02 upright!), Toad=$55/$57 (Bank $C4), Peach=$37/$39
    CPX #$03
    BEQ .body_peach
    CPX #$02
    BEQ .body_toad
    LDA #$2B
    STA <Temp_Var4
    LDA #$2D
    STA <Temp_Var5
    JMP .emit_char
.body_toad:
    LDA #$55                ; Bank $C4 EXACT unstretched Toad House Body ($05:$3C/$3E: face+vest+boots!)
    STA <Temp_Var4
    LDA #$57
    STA <Temp_Var5
    JMP .emit_char
.body_peach:
    LDA #$37
    STA <Temp_Var4
    LDA #$39
    STA <Temp_Var5

.emit_char:
    ; Top row (Head)
    LDA <Temp_Var1
    STA Sprite_RAM+$00,Y
    STA Sprite_RAM+$04,Y
    ; Bottom row (Body = Y + 16)
    CLC
    ADC #16
    STA Sprite_RAM+$08,Y
    STA Sprite_RAM+$0C,Y

    ; Tiles (H-flipped to face right cleanly!)
    LDA <Temp_Var3
    STA Sprite_RAM+$01,Y
    LDA <Temp_Var2
    STA Sprite_RAM+$05,Y
    LDA <Temp_Var5
    STA Sprite_RAM+$09,Y
    LDA <Temp_Var4
    STA Sprite_RAM+$0D,Y

    ; Palette + HFLIP
    LDA MP_CS_CharPal,X
    ORA #SPR_HFLIP
    STA Sprite_RAM+$02,Y
    STA Sprite_RAM+$06,Y
    STA Sprite_RAM+$0A,Y
    STA Sprite_RAM+$0E,Y

    ; X positions
    LDA MP_CS_CharX,X
    STA Sprite_RAM+$03,Y
    STA Sprite_RAM+$0B,Y
    CLC
    ADC #$08
    STA Sprite_RAM+$07,Y
    STA Sprite_RAM+$0F,Y

    TYA
    CLC
    ADC #$10
    TAY
    INX
    CPX #$04
    BCS .draw_chars_done
    JMP .draw_char
.draw_chars_done:

    ; 2. Draw active players' P1..P4 cursor badges & READY markers!
    ;    Bank $C4 ($1400-$17FF, tiles $41..$7F odd):
    ;      $41 = P1 badge, $43 = P2 badge, $45 = P3 badge, $47 = P4 badge
    ;      $49 = "OK"/READY check badge, $4B = Down arrow, $4D = "GO!" badge
    LDX #$00
.draw_cur:
    CPX MP_NumPlayers
    BCS .draw_start_hint

    ; Cursor X = MP_CS_CharX[MP_MenuCursor[X]] + 4
    STX <MP_Temp0
    LDA MP_MenuCursor,X
    TAX
    LDA MP_CS_CharX,X
    CLC
    ADC #$04
    STA <Temp_Var1          ; cursor X
    LDX <MP_Temp0

    ; Emit P(X+1) badge sprite
    LDA MP_CS_CursorY,X
    STA Sprite_RAM+$00,Y
    TXA
    ASL A
    CLC
    ADC #$41                ; $41=P1, $43=P2, $45=P3, $47=P4
    STA Sprite_RAM+$01,Y
    ; Color badge by slot palette (or green if READY!)
    LDA MP_MenuLocked,X
    BEQ .cur_browsing
    LDA #$02                ; Green when READY!
    BNE .cur_attr
.cur_browsing:
    TXA
    AND #$03
.cur_attr:
    STA Sprite_RAM+$02,Y
    LDA <Temp_Var1
    STA Sprite_RAM+$03,Y

    TYA
    CLC
    ADC #$04
    TAY

    ; If READY (MP_MenuLocked[X] != 0), emit READY checkmark badge right beside P1..P4!
    LDA MP_MenuLocked,X
    BEQ .next_cur
    LDA MP_CS_CursorY,X
    STA Sprite_RAM+$00,Y
    LDA #$49                ; READY/OK badge tile
    STA Sprite_RAM+$01,Y
    LDA #$02                ; Green
    STA Sprite_RAM+$02,Y
    LDA <Temp_Var1
    CLC
    ADC #$09
    STA Sprite_RAM+$03,Y
    TYA
    CLC
    ADC #$04
    TAY

.next_cur:
    INX
    JMP .draw_cur

    ; 3. If ALL players are READY, blink "GO!" prompt sprite at bottom center!
.draw_start_hint:
    LDA MP_MenuAllReady
    BEQ .cs_spr_done
    LDA MP_MenuTimer
    AND #$10
    BNE .cs_spr_done
    LDA #$B6
    STA Sprite_RAM+$00,Y
    STA Sprite_RAM+$04,Y
    LDA #$4D                ; "GO" left
    STA Sprite_RAM+$01,Y
    LDA #$4F                ; "!" right
    STA Sprite_RAM+$05,Y
    LDA #$02                ; Bright green
    STA Sprite_RAM+$02,Y
    STA Sprite_RAM+$06,Y
    LDA #$78
    STA Sprite_RAM+$03,Y
    LDA #$80
    STA Sprite_RAM+$07,Y
.cs_spr_done:
    RTS
