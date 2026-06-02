-- states/card_offer/render.lua
-- All drawing for the pre-floor event-card offer. Reads fields set by
-- states/card_offer.lua (card, comment, buttons, fade, hoverIdx, fonts); never
-- mutates state. Suit/type styling is done with primitives + color, no assets.

local lg    = love.graphics
local floor = math.floor

local M = {}

-- ---------- Geometry (fixed 800×600) ----------
local PW, PH = 440, 370
local PX, PY = floor((800 - PW) * 0.5), floor((600 - PH) * 0.5)
M.PX, M.PY, M.PW, M.PH = PX, PY, PW, PH

local CW, CH = 165, 215
local CX = PX + floor((PW - CW) * 0.5)
local CY = PY + 56
M.CX, M.CY, M.CW, M.CH = CX, CY, CW, CH

-- ---------- Palette ----------
local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local PANEL_BG = rgb(0xF5, 0xE6, 0xC8)
local INK      = rgb(0x2A, 0x1A, 0x0A)
local GREEN    = rgb(0x5A, 0x9E, 0x3A)
local GOLD_BD  = rgb(0xC8, 0xA8, 0x50)
local HILITE   = rgb(0xF5, 0xCC, 0x1A)
local WHITE    = { 1, 1, 1 }

-- Card border color by type.
local TYPE_COLOR = {
  boost  = rgb(0x3A, 0x7A, 0x3A),
  gamble = rgb(0x9A, 0x7A, 0x10),
  chaos  = rgb(0x6A, 0x2A, 0x8A),
  curse  = rgb(0x7A, 0x1A, 0x1A),
}

local function col(t, a) lg.setColor(t[1], t[2], t[3], a or 1) end

-- ---------- The event card ----------
local function drawCard(card, fonts, a)
  local tc = TYPE_COLOR[card.type] or INK

  -- White base + a faint type-colored wash + the type border.
  col(WHITE, a)
  lg.rectangle("fill", CX, CY, CW, CH, 6, 6)
  lg.setColor(tc[1], tc[2], tc[3], 0.12 * a)
  lg.rectangle("fill", CX, CY, CW, CH, 6, 6)
  lg.setColor(tc[1], tc[2], tc[3], a)
  lg.setLineWidth(3)
  lg.rectangle("line", CX, CY, CW, CH, 6, 6)

  local pad = 8
  local tx, tw = CX + pad, CW - pad * 2

  -- Type label.
  lg.setFont(fonts.type)
  lg.setColor(tc[1], tc[2], tc[3], a)
  lg.printf(string.upper(card.type or ""), tx, CY + 7, tw, "center")

  -- Name.
  lg.setFont(fonts.name)
  col(INK, a)
  lg.printf(card.name or "?", tx, CY + 22, tw, "center")

  -- Divider.
  lg.setColor(tc[1], tc[2], tc[3], 0.5 * a)
  lg.setLineWidth(1)
  lg.line(CX + pad, CY + 48, CX + CW - pad, CY + 48)

  -- Description.
  lg.setFont(fonts.desc)
  col(INK, a)
  lg.printf(card.description or "", tx, CY + 54, tw, "center")

  -- Divider.
  lg.setColor(tc[1], tc[2], tc[3], 0.5 * a)
  lg.setLineWidth(1)
  lg.line(CX + pad, CY + 150, CX + CW - pad, CY + 150)

  -- Flavor (kid voice).
  lg.setFont(fonts.flavor)
  lg.setColor(INK[1], INK[2], INK[3], 0.70 * a)
  lg.printf('"' .. (card.flavor or "") .. '"', tx, CY + 158, tw, "center")
end

-- ---------- Buttons ----------
local function drawButton(b, hovered, fonts, a)
  if b.style == "green" then
    col(GREEN, a)
    lg.rectangle("fill", b.x, b.y, b.w, b.h, 6, 6)
  else -- muted / gold: parchment fill
    col(PANEL_BG, a)
    lg.rectangle("fill", b.x, b.y, b.w, b.h, 6, 6)
  end

  -- Border: yellow on hover, else style border.
  if hovered then col(HILITE, a)
  elseif b.style == "gold" then col(GOLD_BD, a)
  else col(INK, a) end
  lg.setLineWidth(2)
  lg.rectangle("line", b.x, b.y, b.w, b.h, 6, 6)

  lg.setFont(fonts.btn)
  if b.style == "green" then col(WHITE, a) else col(INK, a) end
  local tw = fonts.btn:getWidth(b.label)
  local th = fonts.btn:getHeight()
  lg.print(b.label, b.x + floor((b.w - tw) * 0.5), b.y + floor((b.h - th) * 0.5))
end

-- ---------- Entry point ----------
function M.draw(self)
  local a = self.fade or 1

  -- Full-screen dim (constant) + panel that fades in.
  lg.setColor(0, 0, 0, 0.60)
  lg.rectangle("fill", 0, 0, 800, 600)

  col(PANEL_BG, a)
  lg.rectangle("fill", PX, PY, PW, PH, 8, 8)
  col(INK, a)
  lg.setLineWidth(3)
  lg.rectangle("line", PX, PY, PW, PH, 8, 8)

  -- Nerdy Kid label + comment.
  lg.setFont(self.fonts.label)
  lg.setColor(INK[1], INK[2], INK[3], 0.6 * a)
  lg.printf("NERDY KID", PX + 20, PY + 10, PW - 40, "center")
  lg.setFont(self.fonts.comment)
  col(INK, a)
  lg.printf(self.comment or "", PX + 20, PY + 24, PW - 40, "center")

  if self.card then drawCard(self.card, self.fonts, a) end

  for i = 1, #self.buttons do
    drawButton(self.buttons[i], self.hoverIdx == i, self.fonts, a)
  end

  lg.setColor(1, 1, 1, 1)
end

return M
