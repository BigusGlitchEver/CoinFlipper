-- states/game/cards.lua
-- Active-card store for the current floor. cards_select.lua calls
-- Cards.setActive(ids) when the player confirms their picks; game.lua reads
-- Cards.activeDefs to rebuild the sidebar panel after the slide-out completes.
--
-- Two parallel arrays are kept in sync:
--   activeIds  — id strings (used by the effect system to check which cards
--                are in play; also persisted across floors by cards_select)
--   activeDefs — full card def tables from data/cards/, parallel to activeIds
--                (used by the sidebar panel so it can display name / art)

local CardData = require("data.cards")

local Cards = {}

-- Pre-allocated arrays — reused in place so setActive never churns tables.
Cards.activeIds  = {}
Cards.activeDefs = {}

-- Call on confirm. selectedIds is a scratch array of id strings; we copy it
-- so the caller can reuse their buffer immediately afterwards.
function Cards.setActive(selectedIds)
  local ids  = Cards.activeIds
  local defs = Cards.activeDefs
  for i = #ids,  1, -1 do ids[i]  = nil end
  for i = #defs, 1, -1 do defs[i] = nil end
  if selectedIds then
    for i = 1, #selectedIds do
      local id   = selectedIds[i]
      ids[i]  = id
      defs[i] = CardData.byId(id)   -- may be nil if id is unknown (safe)
    end
  end
  return ids
end

return Cards
