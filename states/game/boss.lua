-- states/game/boss.lua
-- The boss-fight opponent AI. A self-contained, parallel scorer modelled on
-- marble_event.lua: it runs its own interval timer during runState ==
-- "boss_fight" and adds points to self.bossMarbles. The player scores normally
-- on the same board; both race to fill their half of the tug-of-war bar.
--
-- Public API:
--   M.onFightStart(self)  -- (re)initialise boss + player race state for a fight
--   M.update(self, dt)    -- advance the interval timer; score on each fire
--   M.check(self)         -- returns "player" | "boss" | nil (race outcome)
--   M.flipValue()         -- the derived per-flip boss score (for tests / HUD)
--
-- The boss's per-flip value is DERIVED, never hand-tuned: it is the amount that
-- makes the boss reach BOSS_TARGET in exactly BOSS_FILL_SECONDS, given the
-- average of its interval sequence. Edit the three config constants to retune.

local C = require("states.game.config")

local BOSS_TARGET       = C.BOSS_TARGET
local BOSS_FILL_SECONDS = C.BOSS_FILL_SECONDS
local BOSS_SEQ          = C.BOSS_SEQ
local BOSS_SCORE_MULT   = C.BOSS_SCORE_MULT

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
  self.bossScoreMult  = BOSS_SCORE_MULT        -- read by flip.resolveFlip's gain
end

-- Player points scored since the fight began (their side of the tug-of-war).
function M.playerScore(self)
  return (self.runMarbles or 0) - (self.bossPlayerBase or 0)
end

-- Advance the boss timer. On each fire the boss "flips a coin into the red":
-- adds FLIP_VALUE to its score and advances to the next interval in the
-- wrapping sequence. Cheap; called every frame the fight is live.
function M.update(self, dt)
  self.bossTimer = (self.bossTimer or 0) - dt
  if self.bossTimer > 0 then return end

  self.bossMarbles = (self.bossMarbles or 0) + FLIP_VALUE
  self.bossSeqIdx  = (self.bossSeqIdx % #BOSS_SEQ) + 1
  -- Carry any overshoot into the next interval so timing doesn't drift.
  self.bossTimer   = self.bossTimer + BOSS_SEQ[self.bossSeqIdx]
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
