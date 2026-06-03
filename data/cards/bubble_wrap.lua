-- data/cards/bubble_wrap.lua
-- Safety card. Three free reflips this floor instead of one.

return {
  id       = 'bubble_wrap',
  name     = 'Bubble Wrap',
  category = 'safety',
  cost     = 75,
  rarity   = 'common',
  text     = 'Three free reflips this floor.',
  cardType = 'bicycle',
  rank     = '4',
  suit     = 'heart',

  onApply = function(self, _L)
    self.safetyNetCharges = (self.safetyNetCharges or 0) + 3
  end,
}
