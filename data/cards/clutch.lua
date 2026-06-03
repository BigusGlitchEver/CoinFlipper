-- data/cards/clutch.lua
-- Flip-behavior card. +15 extra flips but every scored flip pays 25% less.
-- Volume over quality: only worth it if you can land most of the extra shots.

return {
  id       = 'clutch',
  name     = 'Clutch',
  category = 'flip_behavior',
  cost     = 50,
  rarity   = 'uncommon',
  text     = '+15 flips this floor. Each scoring flip pays 25% less.',
  cardType = 'bicycle',
  rank     = '10',
  suit     = 'diamond',

  onApply = function(self, _L)
    self.flipsLeft     = (self.flipsLeft or 0) + 15
    self.cardScoreMult = (self.cardScoreMult or 1) * 0.75
  end,
}
