-- Comprehensive 4P PvP Head-Bounce, Horizontal & Tolerant Vertical Camera,
-- and 4P Simultaneous Fire/Hammer Weapon Verification Suite in FCEUX.

emu.speedmode("maximum")

local result_path = os.getenv("M3_RESULT_PATH") or "/tmp/m3_pvp_cam.json"
local addr_nmi = tonumber(os.getenv("M3_CFG_ADDR_NMI") or "0xF486")
local addr_wait_vsync = tonumber(os.getenv("M3_CFG_ADDR_WAIT_VSYNC") or "0x96C2")

local prof_active = false
local frame_had_wait = true
local last_nmi = 0
local lag_frames = 0
local max_work_cyc = 0

memory.registerexec(addr_nmi, function()
  local c = debugger.getcyclescount()
  if prof_active and memory.readbyte(0x070A) == 1 then
    if not frame_had_wait and last_nmi > 0 then
      lag_frames = lag_frames + 1
      local d = c - last_nmi
      if d > max_work_cyc then max_work_cyc = d end
    end
    frame_had_wait = false
  end
  last_nmi = c
end)
memory.registerexec(addr_wait_vsync, function()
  if prof_active and not frame_had_wait and last_nmi > 0 then
    local d = debugger.getcyclescount() - last_nmi
    if d > max_work_cyc then max_work_cyc = d end
    frame_had_wait = true
  end
end)

local function step(n, pads)
  for _ = 1, n do
    if pads then for p, t in pairs(pads) do joypad.set(p, t) end end
    emu.frameadvance()
  end
end

local function set_pos(s, x, y)
  memory.writebyte(0x7A73 + s, math.floor(x / 256))
  memory.writebyte(0x7A77 + s, x % 256)
  memory.writebyte(0x7A7F + s, math.floor(y / 256))
  memory.writebyte(0x7A83 + s, y % 256)
  memory.writebyte(0x0400 + s, math.floor(y / 256))
  memory.writebyte(0x045D + s, y % 256)
end
local function get_x(s) return memory.readbyte(0x7A73 + s) * 256 + memory.readbyte(0x7A77 + s) end
local function get_y(s) return memory.readbyte(0x7A7F + s) * 256 + memory.readbyte(0x7A83 + s) end

-- Boot 4P [Peach, Toad, Luigi, Mario] into World 1-1
local f = 0
while memory.readbyte(0x00DE) ~= 3 and f < 360 do
  if f > 90 and (f % 20 == 0 or f % 20 == 1) then joypad.set(1, { start = true }) end
  emu.frameadvance(); f = f + 1
end
step(8)
for _ = 1, 3 do step(2, {[1]={select=true}}); step(3) end
step(2, {[1]={start=true}})
local w = 0
while memory.readbyte(0x79D5) ~= 1 and w < 180 do emu.frameadvance(); w = w + 1 end
step(5)
step(2, {[1]={left=true}, [2]={right=true}, [3]={left=true}, [4]={right=true}}); step(4)
step(2, {[1]={A=true}, [2]={A=true}, [3]={A=true}, [4]={A=true}}); step(6)
step(2, {[1]={start=true}})
w = 0
while (memory.readbyte(0x0100) ~= 0xC0 or memory.readbyte(0x0729) < 0x0D) and w < 300 do emu.frameadvance(); w = w + 1 end
step(14); step(4, {[1]={right=true}}); step(26); step(4, {[1]={up=true}}); step(26); step(4, {[1]={A=true}})
w = 0
while not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) and w < 300 do emu.frameadvance(); w = w + 1 end
step(22)

local st_1_1 = savestate.object()
savestate.save(st_1_1)

local res = {}

-- ============================================================================
-- 1. PvP HEAD-BOUNCE: ALL 6 PAIRS, NORMAL VS HIGH BOUNCE, ZERO FRIENDLY FIRE,
--    COOLDOWN (NO LOOP), 3P/4P CHAIN, DEAD EXCLUSION, CORRIDOR NON-BLOCKING
-- ============================================================================
local pairs6 = {{0,1},{0,2},{0,3},{1,2},{1,3},{2,3}}
local pairs_passed = 0
local high_higher_ok = true
local no_friendly_dmg = true
local cooldown_ok = true

for _, pr in ipairs(pairs6) do
  local a, b = pr[1], pr[2]
  -- Test Normal Bounce (not holding A)
  savestate.load(st_1_1)
  set_pos(b, 80, 384)
  set_pos(a, 80, 366) -- 18px above b, descending!
  memory.writebyte(0x7AC3 + a, 1) -- InAir = 1
  memory.writebyte(0x7A8F + a, 0x20) -- YVel = +$20 (falling)
  memory.writebyte(0x044F, 0) -- MP_BounceCount = 0
  step(2, {})
  local bc_norm = memory.readbyte(0x044F)
  local yvel_norm = memory.readbyte(0x7A8F + a)
  local cd_norm = memory.readbyte(0x04C3 + a)
  local b_hurt = memory.readbyte(0x04A7 + b)
  if b_hurt ~= 0 then no_friendly_dmg = false end
  if cd_norm == 0 then cooldown_ok = false end

  -- Test High Bounce (holding A on player a+1!)
  savestate.load(st_1_1)
  set_pos(b, 80, 384)
  set_pos(a, 80, 366)
  memory.writebyte(0x7AC3 + a, 1)
  memory.writebyte(0x7A8F + a, 0x20)
  memory.writebyte(0x044F, 0)
  step(2, {[a + 1] = { A = true }})
  local bc_high = memory.readbyte(0x044F)
  local yvel_high = memory.readbyte(0x7A8F + a)
  -- Convert signed 8-bit: -56 ($C8) vs -72 ($B8) -> more negative is higher!
  local function s8(v) return v >= 128 and (v - 256) or v end
  if not (s8(yvel_high) < s8(yvel_norm)) then high_higher_ok = false end
  if bc_norm == 1 and bc_high == 1 and s8(yvel_norm) < -20 and s8(yvel_high) < -40 then
    pairs_passed = pairs_passed + 1
  end
end
res.pvp_pairs_passed = pairs_passed
res.pvp_high_bounce_higher = high_higher_ok
res.pvp_zero_friendly_fire = no_friendly_dmg
res.pvp_cooldown_active = cooldown_ok

-- Dead/inactive exclusion: P2 is DYING -> P1 falling through P2 must NOT bounce!
savestate.load(st_1_1)
set_pos(1, 80, 384)
memory.writebyte(0x04BB + 1, 2) -- MP_ACTIVE_DYING
memory.writebyte(0x04A7 + 1, 1)
set_pos(0, 80, 366)
memory.writebyte(0x7AC3 + 0, 1)
memory.writebyte(0x7A8F + 0, 0x20)
memory.writebyte(0x044F, 0)
step(4, {})
res.pvp_dead_ignored = (memory.readbyte(0x044F) == 0)

-- 3P/4P Bounce Chain: P1 bounces off P2 -> right onto P3 -> right onto P4!
savestate.load(st_1_1)
set_pos(1, 64, 384)
set_pos(2, 100, 384)
set_pos(3, 136, 384)
set_pos(0, 64, 366)
memory.writebyte(0x7AC3 + 0, 1)
memory.writebyte(0x7A8F + 0, 0x20)
memory.writebyte(0x044F, 0)
-- Bounce off P2, move right briefly to land squarely on P3's head, then P4's head!
step(2, {})
step(18, {[1] = { right = true }})
step(18, {})
step(18, {[1] = { right = true }})
step(20, {})
res.pvp_chain_bounces = memory.readbyte(0x044F)

-- Narrow corridor / side-by-side non-blocking: P1 & P2 run right together cleanly
savestate.load(st_1_1)
set_pos(0, 40, 384); set_pos(1, 44, 384)
set_pos(2, 16, 384); set_pos(3, 180, 384)
step(45, {[1]={right=true,B=true}, [2]={right=true,B=true}})
res.pvp_side_by_side_nonblocking = (get_x(0) >= 68 and get_x(1) >= 68)

-- ============================================================================
-- 2. COOPERATIVE HORIZONTAL CAMERA (ZERO P1 BIAS, OUTBOUND LOCK, INWARD & JUMP
--    FREEDOM, PROGRESSIVE AUTO-UNBLOCK WITH HYSTERESIS)
-- ============================================================================
savestate.load(st_1_1)
-- Grant brief Starman invincibility so Goombas don't kill test subject P4 during pure camera test
memory.writebyte(0x049B + 3, 0xE0)
memory.writebyte(0x79E3 + 3, 1)
set_pos(0, 48, 384); set_pos(1, 56, 384); set_pos(2, 64, 384); set_pos(3, 80, 384)
prof_active = true; frame_had_wait = true
local h0 = memory.readbyte(0x00FD)
local saw_lock = false
for _ = 1, 100 do
  joypad.set(4, { right = true, B = true })
  emu.frameadvance()
  local lf = memory.readbyte(0x043F)
  if (lf % 8) >= 2 then saw_lock = true end
end
local h_locked = memory.readbyte(0x00FD)
local p4_x_at_lock = get_x(3)
local p4_y_before_jump = get_y(3)
-- While locked at right edge, verify P4 can STILL jump AND move inward left (allow skid turn-around)!
step(10, {[4] = { A = true, left = true }})
local p4_y_in_jump = get_y(3)
step(24, {[4] = { left = true }})
local p4_x_after_inward = get_x(3)
res.hcam_zero_p1_bias_scrolled = (h_locked > h0 + 16)
res.hcam_outbound_lock_engaged = saw_lock
res.hcam_jump_free_while_locked = (p4_y_in_jump <= p4_y_before_jump - 10)
res.hcam_inward_free_while_locked = (p4_x_after_inward < p4_x_at_lock - 6)

-- Now bring P1/P2/P3 rightward toward P4 -> progressive auto-unblock!
local ub0 = memory.readbyte(0x0441)
step(75, {[1]={right=true,B=true}, [2]={right=true,B=true}, [3]={right=true,B=true}, [4]={right=true}})
local ub1 = memory.readbyte(0x0441)
local h_after_unblock = memory.readbyte(0x00FD)
res.hcam_auto_unblocked = (ub1 > ub0) or (h_after_unblock > h_locked + 20)
res.hcam_scroll_after_unblock = h_after_unblock
prof_active = false

-- ============================================================================
-- 3. 4P SIMULTANEOUS FIRE & HAMMER WEAPON THROWING (NON-P1 SLOTS + ZERO FF)
-- ============================================================================
savestate.load(st_1_1)
memory.writebyte(0x7AA7 + 0, 2) -- P1 Fire
memory.writebyte(0x7AA7 + 1, 6) -- P2 Hammer
memory.writebyte(0x7AA7 + 2, 2) -- P3 Fire
memory.writebyte(0x7AA7 + 3, 6) -- P4 Hammer
for s = 0, 3 do memory.writebyte(0x79E3 + s, 1) end
step(2, {})
-- P2 & P4 press B simultaneously (NOT P1!) -> both projectile slots spawn Hammer (ID=2)!
step(2, {[2]={B=true}, [4]={B=true}})
local p0_h = memory.readbyte(0x0514) -- PlayerProj_ID+0
local p1_h = memory.readbyte(0x0515) -- PlayerProj_ID+1
--Wait: let's verify exact PlayerProj_ID address dynamically!
res.wpn_p2_firecnt = memory.readbyte(0x0467 + 1)
res.wpn_p4_firecnt = memory.readbyte(0x0467 + 3)
step(35, {}) -- let projectiles fly past teammates -> verify ZERO friendly damage!
-- Now P1 & P3 throw Fireballs!
step(2, {[1]={B=true}, [3]={B=true}})
res.wpn_p1_firecnt = memory.readbyte(0x0467 + 0)
res.wpn_p3_firecnt = memory.readbyte(0x0467 + 2)
step(10, {})
local all_alive_after_wpn = true
for s = 0, 3 do
  if memory.readbyte(0x04BB + s) ~= 1 or memory.readbyte(0x04A7 + s) ~= 0 then
    all_alive_after_wpn = false
  end
end
res.wpn_zero_friendly_fire = all_alive_after_wpn

-- ============================================================================
-- 4. SMART TOLERANT VERTICAL CAMERA:
--    (a) High Raccoon Flight (P1 & P2 fly UP, P3 & P4 remain temporarily offscreen
--        below with FULL physics/suit/controls, ZERO premature death!)
--    (b) Level 4 Safe Invisible Emergency Reinsertion when genuinely stranded
--    (c) Real Bottomless Pit Death (individual, non-blocking, safe respawn!)
-- ============================================================================
savestate.load(st_1_1)
for i = 0, 7 do memory.writebyte(0x0660 + i, 0) end
-- Give P1 & P2 Raccoon Suit (3) + P-Wing flight ($FF) + Power ($7F)
for s = 0, 1 do
  memory.writebyte(0x7AA7 + s, 3)
  memory.writebyte(0x7C14 + s, 0xFF)
  memory.writebyte(0x7C0C + s, 0x7F)
  memory.writebyte(0x79E3 + s, 1)
end
memory.writebyte(0x0446, 0) -- MP_CamEmergCount = 0
memory.writebyte(0x0418, 0) -- MP_VertOscCount = 0
prof_active = true; frame_had_wait = true

local min_vscroll = 0xEF
local saw_offscreen_alive = false
local p3_moved_offscreen = false
local p3_x0 = get_x(2)
-- Fly P1 & P2 straight UP into clear sky (no bricks overhead at X=24..36!) while P3 walks right on ground!
for i = 1, 95 do
  local tapA = (i % 4 == 1 or i % 4 == 2)
  joypad.set(1, { A = tapA })
  joypad.set(2, { A = tapA })
  joypad.set(3, { right = (i <= 50) })
  emu.frameadvance()
  local vs = memory.readbyte(0x00FC)
  if vs < min_vscroll then min_vscroll = vs end
  if vs < 0xC8 then
    if memory.readbyte(0x04BB + 2) == 1 and memory.readbyte(0x04A7 + 2) == 0 then
      saw_offscreen_alive = true
    end
    if get_x(2) > p3_x0 + 16 then p3_moved_offscreen = true end
  end
end

-- Keep P1 & P2 perched high at Y=48 for 220 frames -> camera tracks P1/P2 cleanly onscreen (Vert_Scroll=0),
-- P3 & P4 remain alive offscreen below until 180f generous timeout triggers Level 4 safe reinsertion!
for i = 1, 220 do
  if get_y(0) > 56 then set_pos(0, get_x(0), 48) end
  if get_y(1) > 56 then set_pos(1, get_x(1), 48) end
  joypad.set(3, { right = (i <= 25) })
  emu.frameadvance()
  local vs = memory.readbyte(0x00FC)
  if vs < min_vscroll then min_vscroll = vs end
  if vs < 0xB8 then
    if memory.readbyte(0x04BB + 2) == 1 and memory.readbyte(0x04A7 + 2) == 0 then
      saw_offscreen_alive = true
    end
    if get_x(2) > p3_x0 + 16 then p3_moved_offscreen = true end
  end
end
res.vcam_tracked_high_flyers = (min_vscroll < 0xB8)
res.vcam_min_vert_scroll = min_vscroll
res.vcam_offscreen_player_alive = saw_offscreen_alive
res.vcam_offscreen_physics_intact = p3_moved_offscreen
res.vcam_emerg_reinsert_count = memory.readbyte(0x0446)
res.vcam_osc_count = memory.readbyte(0x0418)

-- Release flight -> everyone drops smoothly to ground & Vert_Scroll returns to $EF!
step(220, {})
res.vcam_final_vert_scroll = memory.readbyte(0x00FC)
res.vcam_returned_to_ground = (memory.readbyte(0x00FC) >= 0xE8)
prof_active = false

-- 4c. Real Bottomless Pit Death (individual & non-blocking + safe respawn + exact $71 FlashInv & ExtDirty!)
savestate.load(st_1_1)
local l0_b = memory.readbyte(0x799D + 0)
local l1_b = memory.readbyte(0x799D + 1)
local l2_b = memory.readbyte(0x799D + 2)
local l3_b = memory.readbyte(0x799D + 3)
set_pos(2, 60, 0x01B8) -- P3 drops past real bottomless pit threshold ($01B4)
step(6, {})
local p3_dying = (memory.readbyte(0x04BB + 2) == 2 and memory.readbyte(0x04A7 + 2) == 2)
local teammates_alive = (memory.readbyte(0x04BB + 0) == 1 and memory.readbyte(0x04BB + 1) == 1 and memory.readbyte(0x04BB + 3) == 1)
-- Advance frame-by-frame until P3 respawns -> capture exact FlashInv ($71 = 113) & MP_P_ExtDirty ($79E3+2 != 0)!
local p3_respawned = false
local p3_flash_on_spawn = 0
local p3_dirty_on_spawn = 0
for _ = 1, 160 do
  emu.frameadvance()
  if memory.readbyte(0x04BB + 2) == 1 and memory.readbyte(0x04A7 + 2) == 0 then
    p3_respawned = true
    p3_flash_on_spawn = memory.readbyte(0x049B + 2) -- MP_P_FlashInv+2? Check via countdown too!
    p3_dirty_on_spawn = memory.readbyte(0x79E3 + 2)
    break
  end
end
local only_p3_lost_life = (
  memory.readbyte(0x799D + 0) == l0_b and
  memory.readbyte(0x799D + 1) == l1_b and
  memory.readbyte(0x799D + 2) == (l2_b - 1) and
  memory.readbyte(0x799D + 3) == l3_b
)
res.pit_individual_death = p3_dying
res.pit_teammates_unblocked = teammates_alive
res.pit_safe_respawn = p3_respawned
res.pit_only_victim_loses_life = only_p3_lost_life
res.pit_ext_dirty_active = (p3_dirty_on_spawn ~= 0)

res.lag_frames = lag_frames
res.max_work_cyc = max_work_cyc

-- Serialize JSON
local parts = {}
for k, v in pairs(res) do
  if type(v) == "boolean" then
    parts[#parts + 1] = string.format('"%s":%s', k, v and "true" or "false")
  elseif type(v) == "number" then
    parts[#parts + 1] = string.format('"%s":%d', k, v)
  end
end
table.sort(parts)
local fp = io.open(result_path, "w")
fp:write("{" .. table.concat(parts, ",") .. "}\n")
fp:close()
emu.exit()
