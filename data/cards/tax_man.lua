-- data/cards/tax_man.lua
-- Economy card. Costs 75 Candy up front; in return the score multiplier doubles.

return {
  id       = 'tax_man',
  name     = 'Tax Man',
  category = 'economy',
  cost     = 45,
  rarity   = 'uncommon',
  text     = 'Pay 75 Candy to double your score multiplier this floor.',
  cardType = 'bicycle',
  rank     = '6',
  suit     = 'spade',

  onApply = function(self, _L)
    local toll = 75
    self.marbles      = math.max(0, (self.marbles      or 0) - toll)
    self.floorMarbles = math.max(0, (self.floorMarbles or 0) - toll)
    self.runMarbles   = math.max(0, (self.runMarbles   or 0) - toll)
    self.cardScoreMult = (self.cardScoreMult or 1) * 2
  end,
}
