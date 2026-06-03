-- states/game/boss.lua
-- The boss-fight opponent AI. A self-contained, parallel scorer modelled on
-- marble_event.lua: it runs its own interval timer during runState ==
-- "boss_fight". At each interval the boss grabs a random LIVE board coin and
-- physically flips it into a scoring zone (preferring a spot clear of other
-- coins). The boss banks a FIXED amount per flip — derived so it reaches
-- BOSS_TARGET in BOSS_FILL_SECONDS — regardless of which zone the coin lands
-- in; the visible flip is flavour, the score is the schedule.
--
-- Public API:
--   M.onFightStart(self)  -- (re)initialise boss + player race state for a fight
--   M.update(self, dt)    -- advance the interval timer; flip on each fire
--   M.check(self)         -- returns "player" | "boss" | nil (race outcome)
--   M.flipValue()         -- the derived per-flip boss score (for tests / HUD)
--   M.playerScore(self)   -- player points earned since the fight began
--
-- The per-flip value is DERIVED, never hand-tuned: it is the amount that makes
-- the boss reach BOSS_TARGET in exactly BOSS_FILL_SECONDS, given the average of
-- its interval sequence. Edit the config constants to retune.

local C = require("states.game.config")
local L = require("states.game.layout")

local BOSS_TARGET       = C.BOSS_TARGET
local BOSS_FILL_SECONDS = C.BOSS_FILL_SECONDS
local BOSS_SEQ          = C.BOSS_SEQ

local random = math.random
local atan2  = math.atan2
local sqrt   = math.sqrt
local max    = math.max

local BOSS_ARC = 70   -- visible arc height (px) for the boss's flip

local M = {}

-- Average interval across the repeating sequence.
local function avgInterval()
  local sum = 0
  for i = 1, #BOSS_SEQ do sum = sum + BOSS_SEQ[i] end
  return sum / #BOSS_SEQ
end

-- Derived per-flip boss score: BOSS_TARGET spread across the number of flips
-- the boss gets in BOSS_FILL_SECONDS. Computed once at load (config is static).
local FLIP_VALUE = math.floor(BOSS_TARGET * avgInterval() / BOSS_FILL_SECONDS + 0.5)
function M.flipValue() return FLIP_VALUE end

-- Begin (or restart) a boss fight. Resets the boss's score + interval timer and
-- records the player's marble baseline so the tug-of-war measures only points
-- earned DURING the fight, not the whole run total.
function M.onFightStart(self)
  self.bossMarbles    = 0
  self.bossSeqIdx     = 1
  self.bossTimer      = BOSS_SEQ[1]            -- seconds until the first boss flip
  self.bossPlayerBase = self.runMarbles or 0  -- player's race progress starts here
  self.bossScoreMult  = C.BOSS_SCORE_MULT      -- read by flip.resolveFlip's gain
end

-- Player points scored since the fight began (their side of the tug-of-war).
function M.playerScore(self)
  return (self.runMarbles or 0) - (self.bossPlayerBase or 0)
end

-- Picks the boss's next flip: a random live (clickable) board coin and a target
-- landing point inside a scoring zone. Up to 30 samples look for a point clear
-- of every other coin; the first sample is kept as a fallback so a crowded board
-- still yields a flip. Returns (coin, tx, ty), or nil if no eligible coin/zone.
local function pickBossFlip(self)
  local coins = self.coins
  if not coins or #coins == 0 then return nil end
  local zones = L.zones
  if not zones or #zones == 0 then return nil end

  -- Collect the boss's OWN live coins (not mid-flip, not already retired). The
  -- boss is only ever allowed to flip isBossCoin coins; player/food coins are
  -- off-limits to it. When none remain the caller scores abstractly and the
  -- per-frame update replenishes a fresh batch (see update.lua).
  local live, n = nil, 0
  for i = 1, #coins do
    local cc = coins[i]
    if cc.isBossCoin and not cc.flipping and not cc.used then
      n = n + 1
      live = live or {}
      live[n] = cc
    end
  end
  if n == 0 then return nil end
  local coin = live[random(n)]
  local cr   = coin.radius

  local fbx, fby
  for _ = 1, 30 do
    local z  = zones[random(#zones)]
    local tx = z.x + cr + random() * max(0, z.w - 2 * cr)
    local ty = z.y + cr + random() * max(0, z.h - 2 * cr)
    if not fbx then fbx, fby = tx, ty end
    local clear = true
    for i = 1, #coins do
      local oc = coins[i]
      if oc ~= coin then
        local dx, dy = tx - oc.x, ty - oc.y
        local minD   = cr + oc.radius + 6
        if dx * dx + dy * dy < minD * minD then clear = false; break end
      end
    end
    if clear then return coin, tx, ty end
  end
  return coin, fbx, fby
end

-- Performs one boss flip: launch a live coin into a zone and bank FLIP_VALUE
-- when it lands. The boss uses its OWN landing callback (never the player's
-- resolveFlip), so the points go to bossMarbles and the coin is retired. If the
-- board has no eligible coin, score abstractly so the boss stays on schedule.
function M.doFlip(self)
  local coin, tx, ty = pickBossFlip(self)
  if not coin then
    self.bossMarbles = (self.bossMarbles or 0) + FLIP_VALUE
    return
  end
  local dx, dy = tx - coin.x, ty - coin.y
  local angle  = atan2(dy, dx)
  local power  = sqrt(dx * dx + dy * dy)
  -- The boss banks its fixed score on landing; the flipped coin retires like
  -- any scored coin.
  coin:launch(angle, power, BOSS_ARC, nil, function()
    self.bossMarbles = (self.bossMarbles or 0) + FLIP_VALUE
    coin.used = true
  end)
end

-- Advance the boss timer. On each fire the boss flips a coin (see doFlip) and
-- advances to the next interval in the wrapping sequence. Cheap; called every
-- frame the fight is live.
function M.update(self, dt)
  self.bossTimer = (self.bossTimer or 0) - dt
  if self.bossTimer > 0 then return end

  self.bossSeqIdx = (self.bossSeqIdx % #BOSS_SEQ) + 1
  -- Carry any overshoot into the next interval so timing doesn't drift.
  self.bossTimer  = self.bossTimer + BOSS_SEQ[self.bossSeqIdx]
  M.doFlip(self)
end

-- Race outcome check. Returns "player" if the player reached the target first,
-- "boss" if the boss did, or nil if the fight is still ongoing. The player is
-- checked first so a simultaneous-frame tie favours the player.
function M.check(self)
  if M.playerScore(self) >= BOSS_TARGET then return "player" end
  if (self.bossMarbles or 0) >= BOSS_TARGET then return "boss" end
  return nil
end

return M
