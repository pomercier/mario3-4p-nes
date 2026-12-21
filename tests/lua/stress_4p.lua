-- 4-Player Extreme Stress, OAM Fairness [16,16,16,16], Multi-Suit Showcase,
-- Chaos Input Fuzzer, and Simultaneous Team Wipeout Suite in FCEUX.

emu.speedmode("maximum")

local result_path = os.getenv("M3_RESULT_PATH") or "/tmp/m3_stress.json"
local shot_suits = os.getenv("M3_CFG_SHOT_SUITS") or ""
local addr_nmi = tonumber(os.getenv("M3_CFG_ADDR_NMI") or "0xF486")
local addr_wait_vsync = tonumber(os.getenv("M3_CFG_ADDR_WAIT_VSYNC") or "0x96C2")

local prof_active = false
local frame_had_wait = true
local last_nmi = 0
local lag_frames = 0
local work_sum, work_n, work_max = 0, 0, 0

memory.registerexec(addr_nmi, function()
  local c = debugger.getcyclescount()
  if prof_active and memory.readbyte(0x070A) >= 1 then
    if not frame_had_wait and last_nmi > 0 then
      lag_frames = lag_frames + 1
      local d = c - last_nmi
      work_sum = work_sum + d; work_n = work_n + 1
      if d > work_max then work_max = d end
    end
    frame_had_wait = false
  end
  last_nmi = c
end)
memory.registerexec(addr_wait_vsync, function()
  if prof_active and not frame_had_wait and last_nmi > 0 then
    local d = debugger.getcyclescount() - last_nmi
    work_sum = work_sum + d; work_n = work_n + 1
    if d > work_max then work_max = d end
    frame_had_wait = true
  end
end)

local function step(n, pads)
  for _ = 1, n do
    if pads then for p, t in pairs(pads) do joypad.set(p, t) end end
    emu.frameadvance()
  end
end

-- Boot 4P [Peach(3), Toad(2), Luigi(1), Mario(0)] into World 1-1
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

-- 1. 4 DIFFERENT SUITS SIMULTANEOUSLY + 64-FRAME OAM FAIRNESS ON SAME SCANLINE!
-- P1=Peach(Raccoon=3), P2=Toad(Fire=2), P3=Luigi(Hammer=6), P4=Mario(Tanooki=5)
local suits = {3, 2, 6, 5}
for s = 0, 3 do
  memory.writebyte(0x7AA7 + s, suits[s + 1])
  memory.writebyte(0x79E3 + s, 1)
  memory.writebyte(0x7A73 + s, 0)
  memory.writebyte(0x7A77 + s, 32 + s * 28)
  memory.writebyte(0x7A7F + s, 1)
  memory.writebyte(0x7A83 + s, 128) -- exact same scanline Y=384!
end
step(4, {})
local mega_chr_bank = memory.readbyte(0x79DB)
if shot_suits ~= "" then
  gui.savescreenshotas(shot_suits)
  emu.frameadvance()
end

local oam_first = {0, 0, 0, 0}
local max_spr = 0
for _ = 1, 64 do
  emu.frameadvance()
  local rot = memory.readbyte(0x79DC)
  if rot >= 0 and rot <= 3 then oam_first[rot + 1] = oam_first[rot + 1] + 1 end
  local vis = 0
  for i = 0, 63 do
    if memory.readbyte(0x0200 + i * 4) < 0xF0 then vis = vis + 1 end
  end
  if vis > max_spr then max_spr = vis end
end
local oam_fair_exact = (oam_first[1]==16 and oam_first[2]==16 and oam_first[3]==16 and oam_first[4]==16)

-- 2. 240-FRAME DETERMINISTIC 4-PLAYER CHAOS FUZZER (JUMP/FIRE/HAMMER/TAIL/BOUNCE/STAR)
-- Grant Starman to P1 so chaos stays lively without instant wipeout
memory.writebyte(0x049B + 0, 0xE0)
local seed = 1337
local function rnd()
  seed = (seed * 1103515245 + 12345) % 2147483648
  return math.floor(seed / 65536) % 256
end
prof_active = true; frame_had_wait = true
local fuzzer_alive_end = false
for fr = 1, 240 do
  local pads = {}
  for p = 1, 4 do
    local r = rnd()
    pads[p] = {
      right = (r % 5 ~= 0),
      left = (r % 5 == 0),
      A = (r % 3 == 0),
      B = (r % 2 == 0),
      down = (r % 17 == 0),
    }
  end
  for p, t in pairs(pads) do joypad.set(p, t) end
  emu.frameadvance()
end
prof_active = false
local chars_intact = (memory.readbyte(0x7999)==3 and memory.readbyte(0x799A)==2 and memory.readbyte(0x799B)==1 and memory.readbyte(0x799C)==0)
local still_in_game = (memory.readbyte(0x070A) == 1)
local dpcm_glitches = memory.readbyte(0x03D1)

-- 3. SIMULTANEOUS 4-PLAYER TEAM WIPEOUT -> CLEAN RETURN TO WORLD 1 MAP (ZERO SOFTLOCK!)
savestate.load(st_1_1)
for s = 0, 3 do
  -- Drop all 4 players into pit simultaneously!
  memory.writebyte(0x7A7F + s, 1)
  memory.writebyte(0x7A83 + s, 0xBA)
end
local ww = 0
while memory.readbyte(0x070A) ~= 0 and ww < 260 do
  emu.frameadvance(); ww = ww + 1
end
step(15)
local wipeout_clean_map = (memory.readbyte(0x070A) == 0)

local wmean = (work_n > 0) and (work_sum / work_n) or 0
local out = string.format(
  '{"mega_chr_bank":%d,"oam_first":[%d,%d,%d,%d],"oam_fair_exact":%s,"max_spr":%d,"chars_intact":%s,"still_in_game":%s,"dpcm_glitches":%d,"fuzzer_lag":%d,"fuzzer_work_mean":%.1f,"fuzzer_work_max":%d,"wipeout_clean_map":%s,"wipeout_frames":%d}\n',
  mega_chr_bank, oam_first[1], oam_first[2], oam_first[3], oam_first[4],
  oam_fair_exact and "true" or "false", max_spr,
  chars_intact and "true" or "false", still_in_game and "true" or "false",
  dpcm_glitches, lag_frames, wmean, work_max,
  wipeout_clean_map and "true" or "false", ww
)
local fp = io.open(result_path, "w")
fp:write(out)
fp:close()
emu.exit()
