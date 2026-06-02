-- data/house_coins/cookie_coin.lua
-- Grandma's house coin. A reliable chocolate-chip cookie: breaks on the 5th
-- scoring flip and crumbles into two Basic Coins. Placeholder fill until art.

local Degradation = require("data.player_coins.coin_degradation")

return {
  id          = "cookie_coin",
  name        = "Cookie Coin",
  description = "A crumbly chocolate-chip coin. Splits into two Basic Coins when it breaks.",
  rarity      = "common",
  house       = "Grandma",
  color       = { 0x8B/255, 0x5E/255, 0x3C/255 },   -- warm cookie brown
  breakPoint  = 5,
  radiusMult  = 1.15,   -- same as Toast
  scoreMult   = 1.0,
  onBreakSpawnBasics = 2,   -- crumble: spawn 2 Basic Coins on break
  newTracker  = function() return Degradation.new(5) end,
}
