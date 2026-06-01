-- data/board_coins.lua
-- BOARD COIN REGISTRY. These are the coins that belong to the BOARD itself —
-- scattered onto the playing surface each floor and flipped with the tool. Each
-- board coin is its own modular file under data/board_coins/ — edit one there,
-- or add a new one and list it below. This file only aggregates the board-coin
-- definitions and provides id lookup; it holds no per-coin tuning itself.
--
-- NOTE: board coins are distinct from PLAYER-OWNED coins (data/player_coins/),
-- which the player brings into a run and chooses between floors. Board coins are
-- attached to the board; player coins are attached to the player.
--
-- Shared geometry (the collision/direction grids) lives in
-- data/board_coins/regions.lua. Per-coin schema is documented in
-- data/board_coins/coin.lua.

local Data = {}

Data.items = {
  require("data.board_coins.coin"),
  require("data.board_coins.easy_coin"),
  require("data.board_coins.mini_coin"),
  require("data.board_coins.hard_coin"),
  require("data.board_coins.lucky_coin"),
  require("data.board_coins.toast"),
  require("data.board_coins.egg"),
  require("data.board_coins.skull"),
  require("data.board_coins.pancakes"),
  require("data.board_coins.gold_coin"),
}

function Data.byId(id)
  for i = 1, #Data.items do
    if Data.items[i].id == id then return Data.items[i] end
  end
  return nil
end

return Data
