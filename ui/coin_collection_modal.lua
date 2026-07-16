-- ui/coin_collection_modal.lua
-- A self-contained "COIN COLLECTION" modal overlay shown over the map. NOT a
-- state — states/map.lua owns it (creates it, calls update/draw, routes input to
-- it first while open). Built instance-style (open/close/onConfirm) so it can be
-- reused later as a pre-run loadout screen inside buildings.
--
-- NOTE: this is distinct from ui/coin_collection.lua, which is the in-run coin
-- POUCH (a 5-slot selection tray used by coins_select). This modal is the
-- READ-ONLY sibling: it shows every collectible coin grouped by type with each
-- owned coin's wear, but has no selection — display only. Both screens share the
-- grouped-row look + hover behaviour via ui/coin_group_view.lua.

local Object        = require("lib.classic")
local PlayerCoins   = require("data.player_coins")
local HouseCoins    = require("data.house_coins")
local Inventory     = require("components.coins.inventory")
local CoinGroupView = require("ui.coin_group_view")

local lg    = love.graphics
local floor = math.floor

local CoinCollectionModal = Object:extend()

-- SCREEN_W/H + panel origin PX/PY track the LIVE window (refreshed in
-- relayout()); the values here are just defaults until the modal lays out.
local SCREEN_W, SCREEN_H = 800, 600

local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local PANEL_BG = rgb(0xF5, 0xE6, 0xC8)
local INK      = rgb(0x2A, 0x1A, 0x0A)
local GREEN    = rgb(0x5A, 0x9E, 0x3A)

local PW, PH   = 560, 400
local PX, PY   = floor((SCREEN_W - PW) / 2), floor((SCREEN_H - PH) / 2)
local PAD      = 22
local TITLE_H  = 64   -- title band + the hover flavor line beneath it
local FOOTER_H = 56   -- reserved at the bottom for the CONFIRM button

-- Builds one display group per collectible coin (player coins + conquerable
-- house coins), reading each coin's per-instance wear from the inventory.
local function buildGroups()
  local defs = {}
  for i = 1, #PlayerCoins.coins do defs[#defs + 1] = PlayerCoins.coins[i] end
  for i = 1, #HouseCoins.coins  do defs[#defs + 1] = HouseCoins.coins[i]  end
  local groups = {}
  for i = 1, #defs do
    local def = defs[i]
    groups[i] = {
      name       = def.name,
      breakPoint = def.breakPoint,
      color      = def.color,
      id         = def.id,
      coins      = CoinGroupView.buildCoins(def.breakPoint, Inventory.wearList(def.id)),
    }
  end
  return groups
end

function CoinCollectionModal:new(opts)
  opts = opts or {}
  self.opened    = false
  self.onConfirm = opts.onConfirm
  self.view      = CoinGroupView()
  self.groups    = buildGroups()

  self.closeSize = 24
  self.confirmW, self.confirmH = 160, 36
  self:relayout()

  if not self.fonts then
    self.fonts = {
      title = lg.newFont(22),
      btn   = lg.newFont(14),
    }
  end
end

-- Re-centre the panel (module-level PX/PY), close button, and confirm button on
-- the live window size. Called on construct, open, and resize.
function CoinCollectionModal:relayout()
  SCREEN_W, SCREEN_H = lg.getWidth(), lg.getHeight()
  PX = floor((SCREEN_W - PW) / 2)
  PY = floor((SCREEN_H - PH) / 2)
  -- Close button (top-right corner of the panel).
  self.closeX = PX + PW - self.closeSize - 14
  self.closeY = PY + 14
  -- Confirm button (bottom center).
  self.confirmX = PX + floor((PW - self.confirmW) / 2)
  self.confirmY = PY + PH - FOOTER_H + floor((FOOTER_H - self.confirmH) / 2)
end

function CoinCollectionModal:resize(w, h) self:relayout() end

function CoinCollectionModal:open()
  self:relayout()   -- re-centre in case the window changed size while closed
  self.opened = true
  self.groups = buildGroups()   -- refresh counts (boss grants, shop buys)
  self.view:reset()
end
function CoinCollectionModal:close() self.opened = false end
function CoinCollectionModal:isOpen() return self.opened end
function CoinCollectionModal:update(dt) end

-- The scrollable group area + the flavor line position above it.
function CoinCollectionModal:_groupArea()
  return {
    x       = PX + PAD,
    y       = PY + TITLE_H,
    w       = PW - PAD * 2,
    h       = PH - TITLE_H - FOOTER_H,
    flavorX = PX,
    flavorY = PY + 40,
    flavorW = PW,
  }
end

function CoinCollectionModal:wheelmoved(x, y)
  if not self.opened then return end
  self.view:wheelmoved(y)
end

function CoinCollectionModal:mousemoved(x, y)
  if not self.opened then return end
  self.view:mousemoved(x, y)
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

  -- Grouped coin rows + hover (read-only; no selection).
  self.view:draw(self.groups, self:_groupArea())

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

-- Returns true if the click was consumed (always true while open). Read-only:
-- only the Close X and Confirm button respond — coins are not selectable here.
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
