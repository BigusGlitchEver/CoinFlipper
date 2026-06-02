-- components/player/collection.lua
-- The player's PERSISTENT, session-spanning belongings: which cards they own
-- (id → count), which coins they own (id → count), and the saved card loadout
-- (up to 3 card ids carried into a run). This survives between runs, so cards
-- bought in the shop show up as owned in the next run's card-select screen.
--
-- This is the single source of truth for ownership. The card-select screen reads
-- it to decide which cards are selectable; the shop writes to it on purchase.
-- Coins are tracked here too so shop coin purchases have a home, though the coin
-- pouch UI still reads its own placeholder until it is wired to this component.
--
-- TODO: persist to save file when save system is implemented

local CardData = require("data.cards")

local Collection = {}

Collection.MAX_LOADOUT = 3

-- id → count maps, and the ordered loadout list. Populated by _ensureInit().
Collection.cards   = nil
Collection.coins   = nil
Collection.loadout = nil

-- Grants the starting collection. With the current small card set the player
-- starts owning EVERY defined card, so nothing is mysteriously locked / unclickable
-- on the run-start card-select screen (the shop still sells duplicates).
-- TODO: when the card pool grows, narrow this to a starter hand so most cards
-- are earned from the shop instead of owned up front.
local function grantStarter()
  for i = 1, #CardData.cards do
    local id = CardData.cards[i].id
    Collection.cards[id] = (Collection.cards[id] or 0) + 1
  end
end

-- Lazily builds the starting collection the first time anything reads it. Idempotent.
local function ensureInit()
  if Collection.cards then return end
  Collection.cards   = {}
  Collection.coins   = {}
  Collection.loadout = {}
  grantStarter()
end

-- ---------- Cards ----------

function Collection.cardCount(id)
  ensureInit()
  return Collection.cards[id] or 0
end

function Collection.ownsCard(id)
  return Collection.cardCount(id) > 0
end

-- Adds one copy of a card (shop purchase).
function Collection.addCard(id)
  ensureInit()
  Collection.cards[id] = (Collection.cards[id] or 0) + 1
end

-- ---------- Loadout ----------

function Collection.getLoadout()
  ensureInit()
  return Collection.loadout
end

function Collection.loadoutCount()
  ensureInit()
  return #Collection.loadout
end

function Collection.isInLoadout(id)
  ensureInit()
  for i = 1, #Collection.loadout do
    if Collection.loadout[i] == id then return true end
  end
  return false
end

-- Toggles a card in/out of the loadout. Only owned cards may be added, and the
-- loadout caps at MAX_LOADOUT (a click past the cap is a no-op). Returns the new
-- membership state (true = now in loadout).
function Collection.toggleLoadout(id)
  ensureInit()
  local lo = Collection.loadout
  for i = 1, #lo do
    if lo[i] == id then
      table.remove(lo, i)
      return false
    end
  end
  if not Collection.ownsCard(id) then return false end
  if #lo >= Collection.MAX_LOADOUT then return false end
  lo[#lo + 1] = id
  return true
end

-- Replaces the loadout wholesale (card-select confirm). Copies the ids in,
-- dropping any not owned and anything past the cap.
function Collection.setLoadout(ids)
  ensureInit()
  local lo = Collection.loadout
  for i = #lo, 1, -1 do lo[i] = nil end
  if ids then
    for i = 1, #ids do
      if #lo >= Collection.MAX_LOADOUT then break end
      if Collection.ownsCard(ids[i]) then lo[#lo + 1] = ids[i] end
    end
  end
end

-- ---------- Coins ----------

function Collection.coinCount(id)
  ensureInit()
  return Collection.coins[id] or 0
end

-- Adds n copies of a coin (shop sells coins in packs).
function Collection.addCoins(id, n)
  ensureInit()
  Collection.coins[id] = (Collection.coins[id] or 0) + (n or 1)
end

-- ---------- Test / new-game helper ----------

-- Wipes everything and re-grants the starter. (Not used in normal flow yet; the
-- collection persists for the whole session. Handy for tests / a real new-game.)
function Collection.reset()
  Collection.cards   = nil
  Collection.coins   = nil
  Collection.loadout = nil
  ensureInit()
end

return Collection
