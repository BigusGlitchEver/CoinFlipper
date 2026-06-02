-- states/shop/render.lua
-- All drawing for the shop screen. Reads fields set by states/shop.lua; never
-- mutates game state. Suit glyphs are drawn with primitives (no font reliance),
-- matching the hand-drawn look of cards_select.

local C = require("states.shop.config")
local L = require("states.shop.layout")

local lg    = love.graphics
local floor = math.floor

local M = {}

local function setColor(t, a) lg.setColor(t[1], t[2], t[3], a or 1) end

-- ---------- Suit glyphs (primitives) ----------
local function drawHeart(cx, cy, s)
  local r = s * 0.30
  lg.circle("fill", cx - r, cy - r * 0.5, r)
  lg.circle("fill", cx + r, cy - r * 0.5, r)
  lg.polygon("fill", cx - s*0.6, cy - r*0.1, cx + s*0.6, cy - r*0.1, cx, cy + s*0.7)
end
local function drawDiamond(cx, cy, s)
  lg.polygon("fill", cx, cy - s*0.8, cx + s*0.6, cy, cx, cy + s*0.8, cx - s*0.6, cy)
end
local function drawSpade(cx, cy, s)
  local r = s * 0.30
  lg.polygon("fill", cx, cy - s*0.7, cx + s*0.6, cy + r*0.3, cx - s*0.6, cy + r*0.3)
  lg.circle("fill", cx - r, cy + r*0.2, r)
  lg.circle("fill", cx + r, cy + r*0.2, r)
  lg.rectangle("fill", cx - s*0.08, cy, s*0.16, s*0.6)
end
local function drawClub(cx, cy, s)
  local r = s * 0.28
  lg.circle("fill", cx, cy - s*0.35, r)
  lg.circle("fill", cx - r, cy + r*0.2, r)
  lg.circle("fill", cx + r, cy + r*0.2, r)
  lg.rectangle("fill", cx - s*0.08, cy, s*0.16, s*0.6)
end
local function drawSuit(suit, cx, cy, s)
  if suit == "heart" then drawHeart(cx, cy, s)
  elseif suit == "diamond" then drawDiamond(cx, cy, s)
  elseif suit == "club" then drawClub(cx, cy, s)
  else drawSpade(cx, cy, s) end
end

-- ---------- Shared bits ----------
local function drawMarble(cx, cy, r)
  setColor(C.COLOR_YELLOW)
  lg.circle("fill", cx, cy, r)
  lg.setColor(1, 1, 0.7, 0.45)
  lg.circle("fill", cx - r * 0.32, cy - r * 0.32, r * 0.38)
end

-- Price row (marble + number), centred in a w×h local slot at (0,0).
local function drawPrice(price, canAfford, w, h, smallFont)
  local str   = tostring(price)
  local iconR = 5
  local gap   = 4
  local tw    = smallFont:getWidth(str)
  local total = iconR * 2 + gap + tw
  local px    = floor((w - total) * 0.5)
  local py    = h - 19
  local col   = canAfford and C.COLOR_YELLOW or C.COLOR_RED_PRICE
  drawMarble(px + iconR, py + iconR, iconR)
  lg.setFont(smallFont)
  setColor(col)
  lg.print(str, px + iconR * 2 + gap, py)
end

local function drawSold(w, h, font)
  lg.setColor(0, 0, 0, 0.45)
  lg.rectangle("fill", 0, 0, w, h, 6, 6)
  lg.push()
  lg.translate(w * 0.5, h * 0.5)
  lg.rotate(-0.38)
  lg.setColor(0.88, 0.12, 0.12, 0.96)
  lg.setFont(font)
  local sw = font:getWidth("SOLD")
  lg.print("SOLD", -floor(sw * 0.5), -floor(font:getHeight() * 0.5))
  lg.pop()
end

-- ---------- Background ----------
local function drawBackground()
  setColor(C.COLOR_BG)
  lg.rectangle("fill", 0, 0, L.W, L.H)
  setColor(C.COLOR_BG_CHEVRON)
  lg.setLineWidth(1.2)
  local sx, sy, hw = C.CHEV_X, C.CHEV_Y, C.CHEV_HALF
  local vy = sy * 0.4
  local row, y = 0, -sy
  while y < L.H + sy do
    local x = -sx + ((row % 2 == 0) and 0 or sx * 0.5)
    while x < L.W + sx do
      lg.line(x - hw, y + vy, x, y - vy, x + hw, y + vy)
      x = x + sx
    end
    y = y + sy
    row = row + 1
  end
end

-- ---------- Top bar ----------
local function drawTopBar(wallet, font, bigFont)
  setColor(C.COLOR_BAR)
  lg.rectangle("fill", 0, 0, L.W, L.topBarH)
  setColor(C.COLOR_BAR_BORDER)
  lg.setLineWidth(2)
  lg.line(0, L.topBarH, L.W, L.topBarH)

  setColor(C.COLOR_WHITE)
  lg.setFont(bigFont)
  lg.print("NERDY KID'S SHOP", 20, floor((L.topBarH - bigFont:getHeight()) * 0.5))

  local mStr  = tostring(floor(wallet or 0))
  local iconR = 9
  local gap   = 7
  local total = iconR * 2 + gap + font:getWidth(mStr)
  local rx    = L.W - 20 - total
  local ry    = floor(L.topBarH * 0.5)
  drawMarble(rx + iconR, ry, iconR)
  setColor(C.COLOR_WHITE)
  lg.setFont(font)
  lg.print(mStr, rx + iconR * 2 + gap, floor(ry - font:getHeight() * 0.5))
end

-- ---------- Card slot ----------
local function drawCardSlot(slot, sx, sy, hovered, wallet, font, smallFont)
  local def       = slot.def
  local w, h      = C.CARD_W, C.CARD_H
  local canAfford = (wallet or 0) >= slot.price
  local sc        = slot.scale or 1

  lg.push()
  lg.translate(sx + w * 0.5, sy + h * 0.5)
  lg.scale(sc, sc)
  lg.translate(-w * 0.5, -h * 0.5)

  setColor(C.SUIT_BG[def.suit] or { 0.25, 0.25, 0.30 })
  lg.rectangle("fill", 0, 0, w, h, 6, 6)
  if hovered then setColor(C.COLOR_HIGHLIGHT); lg.setLineWidth(2.5)
  else lg.setColor(0, 0, 0, 0.55); lg.setLineWidth(1.5) end
  lg.rectangle("line", 0, 0, w, h, 6, 6)

  -- Suit glyph, top-left.
  setColor(C.SUIT_SYM_COLOR[def.suit] or C.COLOR_WHITE)
  drawSuit(def.suit, 13, 15, 8)

  setColor(C.COLOR_WHITE)
  lg.setFont(font)
  lg.printf(def.name or "?", 4, 30, w - 8, "center")
  lg.setColor(0.82, 0.82, 0.82)
  lg.setFont(smallFont)
  lg.printf(def.text or "", 4, 52, w - 8, "center")

  drawPrice(slot.price, canAfford, w, h, smallFont)

  if not canAfford then
    lg.setColor(0, 0, 0, 0.38)
    lg.rectangle("fill", 0, 0, w, h, 6, 6)
  end
  if slot.sold then drawSold(w, h, font) end
  lg.pop()
end

-- ---------- Coin slot ----------
local function drawCoinSlot(slot, sx, sy, hovered, wallet, font, smallFont)
  local def       = slot.def
  local w, h      = C.COIN_W, C.COIN_H
  local canAfford = (wallet or 0) >= slot.price
  local sc        = slot.scale or 1

  lg.push()
  lg.translate(sx + w * 0.5, sy + h * 0.5)
  lg.scale(sc, sc)
  lg.translate(-w * 0.5, -h * 0.5)

  setColor(C.COLOR_PARCHMENT)
  lg.rectangle("fill", 0, 0, w, h, 6, 6)
  if hovered then setColor(C.COLOR_HIGHLIGHT); lg.setLineWidth(2.5)
  else local d = C.COLOR_DARK_INK; lg.setColor(d[1], d[2], d[3], 0.45); lg.setLineWidth(1.5) end
  lg.rectangle("line", 0, 0, w, h, 6, 6)

  -- Coin disc.
  local cr, ccx, ccy = 16, w * 0.5, 24
  local col = def.color or { 0.8, 0.8, 0.8 }
  setColor(col)
  lg.circle("fill", ccx, ccy, cr)
  lg.setColor(col[1] * 0.55, col[2] * 0.55, col[3] * 0.55)
  lg.setLineWidth(1.5)
  lg.circle("line", ccx, ccy, cr)
  lg.setColor(1, 1, 1, 0.28)
  lg.circle("fill", ccx - cr * 0.3, ccy - cr * 0.3, cr * 0.36)

  setColor(C.COLOR_DARK_INK)
  lg.setFont(smallFont)
  lg.printf(C.COIN_PACK .. "x " .. (def.name or "?"), 2, ccy + cr + 4, w - 4, "center")

  drawPrice(slot.price, canAfford, w, h, smallFont)

  if not canAfford then
    lg.setColor(0, 0, 0, 0.35)
    lg.rectangle("fill", 0, 0, w, h, 6, 6)
  end
  if slot.sold then drawSold(w, h, font) end
  lg.pop()
end

-- ---------- Bottom bar ----------
local function drawBottomBar(flavor, mx, my, font, smallFont)
  setColor(C.COLOR_BAR)
  lg.rectangle("fill", 0, L.bottomBarY, L.W, L.bottomBarH)
  setColor(C.COLOR_BAR_BORDER)
  lg.setLineWidth(2)
  lg.line(0, L.bottomBarY, L.W, L.bottomBarY)

  local hovered = mx >= L.leaveX and mx <= L.leaveX + L.leaveW
              and my >= L.leaveY and my <= L.leaveY + L.leaveH
  setColor(hovered and C.COLOR_LEAVE_HL or C.COLOR_LEAVE)
  lg.rectangle("fill", L.leaveX, L.leaveY, L.leaveW, L.leaveH, 6, 6)
  lg.setColor(0, 0, 0, 0.28)
  lg.setLineWidth(1.5)
  lg.rectangle("line", L.leaveX, L.leaveY, L.leaveW, L.leaveH, 6, 6)
  setColor(C.COLOR_WHITE)
  lg.setFont(font)
  lg.print("LEAVE",
    L.leaveX + floor((L.leaveW - font:getWidth("LEAVE")) * 0.5),
    L.leaveY + floor((L.leaveH - font:getHeight()) * 0.5))

  if flavor then
    local b = C.COLOR_BAR_BORDER
    lg.setColor(b[1], b[2], b[3], 0.78)
    lg.setFont(smallFont)
    local fy = L.bottomBarY + floor((L.bottomBarH - smallFont:getHeight()) * 0.5)
    lg.printf('"' .. flavor .. '"', 0, fy, L.W, "center")
  end
end

local function drawLabel(text, y, font)
  setColor(C.COLOR_LABEL)
  lg.setFont(font)
  lg.printf(text, 0, y, L.W, "center")
end

-- Thin scrollbar on the right edge, only shown when content overflows.
local function drawScrollbar(scrollY)
  local maxS = L.maxScroll()
  if maxS <= 0 then return end
  local trackH = L.viewH
  local trackY = L.topBarH
  local thumbH = math.max(24, trackH * (L.viewH / L.contentH))
  local thumbY = trackY + (scrollY / maxS) * (trackH - thumbH)
  lg.setColor(0, 0, 0, 0.25)
  lg.rectangle("fill", L.W - 6, trackY, 6, trackH)
  lg.setColor(1, 1, 1, 0.40)
  lg.rectangle("fill", L.W - 5, thumbY, 4, thumbH, 2, 2)
end

-- ---------- Entry point ----------
function M.draw(self)
  drawBackground()
  local font, smallFont, bigFont = self._font, self._fontSmall, self._fontBig
  local mx, my  = self._mx or 0, self._my or 0
  local wallet  = self.wallet or 0
  local scrollY = self.scrollY or 0

  drawTopBar(wallet, font, bigFont)

  -- Clip the scrollable content to the area between the two bars, then
  -- translate up by scrollY so content-space positions map to screen.
  lg.setScissor(0, L.topBarH, L.W, L.viewH)
  lg.push()
  lg.translate(0, -scrollY)

  drawLabel("CARDS FOR SALE", L.cardsLabelY, smallFont)
  for i = 1, #self.cardSlots do
    local sx = L.cardSlotX(i)
    local sy = L.cardsRowY
    local hov = (self._hoverKind == "card" and self._hoverIdx == i)
    drawCardSlot(self.cardSlots[i], sx, sy, hov, wallet, font, smallFont)
  end

  drawLabel("COINS FOR SALE", L.coinsLabelY, smallFont)
  for i = 1, #self.coinSlots do
    local sx = L.coinSlotX(i)
    local sy = L.coinsRowY
    local hov = (self._hoverKind == "coin" and self._hoverIdx == i)
    drawCoinSlot(self.coinSlots[i], sx, sy, hov, wallet, font, smallFont)
  end

  lg.pop()
  lg.setScissor()

  drawScrollbar(scrollY)
  drawBottomBar(self._flavorText, mx, my, font, smallFont)
  lg.setColor(1, 1, 1, 1)
end

return M
