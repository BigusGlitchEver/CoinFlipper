-- states/game/coins_select.lua
-- PLACEHOLDER pre-Floor-1 coin selection screen. Shown ONCE at run start, right
-- after the card select confirms ("LET'S GO!") and before Floor 1 begins. It is
-- NOT shown between floors. Mirrors the cards_select.lua submodule pattern:
-- required by states/game.lua, same init/open/update/draw/mousepressed/
-- mousemoved shape and the same slide-in animation.
--
-- update() returns true once the player confirms with CONTINUE (after the
-- slide-out completes), which tells the caller to start Floor 1.
--
-- TODO: replace with real coin selection screen

local C = require("states.game.config")
local F = require("states.game.fonts")

local lg    = love.graphics
local floor = math.floor
local min   = math.min

local SCREEN_W = 800
local SCREEN_H = 600
local HUD_W    = 220   -- matches config.PANEL_W; board area starts here

local IN_DUR  = 0.25
local OUT_DUR = 0.20

local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local BTN_GREEN  = rgb(0x5A, 0x9E, 0x3A)   -- same green as the other confirm buttons
local BTN_BORDER = rgb(0xC8, 0xA9, 0x6E)
local BTN_TEXT_C = { 1, 1, 1 }
local LABEL_COL  = C.COLOR_CARD_LABEL

local CS = {}

CS.phase    = "idle"     -- "idle" | "in" | "open" | "out"
CS.animTime = 0
CS.slideY   = SCREEN_H    -- vertical offset; SCREEN_H = fully off-screen below
CS.fBtn     = nil
CS.fLabel   = nil
CS.btn      = nil         -- CONTINUE button rect {x,y,w,h}

-- ---------- init (pre-allocate fonts + rects, once) ----------
function CS.init(gameState)
  F.ensure()
  if not CS.fBtn then
    CS.fBtn   = lg.newFont(15)
    CS.fLabel = lg.newFont(10)
  end
  if not CS.btn then CS.btn = { x = 0, y = 0, w = 0, h = 0 } end
  -- CONTINUE button centered in the board area, lower-middle.
  local b = CS.btn
  b.w = 160
  b.h = 44
  b.x = HUD_W + floor((SCREEN_W - HUD_W - b.w) * 0.5)
  b.y = floor(SCREEN_H * 0.62)
  CS.phase  = "idle"
  CS.slideY = SCREEN_H
end

-- ---------- open (start the slide-in) ----------
function CS.open(gameState)
  CS.phase    = "in"
  CS.animTime = 0
  CS.slideY   = SCREEN_H
end

-- ---------- update ----------
-- Returns true exactly once: when the CONTINUE slide-out finishes.
function CS.update(gameState, dt)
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
      return true    -- confirmed; caller starts Floor 1
    end
    return false
  end
  return false
end

-- ---------- draw ----------
function CS.draw(gameState)
  if CS.phase == "idle" then return end
  local dY = CS.slideY

  -- Dim the frozen board behind the placeholder.
  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", 0, 0, SCREEN_W, SCREEN_H)

  -- "PICK YOUR COINS" — small-caps HUD label at the top of the board area.
  lg.setFont(CS.fLabel)
  lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
  lg.print("PICK YOUR COINS", HUD_W + 16, 24 + dY)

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
  local lw = CS.fBtn:getWidth(label)
  local lh = CS.fBtn:getHeight()
  lg.setColor(BTN_TEXT_C[1], BTN_TEXT_C[2], BTN_TEXT_C[3])
  lg.print(label, b.x + floor((b.w - lw) * 0.5), by + floor((b.h - lh) * 0.5))

  lg.setColor(1, 1, 1, 1)
  lg.setFont(F.DEFAULT)
end

-- ---------- mousepressed ----------
-- Returns true if the event was consumed (board input must stay suppressed).
function CS.mousepressed(gameState, x, y)
  if CS.phase ~= "open" then return false end
  local b = CS.btn
  if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
    CS.phase    = "out"
    CS.animTime = 0
    return true
  end
  return true   -- swallow all clicks while the placeholder is up
end

-- ---------- mousemoved ----------
function CS.mousemoved(gameState, x, y)
  -- Placeholder: no hover state yet.
  -- TODO: replace with real coin selection screen
end

return CS
