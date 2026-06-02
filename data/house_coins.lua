-- data/house_coins.lua
-- HOUSE COIN REGISTRY. Each house, once conquered, drops its own special coin
-- into the player's collection and onto its boards. These are player-collectible
-- coins (degradation trackers + break visuals via entities/player_coin.lua) with
-- extra per-coin mechanics (cookie crumble, cat push, protein power).
--
-- Each coin is its own modular file under data/house_coins/. This file only
-- aggregates them, provides id lookup, and maps each house name to its coin.

local HouseCoins = {}

HouseCoins.coins = {
  require("data.house_coins.cookie_coin"),
  require("data.house_coins.cat_coin"),
  require("data.house_coins.protein_coin"),
}

-- House display name (as used by states/map.lua) -> coin id.
local BY_HOUSE = {
  Grandma = "cookie_coin",
  Cat     = "cat_coin",
  GymBro  = "protein_coin",
}

function HouseCoins.byId(id)
  for i = 1, #HouseCoins.coins do
    if HouseCoins.coins[i].id == id then return HouseCoins.coins[i] end
  end
  return nil
end

-- The coin id awarded for conquering the named house, or nil.
function HouseCoins.coinIdForHouse(name)
  return BY_HOUSE[name]
end

-- The coin def for the named house, or nil.
function HouseCoins.forHouse(name)
  local id = BY_HOUSE[name]
  return id and HouseCoins.byId(id) or nil
end

return HouseCoins
