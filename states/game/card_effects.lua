-- states/game/card_effects.lua
-- Thin dispatcher: resets per-floor effect flags, then calls each active
-- card's onApply(self, L) so the card's own file handles its logic.
-- Called by rebuildCardPanel() in states/game.lua once the card-select
-- slide-out finishes and the floor begins.

local Cards = require("states.game.cards")
local L     = require("states.game.layout")

local M = {}

function M.apply(self)
  -- Reset all per-floor flags so stale effects don't bleed into the next floor.
  self.doubleNextFlip   = false
  self.safetyNetCharges = 0
  self.cursedChainMult  = 1
  self.cardScoreMult    = 1   -- Lucky Seven (and any future flat score boosts)

  local ids  = Cards.activeIds
  local defs = Cards.activeDefs
  for i = 1, #ids do
    local def = defs[i]
    if def and def.onApply then
      def.onApply(self, L)
    end
  end
end

return M
