-- states/card_offer.lua
-- Pre-floor event-card offer. Three phases:
--   mystery  : card shown face-down; buttons are SKIP / TAKE IT (+ VISIT SHOP on floors 2+)
--   revealing: flip animation plays (no input)
--   revealed : card shown face-up; buttons are SKIP / TAKE IT (no shop)
--
-- TAKE IT in the mystery phase starts the reveal. After the reveal the player
-- sees the real card and can still SKIP it or confirm TAKE IT. Cards are only
-- collected in-run — there is no pre-run card-select screen.

local Render = require("states.card_offer.render")

local lg    = love.graphics
local lm    = love.mouse
local min   = math.min
local floor = math.floor

local FADE_DUR   = 0.20
local REVEAL_DUR = 0.45   -- total flip duration (two half-turns)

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

local BTN_H = 36

-- Buttons sit a fixed inset above the panel's bottom edge. Read live each build
-- (Render.PY/PH re-flow with the window) rather than caching at module load.
local function btnRowY() return Render.PY + Render.PH - 52 end

-- Mystery-phase buttons: SKIP / TAKE IT on floor 1; add VISIT SHOP on 2+.
local function buildMysteryButtons(floorNum)
  local BTN_Y = btnRowY()
  local b = {}
  if floorNum == 1 then
    local w, gap = 160, 12
    local x0 = Render.PX + floor((Render.PW - (w * 2 + gap)) * 0.5)
    b[1] = { id = "skip", label = "SKIP",    style = "muted", x = x0,           y = BTN_Y, w = w, h = BTN_H }
    b[2] = { id = "peek", label = "TAKE IT", style = "green", x = x0 + w + gap, y = BTN_Y, w = w, h = BTN_H }
  else
    local w, gap = 120, 12
    local x0 = Render.PX + floor((Render.PW - (w * 3 + gap * 2)) * 0.5)
    b[1] = { id = "skip", label = "SKIP BOTH",  style = "muted", x = x0,               y = BTN_Y, w = w, h = BTN_H }
    b[2] = { id = "shop", label = "VISIT SHOP", style = "gold",  x = x0 + (w + gap),   y = BTN_Y, w = w, h = BTN_H }
    b[3] = { id = "peek", label = "TAKE IT",    style = "green", x = x0 + (w+gap)*2,   y = BTN_Y, w = w, h = BTN_H }
  end
  return b
end

-- Revealed-phase buttons: always just SKIP / TAKE IT (no shop).
local function buildRevealedButtons()
  local BTN_Y = btnRowY()
  local w, gap = 160, 12
  local x0 = Render.PX + floor((Render.PW - (w * 2 + gap)) * 0.5)
  return {
    { id = "skip_reveal", label = "SKIP",    style = "muted", x = x0,           y = BTN_Y, w = w, h = BTN_H },
    { id = "take",        label = "TAKE IT", style = "green", x = x0 + w + gap, y = BTN_Y, w = w, h = BTN_H },
  }
end

-- Swap-phase buttons: one clickable row per current active card, plus a
-- "KEEP CURRENT" button (continue without adding the new card). Geometry is
-- shared with render.lua so the rows and their hit-boxes line up.
local function buildSwapButtons(n)
  local b = {}
  local rowX, rowW = Render.PX + 20, Render.PW - 40
  for i = 1, n do
    b[i] = { id = "swap" .. i, slot = i, x = rowX,
             y = Render.SWAP_TOP + (i - 1) * (Render.SWAP_ROW_H + Render.SWAP_GAP),
             w = rowW, h = Render.SWAP_ROW_H }
  end
  local kw, kh = 200, 34
  b[n + 1] = { id = "keep", label = "KEEP CURRENT", style = "muted",
               x = Render.PX + floor((Render.PW - kw) * 0.5),
               y = Render.SWAP_TOP + n * (Render.SWAP_ROW_H + Render.SWAP_GAP) + 8,
               w = kw, h = kh }
  return b
end

function Offer:enter(prev, context)
  self.ctx  = context or {}
  local fnum = self.ctx.floor or 1

  -- Centre the modal on the current window before any button geometry is built.
  Render.layout()

  local EventCards = require("data.event_cards")
  local picked     = EventCards.getRandom(1, {})
  self.card = picked[1]

  local pool   = (fnum == 1) and FLOOR1_COMMENTS or LATER_COMMENTS
  self.comment = pool[math.random(1, #pool)]

  self.phase       = "mystery"
  self.revealTimer = 0
  self.buttons     = buildMysteryButtons(fnum)
  self.hoverIdx    = nil
  self.fade        = 0

  if not self.fonts then
    self.fonts = {
      label   = lg.newFont(9),
      comment = lg.newFont(14),
      type    = lg.newFont(10),
      name    = lg.newFont(15),
      desc    = lg.newFont(10),
      flavor  = lg.newFont(10),
      btn     = lg.newFont(13),
      mystery = lg.newFont(56),
    }
  end

  lm.setVisible(true)
end

function Offer:exit() end

-- Re-centre the modal and rebuild the current phase's buttons for the new size.
function Offer:resize(w, h)
  Render.layout()
  local fnum = (self.ctx and self.ctx.floor) or 1
  if self.phase == "mystery" then
    self.buttons = buildMysteryButtons(fnum)
  elseif self.phase == "revealed" then
    self.buttons = buildRevealedButtons()
  elseif self.phase == "swap" then
    self.buttons = buildSwapButtons(self.swapCards and #self.swapCards or 3)
  end
end

function Offer:update(dt)
  -- Panel fade-in.
  if self.fade < 1 then
    self.fade = min(1, self.fade + dt / FADE_DUR)
  end

  -- Reveal animation.
  if self.phase == "revealing" then
    self.revealTimer = self.revealTimer + dt
    if self.revealTimer >= REVEAL_DUR then
      self.revealTimer = REVEAL_DUR
      self.phase   = "revealed"
      self.buttons = buildRevealedButtons()
    end
    return  -- no hover updates during flip
  end

  -- Hover detection.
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

local function storeActiveEventCard(key)
  local Game = require("states.game")
  Game.activeEventCard = key
  -- TODO: wire effectTag to gameplay when effect system is built
end

function Offer:mousepressed(x, y, button)
  if button ~= 1 or self.phase == "revealing" then return end
  for i = 1, #self.buttons do
    local b = self.buttons[i]
    if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
      self:_activate(b.id)
      return
    end
  end
end

-- Adds the revealed card to the active loadout (replacing slot `replaceIdx` if
-- given), logs it, and continues the floor transition.
function Offer:_accept(replaceIdx)
  local Cards = require("states.game.cards")
  if replaceIdx then
    Cards.replaceAt(replaceIdx, self.card)
  else
    Cards.addEvent(self.card)
  end
  storeActiveEventCard(self.card and self.card.key or nil)
  print("[EventCard] Accepted:", self.card and self.card.name,
        "|", self.card and self.card.effectTag)
  if self.ctx.onTakeIt then self.ctx.onTakeIt() end
end

function Offer:_activate(id)
  local ctx = self.ctx
  if id == "peek" then
    -- Start the reveal — don't call callbacks yet.
    self.phase       = "revealing"
    self.revealTimer = 0
    self.hoverIdx    = nil
    self.buttons     = {}
  elseif id == "take" then
    -- Post-reveal confirm. If the loadout is full (3), go to the swap step so
    -- the player chooses which card to replace; otherwise just add it.
    local Cards = require("states.game.cards")
    if Cards.count() < 3 then
      self:_accept(nil)
    else
      self.phase     = "swap"
      self.hoverIdx  = nil
      self.swapCards = Cards.activeDefs   -- the 3 current active cards (live ref)
      self.buttons   = buildSwapButtons(3)
    end
  elseif id == "swap1" or id == "swap2" or id == "swap3" then
    self:_accept(tonumber(id:sub(5)))     -- replace that slot with the new card
  elseif id == "keep" then
    -- Saw the card, decided not to add it. Continue without changing the loadout.
    print("[EventCard] Kept current cards")
    if ctx.onTakeIt then ctx.onTakeIt() end
  elseif id == "shop" then
    storeActiveEventCard(nil)
    print("[EventCard] Skipped — going to shop")
    if ctx.onShop then ctx.onShop() end
  else -- "skip" or "skip_reveal"
    storeActiveEventCard(nil)
    print("[EventCard] Skipped")
    if ctx.onSkip then ctx.onSkip() end
  end
end

return Offer
