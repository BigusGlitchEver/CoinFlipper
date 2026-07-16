-- states/game/overlays.lua
-- All full-screen overlay rendering + button geometry for the game state:
-- floor-clear, win/lose, the boss challenge prompt, and the boss win/lose
-- screens. Extracted from game.lua to keep that file an orchestrator.
--
-- This module owns DRAWING and GEOMETRY only. It never changes game state:
--   O.draw(self)            -- draw the overlay matching self.runState
--   O.drawDebugArrows()     -- the debug floor-jump arrows (playing state)
--   O.hitTest(self, x, y)   -- returns an action token for the button clicked,
--                              or nil. game.lua maps tokens → state changes.
--
-- Action tokens: "next_floor", "play_again", "to_map", "challenge_boss",
-- "decline_boss".

local C = require("states.game.config")
local F = require("states.game.fonts")
local L = require("states.game.layout")

local lg    = love.graphics
local lm    = love.mouse
local floor = math.floor
local max   = math.max

local NUM_FLOORS = C.NUM_FLOORS

-- ---------- Overlay geometry ----------
-- These are AUTHORING coordinates for the reference 800×600 layout. The overlay
-- cluster is drawn/hit-tested through a translate offset (overlayOffset below)
-- that re-centres the whole cluster on the live window, so it stays centered at
-- any resolution and is pixel-identical at 800×600 (offset 0,0).
local OVL_X, OVL_Y, OVL_W, OVL_H = 180, 95,  440, 230
local PRI_X, PRI_Y, PRI_W, PRI_H = 315, 263, 170, 42   -- single action btn (legacy)
-- "between" overlay now offers two side-by-side buttons: visit the shop or
-- advance. Both sit inside the main info box (x 180..620).
local BSHOP_X, BSHOP_Y, BSHOP_W, BSHOP_H = 200, 262, 195, 42
local BNEXT_X, BNEXT_Y, BNEXT_W, BNEXT_H = 405, 262, 195, 42
local SEC_X, SEC_Y, SEC_W, SEC_H = 180, 340, 440, 120  -- two-button box (win/lose/prompt)
local YEA_X, YEA_Y, YEA_W, YEA_H = 219, 408, 175, 38   -- left button
local NAH_X, NAH_Y, NAH_W, NAH_H = 406, 408, 175, 38   -- right button

-- DEBUG floor-jump arrows. Anchored to the LIVE board's bottom-right corner
-- (positions recomputed each drawDebugArrows so they follow a resize; input.lua
-- hit-tests the O.DBG_* fields, which stay fresh because the arrows redraw every
-- playing frame).
local DBG_W, DBG_H = 30, 26
local O = {}
O.DBG_W, O.DBG_H = DBG_W, DBG_H
O.DBG_PREV_X, O.DBG_PREV_Y = 705, 566   -- initial defaults; overwritten in layoutDebugArrows
O.DBG_NEXT_X, O.DBG_NEXT_Y = 742, 566

-- The offset that re-centres the overlay cluster on the live window. Zero at the
-- reference 800×600 size, so the authoring coordinates draw pixel-identical.
local function overlayOffset()
  return floor(lg.getWidth() * 0.5 - 400), floor(lg.getHeight() * 0.5 - 300)
end

-- Recompute the debug arrows against the current board rectangle.
local function layoutDebugArrows()
  local bx2 = L.boardX + L.boardW
  local by2 = L.boardY + L.boardH
  O.DBG_NEXT_X = bx2 - DBG_W - 8
  O.DBG_PREV_X = O.DBG_NEXT_X - DBG_W - 7
  O.DBG_NEXT_Y = by2 - DBG_H - 12
  O.DBG_PREV_Y = O.DBG_NEXT_Y
end

-- ---------- Palette ----------
local OVL_BG         = { 0.12, 0.10, 0.08, 0.93 }
local OVL_BORDER     = { 0.70, 0.55, 0.20, 1.00 }
local OVL_TITLE_WIN  = { 0.92, 0.80, 0.20 }
local OVL_TITLE_LOSE = { 0.85, 0.22, 0.18 }
local OVL_TITLE_NEXT = { 0.30, 0.80, 0.45 }
local OVL_TITLE_BOSS = { 0.85, 0.45, 0.95 }
local OVL_TEXT       = { 0.90, 0.88, 0.84 }
local OVL_DIM        = { 0.60, 0.58, 0.54 }
local BTN_PRI_BG     = { 0.22, 0.58, 0.22 }
local BTN_PRI_HL     = { 0.30, 0.75, 0.30 }
local BTN_SHOP_BG    = { 0.20, 0.40, 0.62 }   -- bluish "visit shop"
local BTN_NEG_BG     = { 0.50, 0.18, 0.14 }
local BTN_TEXT       = { 1.00, 1.00, 1.00 }

local function commaNum(n)
  local s = tostring(floor(n or 0))
  local result, i = "", #s
  while i > 0 do
    local from = max(1, i - 2)
    result = s:sub(from, i) .. result
    if from > 1 then result = "," .. result end
    i = from - 1
  end
  return result
end

-- Draws a rounded-rect button; returns whether the mouse is over it.
local function drawBtn(x, y, w, h, bgColor, label, font, mx, my)
  local hovered = mx >= x and mx <= x + w and my >= y and my <= y + h
  local c = hovered and BTN_PRI_HL or bgColor
  lg.setColor(c[1], c[2], c[3])
  lg.rectangle("fill", x, y, w, h, 7, 7)
  lg.setColor(OVL_BORDER[1], OVL_BORDER[2], OVL_BORDER[3], 0.60)
  lg.setLineWidth(1.5)
  lg.rectangle("line", x, y, w, h, 7, 7)
  lg.setFont(font)
  local tw = font:getWidth(label)
  local th = font:getHeight()
  lg.setColor(BTN_TEXT[1], BTN_TEXT[2], BTN_TEXT[3])
  lg.print(label, x + floor((w - tw) * 0.5), y + floor((h - th) * 0.5))
  return hovered
end

-- DEBUG: the two floor-jump arrow buttons in the board's bottom-right.
function O.drawDebugArrows()
  layoutDebugArrows()
  local pX, pY = O.DBG_PREV_X, O.DBG_PREV_Y
  local nX, nY = O.DBG_NEXT_X, O.DBG_NEXT_Y
  lg.setFont(F.SMALL)
  lg.setColor(1, 1, 1, 0.45)
  lg.printf("DEBUG FLOOR", pX - 60, pY - 14, DBG_W + 127, "right")
  lg.setColor(0, 0, 0, 0.40)
  lg.rectangle("fill", pX, pY, DBG_W, DBG_H, 4, 4)
  lg.setColor(1, 1, 1, 0.85)
  local pcx, pcy = pX + DBG_W * 0.5, pY + DBG_H * 0.5
  lg.polygon("fill", pcx + 6, pcy - 7, pcx + 6, pcy + 7, pcx - 7, pcy)
  lg.setColor(0, 0, 0, 0.40)
  lg.rectangle("fill", nX, nY, DBG_W, DBG_H, 4, 4)
  lg.setColor(1, 1, 1, 0.85)
  local ncx, ncy = nX + DBG_W * 0.5, nY + DBG_H * 0.5
  lg.polygon("fill", ncx - 6, ncy - 7, ncx - 6, ncy + 7, ncx + 7, ncy)
end

-- Per-runState overlay content. Returns title color/text + two body lines.
local function overlayContent(self)
  local rs = self.runState
  if rs == "boss_win" then
    return OVL_TITLE_WIN, "HOUSE CONQUERED!",
      "You beat the boss!",
      commaNum(self.runMarbles) .. " candy banked."
  elseif rs == "boss_lose" then
    return OVL_TITLE_LOSE, "THE BOSS WINS",
      "The boss filled the bar first.",
      "Your run candy is lost."
  elseif rs == "boss_prompt" then
    return OVL_TITLE_BOSS, "THE BOSS AWAITS",
      "Challenge the boss to conquer the house —",
      "or take your " .. commaNum(self.runMarbles) .. " candy and leave."
  elseif rs == "win" then
    return OVL_TITLE_WIN, "YOU WIN THE HOUSE!",
      "All " .. NUM_FLOORS .. " floors cleared!",
      commaNum(self.runMarbles) .. " candy banked."
  elseif rs == "lose" then
    return OVL_TITLE_LOSE, "YOU LOSE",
      "Out of coins before the target!",
      "You earned " .. commaNum(self.runMarbles) .. " candy."
  else -- between
    return OVL_TITLE_NEXT, "FLOOR " .. self.floor .. " CLEAR!",
      "Floor " .. self.floor .. " target reached.",
      "Total so far: " .. commaNum(self.runMarbles) .. " candy."
  end
end

-- Draws the secondary two-button box with a caption and two labelled buttons.
local function drawTwoButtonBox(caption, leftLabel, rightLabel, leftBg, rightBg, mx, my)
  lg.setColor(OVL_BG[1], OVL_BG[2], OVL_BG[3], OVL_BG[4])
  lg.rectangle("fill", SEC_X, SEC_Y, SEC_W, SEC_H, 10, 10)
  lg.setColor(OVL_BORDER[1], OVL_BORDER[2], OVL_BORDER[3], 0.60)
  lg.setLineWidth(1.5)
  lg.rectangle("line", SEC_X, SEC_Y, SEC_W, SEC_H, 10, 10)
  lg.setFont(F.MEDIUM)
  lg.setColor(OVL_DIM[1], OVL_DIM[2], OVL_DIM[3])
  lg.printf(caption, SEC_X, SEC_Y + 18, SEC_W, "center")
  drawBtn(YEA_X, YEA_Y, YEA_W, YEA_H, leftBg,  leftLabel,  F.MEDIUM, mx, my)
  drawBtn(NAH_X, NAH_Y, NAH_W, NAH_H, rightBg, rightLabel, F.MEDIUM, mx, my)
end

function O.draw(self)
  local mx, my = lm.getPosition()
  local rs = self.runState
  F.ensure()

  -- Dim the whole screen (full-size, drawn before the centering translate).
  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", 0, 0, L.W, L.H)

  -- Re-centre the whole overlay cluster on the live window. Buttons are drawn in
  -- translated space, so shift the mouse into that space too for hover tests.
  local dx, dy = overlayOffset()
  mx, my = mx - dx, my - dy
  lg.push()
  lg.translate(dx, dy)

  -- Main info box.
  lg.setColor(OVL_BG[1], OVL_BG[2], OVL_BG[3], OVL_BG[4])
  lg.rectangle("fill", OVL_X, OVL_Y, OVL_W, OVL_H, 10, 10)
  lg.setColor(OVL_BORDER[1], OVL_BORDER[2], OVL_BORDER[3])
  lg.setLineWidth(2.5)
  lg.rectangle("line", OVL_X, OVL_Y, OVL_W, OVL_H, 10, 10)

  local titleColor, titleText, bodyLine1, bodyLine2 = overlayContent(self)
  lg.setFont(F.LARGE)
  lg.setColor(titleColor[1], titleColor[2], titleColor[3])
  local tw = F.LARGE:getWidth(titleText)
  lg.print(titleText, OVL_X + floor((OVL_W - tw) * 0.5), OVL_Y + 22)
  lg.setFont(F.MEDIUM)
  lg.setColor(OVL_TEXT[1], OVL_TEXT[2], OVL_TEXT[3])
  lg.printf(bodyLine1, OVL_X + 20, OVL_Y + 90,  OVL_W - 40, "center")
  lg.printf(bodyLine2, OVL_X + 20, OVL_Y + 118, OVL_W - 40, "center")

  if rs == "between" then
    drawBtn(BSHOP_X, BSHOP_Y, BSHOP_W, BSHOP_H, BTN_SHOP_BG, "VISIT SHOP", F.MEDIUM, mx, my)
    drawBtn(BNEXT_X, BNEXT_Y, BNEXT_W, BNEXT_H, BTN_PRI_BG, "NEXT FLOOR", F.MEDIUM, mx, my)
  elseif rs == "boss_prompt" then
    drawTwoButtonBox("Risk it all?", "CHALLENGE", "TAKE WINNINGS",
      BTN_PRI_BG, BTN_NEG_BG, mx, my)
  else  -- win / lose / boss_win / boss_lose
    drawTwoButtonBox("Play this house again?", "You Betcha!", "Nah",
      BTN_PRI_BG, BTN_NEG_BG, mx, my)
  end

  lg.pop()
  lg.setColor(1, 1, 1, 1)
end

-- Maps a click to an action token based on the current overlay, or nil.
local function inRect(x, y, rx, ry, rw, rh)
  return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

function O.hitTest(self, x, y)
  -- Clicks arrive in screen space; the overlay is drawn through overlayOffset(),
  -- so shift the click into the overlay's translated space before hit-testing.
  local dx, dy = overlayOffset()
  x, y = x - dx, y - dy
  local rs = self.runState
  if rs == "between" then
    if inRect(x, y, BSHOP_X, BSHOP_Y, BSHOP_W, BSHOP_H) then return "visit_shop" end
    if inRect(x, y, BNEXT_X, BNEXT_Y, BNEXT_W, BNEXT_H) then return "next_floor" end
  elseif rs == "boss_prompt" then
    if inRect(x, y, YEA_X, YEA_Y, YEA_W, YEA_H) then return "challenge_boss" end
    if inRect(x, y, NAH_X, NAH_Y, NAH_W, NAH_H) then return "decline_boss" end
  else  -- win / lose / boss_win / boss_lose
    if inRect(x, y, YEA_X, YEA_Y, YEA_W, YEA_H) then return "play_again" end
    if inRect(x, y, NAH_X, NAH_Y, NAH_W, NAH_H) then return "to_map" end
  end
  return nil
end

return O
