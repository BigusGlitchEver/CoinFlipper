-- components/coins/inventory.lua
-- The player's owned-coin counts, keyed by coin id (e.g. "cookie_coin" -> 10).
-- A flat session-spanning table with add / spend / count helpers. The coin
-- collection overlay reads counts from here; conquering a house adds coins here.
--
-- TODO: persist to a save file when the save system is implemented.

local Inventory = {}

Inventory.counts = {}
Inventory._inited = false

-- Starting coins the player owns on a fresh game. Basics plus a small spread of
-- the early player coins so the pre-run pouch isn't empty; everything else is
-- earned from the shop (purchases) and bosses (house coins).
local STARTER = {
  basic_coin  = 8,
  split_coin  = 3,
  heavy_coin  = 1,
  lucky_coin  = 2,
  glass_coin  = 5,
  sticky_coin = 4,
}

-- Grants the starter set the first time the inventory is read/written.
local function ensureInit()
  if Inventory._inited then return end
  Inventory._inited = true
  for id, n in pairs(STARTER) do
    Inventory.counts[id] = (Inventory.counts[id] or 0) + n
  end
end

-- Adds n (default 1) of a coin id.
function Inventory.add(id, n)
  if not id then return end
  ensureInit()
  Inventory.counts[id] = (Inventory.counts[id] or 0) + (n or 1)
end

-- Spends n (default 1) of a coin id. Returns true if successful, false if the
-- player doesn't own enough (count is left unchanged on failure).
function Inventory.spend(id, n)
  ensureInit()
  n = n or 1
  local have = Inventory.counts[id] or 0
  if have < n then return false end
  Inventory.counts[id] = have - n
  return true
end

function Inventory.count(id)
  ensureInit()
  return Inventory.counts[id] or 0
end

-- Test / new-game helper: wipe everything and re-grant the starter.
function Inventory.reset()
  Inventory.counts = {}
  Inventory._inited = false
  ensureInit()
end

return Inventory
