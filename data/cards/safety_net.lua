-- data/cards/safety_net.lua
-- Safety card. Grants one free reflip — a missed flip can be retried once.

return {
  id       = 'safety_net',
  name     = 'Safety Net',
  category = 'safety',
  cost     = 100,
  rarity   = 'uncommon',
  text     = 'Get one free reflip on this floor.',
  cardType = 'bicycle',
  rank     = 'A',
  suit     = 'diamond',

  -- Grants one charge; flip.lua refunds the flip cost on the first miss.
  onApply = function(self, _L)
    self.safetyNetCharges = 1
  end,
}
