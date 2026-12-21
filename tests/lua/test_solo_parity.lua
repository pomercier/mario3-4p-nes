-- 1P Solo Differential Physics Parity & Character Visual Verification in FCEUX.
-- Tests 1P solo mode for Mario (0), Luigi (1), Toad (2), and Princess Peach (3):
--   Title Screen -> 1P -> Character Select (select target char) -> World 1 Map -> World 1-1 ->
--   runs exact vanilla deterministic input sequence and compares frame-by-frame physics!

emu.speedmode("maximum")

local result_path = os.getenv("M3_RESULT_PATH") or "/tmp/m3_solo_parity.json"
local target_char = tonumber(os.getenv("M3_CFG_CHAR") or "0")
local shot_cs = os.getenv("M3_CFG_SHOT_CS") or ""
local shot_game = os.getenv("M3_CFG_SHOT_GAME") or ""
local addr_nmi = tonumber(os.getenv("M3_CFG_ADDR_NMI") or "0xF486")
local addr_nmi_rti = tonumber(os.getenv("M3_CFG_ADDR_NMI_RTI") or "0xF59F")
local addr_wait_vsync = tonumber(os.getenv("M3_CFG_ADDR_WAIT_VSYNC") or "0x96D0")

local last_nmi_start = 0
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

local function step(n, pad1)
  for _ = 1, n do
    if pad1 then joypad.set(1, pad1) end
    emu.frameadvance()
  end
end

-- 1. Skip Title curtain/intro to Title Menu (Title_State $00DE == 3 is Title_Do1P2PMenu!)
local f = 0
while memory.readbyte(0x00DE) ~= 3 and f < 360 do
  if f > 90 and (f % 20 == 0 or f % 20 == 1) then
    joypad.set(1, { start = true })
  end
  emu.frameadvance()
  f = f + 1
end
step(8)

-- Confirm 1P on Title Screen (MP_TitlePlayers == 0)
step(2, { start = true })

-- Wait for Character Select screen (MP_MenuActive $79D5 == 1)
local wait_cs = 0
while memory.readbyte(0x79D5) ~= 1 and wait_cs < 180 do
  emu.frameadvance()
  wait_cs = wait_cs + 1
end
step(8)

-- Move P1 cursor right `target_char` times (0=Mario, 1=Luigi, 2=Toad, 3=Peach)
for _ = 1, target_char do
  step(2, { right = true })
  step(5)
end
-- Confirm with A
step(2, { A = true })
step(8)
if shot_cs ~= "" then
  gui.savescreenshotas(shot_cs)
  emu.frameadvance()
end
-- Launch with START
step(2, { start = true })

-- Wait for World 1 Map normal input (Update_Select $0100 == $C0 and Map_Operation $0729 >= $0D)
local wait_map = 0
while (memory.readbyte(0x0100) ~= 0xC0 or memory.readbyte(0x0729) < 0x0D) and wait_map < 300 do
  emu.frameadvance()
  wait_map = wait_map + 1
end

-- Navigate World 1 Map: RIGHT -> UP -> A (World 1-1)
step(15)
step(4, { right = true })
step(28)
step(4, { up = true })
step(28)
step(4, { A = true })

-- Wait for World 1-1 load
local load_f = 0
while not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) and load_f < 300 do
  emu.frameadvance()
  load_f = load_f + 1
end
step(20)

local reached_1_1 = (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0)
local selected_char = memory.readbyte(0x7999)
local num_players = memory.readbyte(0x7997)
local chr_bank = memory.readbyte(0x071B) -- PatTable_BankSel+2 ($0719 + 2)

profiling_active = true
frame_had_wait = true
local seq_f = 0

local function rec_step(n, pad1)
  for _ = 1, n do
    if pad1 then joypad.set(1, pad1) end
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
  -- EXACT same sequence as vanilla baseline_solo.lua!
  step(25)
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
  chr_bank = memory.readbyte(0x071B)
  if shot_game ~= "" then
    gui.savescreenshotas(shot_game)
    emu.frameadvance()
  end
end

profiling_active = false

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
local tparts = {}
for i = 1, #trace_samples do
  local t = trace_samples[i]
  tparts[#tparts + 1] = string.format(
    '{"f":%d,"xhi":%d,"x":%d,"yhi":%d,"y":%d,"xv":%d,"yv":%d,"air":%d,"suit":%d,"die":%d,"hs":%d,"hsh":%d}',
    t.f, t.xhi, t.x, t.yhi, t.y, t.xv, t.yv, t.air, t.suit, t.die, t.hs, t.hsh
  )
end

local json = string.format(
  '{\n' ..
  '  "target_char": %d,\n' ..
  '  "selected_char": %d,\n' ..
  '  "num_players": %d,\n' ..
  '  "reached_1_1": %s,\n' ..
  '  "wait_cs": %d, "wait_map": %d, "load_f": %d,\n' ..
  '  "chr_bank": %d,\n' ..
  '  "pal0": [%d,%d,%d],\n' ..
  '  "lag_frames": %d,\n' ..
  '  "work_cycles": {"count":%d,"mean":%.1f,"p95":%d,"p99":%d,"max":%d,"headroom_pct_at_max":%.2f},\n' ..
  '  "nmi_cycles": {"count":%d,"mean":%.1f,"max":%d},\n' ..
  '  "trace": [%s]\n' ..
  '}\n',
  target_char, selected_char, num_players, tostring(reached_1_1),
  wait_cs, wait_map, load_f, chr_bank,
  memory.readbyte(0x7DEF), memory.readbyte(0x7DF0), memory.readbyte(0x7DF1),
  lag_frames,
  ws.count, ws.mean, ws.p95, ws.p99, ws.max, ws.headroom,
  ns.count, ns.mean, ns.max,
  table.concat(tparts, ",")
)

local fp = io.open(result_path, "w")
if fp then fp:write(json); fp:close() end
os.exit(0)
