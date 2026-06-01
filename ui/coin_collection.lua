-- ui/coin_collection.lua
-- The player's coin-pouch overlay: a parchment panel that lists every
-- player-ownable coin type grouped with the count owned. Display only — opened
-- from the coin select screen (states/game/coins_select.lua) so the player can
-- peek at their stash before committing to a floor. classic OOP (Object:extend).
--
-- API:
--   CoinCollection(inventory)      inventory = { {def=<coinDef>, count=N}, ... }
--   :open() / :close() / :isOpen()
--   :update(dt)
--   :draw()
--   :mousepressed(x, y) -> bool    true if it consumed the click (close X, etc.)
--   :keypressed(key)    -> bool    true if it handled the key (Escape closes)
--
-- TODO: replace with real player coin inventory when coin economy is wired up

local Object = require("lib.classic")

local lg    = love.graphics
local floor = math.floor
local min   = math.min

local CoinCollection = Object:extend()

local SCREEN_W, SCREEN_H = 800, 600

local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local PANEL_BG  = rgb(0xF5, 0xE6, 0xC8)   -- parchment tan (matches HUD sidebar)
local INK       = rgb(0x3A, 0x28, 0x12)   -- dark ink: border, X, title
local LABEL_COL = rgb(0x5A, 0x48, 0x30)   -- group labels
local EMPTY_COL = { 0.62, 0.58, 0.50 }    -- greyed "out of stock" circle

local ICON_R     = 15
local ICON_GAP   = 9
local MAX_ICONS  = 5     -- show at most this many icons; badge the count beyond
local GROUP_H    = 84    -- vertical space per group row
local TITLE_H    = 52

-- Lazy fonts (created once the window exists).
local F_TITLE, F_GROUP, F_BADGE
local function ensureFonts()
  if F_TITLE then return end
  F_TITLE = lg.newFont(20)
  F_GROUP = lg.newFont(12)
  F_BADGE = lg.newFont(11)
end

function CoinCollection:new(inventory)
  self.inventory = inventory or {}
  self.opened    = false
  self.scroll    = 0
  -- Panel: ~85% width, ~75% height, centered.
  self.w = floor(SCREEN_W * 0.85)
  self.h = floor(SCREEN_H * 0.75)
  self.x = floor((SCREEN_W - self.w) / 2)
  self.y = floor((SCREEN_H - self.h) / 2)
  -- Close button (top-right).
  self.closeSize = 24
  self.closeX    = self.x + self.w - self.closeSize - 16
  self.closeY    = self.y + 16
end

function CoinCollection:open()   self.opened = true; self.scroll = 0 end
function CoinCollection:close()  self.opened = false end
function CoinCollection:isOpen() return self.opened end
function CoinCollection:update(dt) end

-- Draws one coin-type group at (gx, gy). Label on top, then a row of icons.
local function drawGroup(entry, gx, gy)
  local def   = entry.def
  local count = entry.count or 0
  local name  = (def and def.name or "?"):upper()

  lg.setFont(F_GROUP)
  lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
  lg.print(name, gx, gy)

  local rowY = gy + 24 + ICON_R
  if count <= 0 then
    -- Owns the type but is out of stock: one greyed circle + "x0".
    local cx = gx + ICON_R
    lg.setColor(EMPTY_COL[1], EMPTY_COL[2], EMPTY_COL[3])
    lg.circle("fill", cx, rowY, ICON_R)
    lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(2)
    lg.circle("line", cx, rowY, ICON_R)
    lg.setFont(F_BADGE); lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
    lg.print("x0", cx + ICON_R + 8, rowY - 6)
    return
  end

  local shown = min(count, MAX_ICONS)
  local col   = (def and def.color) or { 0.8, 0.8, 0.8 }
  for i = 1, shown do
    local cx = gx + ICON_R + (i - 1) * (ICON_R * 2 + ICON_GAP)
    lg.setColor(col[1], col[2], col[3])
    lg.circle("fill", cx, rowY, ICON_R)
    lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(2)
    lg.circle("line", cx, rowY, ICON_R)
  end
  -- Count badge on the last icon when the player owns more than MAX_ICONS.
  if count > MAX_ICONS then
    local lastcx = gx + ICON_R + (shown - 1) * (ICON_R * 2 + ICON_GAP)
    local bx, by = lastcx + ICON_R * 0.7, rowY - ICON_R * 0.7
    lg.setColor(INK[1], INK[2], INK[3])
    lg.circle("fill", bx, by, 10)
    lg.setFont(F_BADGE)
    lg.setColor(1, 1, 1)
    local bs = "x" .. count
    lg.print(bs, bx - F_BADGE:getWidth(bs) / 2, by - 6)
  end
end

function CoinCollection:draw()
  if not self.opened then return end
  ensureFonts()

  -- Dim everything behind the panel.
  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", 0, 0, SCREEN_W, SCREEN_H)

  -- Parchment panel + chunky border.
  lg.setColor(PANEL_BG[1], PANEL_BG[2], PANEL_BG[3])
  lg.rectangle("fill", self.x, self.y, self.w, self.h, 12, 12)
  lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(3)
  lg.rectangle("line", self.x, self.y, self.w, self.h, 12, 12)

  -- Title.
  lg.setFont(F_TITLE)
  lg.setColor(INK[1], INK[2], INK[3])
  lg.print("YOUR COINS", self.x + 20, self.y + 15)

  -- Close X (top-right).
  local cs = self.closeSize
  lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(3)
  lg.line(self.closeX, self.closeY, self.closeX + cs, self.closeY + cs)
  lg.line(self.closeX + cs, self.closeY, self.closeX, self.closeY + cs)

  -- Groups: 2-column grid inside a clipped, scrollable content region.
  local pad      = 22
  local contentX = self.x + pad
  local contentY = self.y + TITLE_H
  local contentW = self.w - pad * 2
  local contentH = self.h - TITLE_H - pad
  local colW     = floor((contentW - pad) / 2)

  lg.setScissor(contentX, contentY, contentW, contentH)
  for i, entry in ipairs(self.inventory) do
    local colIdx = (i - 1) % 2
    local rowIdx = floor((i - 1) / 2)
    local gx = contentX + colIdx * (colW + pad)
    local gy = contentY + rowIdx * GROUP_H - self.scroll
    drawGroup(entry, gx, gy)
  end
  lg.setScissor()

  lg.setColor(1, 1, 1, 1)
end

-- Returns true if the click was consumed. The close X dismisses the overlay;
-- any other click inside the open overlay is swallowed so it never reaches the
-- screen underneath.
function CoinCollection:mousepressed(x, y)
  if not self.opened then return false end
  local cs = self.closeSize
  if x >= self.closeX - 6 and x <= self.closeX + cs + 6
     and y >= self.closeY - 6 and y <= self.closeY + cs + 6 then
    self:close()
    return true
  end
  return true
end

function CoinCollection:keypressed(key)
  if self.opened and key == "escape" then
    self:close()
    return true
  end
  return false
end

return CoinCollection
