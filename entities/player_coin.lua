-- entities/player_coin.lua
-- A player-owned coin on the flip board. Extends entities/coin.lua so it
-- inherits all flight physics (launch, arc animation, wall bounce, trail).
-- Adds a degradation tracker that drives two extra visual states:
--   CRACKED  : one scoring flip from breaking — zigzag line across the face
--   BROKEN   : tracker triggered — coin splits into two tilted grey halves
--
-- A broken coin is visual debris only: the tool, chain reactions, and replenish
-- all skip it (they check coin.broken). The flip path calls :onScore() AFTER
-- resolving the score so the breaking flip still earns its marbles.
--
-- Public API (beyond Coin's):
--   PlayerCoin(def, x, y, radius)
--   :onScore()   -> bool    advance wear; returns true on the breaking flip
--   :isCracked() -> bool    one flip from breaking (drives the crack overlay)

local Coin = require("entities.coin")

local lg  = love.graphics
local pi  = math.pi
local rad = math.rad

local PlayerCoin = Coin:extend()

-- Broken-state palette (desaturated debris).
local BROKEN_FILL = { 0.55, 0.55, 0.55 }
local BROKEN_EDGE = { 0.30, 0.30, 0.30 }
local CRACK_COL   = { 0.18, 0.18, 0.18 }
local TILT        = rad(15)

-- Pre-breaking crack overlay: zigzag points in coin-local normalised space.
local NEAR_CRACK_COL = { 0x2A/255, 0x1A/255, 0x0A/255, 0.75 }
local NEAR_CRACK_PTS = {
  { -0.15, -0.55 }, { 0.10, -0.15 }, { -0.10, 0.20 }, { 0.15, 0.55 },
}

function PlayerCoin:new(def, x, y, radius)
  -- Initialise all Coin fields (position, flipping, tier, arc state, etc.).
  PlayerCoin.super.new(self, x, y, radius)

  self.def          = def
  self.isPlayerCoin = true
  self.tracker      = (def and def.newTracker) and def.newTracker() or nil
  self.broken       = false
  self.scoringFlips = 0
  self.breakPoint   = def and def.breakPoint   -- exposed for smoke-test checks
  self.playerColor  = def and def.color        -- overrides tier fill in Coin:draw
  -- Set itemType to the coin's id so spawn/replenish checks work correctly.
  self.itemType     = (def and def.id) or "coin"
  -- House-coin mechanics (nil for ordinary player coins). flip.lua reads these.
  self.mechanic           = def and def.mechanic            -- e.g. "push" (Cat Coin)
  self.powerMult          = def and def.powerMult           -- e.g. 1.3 (Protein)
  self.onBreakSpawnBasics = def and def.onBreakSpawnBasics  -- e.g. 2 (Cookie)
  self.scoreMult          = (def and def.scoreMult) or self.scoreMult
end

-- Advances the degradation tracker. Returns true on the flip that breaks the
-- coin (the score is already banked; the caller sets coin.broken).
function PlayerCoin:onScore()
  self.scoringFlips = self.scoringFlips + 1
  if not self.tracker then return false end
  if self.tracker:onScore() then
    self.broken = true
    return true
  end
  return false
end

-- True when the NEXT scoring flip would break this coin — i.e. it's one flip
-- from breaking. Predicts the tracker's next onScore() without mutating it, so
-- it's correct for fast-wear coins too (Heavy/Protein add 2 wear per flip, so
-- they crack a flip earlier than a call-count would suggest).
function PlayerCoin:isCracked()
  if self.broken then return false end
  local t = self.tracker
  if not t or not t.breakPoint then return false end
  local nextCalls = t.calls + 1
  local nextWear  = t.wear + t.step
  if t.grace and nextCalls == 1 then return false end  -- next flip is still the safe one
  return nextWear >= t.breakPoint
end

-- Two tilted grey halves with a jagged crack between them.
function PlayerCoin:_drawBroken()
  local x, y, r = self.x, self.y, self.radius
  local gap = r * 0.12
  lg.push()
  lg.translate(x - gap, y)
  lg.rotate(-TILT)
  lg.setColor(BROKEN_FILL)
  lg.arc("fill", 0, 0, r, pi * 0.5, pi * 1.5)
  lg.setColor(BROKEN_EDGE); lg.setLineWidth(2)
  lg.arc("line", "closed", 0, 0, r, pi * 0.5, pi * 1.5)
  lg.pop()

  lg.push()
  lg.translate(x + gap, y)
  lg.rotate(TILT)
  lg.setColor(BROKEN_FILL)
  lg.arc("fill", 0, 0, r, -pi * 0.5, pi * 0.5)
  lg.setColor(BROKEN_EDGE); lg.setLineWidth(2)
  lg.arc("line", "closed", 0, 0, r, -pi * 0.5, pi * 0.5)
  lg.pop()

  lg.setColor(CRACK_COL); lg.setLineWidth(2)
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

function PlayerCoin:draw()
  -- Broken: debris only — skip all flight rendering.
  if self.broken then
    self:_drawBroken()
    return
  end

  -- Delegate to Coin:draw() for the full flight pipeline:
  -- shadow, tumble squash, motion trail, disc (using self.playerColor),
  -- and the leading-edge indicator. The icon section in Coin:draw() is
  -- guarded by `not self.isPlayerCoin` so it's already skipped.
  PlayerCoin.super.draw(self)

  -- Crack overlay: zigzag across the coin face one flip before breaking.
  -- Drawn at (self.x, self.y - self.z) so it tracks the coin during flight.
  if self:isCracked() then
    local x  = self.x
    local y  = self.y - (self.z or 0)
    local r  = self.radius
    lg.setColor(NEAR_CRACK_COL[1], NEAR_CRACK_COL[2],
                NEAR_CRACK_COL[3], NEAR_CRACK_COL[4])
    lg.setLineWidth(2)
    local p = NEAR_CRACK_PTS
    lg.line(x + p[1][1]*r, y + p[1][2]*r,
            x + p[2][1]*r, y + p[2][2]*r,
            x + p[3][1]*r, y + p[3][2]*r,
            x + p[4][1]*r, y + p[4][2]*r)
    lg.setColor(1, 1, 1, 1)
  end
end

return PlayerCoin
