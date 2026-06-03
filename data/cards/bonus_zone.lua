-- data/cards/bonus_zone.lua
-- Zone-manipulation card. Adds a bonus scoring pocket in the lower board.

return {
  id       = 'bonus_zone',
  name     = 'Bonus Zone',
  category = 'zone_manipulation',
  cost     = 100,
  rarity   = 'rare',
  text     = 'A bonus 2-point pocket appears in the lower board.',
  cardType = 'bicycle',
  rank     = '2',
  suit     = 'club',

  onApply = function(_self, L)
    local bx, by, bw, bh = L.boardX, L.boardY, L.boardW, L.boardH
    -- Bonus zone: bottom-left quadrant, medium-sized, 2 points (amber equivalent).
    L.zones[#L.zones + 1] = {
      x      = bx + bw * 0.05,
      y      = by + bh * 0.72,
      w      = bw * 0.28,
      h      = bh * 0.20,
      points = 2,
      color  = { 0.70, 0.20, 0.85 },
    }
  end,
}
