-- data/cards/pressure_cooker.lua
-- Scoring-multiplier card. Scales with floor: nothing floor 1, 1.5x floor 2,
-- 2.5x floor 3. Weak early; a serious late-run powerhouse.

return {
  id       = 'pressure_cooker',
  name     = 'Pressure Cooker',
  category = 'scoring_multiplier',
  cost     = 60,
  rarity   = 'uncommon',
  text     = 'Score mult by floor: 1x / 1.5x / 2.5x.',
  cardType = 'bicycle',
  rank     = '9',
  suit     = 'heart',

  onApply = function(self, _L)
    local f = self.floor or 1
    if f == 2 then
      self.cardScoreMult = (self.cardScoreMult or 1) * 1.5
    elseif f >= 3 then
      self.cardScoreMult = (self.cardScoreMult or 1) * 2.5
    end
    -- Floor 1: no effect.
  end,
}
