-- One-time-use event cards offered to the player before each floor.
-- Not part of the permanent card loadout. Each card is used once and discarded.
-- Gameplay effects are wired separately via effectTag when the effect system is built.

local EventCards = {}

EventCards.cards = {
  -- ---------- BOOST ----------
  {
    key         = "double_zone",
    name        = "BIGGER TARGETS",
    type        = "boost",
    description = "All scoring zones are doubled in size for this floor only.",
    flavor      = "easy mode. don't get used to it.",
    effectTag   = "zone_scale",
    param       = 2.0,
  },
  {
    key         = "chain_starter",
    name        = "HOT STREAK",
    type        = "boost",
    description = "Your multiplier chain starts at 5 instead of 1 at the beginning of this floor.",
    flavor      = "already warmed up.",
    effectTag   = "start_multiplier",
    param       = 5,
  },
  {
    key         = "free_coins",
    name        = "COIN DUMP",
    type        = "boost",
    description = "Five extra Basic Coins are tossed onto the board at the start of this floor.",
    flavor      = "where did those come from.",
    effectTag   = "bonus_spawn_basic",
    param       = 5,
  },
  {
    key         = "lucky_board",
    name        = "GOLDEN FLOOR",
    type        = "boost",
    description = "Every coin on the board this floor has a 1 in 3 chance of being golden.",
    flavor      = "shiny.",
    effectTag   = "golden_chance",
    param       = 0.33,
  },

  -- ---------- GAMBLE ----------
  {
    key         = "double_or_nothing",
    name        = "DOUBLE OR NOTHING",
    type        = "gamble",
    description = "Your current Marble total is doubled. Miss a single flip this floor and it resets to zero.",
    flavor      = "bold move.",
    effectTag   = "double_or_nothing",
    param       = nil,
  },
  {
    key         = "mystery_breakpoint",
    name        = "MYSTERY COINS",
    type        = "gamble",
    description = "All your coins this floor get a random breakPoint between 1 and 6. No peeking until they break.",
    flavor      = "spin the wheel.",
    effectTag   = "randomise_breakpoints",
    param       = nil,
  },
  {
    key         = "all_glass",
    name        = "GLASS FLOOR",
    type        = "gamble",
    description = "All your coins become Glass Coins this floor. Massive multipliers. Zero durability.",
    flavor      = "careful now.",
    effectTag   = "force_type_glass",
    param       = nil,
  },
  {
    key         = "threshold_gamble",
    name        = "HIGH STAKES",
    type        = "gamble",
    description = "The floor threshold doubles. If you beat it, your Marble total is tripled.",
    flavor      = "you either win big or go home.",
    effectTag   = "threshold_gamble",
    param       = nil,
  },

  -- ---------- CHAOS ----------
  {
    key         = "gremlin_board",
    name        = "GREMLIN LOOSE",
    type        = "chaos",
    description = "A gremlin nudges a random coin every 5 seconds. Could be helpful. Probably isn't.",
    flavor      = "hehehe.",
    effectTag   = "gremlin_timer",
    param       = 5,
  },
  {
    key         = "coin_magnet",
    name        = "MAGNET BOARD",
    type        = "chaos",
    description = "All coins slowly drift toward the center of the board throughout the floor.",
    flavor      = "they want to be together.",
    effectTag   = "magnet_drift",
    param       = nil,
  },
  {
    key         = "bouncy_floor",
    name        = "RUBBER FLOOR",
    type        = "chaos",
    description = "Every coin bounces once off any wall before settling. You will lose control. You will also score weird.",
    flavor      = "boing.",
    effectTag   = "force_bounce",
    param       = nil,
  },
  {
    key         = "coin_rain",
    name        = "COIN RAIN",
    type        = "chaos",
    description = "A new random coin falls onto the board every 8 seconds.",
    flavor      = "it just keeps coming.",
    effectTag   = "coin_rain_timer",
    param       = 8,
  },

  -- ---------- CURSE ----------
  {
    key         = "shrunk_zones",
    name        = "TINY TARGETS",
    type        = "curse",
    description = "All scoring zones are cut in half for this floor. Completing the threshold still earns double Marbles.",
    flavor      = "oof.",
    effectTag   = "zone_scale_penalised",
    param       = 0.5,
  },
  {
    key         = "no_chain",
    name        = "CHAIN BREAKER",
    type        = "curse",
    description = "Your multiplier chain cannot go above 3 this floor. Every scoring flip is worth 5x base instead.",
    flavor      = "capped but compensated.",
    effectTag   = "chain_cap",
    param       = 3,
  },
  {
    key         = "fragile_everything",
    name        = "FRAGILE FLOOR",
    type        = "curse",
    description = "All coins lose 1 durability at the start of this floor before any flips happen.",
    flavor      = "handle with care.",
    effectTag   = "pre_damage_all",
    param       = 1,
  },
  {
    key         = "blind_flip",
    name        = "LIGHTS OUT",
    type        = "curse",
    description = "The trajectory preview is disabled for this floor. Completing the threshold earns triple Marbles.",
    flavor      = "feel it out.",
    effectTag   = "disable_preview",
    param       = nil,
  },
}

-- O(n) lookup by key. Fine for the small event-card count.
function EventCards.byKey(key)
  for i = 1, #EventCards.cards do
    if EventCards.cards[i].key == key then return EventCards.cards[i] end
  end
  return nil
end

-- Returns a list of `count` randomly selected event cards.
-- excludeKeys is a table of key strings to skip (pass {} to skip nothing).
function EventCards.getRandom(count, excludeKeys)
  excludeKeys = excludeKeys or {}
  local skip = {}
  for i = 1, #excludeKeys do skip[excludeKeys[i]] = true end

  -- Build the eligible pool.
  local pool = {}
  for i = 1, #EventCards.cards do
    local card = EventCards.cards[i]
    if not skip[card.key] then pool[#pool + 1] = card end
  end

  -- Fisher-Yates partial shuffle: pick `count` without repeats.
  local result = {}
  local n = #pool
  local take = math.min(count or 1, n)
  for i = 1, take do
    local j = math.random(i, n)
    pool[i], pool[j] = pool[j], pool[i]
    result[i] = pool[i]
  end
  return result
end

return EventCards
