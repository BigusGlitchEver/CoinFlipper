-- entities/player_coin.lua
-- A PLAYER-OWNED coin on the flip board. Separate from entities/coin.lua (the
-- board objects): this one carries a coin definition (data/player_coins/<id>)
-- and a degradation tracker, and it can enter a permanent BROKEN state.
--
-- A broken coin is purely visual debris: it stays exactly where it landed and
-- is invisible to every mechanic (the tool skips it, chains skip it, replenish
-- ignores it). The flip path is responsible for resolving the score FIRST,
-- then calling onScore(); if that returns true the coin flips to broken.
--
-- Public API:
--   PlayerCoin(def, x, y, radius)   constructor
--   :onScore()  -> bool             advance wear; true on the breaking flip
--   :draw()                          normal disc, or two cracked grey halves

local Object = require("lib.classic")

local lg  = love.graphics
local pi  = math.pi
local rad = math.rad

local PlayerCoin = Object:extend()

-- Broken-state palette (desaturated debris).
local BROKEN_FILL = { 0.55, 0.55, 0.55 }
local BROKEN_EDGE = { 0.30, 0.30, 0.30 }
local CRACK_COL   = { 0.18, 0.18, 0.18 }
local TILT        = rad(15)   -- each half rotates this much (opposing)

-- One-flip-from-breaking crack: a dark-ink zigzag across ~half the coin face.
-- Points are coin-local (relative to centre, scaled by radius), so the crack
-- scales with any coin size. Drawn over the live coin (NOT the broken state).
local NEAR_CRACK_COL = { 0x2A/255, 0x1A/255, 0x0A/255, 0.75 }
local NEAR_CRACK_PTS = {
  { -0.15, -0.55 }, { 0.10, -0.15 }, { -0.10, 0.20 }, { 0.15, 0.55 },
}

function PlayerCoin:new(def, x, y, radius)
  self.def      = def
  self.x        = x or 0
  self.y        = y or 0
  self.radius   = radius or 24
  self.tracker  = (def and def.newTracker) and def.newTracker() or nil
  self.broken   = false
  -- Mirror the board-coin flags so existing systems treat this uniformly.
  self.used     = false
  self.flipping = false
end

-- Call once per scoring flip (AFTER the score has been applied). Advances the
-- degradation tracker; if the coin breaks it flips to the broken state and
-- returns true. Coins with no tracker (or no break point) never break.
function PlayerCoin:onScore()
  if not self.tracker then return false end
  if self.tracker:onScore() then
    self.broken = true
    return true
  end
  return false
end

-- Draws the two cracked grey halves centered on the coin's landing position.
function PlayerCoin:_drawBroken()
  local x, y, r = self.x, self.y, self.radius
  local gap = r * 0.12   -- small separation so the split reads

  -- Left half: shifted left, rotated the opposite way to the right half.
  lg.push()
  lg.translate(x - gap, y)
  lg.rotate(-TILT)
  lg.setColor(BROKEN_FILL)
  lg.arc("fill", 0, 0, r, pi * 0.5, pi * 1.5)
  lg.setColor(BROKEN_EDGE)
  lg.setLineWidth(2)
  lg.arc("line", "closed", 0, 0, r, pi * 0.5, pi * 1.5)
  lg.pop()

  -- Right half: shifted right, opposing tilt.
  lg.push()
  lg.translate(x + gap, y)
  lg.rotate(TILT)
  lg.setColor(BROKEN_FILL)
  lg.arc("fill", 0, 0, r, -pi * 0.5, pi * 0.5)
  lg.setColor(BROKEN_EDGE)
  lg.setLineWidth(2)
  lg.arc("line", "closed", 0, 0, r, -pi * 0.5, pi * 0.5)
  lg.pop()

  -- Jagged crack down the middle (top to bottom, zig-zagging side to side).
  lg.setColor(CRACK_COL)
  lg.setLineWidth(2)
  local steps = 5
  local px, py = x, y - r
  for i = 1, steps do
    local ny = (y - r) + (2 * r) * (i / steps)
    local nx = x
    if i < steps then nx = x + ((i % 2 == 0) and -1 or 1) * (r * 0.14) end
    lg.line(px, py, nx, ny)
    px, py = nx, ny
  end

  lg.setColor(1, 1, 1, 1)
end

-- True when the coin is exactly one scoring flip from breaking (and not yet
-- broken): (breakPoint - scoringFlips) == 1. Driven entirely by the degradation
-- tracker already on the coin — breakPoint and the scoring-flip count (calls)
-- both live there. Coins with no break point (e.g. Basic) never crack.
function PlayerCoin:isCracked()
  if self.broken then return false end
  local t = self.tracker
  return t ~= nil and t.breakPoint ~= nil and (t.breakPoint - t.calls) == 1
end

function PlayerCoin:draw()
  if self.broken then
    self:_drawBroken()
    return
  end
  local c = (self.def and self.def.color) or { 0.80, 0.80, 0.80 }
  lg.setColor(c[1], c[2], c[3])
  lg.circle("fill", self.x, self.y, self.radius)
  lg.setColor(0.20, 0.20, 0.20)
  lg.setLineWidth(2)
  lg.circle("line", self.x, self.y, self.radius)

  -- One flip from breaking: draw the half-face crack over the coin (before any
  -- overlay effects). Hardcoded zigzag points, scaled to the coin radius.
  if self:isCracked() then
    local x, y, r = self.x, self.y, self.radius
    lg.setColor(NEAR_CRACK_COL)
    lg.setLineWidth(2)
    local p = NEAR_CRACK_PTS
    lg.line(
      x + p[1][1] * r, y + p[1][2] * r,
      x + p[2][1] * r, y + p[2][2] * r,
      x + p[3][1] * r, y + p[3][2] * r,
      x + p[4][1] * r, y + p[4][2] * r)
  end

  lg.setColor(1, 1, 1, 1)
end

return PlayerCoin
