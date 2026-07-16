-- ui/card_collection.lua
-- A view-only "CARD COLLECTION" modal overlay shown over the map. Mirrors
-- ui/coin_collection_modal.lua (open/close/backdrop/input rules) but renders the
-- cards as banner rows using the existing ui/card.lua widget — the same visual
-- style as the active-cards panel in the game HUD sidebar.

local Object   = require("lib.classic")
local Card     = require("ui.card")
local CardData = require("data.cards")

local lg    = love.graphics
local floor = math.floor
local max   = math.max
local min   = math.min

local CardCollection = Object:extend()

-- SCREEN_W/H + panel origin PX/PY track the LIVE window (refreshed in
-- relayout()); the values here are just defaults until the modal lays out.
local SCREEN_W, SCREEN_H = 800, 600

local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local PANEL_BG = rgb(0xF5, 0xE6, 0xC8)
local INK      = rgb(0x2A, 0x1A, 0x0A)

local PW, PH  = 560, 400
local PX, PY  = floor((SCREEN_W - PW) / 2), floor((SCREEN_H - PH) / 2)
local TITLE_H = 50
local ROW_GAP = 8
local CARD_W  = PW - 60

function CardCollection:new(opts)
  opts = opts or {}
  self.opened = false
  self.scroll = 0

  -- Build a Card widget per card definition (def.text -> description).
  self.cards = {}
  for i = 1, #CardData.cards do
    local def = CardData.cards[i]
    self.cards[i] = Card({
      rank        = def.rank,
      suit        = def.suit,
      name        = def.name,
      description = def.text,
      cardType    = def.cardType or "bicycle",
      width       = CARD_W,
    })
  end

  self.closeSize = 24
  self:relayout()

  if not self.fonts then
    self.fonts = { title = lg.newFont(22) }
  end
end

-- Re-centre the panel (module-level PX/PY) + close button on the live window.
function CardCollection:relayout()
  SCREEN_W, SCREEN_H = lg.getWidth(), lg.getHeight()
  PX = floor((SCREEN_W - PW) / 2)
  PY = floor((SCREEN_H - PH) / 2)
  self.closeX = PX + PW - self.closeSize - 14
  self.closeY = PY + 14
end

function CardCollection:resize(w, h) self:relayout() end

function CardCollection:open()  self:relayout(); self.opened = true; self.scroll = 0 end
function CardCollection:close() self.opened = false end
function CardCollection:isOpen() return self.opened end
function CardCollection:update(dt) end

function CardCollection:_listArea()
  return PX + 30, PY + TITLE_H, PH - TITLE_H - 16
end

function CardCollection:_contentH()
  local rowH = (self.cards[1] and self.cards[1]:getHeight() or 58) + ROW_GAP
  return #self.cards * rowH
end

function CardCollection:_maxScroll()
  local _, _, lh = self:_listArea()
  return max(0, self:_contentH() - lh)
end

function CardCollection:wheelmoved(x, y)
  if not self.opened then return end
  self.scroll = max(0, min(self:_maxScroll(), self.scroll - y * 30))
end

function CardCollection:draw()
  if not self.opened then return end

  lg.setColor(0, 0, 0, 0.60)
  lg.rectangle("fill", 0, 0, SCREEN_W, SCREEN_H)

  lg.setColor(PANEL_BG); lg.rectangle("fill", PX, PY, PW, PH, 10, 10)
  lg.setColor(INK); lg.setLineWidth(3); lg.rectangle("line", PX, PY, PW, PH, 10, 10)

  lg.setFont(self.fonts.title); lg.setColor(INK)
  lg.print("CARD COLLECTION", PX + 20, PY + 12)

  local cs = self.closeSize
  lg.setLineWidth(3)
  lg.line(self.closeX, self.closeY, self.closeX + cs, self.closeY + cs)
  lg.line(self.closeX + cs, self.closeY, self.closeX, self.closeY + cs)

  -- Card rows (clipped + scrolled — ready for future scrolling, harmless now).
  local lx, ly, lh = self:_listArea()
  local rowH = (self.cards[1] and self.cards[1]:getHeight() or 58) + ROW_GAP
  lg.setScissor(PX, ly, PW, lh)
  for i = 1, #self.cards do
    local y = ly + (i - 1) * rowH - self.scroll
    self.cards[i]:draw(lx, y)
  end
  lg.setScissor()

  lg.setColor(1, 1, 1, 1)
end

function CardCollection:mousepressed(x, y)
  if not self.opened then return false end
  local cs = self.closeSize
  if x >= self.closeX - 6 and x <= self.closeX + cs + 6
     and y >= self.closeY - 6 and y <= self.closeY + cs + 6 then
    self:close(); return true
  end
  return true   -- swallow every click while open
end

function CardCollection:keypressed(k)
  if self.opened and k == "escape" then self:close(); return true end
  return false
end

return CardCollection
