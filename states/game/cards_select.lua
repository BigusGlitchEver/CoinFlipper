-- states/game/cards_select.lua
-- The pre-floor CARD SELECTION phase. This is NOT a separate game state: it is
-- a phase inside states/game.lua (runState == "selecting"), drawn on top of the
-- normal board render exactly like the win/lose overlays. While it is up the
-- board is frozen and only this panel takes input.
--
-- A parchment panel slides up from below the screen, shows the player's whole
-- card collection as banner rows (ui/card.lua), and lets them pick exactly 3
-- (or all, if they own fewer). "LET'S GO!" confirms, slides the panel back
-- down, then the floor begins.
--
-- Follows the same submodule shape as render_hud / render_board: a plain table
-- of functions, required once by states/game.lua. All layout tables are
-- pre-allocated in init() and only have their numbers rewritten in
-- openForFloor(); draw()/update()/mousepressed() never create tables.

local C        = require("states.game.config")
local L        = require("states.game.layout")
local F        = require("states.game.fonts")
local Card     = require("ui.card")
local CardData = require("data.cards")
local Cards    = require("states.game.cards")

local lg    = love.graphics
local floor = math.floor
local max   = math.max
local min   = math.min

-- ---------- Tunables / geometry constants ----------
local PANEL_H    = 110   -- panel height (tall enough for one row of banners)
local SIDE_GAP   = 6     -- gap from HUD-right / screen-right edges
local BOTTOM_GAP = 6     -- gap from the screen bottom at rest
local PAD        = 10    -- inner padding
local LABEL_H    = 18    -- height reserved for the "PICK N CARDS" label
local CARD_GAP   = 10    -- horizontal gap between card banners
local CARD_H     = 58    -- ui/card.lua ROW_H (banner height)
local MAX_CARD_W = 150   -- cap so banners don't get comically wide
local BTN_W      = 112   -- confirm button width
local BTN_H      = 46    -- confirm button height

local IN_DUR  = 0.25     -- slide-up duration (seconds)
local OUT_DUR = 0.20     -- slide-down duration (seconds)

-- ---------- Colors (module-level: never allocated in draw) ----------
local function rgb(r, g, b) return { r / 255, g / 255, b / 255 } end
local SEL_BORDER = rgb(0xAA, 0xCF, 0x30)  -- #AACF30 yellow-green selected ring
local BTN_GREEN  = rgb(0x5A, 0x9E, 0x3A)  -- #5A9E3A active confirm (== PREVIEW ON)
local BTN_GREY   = rgb(0x6A, 0x66, 0x5E)  -- muted/disabled confirm
local BTN_TEXT   = { 1, 1, 1 }
local PANEL_BG     = C.COLOR_CARD_BG       -- cream parchment
local PANEL_BORDER = C.COLOR_CARD_BORDER   -- warm brown
local LABEL_COL    = C.COLOR_CARD_LABEL    -- dark brown label text
local SCRIM        = C.COLOR_CARD_BG        -- parchment scrim to fade unselected

local CS = {}

-- ---------- Selection / animation state (set in init/openForFloor) ----------
CS.collection = nil   -- array of ui/card.lua widgets (one per owned card)
CS.cardIds    = nil   -- parallel array of card id strings (for Cards.setActive)
CS.selected   = nil   -- parallel array of booleans
CS.cardBounds = nil   -- parallel array of {x,y,w,h} (resting-position hitboxes)
CS.selectedIds = nil  -- reused scratch array passed to Cards.setActive
CS.panelRect  = nil   -- {x,y,w,h} at resting position
CS.confirmRect = nil  -- {x,y,w,h} at resting position
CS.pickCount  = 0     -- how many cards must be picked (min(3, #collection))
CS.count      = 0     -- how many are currently selected
CS.phase      = "idle"  -- "in" | "open" | "out" | "idle"
CS.animTime   = 0
CS.restY      = 0     -- panel top y when fully up
CS.offY       = 0     -- panel top y when fully off-screen below
CS.panelY     = 0     -- current panel top y (animated)
CS.btnFont    = nil

-- Recompute every pixel position into the pre-allocated tables. Called from
-- init() (first allocation already done) and openForFloor() (card list known).
-- Allocates nothing: it only rewrites fields of existing tables.
local function recomputeLayout()
  local p = CS.panelRect
  p.x = L.panelW + SIDE_GAP
  p.y = L.H - PANEL_H - BOTTOM_GAP
  p.w = L.W - p.x - SIDE_GAP
  p.h = PANEL_H

  CS.restY = p.y
  CS.offY  = L.H            -- fully below the screen (top sits on the bottom edge)

  -- Confirm button: right side, vertically aligned with the card row.
  local b = CS.confirmRect
  b.w = BTN_W
  b.h = BTN_H
  b.x = p.x + p.w - PAD - BTN_W
  local cardsY = p.y + LABEL_H + 8
  b.y = cardsY + floor((CARD_H - BTN_H) * 0.5)

  -- Card banners: evenly spaced in the space left of the confirm button.
  local n = #CS.collection
  local cardsLeft  = p.x + PAD
  local cardsRight = b.x - PAD
  local areaW      = max(0, cardsRight - cardsLeft)
  local cardW      = MAX_CARD_W
  if n > 0 then
    cardW = min(MAX_CARD_W, floor((areaW - (n - 1) * CARD_GAP) / n))
    if cardW < 1 then cardW = 1 end
  end
  local totalW = n * cardW + (n - 1) * CARD_GAP
  local startX = cardsLeft + floor((areaW - totalW) * 0.5)
  for i = 1, n do
    local cb = CS.cardBounds[i]
    cb.x = startX + (i - 1) * (cardW + CARD_GAP)
    cb.y = cardsY
    cb.w = cardW
    cb.h = CARD_H
    CS.collection[i].width = cardW   -- ui/card.lua reads .width when drawing
  end
end

-- Pre-allocate everything. Idempotent: safe to call on every Game:enter (the
-- collection + fonts are built once; only layout numbers get refreshed).
function CS.init(gameState)
  F.ensure()
  if not CS.btnFont then CS.btnFont = lg.newFont(17) end

  if not CS.collection then
    CS.collection  = {}
    CS.cardIds     = {}
    CS.selected    = {}
    CS.cardBounds  = {}
    CS.selectedIds = {}
    CS.panelRect   = { x = 0, y = 0, w = 0, h = 0 }
    CS.confirmRect = { x = 0, y = 0, w = 0, h = 0 }

    -- TODO: replace with real owned-cards list when shop is implemented.
    -- Until the shop exists the player owns EVERY card in data/cards.lua, so
    -- the full list IS the collection.
    local list = CardData.cards
    for i, def in ipairs(list) do
      CS.cardIds[i]    = def.id
      CS.collection[i] = Card({
        cardType    = "bicycle",
        name        = def.name,
        description = def.text,
      })
      CS.selected[i]   = false
      CS.cardBounds[i] = { x = 0, y = 0, w = 0, h = 0 }
    end
    CS.pickCount = min(3, #CS.collection)
  end

  recomputeLayout()
  CS.phase   = "idle"
  CS.panelY  = CS.offY
end

-- Begin the selecting phase for floor n. Floor 1 opens with nothing selected;
-- floors 2+ keep the previous floor's confirmed picks pre-selected (the player
-- can change them or just hit LET'S GO! to keep the same cards).
function CS.openForFloor(n)
  recomputeLayout()

  if (n or 1) <= 1 then
    for i = 1, #CS.collection do CS.selected[i] = false end
  end
  -- Recount (handles both the reset above and the carried-over floors 2/3).
  local count = 0
  for i = 1, #CS.selected do
    if CS.selected[i] then count = count + 1 end
  end
  CS.count = count

  CS.phase    = "in"
  CS.animTime = 0
  CS.panelY   = CS.offY
end

-- Advance the slide animation. Returns true on the single frame the slide-OUT
-- finishes (so game.lua can flip runState to "playing"); false otherwise.
function CS.update(gameState, dt)
  local phase = CS.phase
  if phase == "in" then
    CS.animTime = CS.animTime + dt
    local t = CS.animTime / IN_DUR
    if t >= 1 then
      t = 1
      CS.phase = "open"
    end
    CS.panelY = CS.offY + (CS.restY - CS.offY) * t
    return false
  elseif phase == "out" then
    CS.animTime = CS.animTime + dt
    local t = CS.animTime / OUT_DUR
    if t >= 1 then
      CS.panelY = CS.offY
      CS.phase  = "idle"
      return true            -- slide-down complete: start the floor
    end
    CS.panelY = CS.restY + (CS.offY - CS.restY) * t
    return false
  else
    CS.panelY = (phase == "open") and CS.restY or CS.offY
    return false
  end
end

-- Finalize the player's picks: wire the chosen effects and start the slide-out.
-- Allocates nothing (reuses the pre-allocated selectedIds scratch array).
local function confirm()
  local ids = CS.selectedIds
  for i = #ids, 1, -1 do ids[i] = nil end
  local k = 0
  for i = 1, #CS.collection do
    if CS.selected[i] then
      k = k + 1
      ids[k] = CS.cardIds[i]
    end
  end
  Cards.setActive(ids)
  CS.phase    = "out"
  CS.animTime = 0
end

-- ---------- Drawing ----------
function CS.draw(gameState)
  local p  = CS.panelRect
  local dy = CS.panelY - CS.restY      -- slide offset from the resting position
  local py = CS.panelY

  -- Soft drop shadow under the panel.
  lg.setColor(0, 0, 0, 0.18)
  lg.rectangle("fill", p.x + 3, py + 4, p.w, p.h, 10, 10)

  -- Parchment panel body + border.
  lg.setColor(PANEL_BG[1], PANEL_BG[2], PANEL_BG[3])
  lg.rectangle("fill", p.x, py, p.w, p.h, 10, 10)
  lg.setColor(PANEL_BORDER[1], PANEL_BORDER[2], PANEL_BORDER[3])
  lg.setLineWidth(2.5)
  lg.rectangle("line", p.x, py, p.w, p.h, 10, 10)

  -- Label: "PICK N CARDS" (small-caps style == uppercase, like HUD labels).
  lg.setFont(F.SMALL)
  lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
  lg.print("PICK " .. CS.pickCount .. " CARDS", p.x + PAD, py + 7)

  -- Card banners (drawn via ui/card.lua), with selected/unselected states.
  for i = 1, #CS.collection do
    local cb = CS.cardBounds[i]
    local cx = cb.x
    local cy = cb.y + dy
    CS.collection[i]:draw(cx, cy)
    if CS.selected[i] then
      -- Chunky hand-drawn yellow-green ring.
      lg.setColor(SEL_BORDER[1], SEL_BORDER[2], SEL_BORDER[3], 1)
      lg.setLineWidth(3)
      lg.rectangle("line", cx - 1, cy - 1, cb.w + 2, cb.h + 2, 7, 7)
    else
      -- Fade unselected cards (~0.7 effective) with a parchment scrim.
      lg.setColor(SCRIM[1], SCRIM[2], SCRIM[3], 0.30)
      lg.rectangle("fill", cx, cy, cb.w, cb.h, 6, 6)
    end
  end

  -- Confirm button: green + clickable only at exactly pickCount selected.
  local b     = CS.confirmRect
  local by    = b.y + dy
  local ready = CS.count == CS.pickCount
  local bc    = ready and BTN_GREEN or BTN_GREY
  lg.setColor(bc[1], bc[2], bc[3])
  lg.rectangle("fill", b.x, by, b.w, b.h, 8, 8)
  lg.setColor(PANEL_BORDER[1], PANEL_BORDER[2], PANEL_BORDER[3], ready and 1.0 or 0.5)
  lg.setLineWidth(2)
  lg.rectangle("line", b.x, by, b.w, b.h, 8, 8)
  lg.setFont(CS.btnFont)
  local label = "LET'S GO!"
  local tw = CS.btnFont:getWidth(label)
  local th = CS.btnFont:getHeight()
  local tx = b.x + floor((b.w - tw) * 0.5)
  local ty = by + floor((b.h - th) * 0.5)
  lg.setColor(BTN_TEXT[1], BTN_TEXT[2], BTN_TEXT[3], ready and 1.0 or 0.6)
  lg.print(label, tx + 1, ty)   -- faux-bold: double strike
  lg.print(label, tx, ty)

  lg.setColor(1, 1, 1, 1)
  lg.setFont(F.DEFAULT)
end

-- ---------- Input ----------
-- Returns true if the click was consumed by the panel (game.lua then skips all
-- board input). Only interactive once the panel is fully up ("open").
function CS.mousepressed(gameState, x, y)
  if CS.phase ~= "open" then return false end

  -- Confirm button.
  local b = CS.confirmRect
  if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
    if CS.count == CS.pickCount then confirm() end
    return true
  end

  -- Cards: toggle selection (cap at pickCount; deselect always allowed).
  for i = 1, #CS.cardBounds do
    local cb = CS.cardBounds[i]
    if x >= cb.x and x <= cb.x + cb.w and y >= cb.y and y <= cb.y + cb.h then
      if CS.selected[i] then
        CS.selected[i] = false
        CS.count = CS.count - 1
      elseif CS.count < CS.pickCount then
        CS.selected[i] = true
        CS.count = CS.count + 1
      end
      return true
    end
  end

  -- Any other click on the panel body is swallowed (board stays frozen).
  local p = CS.panelRect
  if x >= p.x and x <= p.x + p.w and y >= CS.panelY and y <= CS.panelY + p.h then
    return true
  end
  return false
end

return CS
