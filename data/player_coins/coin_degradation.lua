-- data/player_coins/coin_degradation.lua
-- Shared wear/break logic for player-owned coins. Each player coin instance
-- gets its own tracker (via newTracker() in its definition file). The tracker
-- counts scoring flips and decides when the coin breaks.
--
-- Rules:
--   • The FIRST scoring flip is always safe (grace). Wear still accumulates,
--     but the coin can never break on flip 1 unless grace is disabled.
--   • The coin breaks on the scoring flip where accumulated wear first reaches
--     breakPoint. With the default step of 1, that's the breakPoint-th flip.
--   • breakPoint == nil means the coin never breaks.
--
-- Constructor:
--   new(breakPoint, opts)
--     breakPoint : number | nil   wear needed to break (nil = never breaks)
--     opts.step  : number = 1      wear added per scoring flip (heavy coin = 2)
--     opts.grace : bool   = true   first-flip safety (glass coin sets false)
--
-- Tracker API:
--   tracker:onScore()  -> bool   call per scoring flip; true if it breaks now
--   tracker:reset()              reset wear + flip count
--   tracker:getWear() -> number  accumulated wear (== flip count when step==1)

local Degradation = {}
Degradation.__index = Degradation

function Degradation.new(breakPoint, opts)
  opts = opts or {}
  return setmetatable({
    breakPoint = breakPoint,
    wear       = 0,
    calls      = 0,
    step       = opts.step or 1,
    grace      = opts.grace ~= false,   -- default true unless explicitly false
  }, Degradation)
end

-- Call on each scoring flip. Returns true exactly once — on the flip that
-- breaks the coin. The caller is expected to resolve the score FIRST, then act
-- on a true return (the breaking flip still scores normally).
function Degradation:onScore()
  self.calls = self.calls + 1
  self.wear  = self.wear + self.step
  if not self.breakPoint then return false end          -- never breaks
  if self.grace and self.calls == 1 then return false end -- first flip is safe
  return self.wear >= self.breakPoint
end

function Degradation:reset()
  self.wear  = 0
  self.calls = 0
end

function Degradation:getWear()
  return self.wear
end

return Degradation
