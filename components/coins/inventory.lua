-- components/coins/inventory.lua
-- The player's owned coins, keyed by coin id. Each owned coin is an individual
-- INSTANCE with its own stable id (iid) and wear value, so a coin keeps its
-- identity across the whole loop: map collection -> picked into a run -> flipped
-- on the board (wear accrues) -> back to the map collection, now more worn (or
-- gone, if it broke). Wear is written live from the board (states/game/flip.lua)
-- via applyWear / removeInstance, so the inventory is always the single truth.
--
-- The count is simply how many instances a coin id has; add/spend/count keep
-- working in count terms for callers that don't care about identity (shop
-- grants, boss rewards). The collection screens read per-instance wear (wearList
-- for read-only display, list for selection that must track which coin is which).
--
-- TODO: persist to a save file when the save system is implemented.

local Inventory = {}

-- id -> array of instances { iid = uniqueInt, wear = int }. The array length IS
-- the owned count. iid is unique across ALL ids for the whole session.
Inventory.instances = {}
Inventory._nextIid  = 0
Inventory._inited   = false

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
  bomb_coin   = 3,
}

local function newIid()
  Inventory._nextIid = Inventory._nextIid + 1
  return Inventory._nextIid
end

-- Appends n fresh (wear 0) instances of a coin id. Internal; assumes init done.
local function grant(id, n)
  local list = Inventory.instances[id]
  if not list then list = {}; Inventory.instances[id] = list end
  for _ = 1, (n or 1) do
    list[#list + 1] = { iid = newIid(), wear = 0 }
  end
end

-- Grants the starter set the first time the inventory is read/written.
local function ensureInit()
  if Inventory._inited then return end
  Inventory._inited = true
  for id, n in pairs(STARTER) do
    grant(id, n)
  end
end

-- Adds n (default 1) fresh coins of a coin id (shop pack, boss reward).
function Inventory.add(id, n)
  if not id then return end
  ensureInit()
  grant(id, n or 1)
end

-- Spends n (default 1) of a coin id, removing the MOST-worn instances first
-- (they're the closest to breaking, so keep the player's best coins). Returns
-- true if successful, false if the player doesn't own enough (no change on fail).
function Inventory.spend(id, n)
  ensureInit()
  n = n or 1
  local list = Inventory.instances[id]
  local have = list and #list or 0
  if have < n then return false end
  -- Remove the n highest-wear instances.
  for _ = 1, n do
    local worstIdx, worstWear = nil, -1
    for i = 1, #list do
      if list[i].wear > worstWear then worstWear = list[i].wear; worstIdx = i end
    end
    table.remove(list, worstIdx)
  end
  return true
end

function Inventory.count(id)
  ensureInit()
  local list = Inventory.instances[id]
  return list and #list or 0
end

-- Every owned coin of `id` as a list of { iid, wear } copies, in storage order.
-- Used by the selection screen, which must track which specific coin is picked
-- so its wear can follow it onto the board and back.
function Inventory.list(id)
  ensureInit()
  local list = Inventory.instances[id]
  local out  = {}
  if list then
    for i = 1, #list do
      out[i] = { iid = list[i].iid, wear = list[i].wear }
    end
  end
  return out
end

-- Wear value for every owned coin of `id`, length == count(id). Read-only view
-- used by the map collection; callers convert wear to remaining durability
-- against the coin's break point.
function Inventory.wearList(id)
  ensureInit()
  local list = Inventory.instances[id]
  local out  = {}
  if list then
    for i = 1, #list do out[i] = list[i].wear end
  end
  return out
end

-- Writes back the live wear of an in-play coin (called as it scores on the
-- board). No-op if the instance is gone (e.g. already broken/spent).
function Inventory.applyWear(id, iid, wear)
  ensureInit()
  local list = Inventory.instances[id]
  if not list then return end
  for i = 1, #list do
    if list[i].iid == iid then list[i].wear = wear; return end
  end
end

-- Removes a specific instance (called when an in-play coin breaks). Returns true
-- if it was present.
function Inventory.removeInstance(id, iid)
  ensureInit()
  local list = Inventory.instances[id]
  if not list then return false end
  for i = 1, #list do
    if list[i].iid == iid then table.remove(list, i); return true end
  end
  return false
end

-- Test / new-game helper: wipe everything and re-grant the starter.
function Inventory.reset()
  Inventory.instances = {}
  Inventory._nextIid  = 0
  Inventory._inited   = false
  ensureInit()
end

return Inventory
