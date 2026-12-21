# Cooperative Horizontal & Smart Vertical Camera System

## 1. Cooperative Horizontal Camera (`MP_DoScrolling`)
- **Zero P1 Bias**: Computes exact 16-bit `[MP_CamMinX, MP_CamMaxX]` across all living players every frame and tracks midpoint `(minX + maxX) / 2 - $78` up to `±4 px/frame`.
- **Autoscroller & Room Lock Preservation**: Whenever `Level_AScrlConfig > 0` (World 1-4, Airships, Tanks, Ships, etc.) or `LevelJctBQ_Flag != 0`, SMB3's native autoscroll position (`Level_AScrlPosH`) is respected directly while keeping all 4 players safely bounded onscreen.
- **Directional Outbound Lock + Progressive Auto-Unblock**:
  - Margins: `MP_CAM_MARGIN_L = $10` (16 px), `MP_CAM_MARGIN_R = $E0` (224 px).
  - Span hysteresis: engages `SpanLocked` at `204 px` (`$CC`), unlocks at `192 px` (`$C0`, `12 px` hysteresis), incrementing `MP_CamUnblockCnt`.
  - When an edge player sits at the opposite margin, ONLY outbound camera scroll is capped (`1..3 px` progressive throttle to `0`), while players retain 100% inward movement, jumping, stomping, and weapon freedom.
  - Direction-reversal hysteresis (`6 px` vs `3 px` deadzone) prevents camera ping-pong.

## 2. Smart Tolerant Predictive Vertical Camera
- **Lightweight 6502 Prediction**: `predY = worldY + sign_ext(YVel >> 1)` (~8-frame short horizon) guides framing without ever modifying player physics.
- **Horizontal Levels (`MP_DoVertScroll_InHoriz`)**:
  - Unlocks smoothly when `Level_FreeVertScroll == 1`, `Vert_Scroll < $EF`, or ANY living player flies, climbs, or enters upper screen (`Y < $00E0`).
  - Uses exact unsigned compare (`CMP Level_VertScroll / BCS`) across `$00..$EF` (no signed overflow at `|delta| >= 128`).
  - **Anti-Empty-Sky Rule**: If vertical spread exceeds `136 px` (`$88`), tracks the leading active group rather than parking in empty sky between players so at least one group remains clearly framed.
- **Vertical Levels (`MP_DoScrolling_Vertical`, `Level_7Vertical != 0`)**:
  - Maintains exact 16-bit 256-px world coordinates (`Level_VertScrollH:Level_VertScroll`), clamped to `[00:00 .. VertLevel_Screen[Level_Width]]`, and converts to 240-px PPU hardware scroll (`Vert_Scroll_Hi:Vert_Scroll`) via SMB3's native `LevelJct_GetVScreenH`.
  - Tracks collective downward dives (`YVel >= $18`) via leading bottom player (`maxY - $60`) up to `+4 px/frame` and upward climbs up to `-3 px/frame` with `8 px` / `16 px` anti-oscillation reversal hold.
- **Offscreen Tolerance vs Real Pit Death (`MP_ManageVerticalOffscreen`)**:
  - Players temporarily offscreen above or below keep full physics, controls, and suits uninterrupted.
  - Real bottomless pit death triggers ONLY past true level geometry (`Y >= $01B4` horizontal; `Y >= VertLevel_Screen[Level_Width] + $E0` vertical) and affects only the falling player (teammates never freeze).
  - **Level 4 Safe Invisible Reinsertion**: Only if a living player remains genuinely stranded offscreen for `>= 180` frames (or `>= 240` frames while falling toward the viewport), safely drops them at `Level_VertScroll - 16` aligned to an onscreen living anchor with brief grace invincibility.
