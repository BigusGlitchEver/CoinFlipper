-- data/player_coins/sticky_coin.lua
-- Sticky coin. Sturdy, no special wear behavior — just a higher break point.

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "sticky_coin",
  name        = "Sticky Coin",
  description = "Tacky but tough. Lasts a good while before it breaks.",
  rarity      = "common",
  breakPoint  = 5,
  color       = { 0.40, 0.70, 0.35 },      -- green
  newTracker  = function() return Degradation.new(5) end,
}
