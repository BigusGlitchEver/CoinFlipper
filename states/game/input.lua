-- states/game/input.lua
-- Mouse + keyboard routing for the game state: card-select clicks, overlay
-- button dispatch, debug arrows, the gameplay flip click, and the keyboard
-- shortcuts. Pure functions over the game state `self`; game.lua's
-- Game:mousepressed / keypressed / mousemoved delegate straight here. State
-- transitions are performed via the Lifecycle module.

local StateMachine = require("statemachine")
local Services     = require("services")
local C            = require("states.game.config")
local L            = require("states.game.layout")
local Flip         = require("states.game.flip")
local MarbleEvent  = require("states.game.marble_event")
local Overlays     = require("states.game.overlays")
local CardsSelect  = require("states.game.cards_select")
local CoinsSelect  = require("states.game.coins_select")
local Hover        = require("states.game.hover")
local Lifecycle    = require("states.game.lifecycle")

local TOOL_CIRCLE   = C.TOOL_CIRCLE
local TOOL_TRIANGLE = C.TOOL_TRIANGLE
local PREVIEW_BTN_H = C.PREVIEW_BTN_H
local NEXT_ARROW_X  = C.NEXT_ARROW_X
local NEXT_ARROW_Y  = C.NEXT_ARROW_Y
local NEXT_ARROW_W  = C.NEXT_ARROW_W
local NEXT_ARROW_H  = C.NEXT_ARROW_H

local M = {}

function M.mousepressed(self, x, y, button)
  if button ~= 1 then return end

  -- ── Run-start selection phases: the panel owns all input; board frozen ─
  if self.runState == "selecting" then
    CardsSelect.mousepressed(self, x, y)
    return
  end
  if self.runState == "coins_selecting" then
    CoinsSelect.mousepressed(self, x, y)
    return
  end

  -- ── Overlay click handling ────────────────────────────────────────────
  -- Any state that is not active play is an overlay; its buttons map to action
  -- tokens (geometry lives in overlays.lua) which we dispatch to state changes.
  local rs = self.runState
  if rs ~= "playing" and rs ~= "boss_fight" then
    -- DEBUG convenience: the ► floor-jump arrow, while the boss prompt is up,
    -- skips the fight and ends the run as a win. Checked before the overlay
    -- eats the click below. (boss_fight reaches the ► handler further down.)
    if rs == "boss_prompt"
       and x >= Overlays.DBG_NEXT_X and x <= Overlays.DBG_NEXT_X + Overlays.DBG_W
       and y >= Overlays.DBG_NEXT_Y and y <= Overlays.DBG_NEXT_Y + Overlays.DBG_H then
      Lifecycle.setRunState(self, "boss_win")
      return
    end
    local action = Overlays.hitTest(self, x, y)
    if action == "next_floor" then
      -- Legacy path: the floor-clear flow now goes straight to the event-card
      -- offer in advanceStage, so the between overlay (and this token) no longer
      -- appears. Kept as a safe fallback that advances the floor.
      self.floor = self.floor + 1
      Lifecycle.resetFloor(self)
    elseif action == "visit_shop" then
      -- The shop spends the run's Marbles; it returns to this between overlay.
      StateMachine.switch("shop", { runMarbles = self.runMarbles })
    elseif action == "challenge_boss" then
      -- Pre-boss event-card offer; on take/skip the boss fight begins, VISIT
      -- SHOP then continues into the boss fight after leaving. (Skipped in tests.)
      Lifecycle.offerThenContinue(self, 4, function(s)
        Lifecycle.enterBossFight(s)
      end)
    elseif action == "decline_boss" then
      -- Take the winnings and leave: bank the run, house stays unconquered.
      if Services.bank then Services.bank:deposit(self.runMarbles or 0) end
      StateMachine.switch("map")
    elseif action == "play_again" then
      Lifecycle.enter(self, self.houseName)
    elseif action == "to_map" then
      StateMachine.switch("map")
    end
    return  -- eat all clicks while an overlay is up
  end

  -- ── Special Marble Event: click the rolling marble to burst it ────────
  if MarbleEvent.click(self, x, y) then return end

  -- ── DEBUG floor-jump arrows ───────────────────────────────────────────
  -- ► advances the current stage (floor 3 → boss prompt); ◄ jumps back a floor.
  if x >= Overlays.DBG_NEXT_X and x <= Overlays.DBG_NEXT_X + Overlays.DBG_W
     and y >= Overlays.DBG_NEXT_Y and y <= Overlays.DBG_NEXT_Y + Overlays.DBG_H then
    -- Debug convenience: at the boss, skip the fight and win outright.
    if self.runState == "boss_prompt" or self.runState == "boss_fight" then
      Lifecycle.setRunState(self, "boss_win")
    else
      Lifecycle.advanceStage(self)
    end
    return
  end
  if x >= Overlays.DBG_PREV_X and x <= Overlays.DBG_PREV_X + Overlays.DBG_W
     and y >= Overlays.DBG_PREV_Y and y <= Overlays.DBG_PREV_Y + Overlays.DBG_H then
    if self.floor > 1 then self.floor = self.floor - 1 end
    Lifecycle.resetFloor(self)
    return
  end

  -- ── Normal gameplay clicks ────────────────────────────────────────────
  if x < L.panelW then
    -- Green "progress to next floor" arrow — only active once the target's met.
    if self.floorTargetMet
       and x >= NEXT_ARROW_X and x <= NEXT_ARROW_X + NEXT_ARROW_W
       and y >= NEXT_ARROW_Y and y <= NEXT_ARROW_Y + NEXT_ARROW_H then
      Lifecycle.advanceStage(self)
      return
    end
    local btnY = L.H - PREVIEW_BTN_H - 10   -- 10 = HUD pm constant
    if y >= btnY and y <= btnY + PREVIEW_BTN_H then
      self.trajectoryPreview = not self.trajectoryPreview
    end
    return
  end
  if self.activeCoin then return end                 -- one flip at a time
  self.toolX, self.toolY = x, y
  Hover.refreshHover(self)
  if not self.armedDotX then return end              -- no coin in contact
  -- Boss fight has no flip budget; normal floors spend a shot per flip.
  if rs ~= "boss_fight" then
    if (self.flipsLeft or 0) <= 0 then return end     -- out of shots
    self.flipsLeft = self.flipsLeft - 1
  end
  Flip._fireFlip(self, self.hoveredCoin, self.armedDotX, self.armedDotY, 0)
end

function M.keypressed(self, k)
  -- During coin select, let the screen handle keys first (Escape closes the
  -- coin-collection overlay). Only a consumed key short-circuits.
  if self.runState == "coins_selecting" and CoinsSelect.keypressed(self, k) then
    return
  end

  if not self.activeCoin and self.conflictCount > 1 then
    if k == "a" or k == "left" then
      self.conflictIdx = self.conflictIdx - 1
      if self.conflictIdx < 1 then self.conflictIdx = self.conflictCount end
      Hover.updateArmed(self)
      return
    elseif k == "d" or k == "right" then
      self.conflictIdx = self.conflictIdx + 1
      if self.conflictIdx > self.conflictCount then self.conflictIdx = 1 end
      Hover.updateArmed(self)
      return
    end
  end
  -- DEBUG ONLY: remove before release
  if k == "m" then
    MarbleEvent.trigger(self)
    return
  end
  if k == "escape" then
    StateMachine.switch("map")
  elseif k == "r" then
    Lifecycle.enter(self, self.houseName)
  elseif k == "g" then
    self.debugRegions = not self.debugRegions
  elseif k == "t" then
    self.toolType = (self.toolType == TOOL_TRIANGLE) and TOOL_CIRCLE or TOOL_TRIANGLE
    Hover.refreshHover(self)
  end
end

function M.mousemoved(self, x, y)
  if self.runState == "selecting" then
    CardsSelect.mousemoved(self, x, y)
  elseif self.runState == "coins_selecting" then
    CoinsSelect.mousemoved(self, x, y)
  end
end

function M.wheelmoved(self, x, y)
  if self.runState == "coins_selecting" then
    CoinsSelect.wheelmoved(self, x, y)
  end
end

return M
