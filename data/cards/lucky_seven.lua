-- data/cards/lucky_seven.lua
-- Scoring-multiplier card. Every scoring flip is worth 50% more for the floor.

return {
  id       = 'lucky_seven',
  name     = 'Lucky Seven',
  category = 'scoring_multiplier',
  cost     = 55,
  rarity   = 'uncommon',
  text     = 'Every scoring flip is worth 50% more this floor.',
  cardType = 'bicycle',
  rank     = '7',
  suit     = 'heart',

  -- cardScoreMult is folded into the gain in flip.lua's resolveFlip.
  onApply = function(self, _L)
    self.cardScoreMult = (self.cardScoreMult or 1) * 1.5
  end,
}
