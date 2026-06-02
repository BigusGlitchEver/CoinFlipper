-- states/shop/inventory.lua
-- Generates the shop's stock for one visit. Returns two arrays of slot tables:
-- cardSlots and coinSlots. Each slot: { def, price, sold, scale, scaleTimer }.
--
-- Cards: Bicycle cards only (Monster cards never appear in the shop), up to 4,
-- no duplicates, priced from each card's own `cost` field.
-- Coins: up to 4 player coins, excluding the always-free Basic Coin, priced from
-- the shop config's COIN_PRICE table (player coins carry no cost of their own).

local C          = require("states.shop.config")
local CardData   = require("data.cards")
local PlayerCoins = require("data.player_coins")

local M = {}

local function shuffle(t)
  for i = #t, 2, -1 do
    local j = math.random(1, i)
    t[i], t[j] = t[j], t[i]
  end
end

local function newSlot(def, price)
  return { def = def, price = price, sold = false, scale = 1.0, scaleTimer = 0 }
end

local function pickCards()
  local pool = {}
  for i = 1, #CardData.cards do
    local def = CardData.cards[i]
    -- Bicycle cards only; monster cards are not sold here.
    if def.cardType == "bicycle" then pool[#pool + 1] = def end
  end
  shuffle(pool)
  local slots = {}
  for i = 1, math.min(C.MAX_SLOTS, #pool) do
    slots[#slots + 1] = newSlot(pool[i], pool[i].cost or 0)
  end
  return slots
end

local function pickCoins()
  local pool = {}
  for i = 1, #PlayerCoins.coins do
    local def   = PlayerCoins.coins[i]
    local price = C.COIN_PRICE[def.id]
    -- Only coins with a shop price (excludes basic_coin) are stocked.
    -- Show ALL available coins every visit so nothing is hidden.
    if price then pool[#pool + 1] = { def = def, price = price } end
  end
  local slots = {}
  for i = 1, #pool do
    slots[#slots + 1] = newSlot(pool[i].def, pool[i].price)
  end
  return slots
end

-- Returns cardSlots, coinSlots for this visit.
function M.generate()
  return pickCards(), pickCoins()
end

return M
