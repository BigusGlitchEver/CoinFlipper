-- data/player_coins/glass_coin.lua
-- Glass coin. No grace period — it can shatter on the very first scoring flip
-- (breakPoint 1, grace disabled).

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "glass_coin",
  name        = "Glass Coin",
  description = "Beautiful and fragile. Shatters on its first scoring flip.",
  rarity      = "rare",
  breakPoint  = 1,
  color       = { 0.70, 0.90, 0.95 },      -- pale glass
  newTracker  = function() return Degradation.new(1, { grace = false }) end,
}
