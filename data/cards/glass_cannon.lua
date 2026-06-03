-- data/cards/glass_cannon.lua
-- Curse card. Zones shrink hard; in exchange scoring flips pay 4x and the
-- first flip is always doubled.

return {
  id       = 'glass_cannon',
  name     = 'Glass Cannon',
  category = 'curse',
  cost     = 40,
  rarity   = 'rare',
  text     = 'Zones shrink 40%. Score is 4x. First flip is doubled.',
  cardType = 'bicycle',
  rank     = 'K',
  suit     = 'spade',

  onApply = function(self, L)
    for i = 1, #L.zones do
      local z  = L.zones[i]
      local cx = z.x + z.w * 0.5
      local cy = z.y + z.h * 0.5
      z.w = z.w * 0.60
      z.h = z.h * 0.60
      z.x = cx - z.w * 0.5
      z.y = cy - z.h * 0.5
    end
    self.cardScoreMult  = (self.cardScoreMult or 1) * 4
    self.doubleNextFlip = true
  end,
}
