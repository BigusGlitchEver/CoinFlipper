-- states/map.lua
-- Neighborhood cul-de-sac. 3 houses, sequential unlock. Now also hosts the
-- "MY TURF" empire panel (right sidebar), a global Candy display (top center),
-- and two collection overlays (coins + cards) opened from panel buttons.
--
-- The overlays are modal: while one is open it intercepts all input and the map
-- behind it does nothing.

local StateMachine = require("statemachine")
local Services     = require("services")
local Inventory    = require("components.coins.inventory")
local HouseCoins   = require("data.house_coins")
local Production   = require("components.coins.production")
local C            = require("states.game.config")
local CoinModal    = require("ui.coin_collection_modal")
local CardModal    = require("ui.card_collection")

local lg    = love.graphics
local floor = math.floor
local max   = math.max
local min   = math.min

local spriteHouse = love.graphics.newImage("assets/map/house.png")

local Map = {}

-- Reference layout is authored at 800×600 (BASE_W/BASE_H). rebuildLayout()
-- scales every map-area position/size by the live window ratio, so the
-- neighborhood re-flows to any resolution and is identical at 800×600.
local BASE_W, BASE_H = 800, 600

-- Module-scope so conquest state survives state transitions. bx/by are the
-- authored (800×600) positions; x/y are the live scaled positions (set by
-- rebuildLayout, read by drawing / hit-testing / the smoke tests).
local houses = {
  { name = "Grandma", bx = 200, by = 210, x = 200, y = 210, conquered = false },
  { name = "Cat",     bx = 600, by = 210, x = 600, y = 210, conquered = false },
  { name = "GymBro",  bx = 400, by = 430, x = 400, y = 430, conquered = false },
}

-- Live values (scaled in rebuildLayout); defaults match the 800×600 reference.
local HOUSE_RADIUS = 70
local CUL_DE_SAC_CX, CUL_DE_SAC_CY, CUL_DE_SAC_R = 400, 310, 180

-- Global candy total = the banked run winnings. Services.bank only grows when
-- the player beats a boss or takes the winnings and leaves at the boss prompt
-- (see lifecycle.setRunState "boss_win" and input.lua "decline_boss").
local function candyTotal()
  return floor(Services.bank and Services.bank:balance() or 0)
end

-- Empire panel geometry. PANEL_X follows the live window's right edge (set in
-- rebuildLayout); the panel keeps a fixed width and full height.
local PANEL_W   = 180
local PANEL_X   = BASE_W - PANEL_W
local ROW_H     = 44
local ROW_GAP   = 8
local ROWS_TOP  = 50          -- first row's top, in content space
local BTN_H     = 36
local BTN_GAP   = 8

-- Tan from the game HUD sidebar (do NOT hardcode a different value).
local TAN  = C.COLOR_HUD_BG
local INK  = { 0.16, 0.11, 0.05 }

-- Coin icon radius inside an empire row (matches old square size).
local ICON_R = (ROW_H - 16) / 2   -- = 14

-- Lazy fonts.
local F_TITLE, F_ROW, F_BTN, F_CANDY, F_CANDY_LBL, F_SUB
local function ensureFonts()
  if F_TITLE then return end
  F_TITLE     = lg.newFont(20)
  F_ROW       = lg.newFont(13)
  F_BTN       = lg.newFont(12)
  F_CANDY     = lg.newFont(28)
  F_CANDY_LBL = lg.newFont(11)
  F_SUB       = lg.newFont(10)
end

-- ---------- Layout ----------
-- Recompute every map-area position/size from the live window. Called on enter
-- and resize. Scaling by the window ratio keeps the authored 800×600 look at
-- that size (ratio 1) and re-flows everything at any other resolution.
local function rebuildLayout()
  local W, H = lg.getWidth(), lg.getHeight()
  local sx, sy = W / BASE_W, H / BASE_H
  local s      = min(sx, sy)   -- uniform scale for radii so circles stay round

  for _, h in ipairs(houses) do
    h.x = h.bx * sx
    h.y = h.by * sy
  end
  HOUSE_RADIUS   = 70 * s
  CUL_DE_SAC_CX  = BASE_W * 0.5 * sx      -- stays horizontally centred (= 0.5·W)
  CUL_DE_SAC_CY  = 310 * sy
  CUL_DE_SAC_R   = 180 * s
  PANEL_X        = W - PANEL_W
end

-- ---------- Helpers ----------
local function isUnlocked(i)
  if i == 1 then return true end
  return houses[i - 1].conquered
end

local function houseAt(x, y)
  for i, h in ipairs(houses) do
    local dx = x - h.x
    local dy = y - h.y
    if (dx * dx + dy * dy) <= (HOUSE_RADIUS * HOUSE_RADIUS) then
      return i, h
    end
  end
  return nil, nil
end

-- Panel layout: button rects (computed each use; cheap, no per-frame alloc need).
local function cardBtnRect()
  local w = PANEL_W - 24
  local x = PANEL_X + 12
  local y = lg.getHeight() - 12 - BTN_H - BTN_GAP - BTN_H
  return x, y, w, BTN_H
end
local function coinBtnRect()
  local w = PANEL_W - 24
  local x = PANEL_X + 12
  local y = lg.getHeight() - 12 - BTN_H
  return x, y, w, BTN_H
end

-- Scrollable rows region (between the title and the buttons).
local function rowsRegion()
  local top    = ROWS_TOP
  local cardY  = select(2, cardBtnRect())
  local bottom = cardY - 12
  return top, bottom - top   -- y, height
end

local function maxRowScroll()
  local _, viewH = rowsRegion()
  local contentH = #houses * (ROW_H + ROW_GAP)
  return max(0, contentH - viewH)
end

-- ---------- Lifecycle ----------
function Map:enter(prev)
  ensureFonts()
  rebuildLayout()       -- project house/panel geometry onto the live window size
  Production.update()   -- catch-up: credit coins earned while inside a building
  self.rowScroll = 0
  if not self.coinModal then self.coinModal = CoinModal() end
  if not self.cardModal then self.cardModal = CardModal() end
  self.coinModal:close()
  self.cardModal:close()
end

function Map:exit() end

-- Re-flow the neighborhood + panel, and forward to the open-able modals so they
-- re-centre on the new window size too.
function Map:resize(w, h)
  rebuildLayout()
  if self.coinModal and self.coinModal.resize then self.coinModal:resize(w, h) end
  if self.cardModal and self.cardModal.resize then self.cardModal:resize(w, h) end
end

function Map:update(dt)
  Production.update()   -- real-time production tick
  if self.coinModal then self.coinModal:update(dt) end
  if self.cardModal then self.cardModal:update(dt) end
end

-- ---------- Drawing ----------
local function drawCandyBag(cx, cy, r)
  -- Wrapper ears.
  lg.setColor(0.85, 0.30, 0.45)
  lg.polygon("fill", cx - r, cy - r * 0.2, cx - r * 1.7, cy - r * 0.7, cx - r * 1.5, cy + r * 0.4)
  lg.polygon("fill", cx + r, cy - r * 0.2, cx + r * 1.7, cy - r * 0.7, cx + r * 1.5, cy + r * 0.4)
  -- Candy body.
  lg.setColor(0.95, 0.45, 0.60)
  lg.circle("fill", cx, cy, r)
  lg.setColor(1, 1, 1, 0.35)
  lg.circle("fill", cx - r * 0.3, cy - r * 0.3, r * 0.35)
end

local function drawCandyDisplay()
  local cx = lg.getWidth() * 0.5
  local bagCx = cx - 70
  drawCandyBag(bagCx, 26, 11)
  lg.setFont(F_CANDY)
  lg.setColor(0.12, 0.10, 0.06)
  local n = tostring(candyTotal())
  lg.print(n, bagCx + 20, 12)
  lg.setFont(F_CANDY_LBL)
  lg.setColor(0.30, 0.26, 0.18)
  lg.printf("CANDY", cx - 100, 42, 200, "center")
end

-- Draws the filled arc of a coin circle (bottom-to-top fill, 0.0–1.0).
-- Uses a polygon computed from the circle arc so no stencil is needed.
local function drawCoinFill(cx, cy, r, color, progress)
  if progress <= 0 then return end
  lg.setColor(color[1], color[2], color[3], 1)
  if progress >= 1 then
    lg.circle("fill", cx, cy, r)
    return
  end
  -- Arc from the right cut-point to the left cut-point through the bottom.
  -- sinCut = 1 - 2p maps [0,1] → [1,-1]; tStart/tEnd are circle angles at the cut y.
  local sinCut = 1 - 2 * progress
  local tStart = math.asin(sinCut)          -- right cut-point (Q1/Q4)
  local tEnd   = math.pi - tStart           -- left cut-point  (Q2/Q3)
  local arcLen = tEnd - tStart
  local N      = math.max(6, math.ceil(arcLen / (2 * math.pi) * 32))
  local verts  = {}
  for i = 0, N do
    local theta = tStart + arcLen * i / N
    verts[#verts + 1] = cx + r * math.cos(theta)
    verts[#verts + 1] = cy + r * math.sin(theta)
  end
  -- Polygon closes automatically from last point back to first (the chord).
  lg.polygon("fill", verts)
end

-- Draws one empire row at (x, y). state: "conquered" | "unlocked" | "locked".
-- Coin circle icon replaces the old colored square; conquered rows also show
-- a fill-animation and a "CoinName xN" count line.
local function drawEmpireRow(x, y, w, name, state)
  local iconCX = x + 4 + ICON_R   -- circle center x (same footprint as old square)
  local iconCY = y + ROW_H / 2    -- circle center y
  local textX  = x + ROW_H - 4    -- text starts right of the icon (unchanged)

  if state == "locked" then
    -- Black coin circle + dashed border; reveal nothing about the building.
    lg.setColor(0, 0, 0)
    lg.circle("fill", iconCX, iconCY, ICON_R)
    lg.setColor(INK[1], INK[2], INK[3], 0.30)
    lg.setLineWidth(1.5)
    local dash, gap = 8, 5
    local px = x
    while px < x + w do
      lg.line(px, y, min(px + dash, x + w), y)
      lg.line(px, y + ROW_H, min(px + dash, x + w), y + ROW_H)
      px = px + dash + gap
    end
    local py = y
    while py < y + ROW_H do
      lg.line(x, py, x, min(py + dash, y + ROW_H))
      lg.line(x + w, py, x + w, min(py + dash, y + ROW_H))
      py = py + dash + gap
    end
    return
  end

  local conquered = (state == "conquered")
  local coinDef   = HouseCoins.forHouse(name)

  -- Coin circle icon.
  if conquered and coinDef then
    local col      = coinDef.color
    local progress = Production.getProgress(name)
    drawCoinFill(iconCX, iconCY, ICON_R, col, progress)
    lg.setColor(col[1], col[2], col[3], 1)
    lg.setLineWidth(2)
    lg.circle("line", iconCX, iconCY, ICON_R)
  else
    -- Unlocked-unconquered: solid black circle.
    lg.setColor(0, 0, 0)
    lg.circle("fill", iconCX, iconCY, ICON_R)
  end

  -- Text: one or two lines depending on conquest.
  if conquered and coinDef then
    local coinId   = coinDef.id
    local count    = coinId and Inventory.count(coinId) or 0
    local totalH   = F_ROW:getHeight() + 2 + F_SUB:getHeight()
    local startY   = y + floor((ROW_H - totalH) / 2)
    lg.setFont(F_ROW)
    lg.setColor(INK[1], INK[2], INK[3])
    lg.print(name, textX, startY)
    lg.setFont(F_SUB)
    lg.setColor(INK[1], INK[2], INK[3], 0.75)
    lg.print(coinDef.name .. " x" .. count, textX, startY + F_ROW:getHeight() + 2)
  else
    -- Unlocked-unconquered: house name only, dimmed.
    lg.setFont(F_ROW)
    lg.setColor(0.45, 0.40, 0.32)
    lg.print(name, textX, y + floor((ROW_H - F_ROW:getHeight()) / 2))
  end
end

local function drawButton(x, y, w, h, label, mx, my)
  local hovered = mx >= x and mx <= x + w and my >= y and my <= y + h
  lg.setColor(hovered and 0.36 or 0.28, hovered and 0.62 or 0.50, hovered and 0.30 or 0.24)
  lg.rectangle("fill", x, y, w, h, 6, 6)
  lg.setColor(INK[1], INK[2], INK[3], 0.6)
  lg.setLineWidth(2)
  lg.rectangle("line", x, y, w, h, 6, 6)
  lg.setFont(F_BTN); lg.setColor(1, 1, 1)
  lg.print(label, x + floor((w - F_BTN:getWidth(label)) / 2),
           y + floor((h - F_BTN:getHeight()) / 2))
end

local function drawEmpirePanel(self, mx, my)
  -- Panel background (full window height).
  local panelH = lg.getHeight()
  lg.setColor(TAN[1], TAN[2], TAN[3])
  lg.rectangle("fill", PANEL_X, 0, PANEL_W, panelH)
  lg.setColor(INK[1], INK[2], INK[3], 0.4)
  lg.setLineWidth(2)
  lg.line(PANEL_X, 0, PANEL_X, panelH)

  -- Title.
  lg.setFont(F_TITLE); lg.setColor(0.16, 0.11, 0.05)
  lg.print("MY TURF", PANEL_X + 14, 12)

  -- Scrollable rows.
  local regY, regH = rowsRegion()
  lg.setScissor(PANEL_X, regY, PANEL_W, regH)
  for i, h in ipairs(houses) do
    local y = regY + (i - 1) * (ROW_H + ROW_GAP) - self.rowScroll
    local state
    if h.conquered then state = "conquered"
    elseif isUnlocked(i) then state = "unlocked"
    else state = "locked" end
    drawEmpireRow(PANEL_X + 12, y, PANEL_W - 24, h.name, state)
  end
  lg.setScissor()

  -- Buttons.
  local cx, cy, cw, ch = cardBtnRect()
  drawButton(cx, cy, cw, ch, "CARD COLLECTION", mx, my)
  local ox, oy, ow, oh = coinBtnRect()
  drawButton(ox, oy, ow, oh, "COIN COLLECTION", mx, my)
end

function Map:draw()
  ensureFonts()
  lg.setColor(0.92, 0.92, 0.92)
  lg.rectangle("fill", 0, 0, lg.getWidth(), lg.getHeight())

  -- Cul-de-sac patch.
  lg.setColor(0.42, 0.70, 0.32)
  lg.circle("fill", CUL_DE_SAC_CX, CUL_DE_SAC_CY, CUL_DE_SAC_R)
  lg.setColor(0.30, 0.55, 0.22)
  lg.setLineWidth(3)
  lg.circle("line", CUL_DE_SAC_CX, CUL_DE_SAC_CY, CUL_DE_SAC_R)

  lg.setColor(0.1, 0.1, 0.1)
  lg.printf("NEIGHBORHOOD", 0, 78, lg.getWidth() - PANEL_W, "center")

  -- Houses (unchanged positions / tint logic).
  local hw     = spriteHouse:getWidth()
  local hh     = spriteHouse:getHeight()
  local hScale = (HOUSE_RADIUS * 2) / math.max(hw, hh)
  local hox    = hw * 0.5
  local hoy    = hh * 0.5
  for i, h in ipairs(houses) do
    if h.conquered then
      lg.setColor(0.25, 0.75, 0.30, 1)
    elseif isUnlocked(i) then
      lg.setColor(1, 1, 1, 1)
    else
      lg.setColor(0.45, 0.45, 0.45, 0.7)
    end
    lg.draw(spriteHouse, h.x, h.y, 0, hScale, hScale, hox, hoy)
    lg.setColor(1, 1, 1)
    lg.setLineWidth(3)
    lg.circle("line", h.x, h.y, HOUSE_RADIUS)
    lg.printf(h.name, h.x - 80, h.y - 10, 160, "center")
    if not isUnlocked(i) then
      lg.printf("LOCKED", h.x - 80, h.y + 14, 160, "center")
    elseif h.conquered then
      lg.printf("CONQUERED", h.x - 80, h.y + 14, 160, "center")
    end
  end

  -- Candy display + empire panel on top of the map.
  drawCandyDisplay()
  local mx, my = love.mouse.getPosition()
  drawEmpirePanel(self, mx, my)

  -- Modals draw last (on top of everything).
  if self.coinModal then self.coinModal:draw() end
  if self.cardModal then self.cardModal:draw() end

  lg.setColor(1, 1, 1, 1)
end

-- ---------- Input ----------
local function inRect(x, y, rx, ry, rw, rh)
  return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

function Map:mousepressed(x, y, button)
  if button ~= 1 then return end

  -- Open modal eats all input first.
  if self.coinModal and self.coinModal:isOpen() then self.coinModal:mousepressed(x, y); return end
  if self.cardModal and self.cardModal:isOpen() then self.cardModal:mousepressed(x, y); return end

  -- Panel buttons.
  if inRect(x, y, cardBtnRect()) then
    if self.cardModal then self.cardModal:open() end
    return
  end
  if inRect(x, y, coinBtnRect()) then
    if self.coinModal then self.coinModal:open() end
    return
  end

  -- Clicks inside the panel area never reach the houses behind it.
  if x >= PANEL_X then return end

  -- House click (unchanged behavior).
  local i, h = houseAt(x, y)
  if not i then return end
  if not isUnlocked(i) then return end
  if h.conquered then return end
  Services.lastMapDeparture = love.timer.getTime()
  StateMachine.switch("game", h.name)
end

function Map:keypressed(k)
  if self.coinModal and self.coinModal:isOpen() then self.coinModal:keypressed(k); return end
  if self.cardModal and self.cardModal:isOpen() then self.cardModal:keypressed(k); return end
end

function Map:mousemoved(x, y)
  if self.coinModal and self.coinModal:isOpen() then self.coinModal:mousemoved(x, y); return end
end

function Map:wheelmoved(x, y)
  if self.coinModal and self.coinModal:isOpen() then self.coinModal:wheelmoved(x, y); return end
  if self.cardModal and self.cardModal:isOpen() then self.cardModal:wheelmoved(x, y); return end
  -- Empire panel rows.
  self.rowScroll = max(0, min(maxRowScroll(), (self.rowScroll or 0) - y * 30))
end

-- ---------- Conquest ----------
-- Called on a boss win (states/game/lifecycle.lua). Marks the house green AND
-- flips the conquest flag + grants 10 of that house's coin to the inventory.
function Map.markConquered(name)
  for _, h in ipairs(houses) do
    if h.name == name then
      h.conquered = true
      if Services.conqueredHouses then Services.conqueredHouses[name] = true end
      local coinId = HouseCoins.coinIdForHouse(name)
      if coinId then Inventory.add(coinId, 3) end
      return
    end
  end
end

-- ---------- Test hooks ----------
Map._houses     = houses
Map._isUnlocked = isUnlocked
function Map._reset()
  for _, h in ipairs(houses) do h.conquered = false end
  if Services.conqueredHouses then
    for k in pairs(Services.conqueredHouses) do Services.conqueredHouses[k] = false end
  end
  Production._reset()
end

return Map
