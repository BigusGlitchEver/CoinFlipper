-- data/cards/steady_hand.lua
-- Flip-behavior card. Extra flips each floor — more chances to score.

return {
  id       = 'steady_hand',
  name     = 'Steady Hand',
  category = 'flip_behavior',
  cost     = 50,
  rarity   = 'common',
  text     = '+5 extra flips each floor.',
  cardType = 'bicycle',
  rank     = '9',
  suit     = 'club',

  onApply = function(self, _L)
    self.flipsLeft = (self.flipsLeft or 0) + 5
  end,
}
