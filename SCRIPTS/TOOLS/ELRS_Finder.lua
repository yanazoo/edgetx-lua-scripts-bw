-- ELRS_Finder.lua  (EdgeTX – Boxer B/W + TX15 MAX / TX16S Mark II / Jumper T14)
-- Lost-model finder  ·  real-time signal graph  +  Geiger beep
--
-- Graph: X = time (newest on the right), Y = signal strength 0-100 %
-- Beep : high graph → fast, high-pitched beeps / low graph → slow, low beeps
--
-- Reset: ENT key (clears graph and peak)

-- ── Screen detection ──────────────────────────────────────────────────
local W        = LCD_W or 128
local H        = LCD_H or 64
local IS_LARGE = (W >= 320)   -- TX15 MAX / TX16S Mark II / Jumper T14 = 480×272 ; Boxer = 128×64

-- ── Tunable parameters ────────────────────────────────────────────────
local DBM_MIN      = -110   -- dBm shown as 0 %
local DBM_MAX      = -43    -- dBm shown as 100 %
local AVG_ALPHA    = 0.50   -- smoothing (1.0 = raw, smaller = smoother)
local SAMPLE_TICKS = 10     -- graph sample interval (10ms units → 100 ms)
local BEEP_SLOW    = 150    -- beep interval at 0 %   (10ms units → 1.5 s)
local BEEP_FAST    = 10     -- beep interval at 100 % (10ms units → 0.1 s)

-- ── Graph geometry ────────────────────────────────────────────────────
local GX, GY, GW, GH, SW, LW
if IS_LARGE then
  GX, GY = 40, 58
  GW, GH = W - GX - 6, H - GY - 22
  SW = 2                      -- px per sample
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

local EVT_ENT = EVT_ENTER_BREAK or 0x0059

local function clamp(x, a, b)
  if x < a then return a elseif x > b then return b else return x end
end

local function readSignal()
  local rssi = getValue("1RSS")
  if type(rssi) == "number" and rssi ~= 0 then return rssi, "dBm" end
  local snr  = getValue("RSNR")
  if type(snr)  == "number" and snr  ~= 0 then return (snr*2-120), "SNR" end
  local rql  = getValue("RQly")
  if type(rql)  == "number" and rql  ~= 0 then return (rql-120),   "LQ"  end
  return nil, "NA"
end

local function reset()
  avg = nil; peak = 0; hist = {}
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
  local raw, kind = readSignal()
  local strength = 0
  if raw then
    if avg == nil then avg = raw end
    avg = (1 - AVG_ALPHA) * avg + AVG_ALPHA * raw
    strength = clamp((avg - DBM_MIN) * 100 / (DBM_MAX - DBM_MIN), 0, 100)
    if strength > peak then peak = strength end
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
    playTone(400 + strength * 10, 30, 0, 0)
    lastBeep = now
  end

  lcd.clear()

  if IS_LARGE then
    -- Header
    lcd.drawText(6, 6, "ELRS Finder", MIDSIZE)
    lcd.drawText(220, 6, string.format("Now: %d%%", math.floor(strength)), MIDSIZE)
    lcd.drawText(6, 34, raw
      and string.format("Src:%s  Raw:%.1f dBm  Avg:%.1f dBm  Peak:%d%%",
            kind, raw, avg, math.floor(peak))
      or  "Src:NA  (waiting for telemetry...)", 0)

    -- Y-axis labels
    lcd.drawText(4, GY - 2, "100", 0)
    lcd.drawText(12, GY + math.floor(GH / 2) - 8, "50", 0)
    lcd.drawText(20, GY + GH - 16, "0", 0)

    drawGraph()

    lcd.drawText(6, H - 18, "ENT: reset", 0)
    lcd.drawText(W - 150, H - 18, "time  -->  now", 0)
  else
    -- Boxer 128×64: one status line + graph
    lcd.drawText(0, 0, raw
      and string.format("%d%% %.1f", math.floor(strength), avg)
      or  "NA waiting...", SMLSIZE)
    lcd.drawText(90, 0, string.format("Pk%d%%", math.floor(peak)), SMLSIZE)
    drawGraph()
  end

  return 0
end

return { run = run_func }
