-- data/player_coins/basic_coin.lua
-- The plain player coin. Never wears out (breakPoint = nil).

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "basic_coin",
  name        = "Basic Coin",
  description = "A dependable coin. It never wears out.",
  rarity      = "common",
  breakPoint  = nil,                       -- never breaks
  color       = { 0.85, 0.72, 0.30 },      -- brass/gold
  newTracker  = function() return Degradation.new(nil) end,
}
