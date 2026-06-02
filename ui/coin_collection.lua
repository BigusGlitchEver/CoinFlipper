-- ui/coin_collection.lua
-- The player's coin-pouch overlay: lists every player-ownable coin type and
-- lets the player click up to 5 coins into a selection tray. Clicking a tray
-- slot returns the coin to the grid. The tray persists across open/close so
-- the player can review the board, reopen, and adjust without losing picks.
-- classic OOP (Object:extend); owned by states/game/coins_select.lua.
--
-- API:
--   CoinCollection(inventory)   inventory = { {def=coinDef, count=N}, ... }
--   :open() / :close() / :isOpen()
--   :update(dt)
--   :draw()
--   :mousepressed(x, y) -> bool
--   :keypressed(key)    -> bool
--   :getSelectedCoins() -> ordered list of {def=...} (the tray contents)
--
-- TODO: replace with real player coin inventory when coin economy is wired up

local Object = require("lib.classic")

local lg    = love.graphics
local floor = math.floor
local min   = math.min
local max   = math.max

local CoinCollection = Object:extend()

local SCREEN_W, SCREEN_H = 800, 600

local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local PANEL_BG   = rgb(0xF5, 0xE6, 0xC8)   -- parchment tan
local INK        = rgb(0x3A, 0x28, 0x12)   -- dark ink: border, X, title
local LABEL_COL  = rgb(0x5A, 0x48, 0x30)   -- group + dot labels
local EMPTY_COL  = { 0.62, 0.58, 0.50 }    -- greyed out-of-stock circle
local SLOT_DASH  = rgb(0x8A, 0x7A, 0x60)   -- empty tray slot dashed border
local DOT_FILL   = rgb(0x2A, 0x1A, 0x0A)   -- filled durability dot (dark ink)

local ICON_R    = 15
local ICON_GAP  = 9
local MAX_ICONS = 5      -- icons shown before a count badge replaces extras
local GROUP_H   = 84     -- vertical space per coin-type group row
local TITLE_H   = 52
local TRAY_H    = 110    -- space reserved at panel bottom for the selection tray
local MAX_TRAY  = 5      -- maximum coins in the selection tray
local DOT_R     = 4      -- durability dot radius
local DOT_GAP   = 4      -- gap between dots

-- Lazy fonts (created once the window exists).
local F_TITLE, F_GROUP, F_BADGE, F_DOT
local function ensureFonts()
  if F_TITLE then return end
  F_TITLE = lg.newFont(20)
  F_GROUP = lg.newFont(12)
  F_BADGE = lg.newFont(11)
  F_DOT   = lg.newFont(11)
end

-- ---------- Constructor ----------

function CoinCollection:new(inventory)
  self.inventory = inventory or {}
  self.opened    = false
  self.scroll    = 0

  -- Panel: ~85% wide, ~75% tall, centered.
  self.w = floor(SCREEN_W * 0.85)
  self.h = floor(SCREEN_H * 0.75)
  self.x = floor((SCREEN_W - self.w) / 2)
  self.y = floor((SCREEN_H - self.h) / 2)

  -- Close button (top-right).
  self.closeSize = 24
  self.closeX    = self.x + self.w - self.closeSize - 16
  self.closeY    = self.y + 16

  -- available[i] mirrors inventory[i].count minus how many of that type are
  -- in the tray. Rebuilt from the tray state each time the overlay opens.
  self.available = {}
  for i = 1, #self.inventory do
    self.available[i] = self.inventory[i].count or 0
  end

  -- Tray: ordered array of {def=coinDef} (up to MAX_TRAY). Persists across
  -- open/close so the player's picks survive checking the board.
  self.tray = {}

  -- Hit boxes rebuilt each draw frame: {cx, cy, groupIdx} for every clickable
  -- grid circle that is currently visible.
  self.hitBoxes = {}

  -- Tray slot center positions (static after construction).
  local slotSpan = MAX_TRAY * (ICON_R * 2) + (MAX_TRAY - 1) * ICON_GAP
  local sx0      = self.x + floor((self.w - slotSpan) * 0.5) + ICON_R
  local sy       = self.y + self.h - TRAY_H + floor(TRAY_H * 0.4)
  self.traySlots = {}
  for i = 1, MAX_TRAY do
    self.traySlots[i] = { cx = sx0 + (i - 1) * (ICON_R * 2 + ICON_GAP), cy = sy }
  end
end

-- ---------- Lifecycle ----------

function CoinCollection:open()
  self.opened = true
  self.scroll = 0
  -- Recalculate available from the tray so the grid reflects prior picks.
  for i = 1, #self.inventory do
    self.available[i] = self.inventory[i].count or 0
  end
  for _, slot in ipairs(self.tray) do
    for i, entry in ipairs(self.inventory) do
      if entry.def == slot.def then
        self.available[i] = max(0, self.available[i] - 1)
        break
      end
    end
  end
end

function CoinCollection:close()  self.opened = false end
function CoinCollection:isOpen() return self.opened end
function CoinCollection:update(dt) end

-- Total height of all coin-type rows in content space.
function CoinCollection:_totalContentH()
  local rows = math.ceil(#self.inventory / 2)
  return rows * GROUP_H
end

-- Mouse-wheel scroll (y > 0 = scroll up).
local SCROLL_SPEED = 30
function CoinCollection:wheelmoved(x, y)
  if not self.opened then return false end
  local pad      = 22
  local contentH = self.h - TITLE_H - TRAY_H - 4
  local maxS     = math.max(0, self:_totalContentH() - contentH)
  self.scroll    = math.max(0, math.min(maxS, self.scroll - y * SCROLL_SPEED))
  return true
end

-- ---------- Selection helpers ----------

function CoinCollection:_addToTray(groupIdx)
  if #self.tray >= MAX_TRAY then return end
  if self.available[groupIdx] <= 0 then return end
  self.available[groupIdx] = self.available[groupIdx] - 1
  self.tray[#self.tray + 1] = { def = self.inventory[groupIdx].def }
end

function CoinCollection:_removeFromTray(slotIdx)
  local slot = self.tray[slotIdx]
  if not slot then return end
  for i, entry in ipairs(self.inventory) do
    if entry.def == slot.def then
      self.available[i] = self.available[i] + 1
      break
    end
  end
  table.remove(self.tray, slotIdx)
end

function CoinCollection:getSelectedCoins()
  local out = {}
  for i, slot in ipairs(self.tray) do out[i] = slot end
  return out
end

-- ---------- Draw helpers ----------

-- Draws one coin-type group, records hit boxes for clickable circles.
function CoinCollection:_drawGroup(entry, avail, groupIdx, gx, gy, clipY, clipH)
  local def  = entry.def
  local name = (def and def.name or "?"):upper()
  lg.setFont(F_GROUP)
  lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
  lg.print(name, gx, gy)

  local rowY = gy + 24 + ICON_R
  if avail <= 0 then
    local cx = gx + ICON_R
    lg.setColor(EMPTY_COL[1], EMPTY_COL[2], EMPTY_COL[3])
    lg.circle("fill", cx, rowY, ICON_R)
    lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(2)
    lg.circle("line", cx, rowY, ICON_R)
    lg.setFont(F_BADGE); lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
    lg.print("x0", cx + ICON_R + 8, rowY - 6)
    return
  end

  local shown = min(avail, MAX_ICONS)
  local col   = (def and def.color) or { 0.8, 0.8, 0.8 }
  for i = 1, shown do
    local cx = gx + ICON_R + (i - 1) * (ICON_R * 2 + ICON_GAP)
    lg.setColor(col[1], col[2], col[3])
    lg.circle("fill", cx, rowY, ICON_R)
    lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(2)
    lg.circle("line", cx, rowY, ICON_R)
    -- Every visible circle is clickable — clicking any one adds a coin.
    if rowY >= clipY and rowY <= clipY + clipH then
      self.hitBoxes[#self.hitBoxes + 1] = { cx = cx, cy = rowY, groupIdx = groupIdx }
    end
  end
  if avail > MAX_ICONS then
    local lastcx = gx + ICON_R + (shown - 1) * (ICON_R * 2 + ICON_GAP)
    local bx = lastcx + ICON_R * 0.7
    local by = rowY  - ICON_R * 0.7
    lg.setColor(INK[1], INK[2], INK[3])
    lg.circle("fill", bx, by, 10)
    lg.setFont(F_BADGE); lg.setColor(1, 1, 1)
    local bs = "x" .. avail
    lg.print(bs, bx - F_BADGE:getWidth(bs) / 2, by - 6)
  end
end

-- Draws the 5-slot tray row at the bottom of the panel.
function CoinCollection:_drawTray()
  local sep = self.y + self.h - TRAY_H
  lg.setColor(INK[1], INK[2], INK[3], 0.25); lg.setLineWidth(1)
  lg.line(self.x + 16, sep, self.x + self.w - 16, sep)

  for i = 1, MAX_TRAY do
    local s  = self.traySlots[i]
    local cx, cy = s.cx, s.cy
    local slot = self.tray[i]
    if slot then
      -- Filled slot: coin circle.
      local col = (slot.def and slot.def.color) or { 0.8, 0.8, 0.8 }
      lg.setColor(col[1], col[2], col[3])
      lg.circle("fill", cx, cy, ICON_R)
      lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(2)
      lg.circle("line", cx, cy, ICON_R)
      -- Durability dot row below the coin.
      local bp = slot.def and slot.def.breakPoint
      local dotBaseY = cy + ICON_R + 8
      if not bp then
        -- No break point (Basic): show ∞ symbol.
        lg.setFont(F_DOT); lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
        local inf = "\xe2\x88\x9e"  -- UTF-8 infinity
        lg.print(inf, cx - F_DOT:getWidth(inf) * 0.5, dotBaseY - 5)
      else
        local dotSpan = bp * (DOT_R * 2) + (bp - 1) * DOT_GAP
        local dx0     = cx - floor(dotSpan * 0.5) + DOT_R
        for d = 1, bp do
          local dcx = dx0 + (d - 1) * (DOT_R * 2 + DOT_GAP)
          lg.setColor(DOT_FILL[1], DOT_FILL[2], DOT_FILL[3])
          lg.circle("fill", dcx, dotBaseY, DOT_R)
        end
      end
    else
      -- Empty slot: dashed circle outline.
      lg.setColor(SLOT_DASH[1], SLOT_DASH[2], SLOT_DASH[3])
      lg.setLineWidth(1.5)
      -- Approximate dashed by drawing small arc segments.
      local segs = 10
      for d = 0, segs - 1 do
        if d % 2 == 0 then
          local a0 = (d / segs) * math.pi * 2
          local a1 = ((d + 0.7) / segs) * math.pi * 2
          lg.arc("line", "open", cx, cy, ICON_R, a0, a1)
        end
      end
    end
  end
end

-- ---------- Main draw ----------

function CoinCollection:draw()
  if not self.opened then return end
  ensureFonts()
  self.hitBoxes = {}

  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", 0, 0, SCREEN_W, SCREEN_H)

  -- Panel.
  lg.setColor(PANEL_BG[1], PANEL_BG[2], PANEL_BG[3])
  lg.rectangle("fill", self.x, self.y, self.w, self.h, 12, 12)
  lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(3)
  lg.rectangle("line", self.x, self.y, self.w, self.h, 12, 12)

  -- Title + close X.
  lg.setFont(F_TITLE); lg.setColor(INK[1], INK[2], INK[3])
  lg.print("YOUR COINS", self.x + 20, self.y + 15)
  local cs = self.closeSize
  lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(3)
  lg.line(self.closeX, self.closeY, self.closeX + cs, self.closeY + cs)
  lg.line(self.closeX + cs, self.closeY, self.closeX, self.closeY + cs)

  -- Scrollable content region (clipped above the tray).
  local pad      = 22
  local contentX = self.x + pad
  local contentY = self.y + TITLE_H
  local contentW = self.w - pad * 2
  local contentH = self.h - TITLE_H - TRAY_H - 4
  local colW     = floor((contentW - pad) / 2)

  lg.setScissor(contentX, contentY, contentW, contentH)
  for i, entry in ipairs(self.inventory) do
    local colIdx = (i - 1) % 2
    local rowIdx = floor((i - 1) / 2)
    local gx = contentX + colIdx * (colW + pad)
    local gy = contentY + rowIdx * GROUP_H - self.scroll
    self:_drawGroup(entry, self.available[i], i, gx, gy, contentY, contentH)
  end
  lg.setScissor()

  -- Scrollbar (only when content overflows).
  local contentH = self.h - TITLE_H - TRAY_H - 4
  local totalH   = self:_totalContentH()
  if totalH > contentH then
    local trackX = self.x + self.w - 10
    local trackY = self.y + TITLE_H
    local trackH = contentH
    local maxS   = totalH - contentH
    local thumbH = math.max(20, trackH * (contentH / totalH))
    local thumbY = trackY + (self.scroll / maxS) * (trackH - thumbH)
    lg.setColor(INK[1], INK[2], INK[3], 0.15)
    lg.rectangle("fill", trackX, trackY, 5, trackH, 2, 2)
    lg.setColor(INK[1], INK[2], INK[3], 0.50)
    lg.rectangle("fill", trackX, thumbY, 5, thumbH, 2, 2)
  end

  self:_drawTray()
  lg.setColor(1, 1, 1, 1)
end

-- ---------- Input ----------

function CoinCollection:mousepressed(x, y)
  if not self.opened then return false end

  -- Close X.
  local cs = self.closeSize
  if x >= self.closeX - 6 and x <= self.closeX + cs + 6
     and y >= self.closeY - 6 and y <= self.closeY + cs + 6 then
    self:close(); return true
  end

  -- Tray slots: click removes that coin and returns it to the grid.
  for i = 1, #self.tray do
    local s = self.traySlots[i]
    local dx, dy = x - s.cx, y - s.cy
    if dx*dx + dy*dy <= (ICON_R + 6)^2 then
      self:_removeFromTray(i)
      return true
    end
  end

  -- Grid circles: click adds the coin to the tray.
  for _, hb in ipairs(self.hitBoxes) do
    local dx, dy = x - hb.cx, y - hb.cy
    if dx*dx + dy*dy <= (ICON_R + 4)^2 then
      self:_addToTray(hb.groupIdx)
      return true
    end
  end

  return true   -- swallow all clicks inside the open panel
end

function CoinCollection:keypressed(key)
  if self.opened and key == "escape" then
    self:close(); return true
  end
  return false
end

return CoinCollection
