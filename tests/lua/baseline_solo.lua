-- Automated vanilla/solo SMB3 World 1-1 baseline & non-regression profiler for FCEUX.
-- Boots from power-on -> Title Screen -> World 1 Map -> moves right to 1-1 -> enters World 1-1 ->
-- executes deterministic gameplay sequence (run right, jump over/stomp Goomba, hit ? blocks, run & jump) ->
-- records exact 6502 CPU cycle timings, lag frames, and frame-by-frame physics trace.

emu.speedmode("maximum")

local result_path = os.getenv("M3_RESULT_PATH") or "/tmp/smb3_baseline.json"
local addr_nmi = tonumber(os.getenv("M3_CFG_ADDR_NMI") or "0xF486")
local addr_nmi_rti = tonumber(os.getenv("M3_CFG_ADDR_NMI_RTI") or "0xF59F")
local addr_wait_vsync = tonumber(os.getenv("M3_CFG_ADDR_WAIT_VSYNC") or "0x96E5")
local screenshot_path = os.getenv("M3_CFG_SCREENSHOT") or ""

local last_nmi_start = 0
local last_nmi_cycles = 0
local frame_had_wait = false
local lag_frames = 0
local profiling_active = false

local work_samples = {}
local nmi_samples = {}
local trace_samples = {}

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
  if last_nmi_start > 0 then
    last_nmi_cycles = c - last_nmi_start
    if profiling_active then
      nmi_samples[#nmi_samples + 1] = last_nmi_cycles
    end
  end
end)

memory.registerexec(addr_wait_vsync, function()
  if profiling_active and not frame_had_wait and last_nmi_start > 0 then
    local c = debugger.getcyclescount()
    work_samples[#work_samples + 1] = c - last_nmi_start
    frame_had_wait = true
  end
end)

local function step(n, pad1)
  for _ = 1, n do
    if pad1 then
      joypad.set(1, pad1)
    end
    emu.frameadvance()
  end
end

-- 1. Boot through Title Screen -> World 1 Map
-- Update_Select ($0100): $20 = Title, $C0 = Map/Level
-- Level_Tileset ($070A): 0 = Map, >0 = In Level (Plains = 1)
local f = 0
while (memory.readbyte(0x0100) ~= 0xC0 or memory.readbyte(0x0729) < 0x0D) and f < 700 do
  if f > 30 and (f % 20 == 0 or f % 20 == 1) then
    joypad.set(1, { start = true })
  end
  emu.frameadvance()
  f = f + 1
end

-- Map_Operation ($0729) == $0D means normal World Map input active!
-- World 1 Start ($20,$40) -> RIGHT ($40,$40) -> UP ($40,$20 = World 1-1) -> A to enter!
step(15)
step(4, { right = true })
step(28)
step(4, { up = true })
step(28)
step(4, { A = true })

-- Wait for World 1-1 level load (Level_Tileset ($070A) == 1 and Player_XStart ($00EB) ~= 0)
local load_f = 0
while not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) and load_f < 300 do
  emu.frameadvance()
  load_f = load_f + 1
end
step(20) -- let fade-in complete

local reached_1_1 = (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0)

-- 2. Enable profiling & run deterministic World 1-1 sequence (~360 frames)
profiling_active = true
frame_had_wait = true
local seq_f = 0

local function rec_step(n, pad1)
  for _ = 1, n do
    if pad1 then
      joypad.set(1, pad1)
    end
    emu.frameadvance()
    seq_f = seq_f + 1
    if seq_f % 5 == 0 then
      trace_samples[#trace_samples + 1] = {
        f = seq_f,
        xhi = memory.readbyte(0x0075),
        x = memory.readbyte(0x0090),
        yhi = memory.readbyte(0x0087),
        y = memory.readbyte(0x00A2),
        xv = memory.readbytesigned(0x00BD),
        yv = memory.readbytesigned(0x00CF),
        air = memory.readbyte(0x00D8),
        suit = memory.readbyte(0x00ED),
        die = memory.readbyte(0x00F1),
        hs = memory.readbyte(0x00FD),
        hsh = memory.readbyte(0x0012),
      }
    end
  end
end

if reached_1_1 then
  -- Wait until level fade-in completes and Mario is standing on ground in W1-1
  step(25)
  -- Walk right, jump early over 1st Goomba, run+B right, bump ? blocks, jump pipes!
  rec_step(35, { right = true })
  rec_step(20, { right = true, A = true })
  rec_step(25, { right = true })
  rec_step(30, { right = true, B = true })
  rec_step(24, { right = true, B = true, A = true })
  rec_step(35, { right = true, B = true })
  rec_step(20, { right = true, A = true })
  rec_step(40, { right = true, B = true })
  rec_step(20, { right = true, B = true, A = true })
  rec_step(35, { right = true })
  if screenshot_path ~= "" then
    gui.savescreenshotas(screenshot_path)
  end
end

profiling_active = false

local function stats(arr)
  if #arr == 0 then
    return { count = 0, mean = 0, p95 = 0, p99 = 0, max = 0, headroom_pct_at_max = 0 }
  end
  table.sort(arr)
  local sum = 0
  for i = 1, #arr do sum = sum + arr[i] end
  local mean = sum / #arr
  local p95 = arr[math.max(1, math.floor(#arr * 0.95))]
  local p99 = arr[math.max(1, math.floor(#arr * 0.99))]
  local mx = arr[#arr]
  local headroom = (1.0 - (mx / 29780.5)) * 100.0
  return { count = #arr, mean = mean, p95 = p95, p99 = p99, max = mx, headroom_pct_at_max = headroom }
end

local ws = stats(work_samples)
local ns = stats(nmi_samples)

local trace_parts = {}
for i = 1, #trace_samples do
  local t = trace_samples[i]
  trace_parts[#trace_parts + 1] = string.format(
    '{"f":%d,"xhi":%d,"x":%d,"yhi":%d,"y":%d,"xv":%d,"yv":%d,"air":%d,"suit":%d,"die":%d,"hs":%d,"hsh":%d}',
    t.f, t.xhi, t.x, t.yhi, t.y, t.xv, t.yv, t.air, t.suit, t.die, t.hs, t.hsh
  )
end

local json = string.format(
  '{\n' ..
  '  "reached_1_1": %s,\n' ..
  '  "boot_frames": %d,\n' ..
  '  "load_frames": %d,\n' ..
  '  "seq_frames": %d,\n' ..
  '  "lag_frames": %d,\n' ..
  '  "final_xhi": %d, "final_x": %d, "final_yhi": %d, "final_y": %d,\n' ..
  '  "final_suit": %d, "final_die": %d, "final_hs": %d, "final_hsh": %d,\n' ..
  '  "work_cycles": {"count":%d,"mean":%.1f,"p95":%d,"p99":%d,"max":%d,"headroom_pct_at_max":%.2f},\n' ..
  '  "nmi_cycles": {"count":%d,"mean":%.1f,"p95":%d,"p99":%d,"max":%d},\n' ..
  '  "trace": [%s]\n' ..
  '}\n',
  tostring(reached_1_1), boot_frames or f, load_f, seq_f, lag_frames,
  memory.readbyte(0x0075), memory.readbyte(0x0090), memory.readbyte(0x0087), memory.readbyte(0x00A2),
  memory.readbyte(0x00ED), memory.readbyte(0x00F1), memory.readbyte(0x00FD), memory.readbyte(0x0012),
  ws.count, ws.mean, ws.p95, ws.p99, ws.max, ws.headroom_pct_at_max,
  ns.count, ns.mean, ns.p95, ns.p99, ns.max,
  table.concat(trace_parts, ",")
)

local fp = io.open(result_path, "w")
if fp then
  fp:write(json)
  fp:close()
end
os.exit(0)
