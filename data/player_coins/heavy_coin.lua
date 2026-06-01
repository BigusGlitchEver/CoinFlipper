-- data/player_coins/heavy_coin.lua
-- Heavy coin. Wears twice as fast (step = 2) so it breaks quickly, but the
-- first-flip grace still applies. breakPoint 3 + step 2 => breaks on flip 2.

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "heavy_coin",
  name        = "Heavy Coin",
  description = "Dense and unforgiving. Wears twice as fast.",
  rarity      = "uncommon",
  breakPoint  = 3,
  color       = { 0.40, 0.42, 0.48 },      -- dark steel
  newTracker  = function() return Degradation.new(3, { step = 2 }) end,
}
