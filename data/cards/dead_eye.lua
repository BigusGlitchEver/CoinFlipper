-- data/cards/dead_eye.lua
-- Zone-manipulation card. Zones shrink but you get two free reflips.

return {
  id       = 'dead_eye',
  name     = 'Dead Eye',
  category = 'zone_manipulation',
  cost     = 90,
  rarity   = 'uncommon',
  text     = 'Zones are 30% smaller this floor. Gain 2 free reflips.',
  cardType = 'bicycle',
  rank     = 'Q',
  suit     = 'spade',

  onApply = function(self, L)
    for i = 1, #L.zones do
      local z  = L.zones[i]
      local cx = z.x + z.w * 0.5
      local cy = z.y + z.h * 0.5
      z.w = z.w * 0.70
      z.h = z.h * 0.70
      z.x = cx - z.w * 0.5
      z.y = cy - z.h * 0.5
    end
    self.safetyNetCharges = (self.safetyNetCharges or 0) + 2
  end,
}
