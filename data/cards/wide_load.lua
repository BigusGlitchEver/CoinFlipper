-- data/cards/wide_load.lua
-- Zone-manipulation card. All scoring zones grow by 20% for the floor.

return {
  id       = 'wide_load',
  name     = 'Wide Load',
  category = 'zone_manipulation',
  cost     = 75,
  rarity   = 'common',
  text     = 'All zones are 20% larger this floor.',
  cardType = 'bicycle',
  rank     = 'K',
  suit     = 'club',

  -- Grow every zone rect 20% outward from its own center.
  onApply = function(_self, L)
    for i = 1, #L.zones do
      local z  = L.zones[i]
      local cx = z.x + z.w * 0.5
      local cy = z.y + z.h * 0.5
      z.w = z.w * 1.20
      z.h = z.h * 1.20
      z.x = cx - z.w * 0.5
      z.y = cy - z.h * 0.5
    end
  end,
}
