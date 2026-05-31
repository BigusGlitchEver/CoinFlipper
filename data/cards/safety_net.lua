-- data/cards/safety_net.lua
-- Safety card. Grants one free reflip — a missed flip can be retried once.

return {
  id       = 'safety_net',
  name     = 'Safety Net',
  category = 'safety',
  cost     = 100,
  rarity   = 'uncommon',
  text     = 'Get one free reflip on this floor.',
  -- Sidebar / selection panel visual
  cardType = 'bicycle',
  rank     = 'A',
  suit     = 'diamond',
}
