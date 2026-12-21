-- Full 4-Player Simultaneous World 1-1 Integration & CPU/OAM Profiler in FCEUX.
-- Boots Title Screen -> selects 4P (Four Score) -> Character Select -> assigns non-default
-- permutation [P1=Peach(3), P2=Toad(2), P3=Luigi(1), P4=Mario(0)] -> World 1 Map -> World 1-1 ->
-- runs simultaneous 4-controller independent movement, jumps, ? block bumps, Goomba interaction,
-- horizontal scroll, and captures live screenshots + exact 6502 CPU/lag/OAM telemetry!

emu.speedmode("maximum")

local result_path = os.getenv("M3_RESULT_PATH") or "/tmp/m3_4p_gameplay.json"
local shot_cs = os.getenv("M3_CFG_SHOT_CS") or ""
local shot_w1 = os.getenv("M3_CFG_SHOT_W1") or ""
local shot_w1_mid = os.getenv("M3_CFG_SHOT_W1_MID") or ""
local addr_nmi = tonumber(os.getenv("M3_CFG_ADDR_NMI") or "0xF486")
local addr_nmi_rti = tonumber(os.getenv("M3_CFG_ADDR_NMI_RTI") or "0xF59F")
local addr_wait_vsync = tonumber(os.getenv("M3_CFG_ADDR_WAIT_VSYNC") or "0x96D1")

local last_nmi_start = 0
local frame_had_wait = false
local lag_frames = 0
local profiling_active = false
local work_samples = {}
local nmi_samples = {}

memory.registerexec(addr_nmi, function()
  local c = debugger.getcyclescount()
  if profiling_active and memory.readbyte(0x070A) == 1 then
    if not frame_had_wait and last_nmi_start > 0 then
      lag_frames = lag_frames + 1
      work_samples[#work_samples + 1] = c - last_nmi_start
    end
    frame_had_wait = false
  end
  last_nmi_start = c
end)

memory.registerexec(addr_nmi_rti, function()
  local c = debugger.getcyclescount()
  if last_nmi_start > 0 and profiling_active then
    nmi_samples[#nmi_samples + 1] = c - last_nmi_start
  end
end)

memory.registerexec(addr_wait_vsync, function()
  if profiling_active and not frame_had_wait and last_nmi_start > 0 then
    local c = debugger.getcyclescount()
    work_samples[#work_samples + 1] = c - last_nmi_start
    frame_had_wait = true
  end
end)

local function step(n, pads)
  for _ = 1, n do
    if pads then
      for p, tbl in pairs(pads) do
        joypad.set(p, tbl)
      end
    end
    emu.frameadvance()
  end
end

-- 1. Skip Title curtain to Title Menu (Title_State $00DE == 3)
local f = 0
while memory.readbyte(0x00DE) ~= 3 and f < 360 do
  if f > 90 and (f % 20 == 0 or f % 20 == 1) then
    joypad.set(1, { start = true })
  end
  emu.frameadvance()
  f = f + 1
end
step(8)

-- Select 4 PLAYERS (press SELECT 3 times: 0->1->2->3) then START
for _ = 1, 3 do
  step(2, { [1]={select=true} })
  step(4)
end
local title_sel = memory.readbyte(0x79DD)
step(2, { [1]={start=true} })

-- Wait for Character Select screen (MP_MenuActive $79D5 == 1)
local wait_cs = 0
while memory.readbyte(0x79D5) ~= 1 and wait_cs < 180 do
  emu.frameadvance()
  wait_cs = wait_cs + 1
end
step(6)

-- Assign non-default permutation simultaneously:
-- Default cursors are P1=0, P2=1, P3=2, P4=3.
-- Target: P1=Peach(3) [left 1], P2=Toad(2) [right 1], P3=Luigi(1) [left 1], P4=Mario(0) [right 1]!
step(2, { [1]={left=true}, [2]={right=true}, [3]={left=true}, [4]={right=true} })
step(5)
-- Confirm all 4 simultaneously with A!
step(2, { [1]={A=true}, [2]={A=true}, [3]={A=true}, [4]={A=true} })
step(10)

if shot_cs ~= "" then
  gui.savescreenshotas(shot_cs)
  emu.frameadvance()
end

local cs_ready = memory.readbyte(0x79D3)
-- Launch via P3 pressing START (any active player can launch once all READY!)
step(2, { [3]={start=true} })

-- Wait for World 1 Map
local wait_map = 0
while (memory.readbyte(0x0100) ~= 0xC0 or memory.readbyte(0x0729) < 0x0D) and wait_map < 300 do
  emu.frameadvance()
  wait_map = wait_map + 1
end

-- Navigate World 1 Map to 1-1: RIGHT -> UP -> A
step(15)
step(4, { [1]={right=true} })
step(28)
step(4, { [1]={up=true} })
step(28)
step(4, { [1]={A=true} })

-- Wait for World 1-1 load
local load_f = 0
while not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) and load_f < 300 do
  emu.frameadvance()
  load_f = load_f + 1
end
step(25)

local reached_1_1 = (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0)

local function read_4p()
  local ps = {}
  for s = 0, 3 do
    ps[s + 1] = {
      char = memory.readbyte(0x7999 + s),
      active = memory.readbyte(0x04BB + s),
      x = memory.readbyte(0x7A73 + s) * 256 + memory.readbyte(0x7A77 + s),
      y = memory.readbyte(0x7A7F + s) * 256 + memory.readbyte(0x7A83 + s),
      suit = memory.readbyte(0x7AA7 + s),
      air = memory.readbyte(0x7AC3 + s),
      die = memory.readbyte(0x04A7 + s),
    }
  end
  return ps
end

local init_4p = read_4p()

if reached_1_1 and shot_w1 ~= "" then
  gui.savescreenshotas(shot_w1)
  emu.frameadvance()
end

-- Start profiling & execute lively 4-player simultaneous World 1-1 gameplay!
profiling_active = true
frame_had_wait = true

local moved_flags = { false, false, false, false }
local jumped_flags = { false, false, false, false }
local max_spr_used = 0
local oam_rot_seen = {}

local function run_4p_step(frames, pads)
  for _ = 1, frames do
    if pads then
      for p, tbl in pairs(pads) do joypad.set(p, tbl) end
    end
    emu.frameadvance()
    local cur = read_4p()
    for s = 1, 4 do
      if math.abs(cur[s].x - init_4p[s].x) >= 12 then moved_flags[s] = true end
      if cur[s].y < init_4p[s].y - 10 then jumped_flags[s] = true end
    end
    -- Count visible sprites in Sprite_RAM
    local vis = 0
    for i = 0, 63 do
      if memory.readbyte(0x0200 + i * 4) < 0xF0 then vis = vis + 1 end
    end
    if vis > max_spr_used then max_spr_used = vis end
    oam_rot_seen[memory.readbyte(0x79DC)] = true
  end
end

if reached_1_1 then
  -- All 4 players run right & jump at staggered intervals cleanly over Goombas and hit ? blocks!
  run_4p_step(30, {
    [1]={right=true},
    [2]={right=true, B=true},
    [3]={right=true},
    [4]={right=true, B=true},
  })
  run_4p_step(25, {
    [1]={right=true, A=true},
    [2]={right=true, B=true, A=true},
    [3]={right=true, A=true},
    [4]={right=true, B=true, A=true},
  })
  if shot_w1_mid ~= "" then
    gui.savescreenshotas(shot_w1_mid)
    emu.frameadvance()
  end
  run_4p_step(15, {
    [1]={right=true, B=true},
    [2]={right=true},
    [3]={right=true, B=true},
    [4]={right=true, B=true},
  })
  run_4p_step(30, {
    [1]={right=true, B=true, A=true},
    [2]={right=true, A=true},
    [3]={right=true, B=true, A=true},
    [4]={right=true, B=true, A=true},
  })
  run_4p_step(45, {
    [1]={right=true},
    [2]={right=true, B=true},
    [3]={right=true},
    [4]={right=true, A=true},
  })
  run_4p_step(50, {
    [1]={right=true, A=true},
    [2]={right=true, B=true, A=true},
    [3]={right=true, B=true, A=true},
    [4]={right=true},
  })
end

profiling_active = false
local final_4p = read_4p()
local hs = memory.readbyte(0x0012) * 256 + memory.readbyte(0x00FD)

local function stats(arr)
  if #arr == 0 then return { count=0, mean=0, p95=0, p99=0, max=0, headroom=0 } end
  table.sort(arr)
  local s = 0
  for i = 1, #arr do s = s + arr[i] end
  local mx = arr[#arr]
  return {
    count = #arr, mean = s / #arr,
    p95 = arr[math.max(1, math.floor(#arr * 0.95))],
    p99 = arr[math.max(1, math.floor(#arr * 0.99))],
    max = mx,
    headroom = (1.0 - (mx / 29780.5)) * 100.0,
  }
end

local ws = stats(work_samples)
local ns = stats(nmi_samples)
local rot_cnt = 0
for _ in pairs(oam_rot_seen) do rot_cnt = rot_cnt + 1 end

local function fmt_p(ps)
  local parts = {}
  for s = 1, 4 do
    local p = ps[s]
    parts[s] = string.format('{"char":%d,"active":%d,"x":%d,"y":%d,"suit":%d,"die":%d}', p.char, p.active, p.x, p.y, p.suit, p.die)
  end
  return "[" .. table.concat(parts, ",") .. "]"
end

local json = string.format(
  '{\n' ..
  '  "title_sel": %d,\n' ..
  '  "cs_ready": %d,\n' ..
  '  "num_players": %d,\n' ..
  '  "reached_1_1": %s,\n' ..
  '  "wait_cs": %d, "wait_map": %d, "load_f": %d,\n' ..
  '  "chr_bank": %d,\n' ..
  '  "outline_at_1": %d,\n' ..
  '  "init_4p": %s,\n' ..
  '  "final_4p": %s,\n' ..
  '  "moved": [%s,%s,%s,%s],\n' ..
  '  "jumped": [%s,%s,%s,%s],\n' ..
  '  "horz_scroll": %d,\n' ..
  '  "max_spr_used": %d,\n' ..
  '  "oam_rot_phases": %d,\n' ..
  '  "lag_frames": %d,\n' ..
  '  "work_cycles": {"count":%d,"mean":%.1f,"p95":%d,"p99":%d,"max":%d,"headroom_pct_at_max":%.2f},\n' ..
  '  "nmi_cycles": {"count":%d,"mean":%.1f,"max":%d}\n' ..
  '}\n',
  title_sel, cs_ready, memory.readbyte(0x7997), tostring(reached_1_1),
  wait_cs, wait_map, load_f,
  memory.readbyte(0x071B), memory.readbyte(0x79DA),
  fmt_p(init_4p), fmt_p(final_4p),
  tostring(moved_flags[1]), tostring(moved_flags[2]), tostring(moved_flags[3]), tostring(moved_flags[4]),
  tostring(jumped_flags[1]), tostring(jumped_flags[2]), tostring(jumped_flags[3]), tostring(jumped_flags[4]),
  hs, max_spr_used, rot_cnt, lag_frames,
  ws.count, ws.mean, ws.p95, ws.p99, ws.max, ws.headroom,
  ns.count, ns.mean, ns.max
)

local fp = io.open(result_path, "w")
if fp then fp:write(json); fp:close() end
os.exit(0)
