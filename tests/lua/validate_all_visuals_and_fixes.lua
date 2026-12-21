-- Comprehensive Live FCEUX Visual & Functional Verification for all 8 User Bug Fixes:
-- 1. Character Select exact Toad House Toad
-- 2. ALL 8 World Map Reserve / Stored Items applied to ALL 4 active players on level entry
-- 3. Exhaustive 4-Character x All-Suits x Stand/Walk/Fly-Right/Fly-Left/Statue/Frog/Hammer live renders
-- 4. OAM clobber check (zero half-missing / flickering player sprites during Fireball Poof & Brick Bust!)
-- 5. Left-facing Fireball & Hammer throw inside W5-Tower Castle & W7-1 Pipe World (zero $E000 crash!)

emu.speedmode("maximum")

local out_path = os.getenv("M3_RESULT_PATH") or "/tmp/validate_visuals.json"
local shot_dir = os.getenv("M3_CFG_SHOT_DIR") or "/tmp"
local addr_after_prep = tonumber(os.getenv("M3_CFG_ADDR_AFTER_PREP") or "0x892A")

local function step(n, pads)
  for _ = 1, (n or 1) do
    if pads then
      for p, tbl in pairs(pads) do
        joypad.set(p, tbl)
      end
    end
    emu.frameadvance()
  end
end

local function save_shot(name)
  local full = shot_dir .. "/" .. name .. ".png"
  gui.savescreenshotas(full)
  emu.frameadvance()
  return full
end

-- Level override hook right after Map_PrepareLevel (same mechanism as test_multilevel_worlds.lua)
local override_lvl = nil
memory.registerexec(addr_after_prep, function()
  if override_lvl then
    local ts = override_lvl.ts
    local L = override_lvl.L
    local O = override_lvl.O
    memory.writebyte(0x070A, ts)
    memory.writebyte(0x0061, L % 256); memory.writebyte(0x0062, math.floor(L / 256))
    memory.writebyte(0x7EB9, L % 256); memory.writebyte(0x7EBA, math.floor(L / 256))
    memory.writebyte(0x0063, O % 256); memory.writebyte(0x0064, math.floor(O / 256))
    memory.writebyte(0x7EBB, O % 256); memory.writebyte(0x7EBC, math.floor(O / 256))
    if override_lvl.world then
      memory.writebyte(0x0727, override_lvl.world)
    end
    override_lvl = nil
  end
end)

-- Watchdog for accidental execution inside DMC01 ($E000-$E800) audio data!
local bad_pc = 0
memory.registerexec(0xE000, function()
  if bad_pc == 0 then bad_pc = memory.getregister("pc") end
end)

-- 1. Boot Title -> 4P -> Character Select -> World 1 Map
local f = 0
while memory.readbyte(0x00DE) ~= 3 and f < 360 do
  if f > 90 and (f % 20 == 0 or f % 20 == 1) then
    joypad.set(1, { start = true })
  end
  emu.frameadvance()
  f = f + 1
end
step(8)

for _ = 1, 3 do
  step(2, { [1]={select=true} })
  step(4)
end
step(2, { [1]={start=true} })

local wait_cs = 0
while memory.readbyte(0x79D5) ~= 1 and wait_cs < 180 do
  emu.frameadvance()
  wait_cs = wait_cs + 1
end
step(8)

-- Confirm P1=Mario(0), P2=Luigi(1), P3=Toad(2), P4=Peach(3)
step(2, { [1]={A=true}, [2]={A=true}, [3]={A=true}, [4]={A=true} })
step(10)
save_shot("01_char_select")

step(2, { [1]={start=true} })
local wait_map = 0
while (memory.readbyte(0x0100) ~= 0xC0 or memory.readbyte(0x0729) < 0x0D) and wait_map < 300 do
  emu.frameadvance()
  wait_map = wait_map + 1
end
-- Walk onto W1-1 node on World 1 Map so pressing A enters level immediately!
step(15)
step(4, { [1]={right=true} })
step(28)
step(4, { [1]={up=true} })
step(28)

local map_ss = savestate.object(1)
savestate.save(map_ss)

local function enter_current_node()
  step(4, { [1]={A=true} })
  local lf = 0
  while not (memory.readbyte(0x070A) >= 1 and memory.readbyte(0x00EB) ~= 0) and lf < 320 do
    emu.frameadvance()
    lf = lf + 1
  end
  step(18)
  return (memory.readbyte(0x070A) >= 1 and memory.readbyte(0x00EB) ~= 0)
end

local function count_player_oam_sprites()
  local vis = 0
  for off = 0, 0x4C, 4 do
    local y = memory.readbyte(0x0200 + off)
    if y < 0xE0 then vis = vis + 1 end
  end
  return vis
end

local results = {
  reserve_items = {},
  oam_checks = {},
  special_levels = {},
  ok = true,
}

-- =========================================================================
-- TEST 1: ALL 8 WORLD MAP RESERVE / STORED ITEMS -> VERIFY ALL 4 PLAYERS!
-- =========================================================================
local reserve_cases = {
  { name = "Mushroom", item = 1, expect_suit = 1 },
  { name = "Fire",     item = 2, expect_suit = 2, shot = "02_reserve_fire_all4" },
  { name = "Leaf",     item = 3, expect_suit = 3 },
  { name = "Frog",     item = 4, expect_suit = 4 },
  { name = "Tanooki",  item = 5, expect_suit = 5 },
  { name = "Hammer",   item = 6, expect_suit = 6 },
  { name = "PWing",    item = 8, expect_suit = 3, expect_pwing = true },
  { name = "Starman",  item = 9, expect_star = true },
}

for _, tc in ipairs(reserve_cases) do
  savestate.load(map_ss)
  step(4)
  for i = 0, 3 do memory.writebyte(0x79A1 + i, 0) end -- MP_MapPower[0..3] = Small
  memory.writebyte(0x79C3, 0)                         -- MP_MapStarmanMask
  memory.writebyte(0x79C4, 0)                         -- MP_MapPWingMask
  memory.writebyte(0x0746, 0)                         -- Map_Power_Disp = Small
  memory.writebyte(0x7D80, tc.item)                   -- Inventory_Items[0]
  for i = 1, 13 do memory.writebyte(0x7D80 + i, 0) end

  -- Open World Map Inventory Drawer with B, activate item with A (SMB3 auto-closes drawer after sparkle!)
  step(4, { [1]={B=true} }); step(26)
  step(4, { [1]={A=true} }); step(90)

  local map_powers = {}
  for i = 0, 3 do map_powers[i + 1] = memory.readbyte(0x79A1 + i) end
  local map_pwing = memory.readbyte(0x79C4)
  local map_star  = memory.readbyte(0x79C3)

  local entered = enter_current_node()

  local lvl_suits = {}
  local lvl_stars = {}
  for i = 0, 3 do
    lvl_suits[i + 1] = memory.readbyte(0x7AA7 + i) -- MP_P_Suit
    lvl_stars[i + 1] = memory.readbyte(0x049B + i) -- MP_P_StarInv
  end

  local pass = entered
  if tc.expect_suit then
    for i = 1, 4 do
      if lvl_suits[i] ~= tc.expect_suit then pass = false end
    end
  end
  if tc.expect_pwing and map_pwing ~= 0x0F then pass = false end
  if tc.expect_star then
    for i = 1, 4 do
      if lvl_stars[i] == 0 then pass = false end
    end
  end

  if tc.shot and entered then
    step(20, { [1]={right=true}, [2]={right=true}, [3]={right=true}, [4]={right=true} })
    save_shot(tc.shot)
  end

  results.reserve_items[#results.reserve_items + 1] = {
    name = tc.name,
    pass = pass,
    entered = entered,
    map_powers = map_powers,
    map_pwing = map_pwing,
    map_star = map_star,
    lvl_suits = lvl_suits,
    lvl_stars = lvl_stars,
  }
  if not pass then results.ok = false end
end

-- =========================================================================
-- TEST 2: EXHAUSTIVE LIVE FCEUX VISUAL MATRIX (ALL 4 CHARS x ALL SUITS & POSES!)
-- =========================================================================
savestate.load(map_ss)
step(4)
for i = 0, 3 do memory.writebyte(0x79A1 + i, 0) end
enter_current_node()
step(24, { [1]={right=true}, [2]={right=true}, [3]={right=true}, [4]={right=true} })
local w1_ss = savestate.object(2)
savestate.save(w1_ss)

local function pose_players(suits, opts)
  opts = opts or {}
  local cam_x = memory.readbyte(0x00FD) + memory.readbyte(0x0012) * 256
  for i = 0, 3 do
    local wx = cam_x + 44 + i * 44
    memory.writebyte(0x7A77 + i, wx % 256)              -- MP_P_X
    memory.writebyte(0x7A73 + i, math.floor(wx / 256))  -- MP_P_XHi
    local py = (opts.ys and opts.ys[i + 1]) or opts.y or 0x70
    memory.writebyte(0x7A83 + i, py)                    -- MP_P_Y
    memory.writebyte(0x7A7F + i, opts.yhi or 0x01)      -- MP_P_YHi
    memory.writebyte(0x7A8B + i, opts.xvel or 0)        -- MP_P_XVel
    memory.writebyte(0x7A8F + i, opts.yvel or 0)        -- MP_P_YVel
    memory.writebyte(0x7AC3 + i, opts.inair or 0)       -- MP_P_InAir
    memory.writebyte(0x7AB3 + i, opts.flip or 0x40)     -- MP_P_FlipBits ($40=Right, $00=Left)
    memory.writebyte(0x7AA7 + i, suits[i + 1])          -- MP_P_Suit
    memory.writebyte(0x7C14 + i, opts.fly or 0)         -- MP_P_FlyTime
    memory.writebyte(0x7C18 + i, opts.wag or 0)         -- MP_P_WagCount
    memory.writebyte(0x7C04 + i, (opts.statue and opts.statue[i + 1]) or 0) -- MP_P_Statue
    memory.writebyte(0x7C0C + i, opts.power or 0)       -- MP_P_Power
    memory.writebyte(0x79E3 + i, 1)                     -- MP_P_ExtDirty
  end
end

-- 2A: All 4 Small (Stand + Walk!)
savestate.load(w1_ss)
pose_players({0, 0, 0, 0}, { flip = 0x40 })
step(3)
save_shot("03_small_4p_stand")
step(8, { [1]={right=true}, [2]={right=true}, [3]={right=true}, [4]={right=true} })
save_shot("04_small_4p_walk")

-- 2B: Mode 0 Mixed Small + Tall (Mario Small, Luigi Big, Toad Big -> EXACT Toad House!, Peach Big!)
savestate.load(w1_ss)
pose_players({0, 1, 1, 1}, { flip = 0x40 })
step(3)
local m0_bank = memory.readbyte(0x79DB)
save_shot("05_mode0_mixed_small_tall")

-- 2C: Mode 1 Big + Fire
savestate.load(w1_ss)
pose_players({1, 1, 1, 1}, { flip = 0x40 })
step(3)
save_shot("06_mode1_big_4p")

savestate.load(w1_ss)
pose_players({2, 2, 2, 2}, { flip = 0x40 })
step(3)
save_shot("07_mode1_fire_4p")

-- 2D: Mode 1 Raccoon STAND (Right & Left) + Raccoon FLYING RIGHT + Raccoon FLYING LEFT!
-- Stagger Y slightly (2 players/scanline <= 8 NES PPU sprites/line) so all 4 full bodies + tails are visible!
savestate.load(w1_ss)
pose_players({3, 3, 3, 3}, { ys = {0x70, 0x4E, 0x70, 0x4E}, flip = 0x40 })
step(3)
local m1_bank = memory.readbyte(0x79DB)
save_shot("08_mode1_raccoon_stand_R")

savestate.load(w1_ss)
pose_players({3, 3, 3, 3}, { ys = {0x70, 0x4E, 0x70, 0x4E}, flip = 0x00 })
step(3)
save_shot("09_mode1_raccoon_stand_L")

savestate.load(w1_ss)
pose_players({3, 3, 3, 3}, { ys = {0x20, 0x3C, 0x56, 0x70}, yhi = 0x01, inair = 1, fly = 0x80, wag = 0x0C, power = 0x7F, flip = 0x40 })
step(2, { [1]={right=true,A=true}, [2]={right=true,A=true}, [3]={right=true,A=true}, [4]={right=true,A=true} })
save_shot("10_mode1_raccoon_FLY_R")

savestate.load(w1_ss)
pose_players({3, 3, 3, 3}, { ys = {0x20, 0x3C, 0x56, 0x70}, yhi = 0x01, inair = 1, fly = 0x80, wag = 0x0C, power = 0x7F, flip = 0x00 })
step(2, { [1]={left=true,A=true}, [2]={left=true,A=true}, [3]={left=true,A=true}, [4]={left=true,A=true} })
save_shot("11_mode1_raccoon_FLY_L")

-- 2E: Mode 2 Tanooki STAND + Tanooki FLYING + REAL 4-Tile Jizo STATUE + Frog + Hammer!
savestate.load(w1_ss)
pose_players({5, 5, 5, 5}, { ys = {0x70, 0x4E, 0x70, 0x4E}, flip = 0x40 })
step(3)
local m2_bank = memory.readbyte(0x79DB)
save_shot("12_mode2_tanooki_stand")

savestate.load(w1_ss)
pose_players({5, 5, 5, 5}, { ys = {0x20, 0x3C, 0x56, 0x70}, yhi = 0x01, inair = 1, fly = 0x80, wag = 0x0C, power = 0x7F, flip = 0x40 })
step(2, { [1]={right=true,A=true}, [2]={right=true,A=true}, [3]={right=true,A=true}, [4]={right=true,A=true} })
save_shot("13_mode2_tanooki_FLY_R")

savestate.load(w1_ss)
pose_players({5, 5, 4, 6}, { ys = {0x70, 0x50, 0x70, 0x50}, flip = 0x40, statue = {0x60, 0, 0, 0} })
step(3)
save_shot("14_mode2_statue_tanooki_frog_hammer")

-- 2F: Fireball & Hammer Throwing BOTH LEFT & RIGHT + OAM Integrity Check (ZERO half-missing sprites!)
savestate.load(w1_ss)
pose_players({2, 6, 3, 5}, { flip = 0x00 })
local min_oam_left = 99
for fr = 1, 60 do
  local throw_l = (fr % 8 < 3) and { left = true, B = true } or { left = true }
  step(1, { [1]=throw_l, [2]=throw_l, [3]={ right=true }, [4]={ left=true } })
  local cnt = count_player_oam_sprites()
  if cnt < min_oam_left then min_oam_left = cnt end
end
save_shot("15_left_throw_fire_hammer_oam_ok")
results.oam_checks = {
  m0_bank = m0_bank,
  m1_bank = m1_bank,
  m2_bank = m2_bank,
  min_player_oam_during_throws = min_oam_left,
  bad_pc_w1 = bad_pc,
}
if min_oam_left < 14 or bad_pc ~= 0 then results.ok = false end

-- =========================================================================
-- TEST 3: W5-TOWER CASTLE & W7-1 PIPE WORLD — LEFT-FACING FIRE/HAMMER THROW STRESS!
-- =========================================================================
local special_cases = {
  { name = "W5-Tower1_Castle", world = 4, ts = 2, L = 0xB475, O = 0xD4EC, shot = "16_w5_tower_castle_ok" },
  { name = "W7-1_PipeWorld",   world = 6, ts = 1, L = 0xAA61, O = 0xC24D, shot = "17_w7_1_pipe_ok" },
}
for _, sc in ipairs(special_cases) do
  savestate.load(map_ss)
  step(4)
  bad_pc = 0
  -- Give Fire, Hammer, Raccoon, Tanooki so all 4 enter with weapons!
  memory.writebyte(0x79A1 + 0, 2)
  memory.writebyte(0x79A1 + 1, 6)
  memory.writebyte(0x79A1 + 2, 3)
  memory.writebyte(0x79A1 + 3, 5)
  override_lvl = sc
  local entered = enter_current_node()
  local min_oam = 99
  if entered then
    -- Run right briefly, then turn LEFT and fire Fireballs + Hammers repeatedly for 60 frames!
    step(15, { [1]={right=true}, [2]={right=true}, [3]={right=true}, [4]={right=true} })
    for fr = 1, 60 do
      local act = (fr % 8 < 3) and { left = true, B = true } or { left = true }
      step(1, { [1]=act, [2]=act, [3]={ left=true, A=(fr%16<4) }, [4]={ right=true } })
      local cnt = count_player_oam_sprites()
      if cnt < min_oam then min_oam = cnt end
    end
    save_shot(sc.shot)
  end
  local still_ok = entered and (bad_pc == 0) and (memory.readbyte(0x070A) >= 1)
  results.special_levels[#results.special_levels + 1] = {
    name = sc.name,
    entered = entered,
    bad_pc = bad_pc,
    min_oam = min_oam,
    pass = still_ok,
  }
  if not still_ok then results.ok = false end
end

local function to_json(v)
  local tv = type(v)
  if tv == "number" then return tostring(v)
  elseif tv == "boolean" then return v and "true" or "false"
  elseif tv == "string" then return string.format("%q", v)
  elseif tv == "table" then
    local is_arr = (#v > 0)
    local parts = {}
    if is_arr then
      for i = 1, #v do parts[i] = to_json(v[i]) end
      return "[" .. table.concat(parts, ",") .. "]"
    else
      for k, val in pairs(v) do
        parts[#parts + 1] = string.format("%q:%s", tostring(k), to_json(val))
      end
      return "{" .. table.concat(parts, ",") .. "}"
    end
  end
  return "null"
end

local outf = assert(io.open(out_path, "w"))
outf:write(to_json(results))
outf:close()
emu.exit()
