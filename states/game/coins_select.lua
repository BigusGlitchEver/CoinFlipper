-- states/game/coins_select.lua
-- Pre-floor COIN selection screen. Shown before every floor and the boss (the
-- card select only runs once at run start; coins are checked each time). Mirrors
-- the cards_select submodule pattern: required by states/game.lua, same
-- init/open/update/draw/mousepressed/mousemoved shape and slide-in animation.
--
-- The screen shows a "PICK YOUR COINS" subtitle, a chunky "CHECK COIN
-- COLLECTION" button that opens the coin-pouch overlay (ui/coin_collection.lua),
-- and the CONTINUE button that ends the phase and starts the floor. The overlay
-- can be opened/closed freely (CHECK toggles it, the panel X or Escape closes
-- it); CONTINUE is inert while the overlay is open.
--
-- update() returns true once the player confirms with CONTINUE (after the
-- slide-out completes), which tells the caller to start the floor / boss.

local C              = require("states.game.config")
local F              = require("states.game.fonts")
local PlayerCoins    = require("data.player_coins")
local HouseCoins     = require("data.house_coins")
local Inventory      = require("components.coins.inventory")
local CoinCollection = require("ui.coin_collection")

local lg    = love.graphics
local floor = math.floor
local min   = math.min

-- SCREEN_W/H track the LIVE window size (refreshed in layout()); the values
-- here are only initial defaults until layout() runs. No layout math may depend
-- on a fixed 800x600 — it all derives from love.graphics.getWidth()/getHeight().
local SCREEN_W = 800
local SCREEN_H = 600
local HUD_W    = 220   -- matches config.PANEL_W; board area starts here

local IN_DUR  = 0.25
local OUT_DUR = 0.20

local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local BTN_GREEN   = rgb(0x5A, 0x9E, 0x3A)   -- CONTINUE: same green as other confirms
local BTN_BORDER  = rgb(0xC8, 0xA9, 0x6E)
local BTN_TEXT_C  = { 1, 1, 1 }
local CHECK_BG    = rgb(0xF5, 0xE6, 0xC8)   -- parchment-tan kid's label
local CHECK_INK   = rgb(0x3A, 0x28, 0x12)   -- dark ink border + text
local LABEL_COL   = C.COLOR_CARD_LABEL

local CS = {}

CS.phase         = "idle"     -- "idle" | "in" | "open" | "out"
CS.selectedCoins = {}         -- ordered list saved when overlay closes / CONTINUE hits
CS.animTime   = 0
CS.slideY     = SCREEN_H    -- vertical offset; SCREEN_H = fully off-screen below
CS.fBtn       = nil
CS.fCheck     = nil
CS.fLabel     = nil
CS.btn        = nil         -- CONTINUE button rect {x,y,w,h}
CS.checkBtn   = nil         -- CHECK COIN COLLECTION button rect
CS.collection = nil         -- the CoinCollection overlay widget

local function inRect(x, y, r)
  return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

-- Builds the pouch inventory from the PLAYER's real coin inventory
-- (components/coins/inventory.lua) — the same counts shown on the map's coin
-- collection. Lists every player coin and every (conquerable) house coin so the
-- in-house pouch and the outside-the-house collection always match.
local function buildInventory()
  local inv = {}
  for i = 1, #PlayerCoins.coins do
    local def = PlayerCoins.coins[i]
    inv[#inv + 1] = { def = def, count = Inventory.count(def.id), instances = Inventory.list(def.id) }
  end
  for i = 1, #HouseCoins.coins do
    local def = HouseCoins.coins[i]
    inv[#inv + 1] = { def = def, count = Inventory.count(def.id), instances = Inventory.list(def.id) }
  end
  return inv
end

-- ---------- layout (live-size button placement) ----------
-- Refreshes SCREEN_W/H from the window and centres both buttons in the board
-- area (right of the HUD). Called from init() and on resize so the screen
-- re-flows to any resolution.
local function layout()
  SCREEN_W = lg.getWidth()
  SCREEN_H = lg.getHeight()

  -- CHECK COIN COLLECTION button: centered, above CONTINUE with breathing room.
  local cb = CS.checkBtn
  cb.w = 260
  cb.h = 50
  cb.x = HUD_W + floor((SCREEN_W - HUD_W - cb.w) * 0.5)
  cb.y = floor(SCREEN_H * 0.42)

  -- CONTINUE button.
  local b = CS.btn
  b.w = 160
  b.h = 44
  b.x = HUD_W + floor((SCREEN_W - HUD_W - b.w) * 0.5)
  b.y = floor(SCREEN_H * 0.62)
end

-- ---------- init (pre-allocate fonts + rects + widget, once) ----------
function CS.init(gameState)
  F.ensure()
  if not CS.fBtn then
    CS.fBtn   = lg.newFont(15)
    CS.fCheck = lg.newFont(16)
    CS.fLabel = lg.newFont(10)
  end
  if not CS.btn then CS.btn = { x = 0, y = 0, w = 0, h = 0 } end
  if not CS.checkBtn then CS.checkBtn = { x = 0, y = 0, w = 0, h = 0 } end

  layout()

  if not CS.collection then
    CS.collection = CoinCollection(buildInventory())
  end

  CS.phase  = "idle"
  CS.slideY = SCREEN_H
end

-- ---------- open (start the slide-in; overlay always starts closed) ----------
function CS.open(gameState)
  CS.phase    = "in"
  CS.animTime = 0
  CS.slideY   = SCREEN_H
  if CS.collection then
    -- Refresh from the player's live inventory so coins bought in the shop or
    -- won from a boss this run show up, and clear the prior floor's picks.
    CS.collection.inventory = buildInventory()
    CS.collection.tray = {}
    CS.collection:close()
  end
end

-- ---------- update ----------
-- Returns true exactly once: when the CONTINUE slide-out finishes.
function CS.update(gameState, dt)
  if CS.collection then CS.collection:update(dt) end
  local phase = CS.phase
  if phase == "in" then
    CS.animTime = CS.animTime + dt
    local t = min(1, CS.animTime / IN_DUR)
    CS.slideY = SCREEN_H * (1 - t)
    if t >= 1 then CS.slideY = 0; CS.phase = "open" end
    return false
  elseif phase == "out" then
    CS.animTime = CS.animTime + dt
    local t = min(1, CS.animTime / OUT_DUR)
    CS.slideY = SCREEN_H * t
    if t >= 1 then
      CS.slideY = SCREEN_H
      CS.phase  = "idle"
      return true    -- confirmed; caller starts the floor / boss
    end
    return false
  end
  return false
end

-- ---------- draw ----------
function CS.draw(gameState)
  if CS.phase == "idle" then return end
  local dY = CS.slideY

  -- Dim the frozen board behind the screen.
  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", 0, 0, SCREEN_W, SCREEN_H)

  -- "PICK YOUR COINS" — small subtitle at the top of the board area.
  lg.setFont(CS.fLabel)
  lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
  lg.print("PICK YOUR COINS", HUD_W + 16, 24 + dY)

  -- CHECK COIN COLLECTION — chunky parchment label button.
  local cb  = CS.checkBtn
  local cby = cb.y + dY
  lg.setColor(CHECK_BG[1], CHECK_BG[2], CHECK_BG[3])
  lg.rectangle("fill", cb.x, cby, cb.w, cb.h, 9, 9)
  lg.setColor(CHECK_INK[1], CHECK_INK[2], CHECK_INK[3])
  lg.setLineWidth(3)
  lg.rectangle("line", cb.x, cby, cb.w, cb.h, 9, 9)
  lg.setFont(CS.fCheck)
  local cl = "CHECK COIN COLLECTION"
  lg.print(cl, cb.x + floor((cb.w - CS.fCheck:getWidth(cl)) * 0.5),
           cby + floor((cb.h - CS.fCheck:getHeight()) * 0.5))

  -- CONTINUE button (same green as the other confirm buttons).
  local b  = CS.btn
  local by = b.y + dY
  lg.setColor(BTN_GREEN[1], BTN_GREEN[2], BTN_GREEN[3])
  lg.rectangle("fill", b.x, by, b.w, b.h, 7, 7)
  lg.setColor(BTN_BORDER[1], BTN_BORDER[2], BTN_BORDER[3])
  lg.setLineWidth(1.5)
  lg.rectangle("line", b.x, by, b.w, b.h, 7, 7)
  lg.setFont(CS.fBtn)
  local label = "CONTINUE"
  lg.setColor(BTN_TEXT_C[1], BTN_TEXT_C[2], BTN_TEXT_C[3])
  lg.print(label, b.x + floor((b.w - CS.fBtn:getWidth(label)) * 0.5),
           by + floor((b.h - CS.fBtn:getHeight()) * 0.5))

  -- The coin-pouch overlay draws on top (it dims + owns the screen when open).
  if CS.collection then CS.collection:draw() end

  lg.setColor(1, 1, 1, 1)
  lg.setFont(F.DEFAULT)
end

-- ---------- mousepressed ----------
-- Returns true if the event was consumed (board input stays suppressed).
function CS.mousepressed(gameState, x, y)
  if CS.phase ~= "open" then return true end

  -- Overlay open: it owns the entire screen. Pass the click straight through;
  -- the overlay handles its own close-X and tray interactions. The CHECK button
  -- is visually behind the overlay, so the checkBtn rect must NOT be tested here
  -- — it sits at y≈252 which overlaps the coin grid and would close the overlay
  -- whenever the player clicks a coin in that band.
  if CS.collection and CS.collection:isOpen() then
    CS.collection:mousepressed(x, y)
    return true
  end

  -- Overlay closed: CHECK opens it; CONTINUE confirms.
  if inRect(x, y, CS.checkBtn) then
    if CS.collection then CS.collection:open() end
    return true
  end
  if inRect(x, y, CS.btn) then
    -- Snapshot the tray; lifecycle.startAfterCoinSelect reads it via getSelectedCoins().
    CS.selectedCoins = CS.collection and CS.collection:getSelectedCoins() or {}
    CS.phase    = "out"
    CS.animTime = 0
    return true
  end
  return true   -- swallow stray clicks while the screen is up
end

-- ---------- mousemoved ----------
function CS.mousemoved(gameState, x, y)
  -- Forward to the overlay so per-coin hover (durability dots + flavor) works.
  if CS.collection and CS.collection:isOpen() then
    CS.collection:mousemoved(x, y)
  end
end

-- ---------- keypressed ----------
-- Escape closes the overlay (without leaving the coin select screen). Returns
-- true only when it consumed the key, so input.lua can fall through otherwise.
function CS.keypressed(gameState, key)
  if CS.collection and CS.collection:isOpen() then
    return CS.collection:keypressed(key)
  end
  return false
end

-- ---------- wheelmoved ----------
function CS.wheelmoved(gameState, x, y)
  if CS.collection and CS.collection:isOpen() then
    CS.collection:wheelmoved(x, y)
  end
end

-- ---------- resize ----------
-- Re-centre the buttons on the new window size. The pouch overlay owns its own
-- layout; forward the resize so it re-flows too.
function CS.resize(gameState, w, h)
  layout()
  if CS.collection and CS.collection.resize then CS.collection:resize(w, h) end
end

-- Returns the tray snapshot captured when the player last hit CONTINUE.
-- Called by lifecycle.startAfterCoinSelect to pass the selection to spawn.
function CS.getSelectedCoins()
  return CS.selectedCoins or {}
end

return CS
