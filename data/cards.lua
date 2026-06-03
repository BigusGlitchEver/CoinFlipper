-- data/cards.lua
-- MAIN CARD REGISTRY. Every card in the game is listed here.
-- Each card is its own modular file under data/cards/ — add a new card there
-- and require() it below. This file only aggregates definitions and provides
-- id lookup; it holds no per-card tuning itself.
--
-- Per-card schema (defined in each data/cards/<id>.lua):
--   id       : string  — unique key used everywhere
--   name     : string  — display name
--   category : string  — effect class (scoring_multiplier, zone_manipulation,
--                         safety, curse, chain_bonus, economy, flip_behavior,
--                         passive)
--   cost     : number  — shop price (marbles)
--   rarity   : string  — 'common' | 'uncommon' | 'rare'
--   text     : string  — one-line effect description shown on the card face
--   cardType : string  — 'bicycle' | 'monster' (drives sidebar art style)
--   rank     : string  — rank label for bicycle cards ('A','2'..'K'); nil for monster
--   suit     : string  — 'heart'|'diamond'|'club'|'spade'; nil for monster

local Data = {}

Data.cards = {
  require("data.cards.double_down"),
  require("data.cards.wide_load"),
  require("data.cards.safety_net"),
  require("data.cards.cursed_marble"),
  require("data.cards.lucky_seven"),
  require("data.cards.warm_up"),
  require("data.cards.allowance"),
  require("data.cards.steady_hand"),
  -- zone_manipulation
  require("data.cards.dead_eye"),
  require("data.cards.bonus_zone"),
  -- chain_bonus
  require("data.cards.on_a_roll"),
  require("data.cards.snowball"),
  -- safety
  require("data.cards.bubble_wrap"),
  -- curse
  require("data.cards.glass_cannon"),
  -- passive
  require("data.cards.compound_interest"),
  -- economy
  require("data.cards.tax_man"),
  -- flip_behavior
  require("data.cards.clutch"),
  -- scoring_multiplier
  require("data.cards.pressure_cooker"),
}

-- O(n) lookup by id. Fine for the card count expected in this game.
function Data.byId(id)
  for i = 1, #Data.cards do
    if Data.cards[i].id == id then return Data.cards[i] end
  end
  return nil
end

return Data
