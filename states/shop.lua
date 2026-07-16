-- states/shop.lua
-- The Nerdy Kid's shop. Reached from the between-floor overlay ("VISIT SHOP").
-- Mouse-wheel scrolls the item area; the top/bottom bars are fixed.

local StateMachine = require("statemachine")
local C          = require("states.shop.config")
local L          = require("states.shop.layout")
local Inventory  = require("states.shop.inventory")
local Render     = require("states.shop.render")
local Collection = require("components.player.collection")
local CoinInv    = require("components.coins.inventory")   -- the player's real coin inventory

local lg  = love.graphics
local lm  = love.mouse
local max = math.max
local min = math.min

local SCROLL_SPEED = 40   -- pixels per wheel tick

local Shop = {}

function Shop:enter(prev, ctx)
  ctx = ctx or {}
  self.wallet = ctx.runMarbles or 0
  -- Where LEAVE returns to. If `resume` is set (shop reached from the event-card
  -- offer), leaving runs it to advance into the floor. Otherwise fall back to a
  -- runState overlay (default "between").
  self._resume         = ctx.resume
  self._returnRunState = ctx.returnRunState or "between"

  L.rebuild()
  self.cardSlots, self.coinSlots = Inventory.generate()
  L.layoutContent(#self.cardSlots, #self.coinSlots)

  self._flavorText = C.FLAVOR[math.random(1, #C.FLAVOR)]
  self.scrollY     = 0

  if not self._font then
    self._font      = lg.newFont(13)
    self._fontSmall = lg.newFont(10)
    self._fontBig   = lg.newFont(18)
  end

  self._hoverKind, self._hoverIdx = nil, nil
  self._mx, self._my = lm.getPosition()
  lm.setVisible(true)
end

function Shop:exit() lm.setVisible(true) end

-- Re-flow the bars, viewport, and centred rows to the new window size, then
-- re-clamp the scroll so it can't sit past the (possibly taller) content.
function Shop:resize(w, h)
  L.rebuild()
  if self.cardSlots and self.coinSlots then
    L.layoutContent(#self.cardSlots, #self.coinSlots)
  end
  self.scrollY = min(L.maxScroll(), max(0, self.scrollY or 0))
end

-- Translates screen y into content-space y for hit-testing.
local function toContentY(self, screenY)
  return screenY - L.topBarH + self.scrollY
end

-- Returns kind ("card"/"coin"), index, slot under (x, screenY), or nils.
-- All slot positions are content-space, so we convert screenY first.
local function slotAt(self, x, screenY)
  -- Ignore clicks outside the scrollable viewport.
  if screenY < L.topBarH or screenY > L.bottomBarY then
    return nil, nil, nil
  end
  local cy = toContentY(self, screenY)
  for i = 1, #self.cardSlots do
    local sx = L.cardSlotX(i)
    local sy = L.cardsRowY
    if x >= sx and x <= sx + C.CARD_W and cy >= sy and cy <= sy + C.CARD_H then
      return "card", i, self.cardSlots[i]
    end
  end
  for i = 1, #self.coinSlots do
    local sx = L.coinSlotX(i)
    local sy = L.coinsRowY
    if x >= sx and x <= sx + C.COIN_W and cy >= sy and cy <= sy + C.COIN_H then
      return "coin", i, self.coinSlots[i]
    end
  end
  return nil, nil, nil
end

local function tickSlots(slots, dt)
  for i = 1, #slots do
    local s = slots[i]
    if s.scaleTimer > 0 then
      s.scaleTimer = s.scaleTimer - dt
      local t = s.scaleTimer / 0.20
      s.scale = 1.0 + 0.10 * math.sin(t * math.pi)
    else
      s.scaleTimer = 0
      s.scale      = 1.0
    end
  end
end

function Shop:update(dt)
  self._mx, self._my = lm.getPosition()
  self._hoverKind, self._hoverIdx = slotAt(self, self._mx, self._my)
  tickSlots(self.cardSlots, dt)
  tickSlots(self.coinSlots, dt)
end

function Shop:draw() Render.draw(self) end

function Shop:wheelmoved(x, y)
  self.scrollY = min(L.maxScroll(), max(0, self.scrollY - y * SCROLL_SPEED))
end

function Shop:mousepressed(mx, my, button)
  if button ~= 1 then return end

  -- LEAVE button (fixed, not scrolled).
  if mx >= L.leaveX and mx <= L.leaveX + L.leaveW
     and my >= L.leaveY and my <= L.leaveY + L.leaveH then
    self:_leave()
    return
  end

  local kind, _, slot = slotAt(self, mx, my)
  if not slot or slot.sold then return end
  if self.wallet < slot.price then return end

  self.wallet     = self.wallet - slot.price
  slot.sold       = true
  slot.scale      = 1.0
  slot.scaleTimer = 0.20

  if kind == "card" then
    Collection.addCard(slot.def.id)
  else
    -- Coins go to the player's real inventory (shown in the pouch + on the map).
    CoinInv.add(slot.def.id, C.COIN_PACK)
  end
end

function Shop:keypressed(k)
  if k == "escape" then self:_leave() end
end

function Shop:_leave()
  local Lifecycle = require("states.game.lifecycle")
  Lifecycle.pendingShopReturn = {
    runMarbles = self.wallet,
    runState   = self._returnRunState,
    resume     = self._resume,
  }
  StateMachine.switch("game")
end

return Shop
