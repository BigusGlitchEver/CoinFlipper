-- states/game/cards.lua
-- Active-card effect wiring for a floor. The pre-floor card-selection phase
-- (states/game/cards_select.lua) calls Cards.setActive(ids) the moment the
-- player confirms their 3 picks; this module records the chosen card ids so
-- the effect system can read them while the floor plays out.
--
-- For now this is a thin store: it just holds the active id list. The real
-- per-card effect hooks (scoring multipliers, zone tweaks, safety nets, ...)
-- will grow here as the card system is designed. Keeping the boundary tiny
-- means CardsSelect only ever touches setActive().

local Cards = {}

-- Reused in place so setActive never churns a new table.
Cards.activeIds = {}

-- selectedIds: an array of card id strings chosen for the upcoming floor.
-- Copied into Cards.activeIds (the caller may reuse its own scratch array).
function Cards.setActive(selectedIds)
  local out = Cards.activeIds
  for i = #out, 1, -1 do out[i] = nil end
  if selectedIds then
    for i = 1, #selectedIds do out[i] = selectedIds[i] end
  end
  return out
end

return Cards
