-- states/shop/config.lua
-- All tunables, palette, and geometry constants for the Nerdy Kid's shop.
-- Pure data; no love.graphics state, no fonts. Mirrors the states/game/config
-- pattern so the shop's draw/layout/inventory modules share one source of truth.

local M = {}

-- Reference desktop size only. The shop's live geometry comes from
-- love.graphics.getWidth()/getHeight() in states/shop/layout.lua — these are
-- just the pre-rebuild defaults, no layout math depends on them.
M.W = 800
M.H = 600

M.TOP_BAR_H    = 60
M.BOTTOM_BAR_H = 56

-- Card slot (tall) and coin slot (short).
M.CARD_W = 92
M.CARD_H = 132
M.COIN_W = 86
M.COIN_H = 92
M.SLOT_GAP = 24
M.MAX_SLOTS = 4      -- per row

-- Coins are sold as a pack of this many.
M.COIN_PACK = 3

-- ---------- Palette ----------
local function rgb(r, g, b) return { r/255, g/255, b/255 } end

M.COLOR_BG          = rgb(0x3A, 0x52, 0x30)   -- worn green felt
M.COLOR_BG_CHEVRON  = rgb(0x4A, 0x68, 0x40)   -- lighter felt arrows
M.COLOR_BAR         = rgb(0x1E, 0x2C, 0x18)   -- dark bar
M.COLOR_BAR_BORDER  = rgb(0xD4, 0xC0, 0x8A)   -- parchment-tan trim
M.COLOR_WHITE       = { 1, 1, 1 }
M.COLOR_YELLOW      = rgb(0xF5, 0xCC, 0x1A)   -- marble / affordable price
M.COLOR_RED_PRICE   = rgb(0xCC, 0x44, 0x44)   -- unaffordable price
M.COLOR_HIGHLIGHT   = rgb(0xF5, 0xCC, 0x1A)   -- hover border
M.COLOR_LABEL       = rgb(0xD0, 0xD0, 0xC4)   -- section labels
M.COLOR_PARCHMENT   = rgb(0xF5, 0xE6, 0xC8)   -- coin slot background
M.COLOR_DARK_INK    = rgb(0x22, 0x18, 0x0A)

M.COLOR_LEAVE       = rgb(0x5A, 0x9E, 0x3A)   -- chunky confirm green
M.COLOR_LEAVE_HL    = rgb(0x72, 0xBE, 0x50)
M.LEAVE_W = 110
M.LEAVE_H = 36

-- Card suit background by suit (singular forms, matching data/cards/*.lua).
M.SUIT_BG = {
  heart   = rgb(0x7A, 0x1E, 0x1E),   -- dark red
  spade   = rgb(0x1E, 0x2A, 0x4A),   -- dark navy
  club    = rgb(0x1E, 0x3A, 0x2A),   -- dark forest
  diamond = rgb(0x4A, 0x3A, 0x0A),   -- dark gold
}
M.SUIT_SYM_COLOR = {
  heart   = { 1.00, 0.55, 0.55 },
  spade   = { 0.82, 0.82, 0.92 },
  club    = { 0.72, 0.92, 0.80 },
  diamond = { 1.00, 0.88, 0.55 },
}

-- Coin shop prices. Player coins (data/player_coins/*.lua) carry no cost field,
-- so the shop owns their prices here. Pack of M.COIN_PACK per purchase.
-- TODO: move onto the coin defs if coins ever need a single source of price.
M.COIN_PRICE = {
  split_coin  = 40,
  heavy_coin  = 55,
  bomb_coin   = 70,
  lucky_coin  = 50,
  glass_coin  = 90,
  sticky_coin = 45,
  -- basic_coin is intentionally absent: it is never sold.
}

-- Chevron tiling.
M.CHEV_X    = 44
M.CHEV_Y    = 32
M.CHEV_HALF = 9

-- Nerdy Kid flavor lines (one picked at random per visit).
M.FLAVOR = {
  "got some good stuff today.",
  "prices are firm. mostly.",
  "don't touch anything you're not buying.",
  "limited stock. real limited.",
  "you look like you need help.",
}

return M
