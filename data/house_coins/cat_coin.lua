-- data/house_coins/cat_coin.lua
-- The Cat house coin. A matted hairball that, instead of chaining, SHOVES a
-- neighboring coin sideways when it lands (see the "push" branch in flip.lua).

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "cat_coin",
  name        = "Cat Coin",
  description = "A matted hairball. On landing it shoves a neighbor sideways instead of chaining.",
  rarity      = "uncommon",
  house       = "Cat",
  color       = { 0x7A/255, 0x66/255, 0x52/255 },   -- grey-brown
  breakPoint  = 3,
  radiusMult  = 1.0,
  scoreMult   = 1.0,
  mechanic     = "push",   -- flip.lua reads this on landing
  pushDistance = 60,
  newTracker  = function() return Degradation.new(3) end,
}
