-- Exhaustive 64-Permutation Character Select & Real World 1-1 Gameplay Validator (FCEUX).
-- Mode "nofs" (--fourscore 0): menu edge cases (duplicate refusal, B-cancel liberation,
--   incomplete START block, same-frame conflict) + ALL 4x1P + ALL 12x2P = 16 real gameplay runs.
-- Mode "fs"   (--fourscore 1): 4-way simultaneous conflict + ALL 24x3P + ALL 24x4P = 48 real gameplay runs.
-- Combined: ALL 64 valid permutations verified end-to-end in real World 1-1 gameplay!

emu.speedmode("maximum")

local result_path = os.getenv("M3_RESULT_PATH") or "/tmp/m3_cs64.json"
local mode = os.getenv("M3_CFG_MODE") or "nofs"
local addr_nmi = tonumber(os.getenv("M3_CFG_ADDR_NMI") or "0xF486")
local addr_wait_vsync = tonumber(os.getenv("M3_CFG_ADDR_WAIT_VSYNC") or "0x96C2")

local prof_active = false
local frame_had_wait = true
local last_nmi = 0
local total_lag = 0

memory.registerexec(addr_nmi, function()
  local c = debugger.getcyclescount()
  if prof_active and memory.readbyte(0x070A) == 1 then
    if not frame_had_wait and last_nmi > 0 then
      total_lag = total_lag + 1
    end
    frame_had_wait = false
  end
  last_nmi = c
end)

memory.registerexec(addr_wait_vsync, function()
  if prof_active then
    frame_had_wait = true
  end
end)

local function step(n, pads)
  for _ = 1, n do
    if pads then
      for p, tbl in pairs(pads) do joypad.set(p, tbl) end
    end
    emu.frameadvance()
  end
end

-- Generate all k-permutations of {0, 1, 2, 3}
local function gen_perms(k)
  local res = {}
  local cur = {}
  local used = {}
  local function rec(d)
    if d > k then
      local copy = {}
      for i = 1, k do copy[i] = cur[i] end
      res[#res + 1] = copy
      return
    end
    for c = 0, 3 do
      if not used[c] then
        used[c] = true
        cur[d] = c
        rec(d + 1)
        used[c] = false
      end
    end
  end
  rec(1)
  return res
end

-- 1. Boot once to Title Menu (Title_State $00DE == 3) and save fast snapshot!
local f = 0
while memory.readbyte(0x00DE) ~= 3 and f < 360 do
  if f > 90 and (f % 20 == 0 or f % 20 == 1) then
    joypad.set(1, { start = true })
  end
  emu.frameadvance()
  f = f + 1
end
step(8)

local st_title = savestate.object()
savestate.save(st_title)

-- Helper: from st_title, enter Character Select for N players (1..4)
local function enter_cs(n_players)
  savestate.load(st_title)
  for _ = 1, (n_players - 1) do
    step(2, { [1] = { select = true } })
    step(3)
  end
  step(2, { [1] = { start = true } })
  local w = 0
  while memory.readbyte(0x79D5) ~= 1 and w < 150 do
    emu.frameadvance()
    w = w + 1
  end
  step(4)
  return memory.readbyte(0x79D5) == 1
end

-- Helper: move player slot p (1..4) cursor to target char c (0..3) using real D-pad
local function move_cursor_to(p, target)
  for _ = 1, 6 do
    local cur = memory.readbyte(0x79C6 + (p - 1))
    if cur == target then return true end
    local diff = (target - cur) % 4
    if diff == 3 then
      step(2, { [p] = { left = true } })
    else
      step(2, { [p] = { right = true } })
    end
    step(2)
  end
  return memory.readbyte(0x79C6 + (p - 1)) == target
end

local edge_checks = {}

if mode == "nofs" then
  -- Test A: 2P duplicate refusal, incomplete START block, B-cancel liberation, same-frame conflict
  local ok_cs = enter_cs(2)
  edge_checks.entered_2p_nofs = ok_cs

  -- P1 locks Mario(0)
  move_cursor_to(1, 0)
  step(2, { [1] = { A = true } }); step(3)
  -- P2 moves to Mario(0) & tries to lock -> MUST BE REFUSED!
  move_cursor_to(2, 0)
  step(2, { [2] = { A = true } }); step(3)
  edge_checks.dup_refused = (memory.readbyte(0x79CA + 0) == 1)
    and (memory.readbyte(0x79CA + 1) == 0)
    and (memory.readbyte(0x79CE + 0) == 0)

  -- Incomplete START block: P1 presses START while P2 unlocked -> stays in CS!
  step(2, { [1] = { start = true } }); step(4)
  edge_checks.incomplete_start_blocked = (memory.readbyte(0x79D5) == 1) and (memory.readbyte(0x79D3) == 0)

  -- B-cancel liberation: P1 presses B -> unlocks Mario(0); then P2 locks Mario(0) -> ACCEPTED!
  step(2, { [1] = { B = true } }); step(3)
  local freed = (memory.readbyte(0x79CA + 0) == 0) and (memory.readbyte(0x79CE + 0) == 0xFF)
  step(2, { [2] = { A = true } }); step(3)
  edge_checks.b_cancel_liberation = freed
    and (memory.readbyte(0x79CA + 1) == 1)
    and (memory.readbyte(0x79CE + 0) == 1)

  -- Same-frame simultaneous conflict: P2 cancels, both hover on Peach(3), press A on EXACT SAME FRAME!
  step(2, { [2] = { B = true } }); step(3)
  move_cursor_to(1, 3)
  move_cursor_to(2, 3)
  step(2, { [1] = { A = true }, [2] = { A = true } }); step(3)
  local l0 = memory.readbyte(0x79CA + 0)
  local l1 = memory.readbyte(0x79CA + 1)
  edge_checks.same_frame_conflict_2p = ((l0 + l1) == 1) and (memory.readbyte(0x79CE + 3) == 0)
else
  -- Test B: 4-way simultaneous conflict on same character Toad(2) on EXACT SAME FRAME!
  local ok_cs = enter_cs(4)
  edge_checks.entered_4p_fs = ok_cs
  move_cursor_to(1, 2); move_cursor_to(2, 2); move_cursor_to(3, 2); move_cursor_to(4, 2)
  step(2, { [1]={A=true}, [2]={A=true}, [3]={A=true}, [4]={A=true} }); step(3)
  local sum_l = 0
  for s = 0, 3 do sum_l = sum_l + memory.readbyte(0x79CA + s) end
  edge_checks.same_frame_conflict_4p = (sum_l == 1) and (memory.readbyte(0x79CE + 2) == 0)
end

-- Build exact list of permutations for this mode
local perms = {}
if mode == "nofs" then
  for _, p in ipairs(gen_perms(1)) do perms[#perms + 1] = p end
  for _, p in ipairs(gen_perms(2)) do perms[#perms + 1] = p end
else
  for _, p in ipairs(gen_perms(3)) do perms[#perms + 1] = p end
  for _, p in ipairs(gen_perms(4)) do perms[#perms + 1] = p end
end

local passed = 0
local failed = {}
local lag_before_all = total_lag

-- Run EVERY permutation through Character Select -> World 1 Map -> World 1-1 REAL GAMEPLAY!
for idx, perm in ipairs(perms) do
  local n = #perm
  local ok_enter = enter_cs(n)
  local err = nil

  if not ok_enter then
    err = "failed_enter_cs"
  else
    -- Navigate all active cursors concurrently (faster & tests simultaneous menu input!)
    for _ = 1, 4 do
      local pads = {}
      local any = false
      for p = 1, n do
        local cur = memory.readbyte(0x79C6 + (p - 1))
        if cur ~= perm[p] then
          any = true
          local diff = (perm[p] - cur) % 4
          if diff == 3 then pads[p] = { left = true } else pads[p] = { right = true } end
        end
      end
      if not any then break end
      step(2, pads)
      step(2)
    end

    -- Confirm all active players simultaneously with A!
    local apads = {}
    for p = 1, n do apads[p] = { A = true } end
    step(2, apads)
    step(4)

    if memory.readbyte(0x79D3) ~= 1 then
      err = "not_all_ready"
    else
      -- Launch using rotating active controller (proves ANY active player can press START!)
      local launcher = ((idx - 1) % n) + 1
      step(2, { [launcher] = { start = true } })

      -- Wait for World 1 Map
      local wm = 0
      while (memory.readbyte(0x0100) ~= 0xC0 or memory.readbyte(0x0729) < 0x0D) and wm < 280 do
        emu.frameadvance(); wm = wm + 1
      end
      -- Navigate to World 1-1: RIGHT -> UP -> A
      step(12)
      step(4, { [1] = { right = true } }); step(26)
      step(4, { [1] = { up = true } }); step(26)
      step(4, { [1] = { A = true } })

      -- Wait for World 1-1 active gameplay
      local wl = 0
      while not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) and wl < 280 do
        emu.frameadvance(); wl = wl + 1
      end
      step(16)

      if not (memory.readbyte(0x070A) == 1 and memory.readbyte(0x00EB) ~= 0) then
        err = "failed_load_1_1"
      elseif memory.readbyte(0x7997) ~= n then
        err = "num_players_mismatch:" .. tostring(memory.readbyte(0x7997))
      else
        -- Verify exact MP_PlayerChar[0..n-1] & MP_P_Active[0..3]
        for s = 0, n - 1 do
          if memory.readbyte(0x7999 + s) ~= perm[s + 1] then
            err = string.format("char_mismatch_slot%d:got=%d_exp=%d", s, memory.readbyte(0x7999 + s), perm[s + 1])
            break
          end
          if memory.readbyte(0x04BB + s) ~= 1 then
            err = "slot_not_alive:" .. tostring(s)
            break
          end
        end
        if not err then
          for s = n, 3 do
            if memory.readbyte(0x04BB + s) ~= 0 then
              err = "inactive_slot_nonzero:" .. tostring(s)
              break
            end
          end
        end

        -- Verify REAL independent movement + jump per active controller!
        if not err then
          local init_x, init_y = {}, {}
          for s = 0, n - 1 do
            if n == 1 then
              init_x[s] = memory.readbyte(0x0075) * 256 + memory.readbyte(0x0090)
              init_y[s] = memory.readbyte(0x0087) * 256 + memory.readbyte(0x00A2)
            else
              init_x[s] = memory.readbyte(0x7A73 + s) * 256 + memory.readbyte(0x7A77 + s)
              init_y[s] = memory.readbyte(0x7A7F + s) * 256 + memory.readbyte(0x7A83 + s)
            end
          end

          local moved, jumped = {}, {}
          for s = 0, n - 1 do moved[s] = false; jumped[s] = false end

          prof_active = true
          frame_had_wait = true
          local gpads = {}
          for p = 1, n do gpads[p] = { right = true, A = true } end
          for _ = 1, 22 do
            for p, tbl in pairs(gpads) do joypad.set(p, tbl) end
            emu.frameadvance()
            for s = 0, n - 1 do
              local cx, cy
              if n == 1 then
                cx = memory.readbyte(0x0075) * 256 + memory.readbyte(0x0090)
                cy = memory.readbyte(0x0087) * 256 + memory.readbyte(0x00A2)
              else
                cx = memory.readbyte(0x7A73 + s) * 256 + memory.readbyte(0x7A77 + s)
                cy = memory.readbyte(0x7A7F + s) * 256 + memory.readbyte(0x7A83 + s)
              end
              if cx >= init_x[s] + 8 then moved[s] = true end
              if cy <= init_y[s] - 8 then jumped[s] = true end
            end
          end
          prof_active = false

          for s = 0, n - 1 do
            if not moved[s] then err = "slot_no_move:" .. tostring(s); break end
            if not jumped[s] then err = "slot_no_jump:" .. tostring(s); break end
          end
        end
      end
    end
  end

  if err then
    local lbl = table.concat(perm, ",")
    failed[#failed + 1] = string.format("[%s]:%s", lbl, err)
  else
    passed = passed + 1
  end
end

-- Serialize compact JSON
local function jbool(b) return b and "true" or "false" end
local ec_parts = {}
for k, v in pairs(edge_checks) do
  ec_parts[#ec_parts + 1] = string.format('"%s":%s', k, jbool(v))
end
local fail_parts = {}
for _, s in ipairs(failed) do
  fail_parts[#fail_parts + 1] = string.format('"%s"', s)
end

local out = string.format(
  '{"mode":"%s","total_perms":%d,"passed":%d,"failed":[%s],"lag_frames":%d,"edge_checks":{%s}}\n',
  mode, #perms, passed, table.concat(fail_parts, ","), total_lag - lag_before_all, table.concat(ec_parts, ",")
)
local fp = io.open(result_path, "w")
fp:write(out)
fp:close()
emu.exit()
