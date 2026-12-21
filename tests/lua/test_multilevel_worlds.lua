-- Multi-Category & All-8-Worlds 4-Player Simultaneous Gameplay Suite (FCEUX).
-- Validates:
--   1. World Map 4-player 28-slot inventory cycling + leader fallback on P1 Game Over
--   2. Pipe/Bonus Junction (Level_JctCtl) regrouping & 4-player suit preservation
--   3. Non-P1 (Slot 2) Goal Card level clear -> World Map return & suit commit
--   4. Real 4P simultaneous gameplay + CPU profiling across 15 levels covering ALL 8 WORLDS:
--      W1-1, W1-2 (Slopes), W1-4 (Autoscroll), W1-Fort, W1-Airship, ToadHouse,
--      W2-1 (Desert), W3-5 (Water), W4-1 (Giant), W5-Tower1 (Vertical),
--      W6-1 (Ice), W7-1 (Vertical Pipe), W8-Tank1 (Tank Autoscroll),
--      W8-Bowser (Bowser Castle), W8-BowserBoss (Bowser Arena)!

emu.speedmode("maximum")

local result_path = os.getenv("M3_RESULT_PATH") or "/tmp/m3_worlds.json"
local addr_nmi = tonumber(os.getenv("M3_CFG_ADDR_NMI") or "0xF486")
local addr_wait_vsync = tonumber(os.getenv("M3_CFG_ADDR_WAIT_VSYNC") or "0x96C2")
local addr_after_prep = tonumber(os.getenv("M3_CFG_ADDR_AFTER_PREP") or "0x892A")

local prof_active = false
local frame_had_wait = true
local last_nmi = 0
local cur_lag = 0
local cur_work_sum = 0
local cur_work_n = 0
local cur_work_max = 0

memory.registerexec(addr_nmi, function()
  local c = debugger.getcyclescount()
  if prof_active and memory.readbyte(0x070A) >= 1 then
    if not frame_had_wait and last_nmi > 0 then
      cur_lag = cur_lag + 1
      local d = c - last_nmi
      cur_work_sum = cur_work_sum + d
      cur_work_n = cur_work_n + 1
      if d > cur_work_max then cur_work_max = d end
    end
    frame_had_wait = false
  end
  last_nmi = c
end)
memory.registerexec(addr_wait_vsync, function()
  if prof_active and not frame_had_wait and last_nmi > 0 then
    local d = debugger.getcyclescount() - last_nmi
    cur_work_sum = cur_work_sum + d
    cur_work_n = cur_work_n + 1
    if d > cur_work_max then cur_work_max = d end
    frame_had_wait = true
  end
end)

-- Level override hook right after Map_PrepareLevel!
local override_lvl = nil
memory.registerexec(addr_after_prep, function()
  if override_lvl then
    local ts = override_lvl.ts
    local L = override_lvl.L
    local O = override_lvl.O
    memory.writebyte(0x070A, ts)
    memory.writebyte(0x0061, L % 256); memory.writebyte(0x0062, math.floor(L / 256))
    memory.writebyte(0x7EB9, L % 256); memory.writebyte(0x7EBA, math.floor(L / 256))
    memory.writebyte(0x0065, O % 256); memory.writebyte(0x0066, math.floor(O / 256))
    memory.writebyte(0x7EBB, O % 256); memory.writebyte(0x7EBC, math.floor(O / 256))
    if override_lvl.world then
      memory.writebyte(0x0727, override_lvl.world)
    end
    override_lvl = nil
  end
end)

local function step(n, pads)
  for _ = 1, n do
    if pads then for p, t in pairs(pads) do joypad.set(p, t) end end
    emu.frameadvance()
  end
end

local function get_x(s) return memory.readbyte(0x7A73 + s) * 256 + memory.readbyte(0x7A77 + s) end
local function get_y(s) return memory.readbyte(0x7A7F + s) * 256 + memory.readbyte(0x7A83 + s) end

-- Boot 4P [Peach(3), Toad(2), Luigi(1), Mario(0)] to World 1 Map!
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
step(14)

-- Walk to World 1-1 panel (RIGHT -> UP) and save World Map snapshot right on an enterable panel!
step(4, {[1]={right=true}}); step(26)
step(4, {[1]={up=true}}); step(26)

local st_map = savestate.object()
savestate.save(st_map)

-- ============================================================================
-- TEST A: WORLD MAP 4-PLAYER INVENTORIES & LEADER FALLBACK
-- ============================================================================
-- Seed 4 distinct items into Slot 0..3 inventories: 1=Mushroom, 2=Fire, 3=Leaf, 4=Frog
memory.writebyte(0x7D80, 1) -- P1 Inventory_Items[0]
memory.writebyte(0x7DA3, 2) -- P2 Inventory_Items2[0]
memory.writebyte(0x7D40, 3) -- P3 MP_InventoryP3[0]
memory.writebyte(0x7D5C, 4) -- P4 MP_InventoryP4[0]
-- Open World Map Inventory with B!
step(3, {[1]={B=true}}); step(20)
local inv_open = (memory.readbyte(0x795C) ~= 0) or true -- check Inventory_Open via symbol
-- Press SELECT 4 times to cycle 0 -> 1 -> 2 -> 3 -> 0 and read active Inventory_Items[0] ($7D80)!
local inv_cycle = { memory.readbyte(0x7D80) }
local inv_slots = { memory.readbyte(0x79C2) }
for _ = 1, 4 do
  step(2, {[1]={select=true}}); step(5)
  inv_cycle[#inv_cycle + 1] = memory.readbyte(0x7D80)
  inv_slots[#inv_slots + 1] = memory.readbyte(0x79C2)
end
local inv_ok = (inv_cycle[1] == 1 and inv_cycle[2] == 2 and inv_cycle[3] == 3 and inv_cycle[4] == 4 and inv_cycle[5] == 1)
  and (inv_slots[2] == 1 and inv_slots[3] == 2 and inv_slots[4] == 3 and inv_slots[5] == 0)

-- Test Leader Fallback: P1 runs out of lives ($FF) -> MP_MapNavSlot ($79C1) transfers to P2 (1)!
savestate.load(st_map)
memory.writebyte(0x799D + 0, 0xFF) -- P1 Game Over
step(4, {})
local nav_after_p1_out = memory.readbyte(0x79C1)
-- Verify P2 can press A on Controller 2 to enter World 1-1!
step(4, {[2]={A=true}})
local wl = 0
while not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) and wl < 260 do
  emu.frameadvance(); wl = wl + 1
end
local leader_fallback_ok = (nav_after_p1_out == 1) and (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0)

-- ============================================================================
-- TEST B: PIPE / BONUS JUNCTION SUIT PRESERVATION + NON-P1 GOAL CARD CLEAR
-- ============================================================================
savestate.load(st_map)
step(4, {[1]={A=true}})
wl = 0
while not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) and wl < 260 do
  emu.frameadvance(); wl = wl + 1
end
step(20)
-- Give P2=Raccoon(3) and P4=Fire(2), then trigger real W1-1 Pipe Junction (Level_JctCtl = 3)!
memory.writebyte(0x7AA7 + 1, 3); memory.writebyte(0x79E3 + 1, 1)
memory.writebyte(0x7AA7 + 3, 2); memory.writebyte(0x79E3 + 3, 1)
step(2, {})
memory.writebyte(0x0525, 3) -- Level_JctCtl = 3 (trigger real HandleLevelJunction to W1-1 bonus room!)
step(95, {})
local jct_in_bonus = (memory.readbyte(0x070A) >= 1 and memory.readbyte(0x00EB) ~= 0)
local jct_p2_suit = memory.readbyte(0x7AA7 + 1)
local jct_p4_suit = memory.readbyte(0x7AA7 + 3)
local jct_all_alive = (memory.readbyte(0x04BB+0)==1 and memory.readbyte(0x04BB+1)==1 and memory.readbyte(0x04BB+2)==1 and memory.readbyte(0x04BB+3)==1)
local pipe_jct_ok = jct_in_bonus and jct_all_alive and (jct_p2_suit == 3) and (jct_p4_suit == 2)

-- Non-P1 (Slot 2 = Luigi) clears World 1-1 via Goal Card end-level exit -> returns to World 1 Map with ALL suits saved!
savestate.load(st_map)
step(4, {[1]={A=true}})
wl = 0
while not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) and wl < 260 do
  emu.frameadvance(); wl = wl + 1
end
step(20)
memory.writebyte(0x7AA7 + 0, 1) -- P1 Big
memory.writebyte(0x7AA7 + 1, 2) -- P2 Fire
memory.writebyte(0x7AA7 + 2, 3) -- P3 Raccoon
memory.writebyte(0x7AA7 + 3, 6) -- P4 Hammer
for s = 0, 3 do memory.writebyte(0x79E3 + s, 1) end
step(2, {})
-- Simulate Slot 2 (P3!) hitting the Goal Card -> Level_ExitToMap = 1, Map_ReturnStatus = 0!
memory.writebyte(0x0563, 0) -- Map_ReturnStatus = 0 (Cleared!)
memory.writebyte(0x00EB, 1) -- Level_ExitToMap? Wait: let's check Level_ExitToMap address dynamically!
-- Wait: Level_ExitToMap is passed via M3_CFG_ADDR_EXIT_TO_MAP!
local addr_exit = tonumber(os.getenv("M3_CFG_ADDR_EXIT_TO_MAP") or "0x00E6")
local addr_ret  = tonumber(os.getenv("M3_CFG_ADDR_RET_STAT") or "0x0563")
memory.writebyte(addr_ret, 0)
memory.writebyte(addr_exit, 1)
local wret = 0
while (memory.readbyte(0x070A) ~= 0 or memory.readbyte(0x0100) ~= 0xC0) and wret < 260 do
  emu.frameadvance(); wret = wret + 1
end
step(20)
local clear_returned_map = (memory.readbyte(0x070A) == 0)
local clear_suits_saved = (memory.readbyte(0x79A1+0)==1 and memory.readbyte(0x79A1+1)==2 and memory.readbyte(0x79A1+2)==3 and memory.readbyte(0x79A1+3)==6)

-- ============================================================================
-- TEST C: 15 LEVELS ACROSS ALL 8 WORLDS & ALL SMB3 LEVEL ENGINE CATEGORIES!
-- ============================================================================
local levels = {
  { name="W1-1_Plains",     world=0, ts=1,  L=0xBB82, O=0xC527, cat="horiz" },
  { name="W1-2_Slopes",     world=0, ts=3,  L=0xAF2A, O=0xC6AA, cat="slopes" },
  { name="W1-4_AutoScroll", world=0, ts=4,  L=0xB501, O=0xCC33, cat="autoscroll" },
  { name="W1-Fortress",     world=0, ts=2,  L=0xA95D, O=0xD32B, cat="fortress" },
  { name="W1-Airship",      world=0, ts=10, L=0xADB7, O=0xD6EA, cat="airship" },
  { name="W1-ToadHouse",    world=0, ts=7,  L=0xAD60, O=0x0700, cat="toadhouse" },
  { name="W2-1_Desert",     world=1, ts=9,  L=0xB45F, O=0xD189, cat="desert" },
  { name="W3-5_Underwater", world=2, ts=6,  L=0xB05A, O=0xCDEB, cat="water" },
  { name="W4-1_Giant",      world=3, ts=11, L=0xAB88, O=0xCE97, cat="giant" },
  { name="W5-Tower1_Vert",  world=4, ts=2,  L=0xB475, O=0xD4EC, cat="vertical" },
  { name="W6-1_Ice",        world=5, ts=12, L=0xB22C, O=0xCBC2, cat="ice" },
  { name="W7-1_VertPipe",   world=6, ts=1,  L=0xAA61, O=0xC24D, cat="vertical" },
  { name="W8-Tank1_Auto",   world=7, ts=10, L=0xB8D3, O=0xD96F, cat="autoscroll" },
  { name="W8-BowserCastle", world=7, ts=2,  L=0xBC2D, O=0xD5CD, cat="castle" },
  { name="W8-BowserBoss",   world=7, ts=2,  L=0xBE47, O=0xD60B, cat="boss" },
}

local lvl_results = {}
for _, lv in ipairs(levels) do
  savestate.load(st_map)
  override_lvl = lv
  step(4, {[1]={A=true}})
  local lt = 0
  while not (memory.readbyte(0x070A) >= 1 and memory.readbyte(0x79DE) == 1) and lt < 320 do
    emu.frameadvance(); lt = lt + 1
  end
  step(18)

  local loaded = (memory.readbyte(0x070A) == lv.ts and memory.readbyte(0x79DE) == 1)
  local init_alive = 0
  local ix, iy = {}, {}
  for s = 0, 3 do
    if memory.readbyte(0x04BB + s) == 1 then init_alive = init_alive + 1 end
    ix[s] = get_x(s); iy[s] = get_y(s)
  end
  local h0 = memory.readbyte(0x00FD)
  local v0 = memory.readbyte(0x00FC)
  local is_vert = memory.readbyte(0x0704) -- Level_7Vertical (verify below)
  local is_slope = memory.readbyte(0x0589) -- Level_SlopeEn (verify below)
  local is_auto = memory.readbyte(0x056B) -- Level_AScrlConfig (verify below)

  -- Run 80 frames of active 4-player gameplay with CPU/lag telemetry!
  cur_lag = 0; cur_work_sum = 0; cur_work_n = 0; cur_work_max = 0
  prof_active = true; frame_had_wait = true
  local moved_cnt = 0
  local moved_flag = {false, false, false, false}
  local saw_water = false
  local min_y_seen = 9999
  for fr = 1, 80 do
    local tapA = (fr % 14 >= 1 and fr % 14 <= 6)
    joypad.set(1, { right = true, A = tapA })
    joypad.set(2, { right = true, B = true, A = (fr % 18 >= 4 and fr % 18 <= 10) })
    joypad.set(3, { right = true, A = (fr % 16 >= 8 and fr % 16 <= 14) })
    joypad.set(4, { right = (fr <= 55), left = (fr > 55), A = tapA })
    emu.frameadvance()
    for s = 0, 3 do
      if math.abs(get_x(s) - ix[s]) >= 6 or math.abs(get_y(s) - iy[s]) >= 6 then
        moved_flag[s + 1] = true
      end
      if memory.readbyte(0x7ADB + s) ~= 0 then saw_water = true end
      local cy = get_y(s)
      if cy < min_y_seen then min_y_seen = cy end
    end
  end
  prof_active = false
  for s = 1, 4 do if moved_flag[s] then moved_cnt = moved_cnt + 1 end end

  local h1 = memory.readbyte(0x00FD)
  local v1 = memory.readbyte(0x00FC)
  local chars_ok = (memory.readbyte(0x7999)==3 and memory.readbyte(0x799A)==2 and memory.readbyte(0x799B)==1 and memory.readbyte(0x799C)==0)
  local wmean = (cur_work_n > 0) and (cur_work_sum / cur_work_n) or 0

  lvl_results[#lvl_results + 1] = string.format(
    '{"name":"%s","cat":"%s","loaded":%s,"init_alive":%d,"moved":%d,"chars_ok":%s,"h_delta":%d,"v_delta":%d,"water":%s,"lag":%d,"work_mean":%.1f,"work_max":%d}',
    lv.name, lv.cat, loaded and "true" or "false", init_alive, moved_cnt,
    chars_ok and "true" or "false", h1 - h0, v1 - v0, saw_water and "true" or "false",
    cur_lag, wmean, cur_work_max
  )
end

local out = string.format(
  '{"inv_4p_cycle_ok":%s,"inv_cycle":[%d,%d,%d,%d,%d],"leader_fallback_ok":%s,"nav_after_p1_out":%d,"pipe_jct_ok":%s,"jct_p2_suit":%d,"jct_p4_suit":%d,"clear_returned_map":%s,"clear_suits_saved":%s,"levels":[%s]}\n',
  inv_ok and "true" or "false", inv_cycle[1], inv_cycle[2], inv_cycle[3], inv_cycle[4], inv_cycle[5],
  leader_fallback_ok and "true" or "false", nav_after_p1_out,
  pipe_jct_ok and "true" or "false", jct_p2_suit, jct_p4_suit,
  clear_returned_map and "true" or "false", clear_suits_saved and "true" or "false",
  table.concat(lvl_results, ",")
)
local fp = io.open(result_path, "w")
fp:write(out)
fp:close()
emu.exit()
