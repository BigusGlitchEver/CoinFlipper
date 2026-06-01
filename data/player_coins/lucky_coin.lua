-- data/player_coins/lucky_coin.lua
-- Lucky coin. Its break point is rolled fresh per instance (2–8), so you never
-- know how many flips it has left. The static breakPoint below is left nil
-- because the real value is randomised in newTracker().

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "lucky_coin",
  name        = "Lucky Coin",
  description = "A wild card. Its break point is random each time (2–8 flips).",
  rarity      = "uncommon",
  breakPoint  = nil,                       -- randomised per instance in newTracker
  color       = { 0.30, 0.55, 0.85 },      -- blue
  newTracker  = function() return Degradation.new(love.math.random(2, 8)) end,
}
