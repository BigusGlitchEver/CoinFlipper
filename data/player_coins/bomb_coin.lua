-- data/player_coins/bomb_coin.lua
-- Bomb coin. On break it triggers a chain reaction on all nearby coins
-- (behavior hook only — not wired yet).

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "bomb_coin",
  name        = "Bomb Coin",
  description = "Volatile. When it breaks it detonates nearby coins.",
  rarity      = "uncommon",
  breakPoint  = 3,
  color       = { 0.65, 0.18, 0.15 },      -- dark red
  breakNote   = "triggers chain reaction on all nearby coins on break",
  newTracker  = function() return Degradation.new(3) end,
}
