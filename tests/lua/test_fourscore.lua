-- Hardware NES Four Score verification script for FCEUX.
-- Tests Four Score ON (4 independent controllers, $10/$20 signatures, opposite D-pad sanitization)
-- and Four Score OFF (MP_FourScoreDetected=0, P3/P4 forced 0, 3P/4P rejected on Title Screen).

emu.speedmode("maximum")

local result_path = os.getenv("M3_RESULT_PATH") or "/tmp/m3_fourscore.json"
local expect_fs = (os.getenv("M3_CFG_EXPECT_FS") or "1") == "1"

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

-- Wait for Title Screen to settle (MP_SessionMagic $79C5 == $A5 and Update_Select $0100 == $20)
local boot_f = 0
while boot_f < 220 do
  emu.frameadvance()
  boot_f = boot_f + 1
  if boot_f > 60 and memory.readbyte(0x79C5) == 0xA5 and memory.readbyte(0x0100) == 0x20 then
    -- wait for curtain animation to open so Title_Do1P2PMenu is active
    if memory.readbyte(0x05F7) >= 0x05 or boot_f > 180 then
      break
    end
  end
end
step(10)

local session_magic = memory.readbyte(0x79C5)
local fs_detected = memory.readbyte(0x07EF)
local sig1 = memory.readbyte(0x0792)
local sig2 = memory.readbyte(0x0793)

-- Read helper
local function read_pads()
  return {
    memory.readbyte(0x07E3),
    memory.readbyte(0x07E4),
    memory.readbyte(0x07E5),
    memory.readbyte(0x07E6),
  }, {
    memory.readbyte(0x07E7),
    memory.readbyte(0x07E8),
    memory.readbyte(0x07E9),
    memory.readbyte(0x07EA),
  }
end

-- Bit masks in SMB3 (MSB first): A=$80, B=$40, Sel=$20, Sta=$10, Up=$08, Dn=$04, L=$02, R=$01
-- Test 1: Neutral (all zeros)
step(3)
local held_idle, _ = read_pads()

-- Test 2: Simultaneous distinct inputs on all 4 ports!
-- P1=Right($01), P2=Left($02), P3=A($80), P4=B($40)
step(1, { [1]={right=true}, [2]={left=true}, [3]={A=true}, [4]={B=true} })
local held_sim, press_sim = read_pads()
step(1, { [1]={right=true}, [2]={left=true}, [3]={A=true}, [4]={B=true} })
local held_sim2, press_sim2 = read_pads()

-- Test 3: Release all -> check falling edge MP_PadRelease ($07EB..$07EE)
step(1)
local rel_after = {
  memory.readbyte(0x07EB),
  memory.readbyte(0x07EC),
  memory.readbyte(0x07ED),
  memory.readbyte(0x07EE),
}

-- Test 4: Opposite D-pad sanitization (L+R and U+D pressed simultaneously on P1 & P3)
step(2, {
  [1]={left=true, right=true, A=true},
  [3]={up=true, down=true, B=true},
})
local held_opp, _ = read_pads()
step(2)

-- Test 5: Title Screen 3P/4P Four Score gating check!
-- Press START during curtain intro (Title_State $00DE < 4) to jump to 1P-4P menu!
local wait_menu = 0
while memory.readbyte(0x00DE) < 4 and wait_menu < 240 do
  if wait_menu % 20 == 5 or wait_menu % 20 == 6 then
    joypad.set(1, { start = true })
  end
  emu.frameadvance()
  wait_menu = wait_menu + 1
end
step(8)

local title_before = memory.readbyte(0x79DD) -- MP_TitlePlayers (0..3 -> 1P..4P)
-- Press SELECT twice to select 3P (MP_TitlePlayers == 2)
step(2, { [1]={select=true} })
step(4)
step(2, { [1]={select=true} })
step(4)
local title_after_2sel = memory.readbyte(0x79DD)
if expect_fs then
  gui.savescreenshotas("artifacts/title_3p_select.png")
end

-- Now press START on 3P!
step(2, { [1]={start=true} })
step(75)
if expect_fs then
  gui.savescreenshotas("artifacts/char_select_3p.png")
end
local menu_active_after_3p = memory.readbyte(0x79D5) -- MP_MenuActive (1 if entered Char Select!)
local fs_warn_after_3p = memory.readbyte(0x79D4)     -- MP_MenuNeedFSWarn (>0 if rejected!)
local num_players_after_3p = memory.readbyte(0x7997)
local dpcm_glitches = memory.readbyte(0x03D1)

local json = string.format(
  '{\n' ..
  '  "expect_fs": %s,\n' ..
  '  "boot_frames": %d,\n' ..
  '  "wait_menu_frames": %d,\n' ..
  '  "session_magic": %d,\n' ..
  '  "fs_detected": %d,\n' ..
  '  "sig1": %d,\n' ..
  '  "sig2": %d,\n' ..
  '  "held_idle": [%d,%d,%d,%d],\n' ..
  '  "held_sim": [%d,%d,%d,%d],\n' ..
  '  "press_sim": [%d,%d,%d,%d],\n' ..
  '  "press_sim2": [%d,%d,%d,%d],\n' ..
  '  "rel_after": [%d,%d,%d,%d],\n' ..
  '  "held_opp": [%d,%d,%d,%d],\n' ..
  '  "title_before": %d,\n' ..
  '  "title_after_2sel": %d,\n' ..
  '  "menu_active_after_3p": %d,\n' ..
  '  "fs_warn_after_3p": %d,\n' ..
  '  "num_players_after_3p": %d,\n' ..
  '  "dpcm_glitches": %d\n' ..
  '}\n',
  tostring(expect_fs), boot_f, wait_menu, session_magic, fs_detected, sig1, sig2,
  held_idle[1], held_idle[2], held_idle[3], held_idle[4],
  held_sim[1], held_sim[2], held_sim[3], held_sim[4],
  press_sim[1], press_sim[2], press_sim[3], press_sim[4],
  press_sim2[1], press_sim2[2], press_sim2[3], press_sim2[4],
  rel_after[1], rel_after[2], rel_after[3], rel_after[4],
  held_opp[1], held_opp[2], held_opp[3], held_opp[4],
  title_before, title_after_2sel, menu_active_after_3p, fs_warn_after_3p, num_players_after_3p,
  dpcm_glitches
)

local fp = io.open(result_path, "w")
if fp then fp:write(json); fp:close() end
os.exit(0)
