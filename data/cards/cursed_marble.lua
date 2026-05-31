-- data/cards/cursed_marble.lua
-- Curse card. Zones shrink (harder to score) but the chain multiplier triples.

return {
  id       = 'cursed_marble',
  name     = 'Cursed Marble',
  category = 'curse',
  cost     = 50,
  rarity   = 'rare',
  text     = 'Zones shrink, but your multiplier triples.',
  cardType = 'monster',
  rank     = nil,
  suit     = nil,

  -- Shrink every zone 20% and signal flip.lua to triple the chain bonus.
  onApply = function(self, L)
    for i = 1, #L.zones do
      local z  = L.zones[i]
      local cx = z.x + z.w * 0.5
      local cy = z.y + z.h * 0.5
      z.w = z.w * 0.80
      z.h = z.h * 0.80
      z.x = cx - z.w * 0.5
      z.y = cy - z.h * 0.5
    end
    self.cursedChainMult = 3
  end,
}
