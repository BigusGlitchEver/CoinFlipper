-- states/card_offer/render.lua
-- Drawing for the pre-floor event-card offer screen.
-- Three phases driven by self.phase ("mystery" | "revealing" | "revealed"):
--   mystery  : face-down card back
--   revealing: horizontal flip animation (card squeezes to 0, flips, expands)
--   revealed : full face-up card

local lg    = love.graphics
local floor = math.floor
local sin   = math.sin
local pi    = math.pi

local M = {}

-- ---------- Geometry ----------
-- The panel is a fixed-size centered modal; only its ORIGIN re-flows with the
-- window. PW/PH/CW/CH are constant sizes; PX/PY (and everything derived) are
-- recomputed from the live window in M.layout(). Values below are defaults for
-- the reference 800×600 size until layout() runs. card_offer calls M.layout()
-- on enter and resize; the M.* fields feed card_offer's button geometry.
local PW, PH = 440, 370
local PX, PY = floor((800 - PW) * 0.5), floor((600 - PH) * 0.5)

local CW, CH = 165, 215
local CCX = PX + floor((PW - CW) * 0.5)  -- card left when scale == 1
local CY  = PY + 56

M.PW, M.PH = PW, PH
M.CW, M.CH = CW, CH
M.SWAP_ROW_H = 50
M.SWAP_GAP   = 8

-- Recompute the centered panel origin + derived anchors from the live window.
function M.layout()
  PX = floor((lg.getWidth()  - PW) * 0.5)
  PY = floor((lg.getHeight() - PH) * 0.5)
  CCX = PX + floor((PW - CW) * 0.5)
  CY  = PY + 56
  M.PX, M.PY   = PX, PY
  M.CX, M.CY   = CCX, CY
  M.SWAP_TOP   = PY + 92
end

M.layout()

-- ---------- Palette ----------
local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local PANEL_BG  = rgb(0xF5, 0xE6, 0xC8)
local INK       = rgb(0x2A, 0x1A, 0x0A)
local GREEN     = rgb(0x5A, 0x9E, 0x3A)
local GOLD_BD   = rgb(0xC8, 0xA8, 0x50)
local HILITE    = rgb(0xF5, 0xCC, 0x1A)
local WHITE     = { 1, 1, 1 }
local BACK_FILL = rgb(0x2A, 0x20, 0x3A)
local BACK_TRIM = rgb(0xC8, 0xA8, 0x50)

local TYPE_COLOR = {
  boost  = rgb(0x3A, 0x7A, 0x3A),
  gamble = rgb(0x9A, 0x7A, 0x10),
  chaos  = rgb(0x6A, 0x2A, 0x8A),
  curse  = rgb(0x7A, 0x1A, 0x1A),
}

local function col(t, a) lg.setColor(t[1], t[2], t[3], a or 1) end

-- ---------- Card back (mystery) ----------
local function drawBack(x, w, fonts, a)
  col(BACK_FILL, a)
  lg.rectangle("fill", x, CY, w, CH, 6, 6)
  lg.setColor(BACK_TRIM[1], BACK_TRIM[2], BACK_TRIM[3], a)
  lg.setLineWidth(3)
  lg.rectangle("line", x, CY, w, CH, 6, 6)
  lg.setColor(BACK_TRIM[1], BACK_TRIM[2], BACK_TRIM[3], 0.45 * a)
  lg.setLineWidth(1)
  lg.rectangle("line", x + 8, CY + 8, w - 16, CH - 16, 4, 4)

  local tx, tw = x + 8, w - 16
  lg.setFont(fonts.type)
  lg.setColor(BACK_TRIM[1], BACK_TRIM[2], BACK_TRIM[3], a)
  lg.printf("MYSTERY CARD", tx, CY + 18, tw, "center")

  lg.setFont(fonts.mystery)
  col(WHITE, a)
  local qh = fonts.mystery:getHeight()
  lg.printf("?", tx, CY + floor((CH - qh) * 0.5), tw, "center")

  lg.setFont(fonts.flavor)
  lg.setColor(WHITE[1], WHITE[2], WHITE[3], 0.65 * a)
  lg.printf("take the gamble?", tx, CY + CH - 30, tw, "center")
end

-- ---------- Card face (revealed) ----------
local function drawFace(x, w, card, fonts, a)
  local tc = TYPE_COLOR[card.type] or INK
  col(WHITE, a)
  lg.rectangle("fill", x, CY, w, CH, 6, 6)
  lg.setColor(tc[1], tc[2], tc[3], 0.12 * a)
  lg.rectangle("fill", x, CY, w, CH, 6, 6)
  lg.setColor(tc[1], tc[2], tc[3], a)
  lg.setLineWidth(3)
  lg.rectangle("line", x, CY, w, CH, 6, 6)

  local pad = 8
  local tx, tw = x + pad, w - pad * 2

  lg.setFont(fonts.type)
  lg.setColor(tc[1], tc[2], tc[3], a)
  lg.printf(string.upper(card.type or ""), tx, CY + 7, tw, "center")

  lg.setFont(fonts.name)
  col(INK, a)
  lg.printf(card.name or "?", tx, CY + 22, tw, "center")

  lg.setColor(tc[1], tc[2], tc[3], 0.5 * a)
  lg.setLineWidth(1)
  lg.line(x + pad, CY + 48, x + w - pad, CY + 48)

  lg.setFont(fonts.desc)
  col(INK, a)
  lg.printf(card.description or "", tx, CY + 54, tw, "center")

  lg.setColor(tc[1], tc[2], tc[3], 0.5 * a)
  lg.setLineWidth(1)
  lg.line(x + pad, CY + 150, x + w - pad, CY + 150)

  lg.setFont(fonts.flavor)
  lg.setColor(INK[1], INK[2], INK[3], 0.70 * a)
  lg.printf('"' .. (card.flavor or "") .. '"', tx, CY + 158, tw, "center")
end

-- ---------- Animated flip ----------
-- t in [0,1] over REVEAL_DUR. Horizontal card-flip:
--   t < 0.5: scaleX shrinks 1→0 (face-down squeezes away)
--   t >= 0.5: scaleX grows 0→1 (face-up expands into view)
local REVEAL_DUR = 0.45
local function drawReveal(card, fonts, t, a)
  local cx = CCX + CW * 0.5   -- pivot at card centre
  if t < 0.5 then
    local scaleX = 1 - (t / 0.5)
    local w  = math.max(1, CW * scaleX)
    local ox = cx - w * 0.5
    drawBack(ox, w, fonts, a)
  else
    local scaleX = (t - 0.5) / 0.5
    local w  = math.max(1, CW * scaleX)
    local ox = cx - w * 0.5
    drawFace(ox, w, card, fonts, a)
  end
end

-- ---------- Buttons ----------
local function drawButton(b, hovered, fonts, a)
  if b.style == "green" then col(GREEN, a)
  else col(PANEL_BG, a) end
  lg.rectangle("fill", b.x, b.y, b.w, b.h, 6, 6)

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

-- ---------- Swap phase ----------
local function drawSwapRow(b, def, hovered, fonts, a)
  col(WHITE, a)
  lg.rectangle("fill", b.x, b.y, b.w, b.h, 6, 6)
  if hovered then col(HILITE, a) else lg.setColor(INK[1], INK[2], INK[3], 0.5 * a) end
  lg.setLineWidth(hovered and 3 or 1.5)
  lg.rectangle("line", b.x, b.y, b.w, b.h, 6, 6)
  local name = def and def.name or "?"
  local desc = def and (def.text or def.description) or ""
  lg.setFont(fonts.name); col(INK, a)
  lg.print(name, b.x + 10, b.y + 6)
  lg.setFont(fonts.desc); lg.setColor(INK[1], INK[2], INK[3], 0.7 * a)
  lg.printf(desc, b.x + 10, b.y + 26, b.w - 20, "left")
end

local function drawSwapPhase(self, a)
  local fonts = self.fonts
  lg.setFont(fonts.comment); col(INK, a)
  lg.printf("REPLACE A CARD?", PX + 20, PY + 12, PW - 40, "center")

  -- New card being swapped in (name in its type color).
  local card = self.card
  local tc   = TYPE_COLOR[card and card.type] or INK
  lg.setFont(fonts.type)
  lg.setColor(tc[1], tc[2], tc[3], a)
  lg.printf("SWAP IN: " .. string.upper(card and card.name or "?")
            .. "  (" .. string.upper(card and card.type or "") .. ")",
            PX + 20, PY + 40, PW - 40, "center")
  lg.setFont(fonts.flavor); lg.setColor(INK[1], INK[2], INK[3], 0.6 * a)
  lg.printf("tap a card to replace it, or keep your current three",
            PX + 20, PY + 58, PW - 40, "center")

  for i = 1, #self.buttons do
    local b = self.buttons[i]
    if b.slot then
      drawSwapRow(b, self.swapCards and self.swapCards[b.slot], self.hoverIdx == i, fonts, a)
    else
      drawButton(b, self.hoverIdx == i, fonts, a)   -- KEEP CURRENT
    end
  end
end

-- ---------- Entry point ----------
function M.draw(self)
  local a     = self.fade or 1
  local phase = self.phase or "mystery"
  local fonts = self.fonts

  lg.setColor(0, 0, 0, 0.60)
  lg.rectangle("fill", 0, 0, lg.getWidth(), lg.getHeight())

  col(PANEL_BG, a)
  lg.rectangle("fill", PX, PY, PW, PH, 8, 8)
  col(INK, a)
  lg.setLineWidth(3)
  lg.rectangle("line", PX, PY, PW, PH, 8, 8)

  -- Swap phase has its own layout (current cards + new card).
  if phase == "swap" then
    drawSwapPhase(self, a)
    lg.setColor(1, 1, 1, 1)
    return
  end

  -- Nerdy Kid label + comment.
  lg.setFont(fonts.label)
  lg.setColor(INK[1], INK[2], INK[3], 0.6 * a)
  lg.printf("NERDY KID", PX + 20, PY + 10, PW - 40, "center")
  lg.setFont(fonts.comment)
  col(INK, a)
  lg.printf(self.comment or "", PX + 20, PY + 24, PW - 40, "center")

  -- Card: phase-dependent.
  if self.card then
    if phase == "mystery" then
      drawBack(CCX, CW, fonts, a)
    elseif phase == "revealing" then
      local t = math.min(1, self.revealTimer / REVEAL_DUR)
      drawReveal(self.card, fonts, t, a)
    else -- "revealed"
      drawFace(CCX, CW, self.card, fonts, a)
    end
  end

  -- Buttons (hidden during the flip).
  if phase ~= "revealing" then
    for i = 1, #self.buttons do
      drawButton(self.buttons[i], self.hoverIdx == i, fonts, a)
    end
  end

  lg.setColor(1, 1, 1, 1)
end

return M
