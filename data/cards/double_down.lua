-- data/cards/double_down.lua
-- Scoring-multiplier card. The next flip after this is activated pays double.

return {
  id       = 'double_down',
  name     = 'Double Down',
  category = 'scoring_multiplier',
  cost     = 50,
  rarity   = 'common',
  text     = 'The next flip is worth 2x Marbles.',
  -- Sidebar / selection panel visual
  cardType = 'bicycle',
  rank     = '7',
  suit     = 'heart',
}
