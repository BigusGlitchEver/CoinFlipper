-- data/player_coins.lua
-- PLAYER-OWNED COIN REGISTRY. These coins belong to the PLAYER — brought into a
-- run and (later) chosen between floors. They are NOT attached to any board;
-- board coins live in data/board_coins/ and are scattered by the board itself.
--
-- Each player coin is its own modular file under data/player_coins/ using the
-- breakPoint / newTracker degradation schema (see coin_degradation.lua). This
-- file only aggregates them and provides id lookup — the data hook the player
-- loadout / pre-floor picking UI (a later prompt) will read from. Add a new
-- player coin by creating its file and listing it here.

local Data = {}

Data.coins = {
  require("data.player_coins.basic_coin"),
  require("data.player_coins.split_coin"),
  require("data.player_coins.heavy_coin"),
  require("data.player_coins.bomb_coin"),
  require("data.player_coins.lucky_coin"),
  require("data.player_coins.glass_coin"),
  require("data.player_coins.sticky_coin"),
}

-- O(n) lookup by id. Fine for the coin count expected in this game.
function Data.byId(id)
  for i = 1, #Data.coins do
    if Data.coins[i].id == id then return Data.coins[i] end
  end
  return nil
end

return Data
