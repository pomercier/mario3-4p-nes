; ============================================================================
; Super Mario Bros. 3 — 4 Players Co-op (NES)
; Verified Zero-Conflict Memory Map (ZP, Internal RAM, MMC3 WRAM)
; ============================================================================
; Every address below has been audited against all 32 PRG banks of SMB3 Rev 1.
; Zero overlap with Title, World Map, Gameplay, Bonus Games, 2P Vs, or Ending.
; ============================================================================

; Character IDs (independent of player slot 0..3!)
MP_CHAR_MARIO   = 0
MP_CHAR_LUIGI   = 1
MP_CHAR_TOAD    = 2
MP_CHAR_PEACH   = 3

; Player lifecycle states (MP_PlayerActive[slot])
MP_ACTIVE_NONE      = 0     ; Slot unused / inactive
MP_ACTIVE_ALIVE     = 1     ; Actively playing in level
MP_ACTIVE_DYING     = 2     ; Playing individual death fall animation
MP_ACTIVE_RESPAWN   = 3     ; Waiting to safely respawn near living teammate
MP_ACTIVE_OUT       = 4     ; Out of lives for remainder of level (0 lives)

; PRG Bank assignments (512 KB MMC3: banks 0..63, fixed banks = 62 @ $8000, 63 @ $E000)
MP_BANK_CORE        = 30    ; $C000-$DFFF: 4P update loop, SoA bind/commit, PvP bounce, cameras
MP_BANK_RENDER      = 31    ; $C000-$DFFF: 4P OAM rotation renderer, CHR selector, dynamic palettes
MP_BANK_MENU        = 32    ; $A000-$BFFF: 1-4P Title menu & Character Select screen
MP_BANK_WORLD       = 33    ; $A000-$BFFF: Shared World Map, per-player inventory, deaths, endings
MP_BANK_OBJECTS     = 34    ; $C000-$DFFF: 4P object/enemy/projectile collision & ownership
MP_BANK_FASTTILE    = 35    ; $C000-$DFFF: Ultra-fast exact 4-tile collision accelerator

; ----------------------------------------------------------------------------
; 1. COMMON ZERO PAGE (verified unused across ALL game contexts)
; ----------------------------------------------------------------------------
MP_CurrentSlot      = $11   ; Active simulation player slot (0..3)
MP_Temp0            = $1F   ; Fast ZP scratch 0
MP_Temp1            = $21   ; Fast ZP scratch 1
MP_Temp2            = $5F   ; Fast ZP scratch 2
MP_Temp3            = $60   ; Fast ZP scratch 3
MP_OAMCursor        = $67   ; Next free OAM byte offset during 4P render
MP_RenderFlags      = $68   ; Bit 0 = area enemy palettes use outline-at-1
MP_NMI_Shift        = $F9   ; NMI Four Score fast shift register
MP_NMI_Retry        = $FA   ; NMI DPCM retry countdown
MP_SavedC000        = $FB   ; Saved PAGE_C000 across bank trampolines
MP_SavedA000        = $FE   ; Saved PAGE_A000 across bank trampolines

; ----------------------------------------------------------------------------
; 2. INTERNAL RAM — NMI / FOUR SCORE CONTROLLERS ($07E3-$07EF, $078E-$0795, $03CB-$03D0)
;    Never cleared between Map <-> Level (Clear_RAM_thru_ZeroPage stops at $06FF).
; ----------------------------------------------------------------------------
MP_PadHeld          = $07E3 ; 4 bytes: P1..P4 held buttons (A B Sel Sta U D L R)
MP_PadPress         = $07E7 ; 4 bytes: P1..P4 rising-edge buttons
MP_PadRelease       = $07EB ; 4 bytes: P1..P4 falling-edge buttons
MP_FourScoreDetected = $07EF ; 0 = absent, 1 = verified NES Four Score ($10/$20 sig)

MP_PadRawA          = $078E ; 6 bytes: P1, P2, P3, P4, Sig1, Sig2 (pass A)
MP_InGameplay       = $0794 ; 1 = active level gameplay (enables fast 8-bit skip w/o Four Score)
MP_FrameTick        = $0795 ; Monotonic frame tick (OAM priority rotation & timers)

MP_PadRawB          = $03CB ; 6 bytes ($03CB-$03D0): temporary DPCM retry compare buffer in NMI
MP_DPCM_GlitchCnt   = $03D1 ; Diagnostic counter of DPCM retry mismatches resolved cleanly

; ----------------------------------------------------------------------------
; 3. PERSISTENT WRAM — SESSION, CHARACTERS, LIVES, INVENTORIES ($7997-$79FF, $7D40-$7D7F)
;    Cleared only on cold power-on reset; preserved across Title -> Menu -> Map -> Levels -> Worlds.
; ----------------------------------------------------------------------------
MP_NumPlayers       = $7997 ; 1..4 active player count (default 1)
MP_ActiveMask       = $7998 ; Bitmask: $01 (1P), $03 (2P), $07 (3P), $0F (4P)
MP_PlayerChar       = $7999 ; 4 bytes ($7999-$799C): char ID (0=Mario,1=Luigi,2=Toad,3=Peach) per slot
MP_Lives            = $799D ; 4 bytes ($799D-$79A0): individual lives per player slot
MP_MapPower         = $79A1 ; 4 bytes ($79A1-$79A4): individual suit (0..6) persisted across levels
MP_Coins            = $79A5 ; 4 bytes ($79A5-$79A8): individual coins (0..99)
MP_Cards            = $79A9 ; 12 bytes ($79A9-$79B4): 3 cards per player (slot*3 + 0..2)
MP_Score            = $79B5 ; 12 bytes ($79B5-$79C0): 3-byte score per player (slot*3 + 0..2)
MP_MapNavSlot       = $79C1 ; Active World Map navigator slot (0..3)
MP_InvViewSlot      = $79C2 ; Active World Map inventory viewer slot (0..3)
MP_MapStarmanMask   = $79C3 ; Bitmask of players who activated Starman on Map
MP_MapPWingMask     = $79C4 ; Bitmask of players who activated P-Wing on Map
MP_SessionMagic     = $79C5 ; $A5 when MP session initialized

; Character Select menu state ($79C6-$79D5, 16 bytes)
MP_MenuCursor       = $79C6 ; 4 bytes: current cursor char index (0..3) per player slot
MP_MenuLocked       = $79CA ; 4 bytes: 0 = browsing, 1 = confirmed/READY
MP_MenuCharTaken    = $79CE ; 4 bytes: $FF = free, or 0..3 = slot owning this character
MP_MenuTimer        = $79D2 ; Menu animation / blink timer
MP_MenuAllReady     = $79D3 ; 1 = all active slots confirmed (START enabled)
MP_MenuNeedFSWarn   = $79D4 ; Timer for "NEED FOUR SCORE" prompt if 3P/4P selected without FS
MP_MenuActive       = $79D5 ; 1 while inside Character Select screen

; Dynamic palette & render state ($79D6-$79E5, 16 bytes)
MP_CharPal          = $79D6 ; 4 bytes: assigned hardware sprite palette (0..3) per character ID
MP_PalOutlineAt1    = $79DA ; 1 if area enemy palettes 1..3 have dark outline at color index 1
MP_ActiveCHRBank    = $79DB ; Chosen PatTable_BankSel+2 for current frame
MP_RenderRotate     = $79DC ; 0..3 rotating start slot for OAM fairness
MP_TitlePlayers     = $79DD ; 0..3 selected on Title Screen (represents 1..4 players)
MP_LevelInitFlag    = $79DE ; 1 once MP_Level_InitPlayers ran for current level/junction
MP_TeamCleared      = $79DF ; Non-zero when any player cleared the level (slot+1)
MP_LastWinnerSlot   = $79E0 ; Slot of player who hit Goal Card / Wand / Boss / Pipe
MP_HudRotateSlot    = $79E1 ; Status bar player indicator rotation
MP_SavedTotalP      = $79E2 ; Scratch
MP_P_ExtDirty       = $79E3 ; 4 bytes ($79E3-$79E6): 1 = slot has non-zero extended/rare state
MP_PrevHadExt       = $79E7 ; 1 = active ZP/RAM window currently holds non-zero extended state
MP_ScoreDigits      = $79E8 ; 20 bytes ($79E8-$79FB): 4 players x 5 BCD score digits [100k..10]
MP_LastScoreSlot    = $79FC ; 0..3 player slot credited with direct Score_Earned / Coins_Earned
MP_StatusBarForce   = $79FD ; 1 = refresh all 3 Status Bar rows on next StatusBar_UpdateValues
MP_AnyDying         = $79FE ; 1 if any player is currently dying (moved off $041B Fade_State!)
MP_TailAnyActive    = $79FF ; Non-zero if any active player has MP_P_TailAttack != 0 this frame!

; Persistent P3 & P4 Full 28-Slot Inventories ($7D40-$7D77) + Score Popup Owners ($7D78-$7D7C)
MP_InventoryP3      = $7D40 ; 28 bytes ($7D40-$7D5B): Player 3 inventory items
MP_InventoryP4      = $7D5C ; 28 bytes ($7D5C-$7D77): Player 4 inventory items
MP_ScorePopupOwner  = $7D78 ; 5 bytes ($7D78-$7D7C): owner player slot (0..3) per floating score/1UP
MP_IntroRowTmp      = $0400 ; 12 bytes ($0400-$040B): transient scratch during World X Intro Box on Map!

; ----------------------------------------------------------------------------
; 4. PER-LEVEL 4-PLAYER SoA STATE (Transient during levels)
;    Block A: WRAM $7A73-$7ADE (108 bytes = 27 x 4)
;    Block B: WRAM $7BD0-$7C1F (80 bytes = 20 x 4)
;    Block C: Internal RAM $0463-$04CE (108 bytes = 27 x 4)
;    Block D: Internal RAM $0429-$0460 (56 bytes: Camera, Ownership, PvP Bounce)
; ----------------------------------------------------------------------------

; --- Block A ($7A73-$7ADE, 27 arrays x 4) ---
MP_P_XHi            = $7A73
MP_P_X              = $7A77
MP_P_XVelFrac       = $7A7B
MP_P_YHi            = $7A7F
MP_P_Y              = $7A83
MP_P_YVelFrac       = $7A87
MP_P_XVel           = $7A8B
MP_P_YVel           = $7A8F
MP_P_XVelAdj        = $7A93
MP_P_SpriteX        = $7A97
MP_P_SpriteY        = $7A9B
MP_P_OffScreen      = $7A9F
MP_P_AboveTop       = $7AA3
MP_P_Suit           = $7AA7
MP_P_QueueSuit      = $7AAB
MP_P_Frame          = $7AAF
MP_P_FlipBits       = $7AB3
MP_P_FlipBitsOld    = $7AB7
MP_P_MoveLR         = $7ABB
MP_P_WalkAnimTicks  = $7ABF
MP_P_InAir          = $7AC3
MP_P_InAirOld       = $7AC7
MP_P_IsDucking      = $7ACB
MP_P_IsClimbing     = $7ACF
MP_P_IsHolding      = $7AD3
MP_P_IsHoldingOld   = $7AD7
MP_P_InWater        = $7ADB ; ends at $7ADE (1 byte $7ADF spare)

; --- Block B ($7BD0-$7C1F, 20 arrays x 4) ---
MP_P_SwimCnt        = $7BD0
MP_P_Slide          = $7BD4
MP_P_SlideRate      = $7BD8
MP_P_UphillFlag     = $7BDC
MP_P_UphillSpdIdx   = $7BE0
MP_P_mGoomba        = $7BE4
MP_P_Slippery       = $7BE8
MP_P_SandSink       = $7BEC
MP_P_LowClearance   = $7BF0
MP_P_BehindEn       = $7BF4
MP_P_Behind         = $7BF8
MP_P_Kuribo         = $7BFC
MP_P_KuriboDir      = $7C00
MP_P_Statue         = $7C04
MP_P_RunFlag        = $7C08
MP_P_Power          = $7C0C
MP_P_PMeterCnt      = $7C10
MP_P_FlyTime        = $7C14
MP_P_WagCount       = $7C18
MP_P_TailCount      = $7C1C ; ends at $7C1F

; --- Block C ($0463-$04CE, 27 arrays x 4, fast internal RAM!) ---
MP_P_TailAttack     = $0463
MP_P_FireCount      = $0467
MP_P_Kick           = $046B
MP_P_PipeFace       = $046F
MP_P_InPipe         = $0473
MP_P_AllowAirJump   = $0477
MP_P_HitCeiling     = $047B
MP_P_Slopes         = $047F
MP_P_NoSlopeStick   = $0483
MP_P_WhiteBlkCnt    = $0487
MP_P_FloatWater     = $048B
MP_P_Flip           = $048F
MP_P_Grow           = $0493
MP_P_FlashInv       = $0497
MP_P_StarInv        = $049B
MP_P_StarOff        = $049F
MP_P_SuitLost       = $04A3
MP_P_IsDying        = $04A7
MP_P_EndLevel       = $04AB
MP_P_VibeDisable    = $04AF
MP_P_TwisterSpin    = $04B3
MP_P_EventCnt       = $04B7
MP_P_Active         = $04BB ; MP_ACTIVE_NONE..OUT
MP_P_RespawnTimer   = $04BF ; Frames remaining before safe respawn
MP_P_BounceCD       = $04C3 ; Player-on-player bounce cooldown (prevents multi-bounce/loops)
MP_P_OffscreenF     = $04C7 ; Consecutive playable frames vertically offscreen
MP_P_PredYHi        = $04CB ; Short-horizon predicted Y Hi (ends $04CE)
MP_ObjHitDirty      = $04CF ; 1 when Object_HitTest returned hit & awaits post-Object_DoStateAction commit!

; --- Block D ($0429-$0460, 56 bytes, fast internal RAM!) ---
MP_P_PredYLo        = $0429 ; 4 bytes: short-horizon predicted Y Lo
MP_P_SprOff         = $042D ; 4 bytes: assigned OAM base offset this frame
MP_ObjectOwner      = $0431 ; 8 bytes ($0431-$0438): owning player slot (0..3 or $FF) per object
MP_ProjOwner        = $0439 ; 2 bytes ($0439-$043A): owning player slot per player projectile
MP_CamMinXHi        = $043B ; Leftmost living player XHi
MP_CamMinXLo        = $043C ; Leftmost living player XLo
MP_CamMaxXHi        = $043D ; Rightmost living player XHi
MP_CamMaxXLo        = $043E ; Rightmost living player XLo
MP_CamLockFlags     = $043F ; Bit 0=LockLeft, Bit 1=LockRight, Bit 2=SpanLocked
MP_CamHystDir       = $0440 ; Last horizontal scroll direction (0=none, 1=right, 2=left)
MP_CamUnblockCnt    = $0441 ; Diagnostic count of span auto-unblocks
MP_CamOffscreenMask = $0442 ; Bitmask (bits 0..3) of living players vertically offscreen
MP_CamVertLevel     = $0443 ; Vertical regrouping level (0=normal..4=emerg reinsert)
MP_CamVertDirHold   = $0444 ; Anti-oscillation vertical direction hold frames
MP_CamLastVertDir   = $0445 ; 0=none, 1=up, 2=down
MP_CamEmergCount    = $0446 ; Diagnostic count of Level 4 invisible emergency reinsertions
MP_CamEmergSlot     = $0447 ; Last slot reinserted
MP_CamEmergCause    = $0448 ; Last reinsertion cause (1..4)
MP_CamScratch0      = $0449
MP_CamScratch1      = $044A
MP_CamScratch2      = $044B
MP_CamScratch3      = $044C
MP_CamScratch4      = $044D
MP_CamScratch5      = $044E
MP_BounceCount      = $044F ; Diagnostic counter of player-on-player head bounces
MP_TransitionOwner  = $0450 ; Slot ($00..$03 or $FF) owning an atomic pipe/door junction
MP_AliveCount       = $0451 ; Number of currently living players in level
MP_OrigPlayerSaved  = $0452 ; Scratch for object collision bind/restore
MP_HitSlot          = $0453 ; Which player slot collided in Object_HitTest
MP_ProjTemp         = $0454 ; Scratch for projectile owner/spawn
MP_P_PipeMove       = $0455 ; 4 bytes ($0455-$0458): per-player pipe movement state
MP_P_HoldTimer      = $0459 ; 4 bytes ($0459-$045C): per-player grace/invuln/stomp helper
MP_P_PrevYLo        = $045D ; 4 bytes ($045D-$0460): previous frame YLo for clean top-landing bounce detection!

; Extra per-player arrays in unused $0400-$041A (27 bytes in Gameplay context!)
MP_P_PrevYHi        = $0400 ; 4 bytes ($0400-$0403): previous frame YHi for clean head-stomp detection
MP_P_BounceChain    = $0404 ; 4 bytes ($0404-$0407): consecutive air bounce counter (prevents infinite vel buildup)
MP_P_XVelFrac_Tmp   = $0408 ; Scratch
MP_P_HaltGame       = $0409 ; 4 bytes ($0409-$040C): per-player halt state (grow/suitlost/dying)
MP_P_ProjSlot       = $040D ; 4 bytes ($040D-$0410): per-player projectile cooldown/tracking
MP_CamFreeVertReq   = $0411 ; Non-zero if ANY living player is flying or climbing (unlocks vertical scroll!)
MP_CamMinYHi        = $0412 ; Topmost living player YHi
MP_CamMinYLo        = $0413 ; Topmost living player YLo
MP_CamMaxYHi        = $0414 ; Bottommost living player YHi
MP_CamMaxYLo        = $0415 ; Bottommost living player YLo
MP_CamTargetYHi     = $0416 ; Target vertical scroll YHi
MP_CamTargetYLo     = $0417 ; Target vertical scroll YLo
MP_VertOscCount     = $0418 ; Diagnostic counter of rapid vertical scroll reversals
MP_SavedPipeExitDir = $0419 ; Preserved pipe exit dir for all players on junction
MP_LevelFrame       = $041A ; Per-level active gameplay frame counter (ends $041A; $041B = Fade_State!)
