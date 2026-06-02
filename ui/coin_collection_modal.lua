-- ui/coin_collection_modal.lua
-- A self-contained "COIN COLLECTION" modal overlay shown over the map. NOT a
-- state — states/map.lua owns it (creates it, calls update/draw, routes input to
-- it first while open). Built instance-style (open/close/onConfirm) so it can be
-- reused later as a pre-run loadout screen inside buildings.
--
-- NOTE: this is distinct from ui/coin_collection.lua, which is the in-run coin
-- POUCH (a 5-slot selection tray used by coins_select). This modal is a
-- view-only grid of every collectible coin with its owned count.

local Object      = require("lib.classic")
local PlayerCoins = require("data.player_coins")
local HouseCoins  = require("data.house_coins")
local Inventory   = require("components.coins.inventory")

local lg    = love.graphics
local floor = math.floor
local max   = math.max
local min   = math.min

local CoinCollectionModal = Object:extend()

local SCREEN_W, SCREEN_H = 800, 600

local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local PANEL_BG = rgb(0xF5, 0xE6, 0xC8)
local INK      = rgb(0x2A, 0x1A, 0x0A)
local GREEN    = rgb(0x5A, 0x9E, 0x3A)
local LABEL    = rgb(0x5A, 0x48, 0x30)

local PW, PH   = 560, 400
local PX, PY   = floor((SCREEN_W - PW) / 2), floor((SCREEN_H - PH) / 2)
local COLS     = 4
local SLOT     = 100
local SLOT_GAP = 14
local TITLE_H  = 50
local FOOTER_H = 56   -- reserved at the bottom for the CONFIRM button

function CoinCollectionModal:new(opts)
  opts = opts or {}
  self.opened    = false
  self.scroll    = 0
  self.onConfirm = opts.onConfirm

  -- Collectible coins = player coins + the conquerable house coins.
  self.coins = {}
  for i = 1, #PlayerCoins.coins do self.coins[#self.coins + 1] = PlayerCoins.coins[i] end
  for i = 1, #HouseCoins.coins  do self.coins[#self.coins + 1] = HouseCoins.coins[i]  end

  -- Close button (top-right corner of the panel).
  self.closeSize = 24
  self.closeX    = PX + PW - self.closeSize - 14
  self.closeY    = PY + 14

  -- Confirm button (bottom center).
  self.confirmW, self.confirmH = 160, 36
  self.confirmX = PX + floor((PW - self.confirmW) / 2)
  self.confirmY = PY + PH - FOOTER_H + floor((FOOTER_H - self.confirmH) / 2)

  if not self.fonts then
    self.fonts = {
      title = lg.newFont(22),
      name  = lg.newFont(10),
      badge = lg.newFont(11),
      btn   = lg.newFont(14),
    }
  end
end

function CoinCollectionModal:open()  self.opened = true; self.scroll = 0 end
function CoinCollectionModal:close() self.opened = false end
function CoinCollectionModal:isOpen() return self.opened end
function CoinCollectionModal:update(dt) end

-- Grid metrics shared by draw + scroll clamp.
function CoinCollectionModal:_gridArea()
  local gx = PX + floor((PW - (COLS * SLOT + (COLS - 1) * SLOT_GAP)) / 2)
  local gy = PY + TITLE_H
  local gh = PH - TITLE_H - FOOTER_H
  return gx, gy, gh
end

function CoinCollectionModal:_contentH()
  local rows = math.ceil(#self.coins / COLS)
  return rows * (SLOT + SLOT_GAP)
end

function CoinCollectionModal:_maxScroll()
  local _, _, gh = self:_gridArea()
  return max(0, self:_contentH() - gh)
end

function CoinCollectionModal:wheelmoved(x, y)
  if not self.opened then return end
  self.scroll = max(0, min(self:_maxScroll(), self.scroll - y * 30))
end

function CoinCollectionModal:draw()
  if not self.opened then return end

  -- Backdrop.
  lg.setColor(0, 0, 0, 0.60)
  lg.rectangle("fill", 0, 0, SCREEN_W, SCREEN_H)

  -- Panel.
  lg.setColor(PANEL_BG); lg.rectangle("fill", PX, PY, PW, PH, 10, 10)
  lg.setColor(INK); lg.setLineWidth(3); lg.rectangle("line", PX, PY, PW, PH, 10, 10)

  -- Title.
  lg.setFont(self.fonts.title); lg.setColor(INK)
  lg.print("COIN COLLECTION", PX + 20, PY + 12)

  -- Close X.
  local cs = self.closeSize
  lg.setLineWidth(3)
  lg.line(self.closeX, self.closeY, self.closeX + cs, self.closeY + cs)
  lg.line(self.closeX + cs, self.closeY, self.closeX, self.closeY + cs)

  -- Coin grid (clipped + scrolled).
  local gx, gy, gh = self:_gridArea()
  lg.setScissor(PX, gy, PW, gh)
  for i = 1, #self.coins do
    local def = self.coins[i]
    local col = (i - 1) % COLS
    local row = floor((i - 1) / COLS)
    local sx  = gx + col * (SLOT + SLOT_GAP)
    local sy  = gy + row * (SLOT + SLOT_GAP) - self.scroll

    -- Slot card.
    lg.setColor(1, 1, 1, 0.55)
    lg.rectangle("fill", sx, sy, SLOT, SLOT, 8, 8)
    lg.setColor(INK[1], INK[2], INK[3], 0.45); lg.setLineWidth(1.5)
    lg.rectangle("line", sx, sy, SLOT, SLOT, 8, 8)

    -- Coin disc (placeholder for sprite).
    local cc  = def.color or { 0.8, 0.8, 0.8 }
    local ccx = sx + SLOT * 0.5
    local ccy = sy + 34
    lg.setColor(cc[1], cc[2], cc[3]); lg.circle("fill", ccx, ccy, 22)
    lg.setColor(cc[1] * 0.55, cc[2] * 0.55, cc[3] * 0.55); lg.setLineWidth(2)
    lg.circle("line", ccx, ccy, 22)
    lg.setColor(1, 1, 1, 0.30); lg.circle("fill", ccx - 7, ccy - 7, 7)

    -- Name.
    lg.setFont(self.fonts.name); lg.setColor(LABEL)
    lg.printf(def.name or "?", sx + 2, sy + SLOT - 26, SLOT - 4, "center")

    -- Count badge (top-right).
    lg.setFont(self.fonts.badge); lg.setColor(INK)
    local badge = "x" .. Inventory.count(def.id)
    lg.print(badge, sx + SLOT - self.fonts.badge:getWidth(badge) - 6, sy + 5)
  end
  lg.setScissor()

  -- Confirm button.
  lg.setColor(GREEN)
  lg.rectangle("fill", self.confirmX, self.confirmY, self.confirmW, self.confirmH, 6, 6)
  lg.setColor(INK); lg.setLineWidth(2)
  lg.rectangle("line", self.confirmX, self.confirmY, self.confirmW, self.confirmH, 6, 6)
  lg.setFont(self.fonts.btn); lg.setColor(1, 1, 1)
  local bl = "CONFIRM"
  lg.print(bl, self.confirmX + floor((self.confirmW - self.fonts.btn:getWidth(bl)) / 2),
           self.confirmY + floor((self.confirmH - self.fonts.btn:getHeight()) / 2))

  lg.setColor(1, 1, 1, 1)
end

-- Returns true if the click was consumed (always true while open).
function CoinCollectionModal:mousepressed(x, y)
  if not self.opened then return false end
  local cs = self.closeSize
  if x >= self.closeX - 6 and x <= self.closeX + cs + 6
     and y >= self.closeY - 6 and y <= self.closeY + cs + 6 then
    self:close(); return true
  end
  if x >= self.confirmX and x <= self.confirmX + self.confirmW
     and y >= self.confirmY and y <= self.confirmY + self.confirmH then
    print("loadout confirmed")
    if self.onConfirm then self.onConfirm() end
    self:close(); return true
  end
  return true   -- swallow every click while open
end

function CoinCollectionModal:keypressed(k)
  if self.opened and k == "escape" then self:close(); return true end
  return false
end

return CoinCollectionModal
