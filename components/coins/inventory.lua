-- components/coins/inventory.lua
-- The player's owned-coin counts, keyed by coin id (e.g. "cookie_coin" -> 10).
-- A flat session-spanning table with add / spend / count helpers. The coin
-- collection overlay reads counts from here; conquering a house adds coins here.
--
-- TODO: persist to a save file when the save system is implemented.

local Inventory = {}

Inventory.counts = {}

-- Adds n (default 1) of a coin id.
function Inventory.add(id, n)
  if not id then return end
  Inventory.counts[id] = (Inventory.counts[id] or 0) + (n or 1)
end

-- Spends n (default 1) of a coin id. Returns true if successful, false if the
-- player doesn't own enough (count is left unchanged on failure).
function Inventory.spend(id, n)
  n = n or 1
  local have = Inventory.counts[id] or 0
  if have < n then return false end
  Inventory.counts[id] = have - n
  return true
end

function Inventory.count(id)
  return Inventory.counts[id] or 0
end

-- Test / new-game helper.
function Inventory.reset()
  Inventory.counts = {}
end

return Inventory
