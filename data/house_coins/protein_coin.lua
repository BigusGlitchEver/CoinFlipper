-- data/house_coins/protein_coin.lua
-- GymBro's house coin. A big chunky shaker cup: flies 30% farther (powerMult)
-- and wears twice as fast (Degradation step 2, like Heavy Coin).

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "protein_coin",
  name        = "Protein Shake Coin",
  description = "A big chunky shaker. Flies 30% farther but burns through wear twice as fast.",
  rarity      = "uncommon",
  house       = "GymBro",
  color       = { 0xE8/255, 0x50/255, 0x3A/255 },   -- bold protein red
  breakPoint  = 4,
  radiusMult  = 1.4,    -- noticeably larger than every other coin
  scoreMult   = 1.0,
  powerMult   = 1.3,    -- flip.lua multiplies resolveShot power by this
  newTracker  = function() return Degradation.new(4, { step = 2 }) end,
}
