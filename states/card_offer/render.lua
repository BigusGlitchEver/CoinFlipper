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

-- ---------- The event card (FACE-DOWN) ----------
-- The card is a blind gamble: its identity stays hidden until accepted, so we
-- render a mystery card back rather than the card's real type/name/description.
local BACK_FILL = rgb(0x2A, 0x20, 0x3A)   -- dark mystery purple
local BACK_TRIM = rgb(0xC8, 0xA8, 0x50)   -- gold trim
local function drawCard(_card, fonts, a)
  -- Card back.
  col(BACK_FILL, a)
  lg.rectangle("fill", CX, CY, CW, CH, 6, 6)
  lg.setColor(BACK_TRIM[1], BACK_TRIM[2], BACK_TRIM[3], a)
  lg.setLineWidth(3)
  lg.rectangle("line", CX, CY, CW, CH, 6, 6)
  -- Inner decorative frame.
  lg.setColor(BACK_TRIM[1], BACK_TRIM[2], BACK_TRIM[3], 0.45 * a)
  lg.setLineWidth(1)
  lg.rectangle("line", CX + 8, CY + 8, CW - 16, CH - 16, 4, 4)

  local tx, tw = CX + 8, CW - 16

  -- "MYSTERY CARD" label up top.
  lg.setFont(fonts.type)
  lg.setColor(BACK_TRIM[1], BACK_TRIM[2], BACK_TRIM[3], a)
  lg.printf("MYSTERY CARD", tx, CY + 18, tw, "center")

  -- Big "?" in the center.
  lg.setFont(fonts.mystery)
  col(WHITE, a)
  local qh = fonts.mystery:getHeight()
  lg.printf("?", tx, CY + floor((CH - qh) * 0.5), tw, "center")

  -- Gamble nudge at the bottom.
  lg.setFont(fonts.flavor)
  lg.setColor(WHITE[1], WHITE[2], WHITE[3], 0.65 * a)
  lg.printf("take the gamble?", tx, CY + CH - 30, tw, "center")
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
