-- ui/coin_group_view.lua
-- Shared, presentational "grouped coin row" view used by BOTH coin screens so
-- they read as siblings: the map's read-only COIN COLLECTION overlay
-- (ui/coin_collection_modal.lua) and the in-run YOUR COINS pouch
-- (ui/coin_collection.lua). It owns ONLY the scrollable group area: layout,
-- vertical scroll, per-coin hover detection, the durability-dot tooltip, the
-- flavor-text line, and the fresh-drawn cracked/greyed coin visual. It does NOT
-- own selection, the tray, the CONFIRM/CLOSE buttons, or any open/close logic —
-- the host screens keep all of that.
--
-- Each coin type is one group: a name header with the type's MAX break-point
-- dots to the right (Basic Coin shows ∞), and beneath it a row of individual
-- coin circles (wrapping within the column), one per coin, sorted highest
-- remaining-durability first. Groups are laid out two-per-row, scroll clamped
-- to content.
--
-- Wear visuals come from each coin instance's remaining durability:
--   • remaining > 0 : normal coin colour
--   • remaining == 0: desaturated/grey disc with a fresh jagged crack overlay
--   • Basic (no break point): always normal, never cracked, no dots ever
--
-- Hover (per individual circle, NOT per header): durability dots appear under
-- the hovered coin (solid = remaining, hollow = used, a single red dot when 0
-- remain) and a one-line flavor blurb appears above the whole group area.
--
-- API:
--   CoinGroupView()                         construct (owns scroll + hover)
--   :reset()                                scroll to top, clear hover
--   :wheelmoved(dy)                         scroll (dy>0 = up)
--   :mousemoved(mx, my)                     update hovered coin
--   :hoveredGroup() -> idx | nil            group index under the cursor
--   :draw(groups, area)                     render; rebuilds hit boxes
--
-- groups : ordered array of {
--            name       = "Cookie Coin",
--            breakPoint = 5 | nil,          -- nil = Basic (∞, never breaks)
--            color      = {r,g,b},
--            id         = "cookie_coin",    -- flavor-text key
--            coins      = { {remaining=N|nil}, ... },  -- already sorted desc
--          }
-- area   : { x, y, w, h, gap?, flavorX, flavorY, flavorW }

local Object = require("lib.classic")

local lg    = love.graphics
local floor = math.floor
local ceil  = math.ceil
local max   = math.max
local min   = math.min
local huge  = math.huge

local CoinGroupView = Object:extend()

-- ---------- palette (shared by both screens so they match) ----------
local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local INK       = rgb(0x2A, 0x1A, 0x0A)   -- outlines, header dots
local LABEL     = rgb(0x5A, 0x48, 0x30)   -- header text, x0 label
local EMPTY     = { 0.62, 0.58, 0.50 }    -- greyed placeholder / desaturated
local CRACK     = { 0.16, 0.16, 0.16 }    -- crack line
local DOT_RED   = { 0.80, 0.20, 0.15 }    -- the lone "0 remaining" dot

-- ---------- metrics ----------
local ICON_R      = 14
local ICON_GAP    = 8     -- horizontal gap between coin circles
local ROW_GAP     = 20    -- vertical gap between wrapped circle rows (fits dots)
local HEADER_H    = 22    -- name + max-dots header band above the circle rows
local GROUP_PAD_B = 10    -- breathing room beneath each group
local DOT_R       = 3
local DOT_GAP     = 3
local INFINITY    = "\xe2\x88\x9e"   -- UTF-8 ∞

-- One punchy placeholder line per coin type, keyed by coin id. Replace freely.
local FLAVOR = {
  basic_coin   = "The classic. Never breaks, never surprises.",
  split_coin   = "Shatters into two Basic Coins when it goes.",
  heavy_coin   = "Burns through durability fast. Hits like a truck.",
  bomb_coin    = "Takes everyone nearby down with it.",
  lucky_coin   = "Nobody knows when this one gives up.",
  glass_coin   = "Massive payoff. One shot. Don't miss.",
  sticky_coin  = "Near-misses crawl toward the zone.",
  cookie_coin  = "Crumbles into two Basic Coins on breaking.",
  cat_coin     = "Shoves coins sideways instead of launching them.",
  protein_coin = "Big, heavy, goes far. Breaks fast.",
}

-- Lazy fonts (window must exist). Header font drives the ∞ + flavor text too.
local F_HEADER, F_FLAVOR
local function ensureFonts()
  if F_HEADER then return end
  F_HEADER = lg.newFont(13)
  F_FLAVOR = lg.newFont(12)
end

-- ---------- shared instance builder ----------
-- Turns a raw wear list into the sorted (highest remaining first) coin-instance
-- list a group expects. remaining == nil means "never breaks" (Basic).
function CoinGroupView.buildCoins(breakPoint, wearList)
  local coins = {}
  for i = 1, #wearList do
    local w   = wearList[i] or 0
    local rem = breakPoint and max(0, breakPoint - w) or nil
    coins[i]  = { remaining = rem }
  end
  table.sort(coins, function(a, b)
    return (a.remaining or huge) > (b.remaining or huge)
  end)
  return coins
end

-- ---------- construction / state ----------
function CoinGroupView:new()
  self.scroll    = 0
  self.maxScroll = 0
  self.hover     = nil   -- { gi = groupIdx, ci = coinIdx } or nil
  self.hits      = {}    -- rebuilt each draw: { {cx,cy,r,gi,ci}, ... }
end

function CoinGroupView:reset()
  self.scroll = 0
  self.hover  = nil
end

function CoinGroupView:wheelmoved(dy)
  self.scroll = max(0, min(self.maxScroll, self.scroll - (dy or 0) * 30))
end

-- Hover is resolved against the previous frame's hit boxes (immediate-mode
-- style); one frame of latency is imperceptible and avoids draw/move ordering.
function CoinGroupView:mousemoved(mx, my)
  self.hover = nil
  local hits = self.hits
  for i = 1, #hits do
    local h  = hits[i]
    local dx = mx - h.cx
    local dy = my - h.cy
    if dx * dx + dy * dy <= h.r * h.r then
      self.hover = { gi = h.gi, ci = h.ci }
      return
    end
  end
end

function CoinGroupView:hoveredGroup()
  return self.hover and self.hover.gi or nil
end

-- ---------- per-coin visual ----------
-- Desaturate a colour toward its own luminance grey (used for cracked coins).
local function desaturate(c)
  local lum = 0.30 * c[1] + 0.59 * c[2] + 0.11 * c[3]
  return {
    c[1] + (lum - c[1]) * 0.70,
    c[2] + (lum - c[2]) * 0.70,
    c[3] + (lum - c[3]) * 0.70,
  }
end

-- A fresh jagged diagonal crack across the coin face (drawn in the UI layer;
-- does NOT borrow entities/coin.lua). Points are coin-local, normalised to r.
local CRACK_PTS = { { -0.30, -0.55 }, { 0.12, -0.18 }, { -0.12, 0.20 }, { 0.30, 0.55 } }
function CoinGroupView:_drawCoin(cx, cy, color, cracked)
  if cracked then
    local d = desaturate(color)
    lg.setColor(d[1], d[2], d[3])
    lg.circle("fill", cx, cy, ICON_R)
    lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(2)
    lg.circle("line", cx, cy, ICON_R)
    -- Jagged crack line.
    lg.setColor(CRACK[1], CRACK[2], CRACK[3]); lg.setLineWidth(2)
    local p = CRACK_PTS
    lg.line(cx + p[1][1]*ICON_R, cy + p[1][2]*ICON_R,
            cx + p[2][1]*ICON_R, cy + p[2][2]*ICON_R,
            cx + p[3][1]*ICON_R, cy + p[3][2]*ICON_R,
            cx + p[4][1]*ICON_R, cy + p[4][2]*ICON_R)
  else
    lg.setColor(color[1], color[2], color[3])
    lg.circle("fill", cx, cy, ICON_R)
    lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(2)
    lg.circle("line", cx, cy, ICON_R)
    -- Soft top-left highlight, matching the existing coin disc style.
    lg.setColor(1, 1, 1, 0.25); lg.circle("fill", cx - 5, cy - 5, 5)
  end
end

-- Durability-dot tooltip directly beneath a hovered coin.
--   solid filled = remaining, hollow = used, total = breakPoint.
--   remaining == 0 -> one red filled dot, the rest hollow.
--   Basic (breakPoint nil) -> nothing.
function CoinGroupView:_drawDots(cx, cy, breakPoint, remaining)
  if not breakPoint then return end
  local total = breakPoint
  local span  = total * (DOT_R * 2) + (total - 1) * DOT_GAP
  local dx0   = cx - floor(span * 0.5) + DOT_R
  local dy    = cy + ICON_R + 7
  local rem   = remaining or 0
  for d = 1, total do
    local dcx = dx0 + (d - 1) * (DOT_R * 2 + DOT_GAP)
    if rem == 0 then
      if d == 1 then
        lg.setColor(DOT_RED[1], DOT_RED[2], DOT_RED[3])
        lg.circle("fill", dcx, dy, DOT_R)
      else
        lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(1)
        lg.circle("line", dcx, dy, DOT_R)
      end
    elseif d <= rem then
      lg.setColor(INK[1], INK[2], INK[3])
      lg.circle("fill", dcx, dy, DOT_R)
    else
      lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(1)
      lg.circle("line", dcx, dy, DOT_R)
    end
  end
end

-- ---------- layout helpers ----------
function CoinGroupView:_perRow(colW)
  return max(1, floor((colW + ICON_GAP) / (ICON_R * 2 + ICON_GAP)))
end

function CoinGroupView:_groupHeight(group, perRow)
  local nc   = (#group.coins > 0) and #group.coins or 1   -- >=1 placeholder
  local rows = ceil(nc / perRow)
  return HEADER_H + rows * (ICON_R * 2) + (rows - 1) * ROW_GAP + ROW_GAP + GROUP_PAD_B
end

-- ---------- draw ----------
function CoinGroupView:draw(groups, area)
  ensureFonts()
  self.hits = {}

  local gap  = area.gap or 22
  local colW = floor((area.w - gap) / 2)
  local perRow = self:_perRow(colW)

  -- Pass 1: pair up groups into rows and measure content height. Both groups in
  -- a row share the taller one's height so the next row aligns.
  local rowTop = {}
  local y = 0
  local i = 1
  while i <= #groups do
    rowTop[i] = y
    local h = self:_groupHeight(groups[i], perRow)
    if groups[i + 1] then
      rowTop[i + 1] = y
      h = max(h, self:_groupHeight(groups[i + 1], perRow))
    end
    y = y + h
    i = i + 2
  end
  self.maxScroll = max(0, y - area.h)
  self.scroll    = max(0, min(self.maxScroll, self.scroll))

  -- Pass 2: draw groups, clipped + scrolled. Collect hover hit boxes and note
  -- which group (if any) holds the currently-hovered, visible coin.
  lg.setScissor(area.x, area.y, area.w, area.h)
  local hoverGroupIdx, hoverDot = nil, nil
  for gi = 1, #groups do
    local g     = groups[gi]
    local col   = (gi - 1) % 2
    local gx    = area.x + col * (colW + gap)
    local gyTop = area.y + rowTop[gi] - self.scroll

    -- Header: NAME + max break-point dots (∞ for Basic).
    lg.setFont(F_HEADER)
    lg.setColor(LABEL[1], LABEL[2], LABEL[3])
    local name = (g.name or "?"):upper()
    lg.print(name, gx, gyTop)
    local nameW = F_HEADER:getWidth(name)
    if g.breakPoint then
      local hr   = 3
      local hgap = 3
      local hy   = gyTop + F_HEADER:getHeight() * 0.5
      lg.setColor(INK[1], INK[2], INK[3])
      for d = 1, g.breakPoint do
        lg.circle("fill", gx + nameW + 8 + (d - 1) * (hr * 2 + hgap) + hr, hy, hr)
      end
    else
      lg.setColor(LABEL[1], LABEL[2], LABEL[3])
      lg.print(INFINITY, gx + nameW + 8, gyTop - 1)
    end

    local rowBaseY = gyTop + HEADER_H + ICON_R
    if #g.coins == 0 then
      -- Owns none: header + greyed placeholder circle with x0 (not hoverable).
      local cx = gx + ICON_R
      lg.setColor(EMPTY[1], EMPTY[2], EMPTY[3])
      lg.circle("fill", cx, rowBaseY, ICON_R)
      lg.setColor(INK[1], INK[2], INK[3], 0.6); lg.setLineWidth(2)
      lg.circle("line", cx, rowBaseY, ICON_R)
      lg.setFont(F_HEADER); lg.setColor(LABEL[1], LABEL[2], LABEL[3])
      lg.print("x0", cx + ICON_R + 8, rowBaseY - 8)
    else
      for ci = 1, #g.coins do
        local inst    = g.coins[ci]
        local k       = ci - 1
        local rowIdx  = floor(k / perRow)
        local colIdx  = k % perRow
        local cx      = gx + ICON_R + colIdx * (ICON_R * 2 + ICON_GAP)
        local cy      = rowBaseY + rowIdx * (ICON_R * 2 + ROW_GAP)
        local cracked = (g.breakPoint ~= nil) and (inst.remaining == 0)
        self:_drawCoin(cx, cy, g.color or { 0.8, 0.8, 0.8 }, cracked)
        -- Register hover hit only when the circle is within the visible band.
        if cy >= area.y and cy <= area.y + area.h then
          self.hits[#self.hits + 1] = { cx = cx, cy = cy, r = ICON_R, gi = gi, ci = ci }
        end
        -- This is the hovered coin: draw its dots now and flag its flavor.
        if self.hover and self.hover.gi == gi and self.hover.ci == ci then
          self:_drawDots(cx, cy, g.breakPoint, inst.remaining)
          hoverGroupIdx = gi
        end
      end
    end
  end
  lg.setScissor()

  -- Flavor line above the whole group area — only while a visible coin is hovered.
  if hoverGroupIdx then
    local g  = groups[hoverGroupIdx]
    local fl = FLAVOR[g.id]
    if fl then
      lg.setFont(F_FLAVOR)
      lg.setColor(LABEL[1], LABEL[2], LABEL[3])
      lg.printf(fl, area.flavorX, area.flavorY, area.flavorW, "center")
    end
  end

  -- Scrollbar (only when content overflows).
  if self.maxScroll > 0 then
    local trackX = area.x + area.w - 5
    local trackH = area.h
    local thumbH = max(20, trackH * (area.h / (area.h + self.maxScroll)))
    local thumbY = area.y + (self.scroll / self.maxScroll) * (trackH - thumbH)
    lg.setColor(INK[1], INK[2], INK[3], 0.15)
    lg.rectangle("fill", trackX, area.y, 4, trackH, 2, 2)
    lg.setColor(INK[1], INK[2], INK[3], 0.50)
    lg.rectangle("fill", trackX, thumbY, 4, thumbH, 2, 2)
  end

  lg.setColor(1, 1, 1, 1)
end

return CoinGroupView
