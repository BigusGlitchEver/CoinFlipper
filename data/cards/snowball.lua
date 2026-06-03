-- data/cards/snowball.lua
-- Chain-bonus card. Floor opens at a massive 6x chain — but a single miss resets it.

return {
  id       = 'snowball',
  name     = 'Snowball',
  category = 'chain_bonus',
  cost     = 120,
  rarity   = 'rare',
  text     = 'Floor opens at a 6x chain. One miss resets it all.',
  cardType = 'bicycle',
  rank     = 'J',
  suit     = 'spade',

  onApply = function(self, _L)
    if (self.multiplier or 1) < 6 then self.multiplier = 6 end
  end,
}
