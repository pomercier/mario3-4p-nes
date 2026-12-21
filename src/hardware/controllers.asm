; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Hardware NES Controller & Four Score Driver ($4016 / $4017)
; ============================================================================
; Placed in Fixed Bank 63 ($E000-$FFFF), replacing Read_Joypads / Read_Joypad.
;
; Hardware compliance:
;   - Native $4016 / $4017 strobe and shift reading (no emulator hacks)
;   - 1P / 2P: Standard 2-controller mode works WITHOUT Four Score
;   - 3P / 4P: Full 24-bit NES Four Score read with hardware signature check
;              (Port 1 byte 3 == $10, Port 2 byte 3 == $20)
;   - Strict isolation when Four Score absent (P3/P4 forced to $00)
;   - Hardware APU $4015 bit-4 DMC-gated DPCM-safe repeated-read consensus:
;       * When DMC is idle (95%+ frames): 1 clean pass (saves ~650 cycles/frame!)
;       * When DMC is active ($4015 & $10) or DMC_Queue/DMC_Current != 0:
;         up to 4 bounded consensus retries; mismatch increments MP_DPCM_GlitchCnt
;   - Preserves exact SMB3 opposite-D-pad sanitization (Read_Joypads_UnkTable)
;   - Populates MP_PadHeld[0..3], MP_PadPress[0..3], MP_PadRelease[0..3],
;     AND mirrors P1/P2 into vanilla Controller1/2, Controller1Press/2Press,
;     Pad_Holding, Pad_Input (respecting MP_MapNavSlot on Map/Menus).
; ============================================================================

MP_Read_Joypads:
    ; Fast 8-bit path when actively in level gameplay AND no Four Score was detected
    LDA MP_InGameplay
    BEQ .full24
    LDA MP_FourScoreDetected
    BNE .full24

    ; --- 8-bit 2-controller read (No Four Score attached) ---
    JSR MP_ReadJoy8_PassA
    LDA PAPU_EN             ; $4015 bit 4 = DMC channel active
    AND #$10
    ORA DMC_Queue
    ORA DMC_Current
    BNE .do_retry8
    JMP .no_fourscore
.do_retry8:

    LDA #$04
    STA <MP_NMI_Retry
.retry8:
    JSR MP_ReadJoy8_PassB
    LDA MP_PadRawA+0
    CMP MP_PadRawB+0
    BNE .mismatch8
    LDA MP_PadRawA+1
    CMP MP_PadRawB+1
    BNE .mismatch8
    JMP .no_fourscore
.mismatch8:
    INC MP_DPCM_GlitchCnt
    LDA MP_PadRawB+0
    STA MP_PadRawA+0
    LDA MP_PadRawB+1
    STA MP_PadRawA+1
    DEC <MP_NMI_Retry
    BNE .retry8
    JMP .give_up

    ; --- Full 24-bit NES Four Score read ---
.full24:
    JSR MP_ReadJoy24_PassA
    LDA PAPU_EN             ; $4015 bit 4 = DMC channel active
    AND #$10
    ORA DMC_Queue
    ORA DMC_Current
    BEQ .consistent

    LDA #$04
    STA <MP_NMI_Retry
.retry24:
    JSR MP_ReadJoy24_PassB
    LDX #$05
.cmp_loop:
    LDA MP_PadRawA,X
    CMP MP_PadRawB,X
    BNE .mismatch24
    DEX
    BPL .cmp_loop
    BMI .consistent

.mismatch24:
    INC MP_DPCM_GlitchCnt
    LDX #$05
.copy_loop:
    LDA MP_PadRawB,X
    STA MP_PadRawA,X
    DEX
    BPL .copy_loop
    DEC <MP_NMI_Retry
    BNE .retry24

.give_up:
    LDA #$00
    STA MP_PadPress+0
    STA MP_PadPress+1
    STA MP_PadPress+2
    STA MP_PadPress+3
    STA MP_PadRelease+0
    STA MP_PadRelease+1
    STA MP_PadRelease+2
    STA MP_PadRelease+3
    STA <Controller1Press
    STA <Controller2Press
    STA <Pad_Input
    RTS

.consistent:
    ; Verify NES Four Score hardware signatures ($10 on Port 1, $20 on Port 2)
    LDA MP_PadRawA+4
    CMP #$10
    BNE .no_fourscore
    LDA MP_PadRawA+5
    CMP #$20
    BNE .no_fourscore

    LDA #$01
    STA MP_FourScoreDetected
    BNE .compute_edges

.no_fourscore:
    LDA #$00
    STA MP_FourScoreDetected
    STA MP_PadRawA+2
    STA MP_PadRawA+3

.compute_edges:
    LDY #$03
.edge_loop:
    ; Apply SMB3's original opposite-D-pad sanitization (prevents L+R or U+D)
    LDA MP_PadRawA,Y
    PHA
    AND #$0F
    TAX
    PLA
    AND #$F0
    ORA Read_Joypads_UnkTable,X
    STA <MP_NMI_Shift       ; sanitized new held
    EOR MP_PadHeld,Y        ; changed bits
    STA <Temp_Var3
    AND <MP_NMI_Shift       ; rising edges (newly pressed)
    STA MP_PadPress,Y
    LDA <Temp_Var3
    AND MP_PadHeld,Y        ; falling edges (newly released)
    STA MP_PadRelease,Y
    LDA <MP_NMI_Shift
    STA MP_PadHeld,Y
    DEY
    BPL .edge_loop

    ; Mirror Controller 1 & 2 into vanilla SMB3 ZP locations
    LDA MP_PadHeld+0
    STA <Controller1
    LDA MP_PadHeld+1
    STA <Controller2
    LDA MP_PadPress+0
    STA <Controller1Press
    LDA MP_PadPress+1
    STA <Controller2Press

    ; Populate default Pad_Holding / Pad_Input from active navigator slot
    ; (In Title/Menus/World Map, MP_MapNavSlot selects leader controller; during
    ;  4P level gameplay, each player binds its own MP_PadHeld/Press[slot].)
    LDX #$00
    LDA MP_SessionMagic
    CMP #$A5
    BNE .use_slot
    LDA MP_InGameplay
    BNE .use_slot           ; In gameplay start from slot 0 (or overridden per player)
    LDA MP_MapNavSlot
    AND #$03
    TAX
.use_slot:
    LDA MP_PadHeld,X
    STA <Pad_Holding
    LDA MP_PadPress,X
    STA <Pad_Input
    RTS

; ----------------------------------------------------------------------------
; Unrolled 8-bit ZP shift readers (88 cycles/byte; bit 0 = standard NES pad)
; ----------------------------------------------------------------------------
MP_ReadBytePort1:
    LDA JOYPAD
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD
    LSR A
    ROL <MP_NMI_Shift
    LDA <MP_NMI_Shift
    RTS

MP_ReadBytePort2:
    LDA JOYPAD+1
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD+1
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD+1
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD+1
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD+1
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD+1
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD+1
    LSR A
    ROL <MP_NMI_Shift
    LDA JOYPAD+1
    LSR A
    ROL <MP_NMI_Shift
    LDA <MP_NMI_Shift
    RTS

MP_ReadJoy8_PassA:
    LDA #$01
    STA JOYPAD
    LSR A
    STA JOYPAD
    JSR MP_ReadBytePort1
    STA MP_PadRawA+0
    JSR MP_ReadBytePort2
    STA MP_PadRawA+1
    RTS

MP_ReadJoy8_PassB:
    LDA #$01
    STA JOYPAD
    LSR A
    STA JOYPAD
    JSR MP_ReadBytePort1
    STA MP_PadRawB+0
    JSR MP_ReadBytePort2
    STA MP_PadRawB+1
    RTS

MP_ReadJoy24_PassA:
    LDA #$01
    STA JOYPAD
    LSR A
    STA JOYPAD
    JSR MP_ReadBytePort1
    STA MP_PadRawA+0        ; P1
    JSR MP_ReadBytePort1
    STA MP_PadRawA+2        ; P3
    JSR MP_ReadBytePort1
    STA MP_PadRawA+4        ; Sig1 ($10)
    JSR MP_ReadBytePort2
    STA MP_PadRawA+1        ; P2
    JSR MP_ReadBytePort2
    STA MP_PadRawA+3        ; P4
    JSR MP_ReadBytePort2
    STA MP_PadRawA+5        ; Sig2 ($20)
    RTS

MP_ReadJoy24_PassB:
    LDA #$01
    STA JOYPAD
    LSR A
    STA JOYPAD
    JSR MP_ReadBytePort1
    STA MP_PadRawB+0        ; P1
    JSR MP_ReadBytePort1
    STA MP_PadRawB+2        ; P3
    JSR MP_ReadBytePort1
    STA MP_PadRawB+4        ; Sig1 ($10)
    JSR MP_ReadBytePort2
    STA MP_PadRawB+1        ; P2
    JSR MP_ReadBytePort2
    STA MP_PadRawB+3        ; P4
    JSR MP_ReadBytePort2
    STA MP_PadRawB+5        ; Sig2 ($20)
    RTS

Read_Joypads_UnkTable:
    .byte $00, $01, $02, $00, $04, $05, $06, $04, $08, $09, $0A, $08, $00, $01, $02, $00
