-- data/cards/warm_up.lua
-- Chain-bonus card. Each floor begins with the multiplier already at 2.

return {
  id       = 'warm_up',
  name     = 'Warm Up',
  category = 'chain_bonus',
  cost     = 60,
  rarity   = 'common',
  text     = 'Start each floor with your multiplier already at 2.',
  cardType = 'bicycle',
  rank     = '3',
  suit     = 'spade',

  onApply = function(self, _L)
    if (self.multiplier or 1) < 2 then self.multiplier = 2 end
  end,
}
