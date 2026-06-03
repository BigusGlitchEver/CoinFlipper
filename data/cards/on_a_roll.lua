-- data/cards/on_a_roll.lua
-- Chain-bonus card. The floor opens with the chain multiplier already at 3.

return {
  id       = 'on_a_roll',
  name     = 'On a Roll',
  category = 'chain_bonus',
  cost     = 55,
  rarity   = 'common',
  text     = 'Each floor begins with your chain at 3x.',
  cardType = 'bicycle',
  rank     = '8',
  suit     = 'club',

  onApply = function(self, _L)
    if (self.multiplier or 1) < 3 then self.multiplier = 3 end
  end,
}
