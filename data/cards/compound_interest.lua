-- data/cards/compound_interest.lua
-- Passive card. Does nothing on floors 1-2. On floor 3 scoring is 5x and
-- you get 2 free reflips — pays out hard at the end.

return {
  id       = 'compound_interest',
  name     = 'Compound Interest',
  category = 'passive',
  cost     = 130,
  rarity   = 'rare',
  text     = 'Floor 3 only: 5x score and 2 free reflips. Nothing before.',
  cardType = 'bicycle',
  rank     = 'A',
  suit     = 'club',

  onApply = function(self, _L)
    if (self.floor or 1) >= 3 then
      self.cardScoreMult    = (self.cardScoreMult or 1) * 5
      self.safetyNetCharges = (self.safetyNetCharges or 0) + 2
    end
  end,
}
