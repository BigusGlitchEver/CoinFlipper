-- states/game/hover.lua
-- Hover / conflict resolution for the flip board: which coin the tool is armed
-- on, and the contact point the next flip would use. Pure functions over the
-- game state `self`; no drawing, no input.
--
--   M.updateArmed(self)   -- set hoveredCoin + armedDotX/Y from the selection
--   M.refreshHover(self)  -- recompute the conflict set from the tool position

local C    = require("states.game.config")
local L    = require("states.game.layout")
local Flip = require("states.game.flip")

local TOOL_TRIANGLE = C.TOOL_TRIANGLE

local M = {}

-- Computes hoveredCoin + armedDotX/Y from the currently selected pair.
function M.updateArmed(self)
  if self.conflictCount == 0 then
    self.hoveredCoin = nil
    self.armedDotX   = nil
    self.armedDotY   = nil
    return
  end
  local i    = (self.conflictCount == 1) and 1 or self.conflictIdx
  local pair = self.conflictDots[i]
  self.hoveredCoin = pair.coin
  self.armedDotX   = pair.contactX
  self.armedDotY   = pair.contactY
end

-- Recompute hover/conflict state from the current tool position. Preserves the
-- player's A/D selection across jitter by matching on coin identity.
function M.refreshHover(self)
  local prevCoin
  if self.conflictCount > 0 then
    local prev = self.conflictDots[self.conflictIdx]
    if prev then prevCoin = prev.coin end
  end

  local count = Flip.findPressedCoin(
    self.coins, self.toolX, self.toolY, L.toolR, self.conflictDots,
    self.toolType == TOOL_TRIANGLE)
  self.conflictCount = count

  if count <= 1 then
    self.conflictIdx = 1
  else
    local newIdx = 1
    if prevCoin then
      for i = 1, count do
        local p = self.conflictDots[i]
        if p.coin == prevCoin then newIdx = i; break end
      end
    end
    self.conflictIdx = newIdx
  end

  M.updateArmed(self)
end

return M
