-- states/card_offer.lua
-- Pre-floor event-card offer. A full standalone state (registered in main.lua
-- as "card_offer"). It shows ONE randomly drawn event card and lets the player
-- TAKE IT, SKIP, or — on floors 2/3/boss — VISIT SHOP instead.
--
-- Entered via StateMachine.switch("card_offer", context) where context is:
--   floor    : 1 | 2 | 3 | 4  (4 = boss)   — picks button set + comment pool
--   onTakeIt : fn() called when the card is accepted
--   onShop   : fn() called when VISIT SHOP is clicked (nil on floor 1)
--   onSkip   : fn() called when the card is declined
-- The callbacks own the actual floor transition; this screen only decides which
-- one fires. Accepting stores the card key on the game state for later wiring.

local Render = require("states.card_offer.render")

local lg  = love.graphics
local lm  = love.mouse
local min = math.min
local floor = math.floor

local FADE_DUR = 0.2

-- Nerdy Kid comment pools.
local FLOOR1_COMMENTS = {
  "you survived zero floors. here's a card. congrats.",
  "good enough, i guess. take this.",
  "starting already? fine. one card.",
  "you want a prize just for showing up? okay. here.",
  "not bad. for someone who hasn't done anything yet.",
  "take it or don't. i'll be here either way.",
  "first floor. big moment. have a card, champ.",
}
local LATER_COMMENTS = {
  "card or shop. choose wisely. or don't. i don't care.",
  "got a card. got a shop. one at a time, kid.",
  "take the card, hit the shop, or just go. up to you.",
  "limited time offer. also limited patience.",
  "card's free. shop costs. that's basically all the info you need.",
  "you look like you need both. pick one.",
  "two options. one good choice. good luck figuring out which.",
}

local Offer = {}

-- Button row geometry, derived from the panel rect in render.lua.
local BTN_Y = Render.PY + Render.PH - 52
local BTN_H = 36

-- Builds the button list for the given floor. Two buttons on floor 1, three
-- otherwise. Each: { id, label, style, x, y, w, h }.
local function buildButtons(self, floorNum)
  local b = {}
  if floorNum == 1 then
    local w, gap = 160, 12
    local total  = w * 2 + gap
    local x0     = Render.PX + floor((Render.PW - total) * 0.5)
    b[1] = { id = "skip",   label = "SKIP",    style = "muted", x = x0,            y = BTN_Y, w = w, h = BTN_H }
    b[2] = { id = "take",   label = "TAKE IT", style = "green", x = x0 + w + gap,  y = BTN_Y, w = w, h = BTN_H }
  else
    local w, gap = 120, 12
    local total  = w * 3 + gap * 2
    local x0     = Render.PX + floor((Render.PW - total) * 0.5)
    b[1] = { id = "skip", label = "SKIP BOTH",  style = "muted", x = x0,                   y = BTN_Y, w = w, h = BTN_H }
    b[2] = { id = "shop", label = "VISIT SHOP", style = "gold",  x = x0 + (w + gap),       y = BTN_Y, w = w, h = BTN_H }
    b[3] = { id = "take", label = "TAKE IT",    style = "green", x = x0 + (w + gap) * 2,   y = BTN_Y, w = w, h = BTN_H }
  end
  return b
end

function Offer:enter(prev, context)
  self.ctx   = context or {}
  local fnum = self.ctx.floor or 1

  -- Draw one card for this offer.
  local EventCards = require("data.event_cards")
  local picked     = EventCards.getRandom(1, {})
  self.card        = picked[1]

  -- Comment from the appropriate pool.
  local pool   = (fnum == 1) and FLOOR1_COMMENTS or LATER_COMMENTS
  self.comment = pool[math.random(1, #pool)]

  self.buttons  = buildButtons(self, fnum)
  self.hoverIdx = nil
  self.fade     = 0

  -- Fonts: created once (window exists by now).
  if not self.fonts then
    self.fonts = {
      label   = lg.newFont(9),
      comment = lg.newFont(14),
      type    = lg.newFont(10),
      name    = lg.newFont(15),
      desc    = lg.newFont(10),
      flavor  = lg.newFont(10),
      btn     = lg.newFont(13),
      mystery = lg.newFont(56),   -- big "?" on the face-down card
    }
  end

  lm.setVisible(true)
end

function Offer:exit() end

function Offer:update(dt)
  if self.fade < 1 then
    self.fade = min(1, self.fade + dt / FADE_DUR)
  end
  local mx, my = lm.getPosition()
  self.hoverIdx = nil
  for i = 1, #self.buttons do
    local b = self.buttons[i]
    if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
      self.hoverIdx = i
      break
    end
  end
end

function Offer:draw() Render.draw(self) end

-- Stores the accepted card key on the game state so later wiring can read it.
local function storeActiveEventCard(key)
  local Game = require("states.game")
  Game.activeEventCard = key
  -- TODO: wire effectTag to gameplay when effect system is built
end

function Offer:mousepressed(x, y, button)
  if button ~= 1 then return end
  for i = 1, #self.buttons do
    local b = self.buttons[i]
    if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
      self:_activate(b.id)
      return
    end
  end
end

function Offer:_activate(id)
  local ctx = self.ctx
  if id == "take" then
    storeActiveEventCard(self.card and self.card.key or nil)
    print("[EventCard] Accepted:", self.card and self.card.name, "|",
          self.card and self.card.effectTag)
    if ctx.onTakeIt then ctx.onTakeIt() end
  elseif id == "shop" then
    storeActiveEventCard(nil)
    print("[EventCard] Skipped — going to shop")
    if ctx.onShop then ctx.onShop() end
  else -- "skip"
    storeActiveEventCard(nil)
    print("[EventCard] Skipped")
    if ctx.onSkip then ctx.onSkip() end
  end
end

return Offer
