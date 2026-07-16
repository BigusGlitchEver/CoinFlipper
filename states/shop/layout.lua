-- states/shop/layout.lua
-- Screen rectangles for the shop. rebuild() computes the fixed bars and
-- viewport; layoutContent(nCards, nCoins) computes the scrollable rows once
-- the inventory is known. All slot positions are in CONTENT SPACE (before the
-- scroll offset is applied) — render.lua and shop.lua both subtract scrollY.

local C = require("states.shop.config")

local lg    = love.graphics
local floor = math.floor
local max   = math.max

local L = {}

-- Fixed geometry (set by rebuild).
L.W          = C.W
L.H          = C.H
L.topBarH    = C.TOP_BAR_H
L.bottomBarH = C.BOTTOM_BAR_H
L.bottomBarY = C.H - C.BOTTOM_BAR_H
L.viewH      = C.H - C.TOP_BAR_H - C.BOTTOM_BAR_H  -- scrollable viewport height

-- Row positions in content space (set by layoutContent).
L.cardsLabelY = 0
L.cardsRowY   = 0
L.cardsRowX   = 0
L.coinsLabelY = 0
L.coinsRowY   = 0
L.coinsRowX   = 0
L.contentH    = 0   -- total scrollable height; scroll is clamped to max(0, contentH - viewH)

-- LEAVE button (in screen space — not scrolled).
L.leaveX = 20
L.leaveY = 0
L.leaveW = C.LEAVE_W
L.leaveH = C.LEAVE_H

function L.rebuild()
  -- Read the LIVE window size so the top/bottom bars and viewport re-flow to any
  -- resolution. C.W/C.H remain only as the reference desktop default.
  L.W          = lg.getWidth()
  L.H          = lg.getHeight()
  L.topBarH    = C.TOP_BAR_H
  L.bottomBarH = C.BOTTOM_BAR_H
  L.bottomBarY = L.H - L.bottomBarH
  L.viewH      = L.H - L.topBarH - L.bottomBarH
  L.leaveY     = L.bottomBarY + floor((L.bottomBarH - C.LEAVE_H) * 0.5)
end

-- Call after inventory is generated so rows are centred on actual counts.
function L.layoutContent(nCards, nCoins)
  -- Cards row.
  local cw = max(1, nCards) * C.CARD_W + (max(1, nCards) - 1) * C.SLOT_GAP
  L.cardsRowX   = floor((L.W - cw) * 0.5)
  L.cardsRowY   = L.topBarH + 54       -- content-space y (no scroll yet)
  L.cardsLabelY = L.cardsRowY - 18

  -- Coin row, below the card row.
  local pw = max(1, nCoins) * C.COIN_W + (max(1, nCoins) - 1) * C.SLOT_GAP
  L.coinsRowX   = floor((L.W - pw) * 0.5)
  L.coinsRowY   = L.cardsRowY + C.CARD_H + 46
  L.coinsLabelY = L.coinsRowY - 18

  -- Total content height (add bottom padding so the last row isn't flush).
  L.contentH = L.coinsRowY + C.COIN_H + 24
end

-- i-th card slot top-left in content space.
function L.cardSlotX(i)
  return L.cardsRowX + (i - 1) * (C.CARD_W + C.SLOT_GAP)
end

-- i-th coin slot top-left in content space.
function L.coinSlotX(i)
  return L.coinsRowX + (i - 1) * (C.COIN_W + C.SLOT_GAP)
end

-- Max scroll distance so content doesn't scroll past its end.
function L.maxScroll()
  return max(0, L.contentH - L.viewH)
end

return L
