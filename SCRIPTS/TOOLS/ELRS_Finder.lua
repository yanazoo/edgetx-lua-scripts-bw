-- ELRS_Finder.lua  (EdgeTX – Boxer B/W + TX15 MAX / TX16S Mark II / Jumper T14)
-- Lost-model finder for ExpressLRS 3.x / 4.x  ·  real-time signal graph  +  Geiger beep
--
-- Graph: X = time (newest on the right), Y = signal strength 0-100 %
-- Beep : high graph → fast, high-pitched beeps / low graph → slow, low beeps
--
-- Tips : set ELRS TX power to a FIXED low value (10-25 mW, Dynamic off)
--        and Telem Ratio to 1:2-1:8 for the fastest updates.
-- Reset: ENT key (clears graph, peak and power warning)

-- ── Screen detection ──────────────────────────────────────────────────
local W        = LCD_W or 128
local H        = LCD_H or 64
local IS_LARGE = (W >= 320)   -- TX15 MAX / TX16S Mark II / Jumper T14 = 480×272 ; Boxer = 128×64

-- ── Tunable parameters ────────────────────────────────────────────────
local DBM_MIN      = -110   -- dBm shown as 0 %
local DBM_MAX      = -43    -- dBm shown as 100 %
local AVG_ALPHA    = 0.70   -- smoothing (1.0 = raw, smaller = smoother)
local SAMPLE_TICKS = 5      -- graph sample interval (10ms units → 50 ms)
local BEEP_SLOW    = 150    -- beep interval at 0 %   (10ms units → 1.5 s)
local BEEP_FAST    = 10     -- beep interval at 100 % (10ms units → 0.1 s)

-- ── Graph geometry ────────────────────────────────────────────────────
local GX, GY, GW, GH, SW, LW
if IS_LARGE then
  GX, GY = 40, 58
  GW, GH = W - GX - 6, H - GY - 22
  SW = 1                      -- px per sample
  LW = 2                      -- line thickness
else
  GX, GY = 0, 10
  GW, GH = W, H - GY
  SW = 1
  LW = 1
end
local N = math.floor((GW - 2) / SW)   -- samples that fit in the graph

-- ── State ─────────────────────────────────────────────────────────────
local avg        = nil
local peak       = 0
local hist       = {}
local lastSample = 0
local lastBeep   = 0
local pwrRef     = nil     -- TX power seen after reset
local pwrChanged = false   -- dynamic power detected
local hasRQly    = false

local EVT_ENT  = EVT_ENTER_BREAK or 0x0059
local PLAY_NOW_FLAG = PLAY_NOW or 0
local INV  = INVERS  or 0
local SML  = SMLSIZE or 0

local function clamp(x, a, b)
  if x < a then return a elseif x > b then return b else return x end
end

local function num(name)
  local v = getValue(name)
  if type(v) == "number" then return v end
  return 0
end

-- Returns dBm-equivalent value (or nil when no link), source label, display text
local function readSignal()
  -- EdgeTX keeps the last sensor values after the link drops: RQly = 0 means lost
  if not hasRQly and getFieldInfo and getFieldInfo("RQly") then hasRQly = true end
  local lq = num("RQly")
  if hasRQly and lq == 0 then return nil, "LOST", "LINK LOST" end

  -- Diversity receivers: use the stronger of both antennas
  local r1, r2 = num("1RSS"), num("2RSS")
  local rssi = 0
  if r1 < 0 then rssi = r1 end
  if r2 < 0 and (rssi == 0 or r2 > rssi) then rssi = r2 end
  if rssi ~= 0 then
    return rssi, "dBm", string.format("%.1f dBm", rssi)
  end

  local snr = num("RSNR")
  if snr ~= 0 then
    local p = clamp((snr + 10) * 100 / 23, 0, 100)
    return DBM_MIN + p * (DBM_MAX - DBM_MIN) / 100, "SNR", string.format("%d dB", snr)
  end
  if lq ~= 0 then
    return DBM_MIN + lq * (DBM_MAX - DBM_MIN) / 100, "LQ", string.format("%d %%", lq)
  end
  return nil, "NA", "waiting..."
end

local function reset()
  avg = nil; peak = 0; hist = {}; pwrRef = nil; pwrChanged = false
end

-- ── Graph drawing (drawFilledRectangle only: drawLine is unreliable on colour LCD)
local function drawGraph()
  lcd.drawRectangle(GX, GY, GW, GH)
  local iw, ih = GW - 2, GH - 2
  local bottom = GY + 1 + ih

  -- dotted grid at 25 / 50 / 75 %
  for p = 25, 75, 25 do
    local y = bottom - math.floor(p * ih / 100)
    for x = GX + 2, GX + iw, 6 do
      lcd.drawFilledRectangle(x, y, 1, 1, 0)
    end
  end

  -- line graph, newest on the right: each step is a vertical segment
  -- joining the previous point to this one, so the trace stays continuous
  local n = #hist
  local x0 = GX + 1 + iw - n * SW
  local top = GY + 1
  local prev
  for i = 1, n do
    local y = bottom - math.floor(hist[i] * ih / 100)
    local y1, y2 = y, y
    if prev then
      if prev < y1 then y1 = prev end
      if prev > y2 then y2 = prev end
    end
    y1 = clamp(y1 - LW + 1, top, bottom)
    y2 = clamp(y2, top, bottom)
    lcd.drawFilledRectangle(x0 + (i - 1) * SW, y1, SW, y2 - y1 + 1, 0)
    prev = y
  end

  -- dashed peak line
  if peak > 0 then
    local y = bottom - math.floor(peak * ih / 100)
    for x = GX + 1, GX + iw - 3, 8 do
      lcd.drawFilledRectangle(x, y, 4, 1, 0)
    end
  end
end

-- ── Main run loop ─────────────────────────────────────────────────────
local function run_func(event)
  local now = getTime()

  if event == EVT_ENT then reset() end

  -- Signal acquisition
  local raw, kind, rawText = readSignal()
  local strength = 0
  if raw then
    if avg == nil then avg = raw end
    avg = (1 - AVG_ALPHA) * avg + AVG_ALPHA * raw
    strength = clamp((avg - DBM_MIN) * 100 / (DBM_MAX - DBM_MIN), 0, 100)
    if strength > peak then peak = strength end
  else
    avg = nil
  end

  -- Dynamic power changes the RSSI scale: warn when TX power moves
  local pwr = num("TPWR")
  if raw and pwr > 0 then
    if pwrRef == nil then pwrRef = pwr
    elseif pwr ~= pwrRef then pwrChanged = true end
  end

  -- Graph sampling
  if now - lastSample >= SAMPLE_TICKS then
    hist[#hist + 1] = strength
    if #hist > N then table.remove(hist, 1) end
    lastSample = now
  end

  -- Geiger beep: interval & pitch follow the graph height
  local period = BEEP_SLOW - (BEEP_SLOW - BEEP_FAST) * strength / 100
  if raw and now - lastBeep >= period then
    playTone(400 + strength * 10, 30, 0, PLAY_NOW_FLAG)
    lastBeep = now
  end

  lcd.clear()

  local lqText  = hasRQly and string.format("LQ:%d", num("RQly")) or "LQ:--"
  local pwrText = pwr > 0 and string.format("%dmW", pwr) or "--mW"

  if IS_LARGE then
    -- Header
    lcd.drawText(6, 6, "ELRS Finder", MIDSIZE)
    lcd.drawText(200, 6, raw and string.format("Now: %d%%", math.floor(strength))
                         or kind == "LOST" and "LINK LOST" or "Now: --", MIDSIZE)
    lcd.drawText(370, 12, lqText .. "  " .. pwrText, 0)
    lcd.drawText(6, 34, string.format("Src:%s  Raw:%s  Avg:%s  Peak:%d%%",
      kind, rawText,
      (avg and kind == "dBm") and string.format("%.1f dBm", avg) or "---",
      math.floor(peak)), 0)

    -- Y-axis labels
    lcd.drawText(4, GY - 2, "100", 0)
    lcd.drawText(12, GY + math.floor(GH / 2) - 8, "50", 0)
    lcd.drawText(20, GY + GH - 16, "0", 0)

    drawGraph()

    if pwrChanged then
      lcd.drawText(6, H - 18, "! TX power changed - set FIXED power, then ENT", INV)
    else
      lcd.drawText(6, H - 18, "ENT: reset", 0)
      lcd.drawText(W - 150, H - 18, "time  -->  now", 0)
    end
  else
    -- Boxer 128×64: one status line + graph
    if raw then
      lcd.drawText(0, 0, string.format("%d%% %s", math.floor(strength),
        kind == "dBm" and string.format("%.1f", avg) or rawText), SML)
    else
      lcd.drawText(0, 0, kind == "LOST" and "LINK LOST" or "NA waiting...", SML)
    end
    lcd.drawText(66, 0, lqText, SML)
    lcd.drawText(98, 0, pwrChanged and "PWR!" or string.format("P%d%%", math.floor(peak)),
      pwrChanged and (SML + INV) or SML)
    drawGraph()
  end

  return 0
end

return { run = run_func }
