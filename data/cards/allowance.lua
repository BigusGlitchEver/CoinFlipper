-- data/cards/allowance.lua
-- Economy card. A flat Candy stipend at the start of each floor.

return {
  id       = 'allowance',
  name     = 'Allowance',
  category = 'economy',
  cost     = 65,
  rarity   = 'common',
  text     = 'Collect 100 Candy at the start of each floor.',
  cardType = 'bicycle',
  rank     = '5',
  suit     = 'diamond',

  onApply = function(self, _L)
    self.marbles      = (self.marbles or 0) + 100
    self.floorMarbles = (self.floorMarbles or 0) + 100
    self.runMarbles   = (self.runMarbles or 0) + 100
  end,
}
