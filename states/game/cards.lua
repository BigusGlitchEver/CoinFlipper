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

-- ---------- Mixed loadout (bicycle cards + accepted event cards) ----------
-- Event cards (data/event_cards) get added to the same active loadout the
-- player picks at house start, so they appear in the ACTIVE CARDS sidebar and
-- their effects apply each floor. An event def is distinguished by .effectTag
-- (and uses .key instead of .id).

function Cards.count() return #Cards.activeDefs end

-- Appends an event-card def to the active loadout.
function Cards.addEvent(def)
  if not def then return end
  local n = #Cards.activeDefs + 1
  Cards.activeDefs[n] = def
  Cards.activeIds[n]  = def.key or def.id
end

-- Replaces the active card in slot i with def (used by the offer's swap step).
function Cards.replaceAt(i, def)
  if not def or not Cards.activeDefs[i] then return end
  Cards.activeDefs[i] = def
  Cards.activeIds[i]  = def.key or def.id
end

return Cards
