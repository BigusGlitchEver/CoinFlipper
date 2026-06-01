-- data/player_coins/split_coin.lua
-- Brown splitting coin. On break it spawns two eggs (behavior hook only — the
-- spawn is NOT wired yet; this just declares the intent + break point).

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "split_coin",
  name        = "Split Coin",
  description = "A brittle brown coin. When it breaks it spawns two eggs.",
  rarity      = "common",
  breakPoint  = 4,
  color       = { 0.55, 0.36, 0.20 },      -- brown
  breakNote   = "spawns two eggs on break",
  newTracker  = function() return Degradation.new(4) end,
}
