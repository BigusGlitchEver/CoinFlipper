-- states/game/update.lua
-- The per-frame game update: advances the card-select animation, runs the
-- shared board simulation for both normal play and the boss fight, and applies
-- each mode's end-condition (floor target + flip budget, or the tug-of-war
-- race). Pure function over the game state `self`; game.lua's Game:update
-- delegates straight here.

local C                = require("states.game.config")
local MarbleEvent      = require("states.game.marble_event")
local Boss             = require("states.game.boss")
local Spawn            = require("states.game.spawn")
local CardsSelect      = require("states.game.cards_select")
local CoinsSelect      = require("states.game.coins_select")
local Hover            = require("states.game.hover")
local Lifecycle        = require("states.game.lifecycle")
local EventCardEffects = require("states.game.event_card_effects")

local lm = love.mouse

local FLOOR_THRESHOLDS = C.FLOOR_THRESHOLDS

local M = {}

function M.run(self, dt)
  self.toolX, self.toolY = lm.getPosition()

  -- Run-start CARD selection: only the panel's slide animation advances. When
  -- the player confirms ("LET'S GO!"), open the COIN selection screen next.
  if self.runState == "selecting" then
    if CardsSelect.update(self, dt) then
      Lifecycle.enterCoinSelect(self, "floor")
    end
    return
  end

  -- COIN selection (before every floor + the boss): when the player confirms
  -- ("CONTINUE"), start whatever it was gating (floor or boss fight).
  if self.runState == "coins_selecting" then
    if CoinsSelect.update(self, dt) then
      Lifecycle.startAfterCoinSelect(self)
    end
    return
  end

  -- Freeze gameplay when an overlay is showing. Both normal play and the boss
  -- fight run the same per-frame board simulation below; only the end-condition
  -- differs (floor target + flip budget vs. the tug-of-war race).
  local rs = self.runState
  if rs ~= "playing" and rs ~= "boss_fight" then return end

  Hover.refreshHover(self)
  for i = 1, #self.coins do self.coins[i]:update(dt) end
  MarbleEvent.update(self, dt)
  if self.activeCoin and not self.activeCoin.flipping then
    self.activeCoin = nil
  end
  if self.multiplier ~= self._prevMult then
    if self.multiplier > (self._prevMult or 1) then
      self.multBounce = 0.28
    end
    self._prevMult = self.multiplier
  end
  if self.marbles ~= self._prevMarbles then
    if self.marbles > (self._prevMarbles or 0) then
      self.scoreFlash = 0.20
    end
    self._prevMarbles = self.marbles
  end
  if self.multBounce  > 0 then self.multBounce  = self.multBounce  - dt end
  if self.scoreFlash  > 0 then self.scoreFlash  = self.scoreFlash  - dt end
  if self.bonusFlash  > 0 then self.bonusFlash  = self.bonusFlash  - dt end
  if (self.displayMultTimer or 0) > 0 then
    self.displayMultTimer = self.displayMultTimer - dt
  end
  if self.cardPanel then self.cardPanel:update(dt) end
  EventCardEffects.update(self, dt)

  -- ── Boss fight: unlimited flips, boss timer, race ─────────────────────
  -- The board is NOT restocked during the boss fight, so coins never
  -- auto-appear mid-fight. Everything else plays exactly like a normal floor.
  if rs == "boss_fight" then
    -- Keep the boss stocked: when none of its OWN coins remain flippable and
    -- nothing is still in flight, the boss can't score any more this batch.
    -- If the player is ahead on points at that moment, the player wins outright
    -- (bomb-clearing the boss supply is a legitimate win condition). Otherwise
    -- a fresh batch shows up so the fight continues.
    local liveBoss, anyBossInFlight = 0, false
    for i = 1, #self.coins do
      local cc = self.coins[i]
      if cc.isBossCoin then
        if cc.flipping then
          anyBossInFlight = true
        elseif not cc.used then
          liveBoss = liveBoss + 1
        end
      end
    end
    if liveBoss == 0 and not anyBossInFlight then
      if Boss.playerScore(self) > (self.bossMarbles or 0) then
        Lifecycle.setRunState(self, "boss_win")
        return
      end
      Spawn.scatterBossCoins(self.coins, C.BOSS_COIN_COUNT)
    end

    Boss.update(self, dt)
    local outcome = Boss.check(self)
    if outcome == "player" then
      Lifecycle.setRunState(self, "boss_win")
      return
    elseif outcome == "boss" then
      Lifecycle.setRunState(self, "boss_lose")
      return
    end
    -- Out of coins: once everything has settled (nothing flipping) and no
    -- PLAYER-flippable coins remain, the player can no longer score — their
    -- coins never restock during the boss fight — so the fight is lost. Boss
    -- coins are excluded: the player can't click them, so they don't count.
    local anyFlipping, anyClickable = false, false
    for i = 1, #self.coins do
      local cc = self.coins[i]
      if cc.flipping then
        anyFlipping = true
      elseif not cc.used and not cc.isBossCoin then
        anyClickable = true
      end
    end
    if not anyFlipping and not anyClickable then
      Lifecycle.setRunState(self, "boss_lose")
    end
    return
  end

  -- No artificial restock: the board is only ever added to through natural
  -- means — egg-chain splits, player-coin breaks (Split/Cookie spawning basics),
  -- and the marble-event burst. Coins are never topped up out of nowhere.

  -- Floor target: once reached, just flag it. This surfaces the green
  -- "progress to next floor" arrow on the progress bar but keeps play going —
  -- the clear/win screen only appears when the player clicks that arrow or
  -- runs out of moves.
  -- ecThresholdMult doubles the floor target for the threshold_gamble event card.
  local thresh = (FLOOR_THRESHOLDS[self.floor] or 0) * (self.ecThresholdMult or 1)
  if (self.floorMarbles or 0) >= thresh then
    self.floorTargetMet = true
  end

  -- No-moves check: every coin has settled (nothing flipping) and there are
  -- no clickable coins left (all in their Done/used state) OR the flip budget
  -- is spent. We wait for settle so a final chain still gets its chance. If
  -- the target was met by then it's a clear/win; otherwise it's a loss.
  local anyFlipping, anyClickable = false, false
  for i = 1, #self.coins do
    local c = self.coins[i]
    if c.flipping then
      anyFlipping = true
    elseif not c.used then
      anyClickable = true
    end
  end
  if not anyFlipping and (not anyClickable or (self.flipsLeft or 0) <= 0) then
    if self.floorTargetMet then
      Lifecycle.advanceStage(self)
    else
      Lifecycle.setRunState(self, "lose")
    end
  end
end

return M
