-- states/game/cards_select.lua
-- The pre-floor CARD SELECTION phase. This is NOT a separate game state: it is
-- a phase inside states/game.lua (runState == "selecting"), drawn on top of the
-- normal board render exactly like the win/lose overlays. While it is up the
-- board is frozen and only this panel takes input.
--
-- Visual: 4 portrait cards peek up from the bottom of the screen. Hovering
-- instantly lifts a card to full height; selected cards stay fully lifted.
-- Arrow buttons page through the full collection in groups of 4.
-- The slide-in/out animation, 3-card limit, LET'S GO! confirm, pre-selection
-- on floors 2+, and Cards.setActive() call are all unchanged from before.
--
-- Submodule shape (render_hud / render_board pattern): plain table of functions,
-- required once by states/game.lua. All layout tables pre-allocated in init();
-- only numbers are rewritten in openForFloor(). draw/update/mousepressed/
-- mousemoved never create tables.

local C        = require("states.game.config")
local L        = require("states.game.layout")
local F        = require("states.game.fonts")
local CardData   = require("data.cards")
local Cards      = require("states.game.cards")
local Collection = require("components.player.collection")

local lg    = love.graphics
local floor = math.floor
local max   = math.max
local min   = math.min
local sin   = math.sin
local cos   = math.cos
local pi    = math.pi

-- ---------- Geometry ----------
-- SCREEN_W/H track the LIVE window size — refreshed every recomputeLayout() so
-- the strip re-flows on resize. The values below are just initial defaults;
-- recomputeLayout() overwrites them (and the derived Y values) from
-- love.graphics.getWidth()/getHeight() before they are read for drawing/input.
local SCREEN_W   = 800
local SCREEN_H   = 600
local HUD_W      = 220   -- L.panelW (matches config.PANEL_W exactly)

local CARD_W     = 72    -- portrait card width
local CARD_H     = 110   -- portrait card full height
local CARD_PEEK  = 37    -- pixels visible in resting state (top 1/3 ish)
local CARD_REST_Y  = SCREEN_H - CARD_PEEK      -- top edge when peeking (live)
local CARD_LIFTED_Y = SCREEN_H - CARD_H        -- top edge when fully up (live)

local SLOTS      = 4     -- cards visible at once
local BOARD_X    = HUD_W
local BOARD_W    = SCREEN_W - HUD_W            -- board area width (live)

local BTN_W      = 76    -- LET'S GO! button width
local BTN_H      = 44
local BTN_MARGIN = 10    -- gap from right edge

local ARROW_W    = 28
local ARROW_H    = 44

local IN_DUR   = 0.25
local OUT_DUR  = 0.20

-- ---------- Colors ----------
local function rgb(r, g, b) return { r/255, g/255, b/255 } end

local SEL_BORDER  = rgb(0xAA, 0xCF, 0x30)   -- #AACF30
local BTN_GREEN   = rgb(0x5A, 0x9E, 0x3A)   -- #5A9E3A
local BTN_GREY    = rgb(0x6A, 0x66, 0x5E)
local BTN_TEXT_C  = { 1, 1, 1 }
local BIKE_BG     = rgb(0xFD, 0xF6, 0xEC)   -- parchment
local BIKE_BORDER = rgb(0xC8, 0xA9, 0x6E)   -- golden-brown
local MON_BG      = rgb(0xD4, 0xF5, 0xD0)   -- light green
local MON_BORDER  = rgb(0x3A, 0x8A, 0x3A)   -- bright green
local TXT_NAME    = rgb(0x2A, 0x20, 0x12)
local TXT_DESC    = rgb(0x55, 0x48, 0x38)
local SUIT_HEART  = rgb(0xB2, 0x22, 0x22)
local SUIT_DIAM   = rgb(0xCC, 0x66, 0x00)
local SUIT_DARK   = rgb(0x1A, 0x1A, 0x8C)
local SLIME_BODY  = rgb(0x6A, 0xC8, 0x5A)
local SLIME_DARK  = rgb(0x12, 0x30, 0x12)
local ARROW_BG    = rgb(0xF5, 0xE8, 0xD0)
local ARROW_BD    = rgb(0xC8, 0xA9, 0x6E)
local LABEL_COL   = C.COLOR_CARD_LABEL

-- ---------- Module state ----------
local CS = {}

CS.collection  = nil   -- array: { id, name, text, cardType, rank, suit }
CS.cardIds     = nil   -- parallel: id strings
CS.selected    = nil   -- parallel: booleans (in the loadout this run)
CS.owned       = nil   -- parallel: booleans (player owns ≥1)
CS.counts      = nil   -- parallel: how many copies owned
CS.selectedIds = nil   -- scratch for Cards.setActive
CS.maxPick     = 3     -- carry up to 3 cards into the run
CS.pickCount   = 0     -- legacy (used only for the label)
CS.count       = 0

CS.phase      = "idle"
CS.animTime   = 0
CS.slideY     = 0      -- current slide offset from rest (0 = at rest, >0 = below)
CS.pageIndex  = 0
CS.pageCount  = 0
CS.hoveredSlot = -1    -- which of the 4 visible slots is hovered (-1 = none)

-- Pre-allocated rects (rewritten in openForFloor, read-only in draw/input)
-- slot rects: 4 entries, each {x, y, w, h} — y is the RESTING y
CS.slotRects  = nil    -- [1..SLOTS]
CS.confirmRect = nil
CS.leftArrow  = nil
CS.rightArrow = nil

-- Fonts (lazy, created in init)
CS.fRank  = nil
CS.fName  = nil
CS.fDesc  = nil
CS.fBtn   = nil
CS.fLabel = nil

-- ---------- Suit / monster drawing helpers (no alloc) ----------
local function drawHeart(cx, cy, s)
  local r = s * 0.30
  lg.circle("fill", cx - r, cy - r * 0.5, r)
  lg.circle("fill", cx + r, cy - r * 0.5, r)
  lg.polygon("fill", cx - s*0.6, cy - r*0.1, cx + s*0.6, cy - r*0.1, cx, cy + s*0.7)
end
local function drawDiamond(cx, cy, s)
  lg.polygon("fill", cx, cy - s*0.8, cx + s*0.6, cy, cx, cy + s*0.8, cx - s*0.6, cy)
end
local function drawSpade(cx, cy, s)
  local r = s * 0.30
  lg.polygon("fill", cx, cy - s*0.7, cx + s*0.6, cy + r*0.3, cx - s*0.6, cy + r*0.3)
  lg.circle("fill", cx - r, cy + r*0.2, r)
  lg.circle("fill", cx + r, cy + r*0.2, r)
  lg.rectangle("fill", cx - s*0.08, cy, s*0.16, s*0.6)
end
local function drawClub(cx, cy, s)
  local r = s * 0.28
  lg.circle("fill", cx, cy - s*0.35, r)
  lg.circle("fill", cx - r, cy + r*0.2, r)
  lg.circle("fill", cx + r, cy + r*0.2, r)
  lg.rectangle("fill", cx - s*0.08, cy, s*0.16, s*0.6)
end
local function drawSlime(cx, cy, s)
  lg.setColor(SLIME_DARK)
  lg.setLineWidth(1.5)
  lg.line(cx - s*0.30, cy - s*0.30, cx - s*0.30, cy - s*0.65)
  lg.line(cx + s*0.30, cy - s*0.30, cx + s*0.30, cy - s*0.65)
  lg.setColor(SLIME_BODY)
  lg.circle("fill", cx - s*0.30, cy - s*0.70, s*0.12)
  lg.circle("fill", cx + s*0.30, cy - s*0.70, s*0.12)
  lg.setColor(SLIME_BODY)
  lg.ellipse("fill", cx, cy + s*0.1, s*0.55, s*0.45)
  lg.setColor(SLIME_DARK)
  lg.circle("fill", cx - s*0.20, cy, s*0.10)
  lg.circle("fill", cx + s*0.20, cy, s*0.10)
  lg.setColor(1, 1, 1, 1)
  lg.circle("fill", cx - s*0.17, cy - s*0.03, s*0.04)
  lg.circle("fill", cx + s*0.23, cy - s*0.03, s*0.04)
  lg.setColor(SLIME_DARK)
  lg.rectangle("fill", cx - s*0.10, cy + s*0.24, s*0.20, s*0.06)
end

-- ---------- Single portrait card draw ----------
-- Draws a full CARD_W x CARD_H portrait card at (x, y).
-- topOnly=true clips drawing to the top CARD_PEEK rows (used when peeking).
local function drawPortraitCard(def, x, y, topOnly, descOverride)
  local w, h = CARD_W, CARD_H
  local isMon = (def.cardType == "monster")
  local bg     = isMon and MON_BG     or BIKE_BG
  local border = isMon and MON_BORDER or BIKE_BORDER

  -- Clip to top third when peeking so nothing bleeds off screen.
  if topOnly then
    lg.setScissor(x, y, w, CARD_PEEK)
  end

  -- Card body.
  lg.setColor(bg)
  lg.rectangle("fill", x, y, w, h, 6, 6)
  lg.setColor(border)
  lg.setLineWidth(2)
  lg.rectangle("line", x, y, w, h, 6, 6)

  -- Top section: rank/suit or monster icon (always visible when peeking).
  local iconCX = x + w * 0.5
  local iconCY = y + CARD_PEEK * 0.5   -- centre within the peek zone

  if isMon then
    drawSlime(iconCX, iconCY, 11)
  else
    -- Rank
    local suit = def.suit or "spade"
    local suitCol = SUIT_DARK
    if suit == "heart"   then suitCol = SUIT_HEART
    elseif suit == "diamond" then suitCol = SUIT_DIAM end
    lg.setColor(suitCol)
    lg.setFont(CS.fRank)
    local rs = tostring(def.rank or "?")
    local rw = CS.fRank:getWidth(rs)
    lg.print(rs, iconCX - floor(rw * 0.5), y + 3)
    -- Suit glyph
    local sy = y + 22
    lg.setColor(suitCol)
    if suit == "heart"   then drawHeart(iconCX, sy, 7)
    elseif suit == "diamond" then drawDiamond(iconCX, sy, 7)
    elseif suit == "club" then drawClub(iconCX, sy, 7)
    else drawSpade(iconCX, sy, 7) end
  end

  -- Bottom section: name + effect (only relevant when lifted; scissor hides it
  -- while peeking, but draw unconditionally so lifted state needs no branch).
  if not topOnly then
    local boty  = y + CARD_PEEK + 6
    local textW = w - 8
    local textX = x + 4
    lg.setColor(border)
    lg.setLineWidth(1)
    lg.line(x + 4, y + CARD_PEEK, x + w - 4, y + CARD_PEEK)
    lg.setColor(TXT_NAME)
    lg.setFont(CS.fName)
    lg.printf(string.upper(def.name or ""), textX, boty, textW, "center")
    lg.setColor(TXT_DESC)
    lg.setFont(CS.fDesc)
    lg.printf(descOverride or def.text or "", textX, boty + 16, textW, "center")
  end

  if topOnly then lg.setScissor() end

  lg.setColor(1, 1, 1, 1)
end

-- ---------- Layout ----------
local function recomputeLayout()
  -- Refresh the live window size and everything derived from it, so the strip
  -- re-flows whenever the window/device resolution changes.
  SCREEN_W      = lg.getWidth()
  SCREEN_H      = lg.getHeight()
  CARD_REST_Y   = SCREEN_H - CARD_PEEK
  CARD_LIFTED_Y = SCREEN_H - CARD_H
  BOARD_W       = SCREEN_W - HUD_W

  -- Confirm button: right of the card area, vertically centred on lifted height.
  local b = CS.confirmRect
  b.w = BTN_W
  b.h = BTN_H
  b.x = SCREEN_W - BTN_MARGIN - BTN_W
  b.y = CARD_LIFTED_Y + floor((CARD_H - BTN_H) * 0.5)

  -- Available board width for arrows + 4 card slots.
  -- Layout from left: [BOARD_X ... left arrow ... slots ... right arrow ... btn ... SCREEN_W]
  local la = CS.leftArrow
  local ra = CS.rightArrow
  la.w, la.h = ARROW_W, ARROW_H
  ra.w, ra.h = ARROW_W, ARROW_H
  la.y = CARD_LIFTED_Y + floor((CARD_H - ARROW_H) * 0.5)
  ra.y = la.y

  -- Cards occupy the space between (BOARD_X + ARROW_W + gap) and
  -- (b.x - ARROW_W - gap). Centre them evenly across 4 slots.
  local cardsLeft  = BOARD_X + ARROW_W + 6
  local cardsRight = b.x - ARROW_W - 6
  local areaW      = cardsRight - cardsLeft
  local gap        = floor((areaW - SLOTS * CARD_W) / (SLOTS + 1))
  gap = max(4, gap)
  local totalW = SLOTS * CARD_W + (SLOTS - 1) * gap
  local startX = cardsLeft + floor((areaW - totalW) * 0.5)

  for s = 1, SLOTS do
    local r = CS.slotRects[s]
    r.x = startX + (s - 1) * (CARD_W + gap)
    r.y = CARD_REST_Y       -- resting top-edge y (peeking)
    r.w = CARD_W
    r.h = CARD_H
  end

  -- Arrow x positions flank the card area.
  la.x = CS.slotRects[1].x - ARROW_W - 4
  ra.x = CS.slotRects[SLOTS].x + CARD_W + 4

  -- Page count.
  local n = CS.collection and #CS.collection or 0
  CS.pageCount = max(1, math.ceil(n / SLOTS))
end

-- ---------- init ----------
function CS.init(gameState)
  F.ensure()
  -- Fonts: created once.
  if not CS.fRank then
    CS.fRank  = lg.newFont(16)
    CS.fName  = lg.newFont(11)
    CS.fDesc  = lg.newFont(9)
    CS.fBtn   = lg.newFont(15)
    CS.fLabel = lg.newFont(10)
  end

  if not CS.collection then
    CS.collection  = {}
    CS.cardIds     = {}
    CS.selected    = {}
    CS.owned       = {}
    CS.counts      = {}
    CS.selectedIds = {}
    CS.slotRects   = {}
    CS.confirmRect = { x=0, y=0, w=0, h=0 }
    CS.leftArrow   = { x=0, y=0, w=0, h=0 }
    CS.rightArrow  = { x=0, y=0, w=0, h=0 }
    for s = 1, SLOTS do
      CS.slotRects[s] = { x=0, y=0, w=CARD_W, h=CARD_H }
    end

    -- The static card LIST is every card in the registry (rank/suit/type come
    -- straight from each card def). Ownership + loadout are dynamic and are
    -- refreshed from the persistent player collection in openForFloor().
    local list = CardData.cards
    for i, def in ipairs(list) do
      CS.cardIds[i]  = def.id
      CS.selected[i] = false
      CS.owned[i]    = false
      CS.counts[i]   = 0
      CS.collection[i] = {
        id       = def.id,
        name     = def.name,
        text     = def.text,
        cardType = def.cardType or "bicycle",
        rank     = def.rank,
        suit     = def.suit,
      }
    end
    CS.pickCount = min(CS.maxPick, #CS.collection)
  end

  recomputeLayout()
  CS.phase       = "idle"
  CS.slideY      = SCREEN_H    -- fully off-screen below
  CS.pageIndex   = 0
  CS.hoveredSlot = -1
end

-- ---------- openForFloor ----------
function CS.openForFloor(n)
  recomputeLayout()

  -- Refresh ownership + copy counts from the persistent collection (shop
  -- purchases since the last run may have changed them) and pre-select the
  -- saved loadout so the player sees their current active cards highlighted.
  for i = 1, #CS.collection do
    local id = CS.cardIds[i]
    CS.counts[i]   = Collection.cardCount(id)
    CS.owned[i]    = CS.counts[i] > 0
    CS.selected[i] = Collection.isInLoadout(id)
  end
  local count = 0
  for i = 1, #CS.selected do
    if CS.selected[i] then count = count + 1 end
  end
  CS.count = count

  CS.pageIndex   = 0
  CS.hoveredSlot = -1
  CS.phase       = "in"
  CS.animTime    = 0
  CS.slideY      = SCREEN_H   -- start fully off-screen
end

-- ---------- update ----------
-- slideY is the ABSOLUTE Y of the panel anchor (cards' resting y plus this
-- offset). Simpler: we drive a single vertical offset dY that we add to
-- every card's y at draw time.
-- Convention: dY = 0 means panel at rest; dY > 0 means panel shifted down.
function CS.update(gameState, dt)
  local phase = CS.phase
  if phase == "in" then
    CS.animTime = CS.animTime + dt
    local t = min(1, CS.animTime / IN_DUR)
    -- slideY interpolates from SCREEN_H (off-screen) to 0 (at rest)
    CS.slideY = SCREEN_H * (1 - t)
    if t >= 1 then
      CS.slideY = 0
      CS.phase  = "open"
    end
    return false
  elseif phase == "out" then
    CS.animTime = CS.animTime + dt
    local t = min(1, CS.animTime / OUT_DUR)
    CS.slideY = SCREEN_H * t
    if t >= 1 then
      CS.slideY = SCREEN_H
      CS.phase  = "idle"
      return true    -- slide-out complete; caller sets runState = "playing"
    end
    return false
  else
    CS.slideY = (phase == "open") and 0 or SCREEN_H
    return false
  end
end

-- ---------- confirm (internal) ----------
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
  Collection.setLoadout(ids)   -- persist the chosen loadout for the run
  Cards.setActive(ids)
  CS.phase    = "out"
  CS.animTime = 0
end

-- ---------- draw ----------
function CS.draw(gameState)
  if CS.phase == "idle" then return end

  local dY      = CS.slideY          -- vertical offset applied to everything
  local pageBase = CS.pageIndex * SLOTS  -- 0-based index of first slot's card

  -- Draw each of the 4 visible slots.
  for s = 1, SLOTS do
    local cardIdx = pageBase + s      -- 1-based index into collection
    if cardIdx > #CS.collection then break end

    local def  = CS.collection[cardIdx]
    local sr   = CS.slotRects[s]
    local owned = CS.owned[cardIdx]

    -- Vertical position: lifted if selected OR hovered; resting otherwise.
    -- Unowned cards still lift on hover so the player can read what they are.
    local isSelected = CS.selected[cardIdx] and owned
    local isHovered  = (CS.hoveredSlot == s) and not isSelected
    local cardY
    if isSelected or isHovered then
      cardY = CARD_LIFTED_Y + dY
    else
      cardY = CARD_REST_Y + dY
    end

    -- Only peek the top when at rest (and not lifted).
    local peeking = (not isSelected and not isHovered)

    -- Unowned cards swap their effect text for a "not in collection" note.
    local descOverride = (not owned) and "- not in collection -" or nil
    drawPortraitCard(def, sr.x, cardY, peeking, descOverride)

    if not owned then
      -- Heavier scrim to read as locked / dimmed (~0.4 effective opacity).
      local scrimH = peeking and CARD_PEEK or CARD_H
      lg.setColor(0, 0, 0, 0.55)
      lg.setScissor(sr.x, cardY, CARD_W, scrimH)
      lg.rectangle("fill", sr.x, cardY, CARD_W, scrimH, 6, 6)
      lg.setScissor()
    elseif not isSelected and not isHovered then
      lg.setColor(0, 0, 0, 0.22)
      lg.setScissor(sr.x, cardY, CARD_W, CARD_PEEK)
      lg.rectangle("fill", sr.x, cardY, CARD_W, CARD_PEEK, 6, 6)
      lg.setScissor()
    end

    -- Count badge for owned duplicates (e.g. "x2"), top-right corner.
    if owned and CS.counts[cardIdx] > 1 then
      local badge = "x" .. CS.counts[cardIdx]
      lg.setFont(CS.fName)
      lg.setColor(TXT_NAME)
      lg.print(badge, sr.x + CARD_W - CS.fName:getWidth(badge) - 4, cardY + 3)
    end

    -- Selection border (owned + in the loadout).
    if isSelected then
      lg.setColor(SEL_BORDER)
      lg.setLineWidth(3)
      lg.rectangle("line", sr.x - 1, cardY - 1, CARD_W + 2, CARD_H + 2, 7, 7)
    end
  end

  -- Arrow buttons (only when needed and panel is up enough to see them).
  if CS.pageIndex > 0 then
    local la = CS.leftArrow
    local lay = la.y + dY
    lg.setColor(ARROW_BG)
    lg.rectangle("fill", la.x, lay, la.w, la.h, 5, 5)
    lg.setColor(ARROW_BD)
    lg.setLineWidth(1.5)
    lg.rectangle("line", la.x, lay, la.w, la.h, 5, 5)
    lg.setFont(CS.fBtn)
    lg.setColor(TXT_NAME)
    local lstr = "<"
    lg.print(lstr, la.x + floor((la.w - CS.fBtn:getWidth(lstr)) * 0.5),
             lay + floor((la.h - CS.fBtn:getHeight()) * 0.5))
  end
  if CS.pageIndex < CS.pageCount - 1 then
    local ra = CS.rightArrow
    local ray = ra.y + dY
    lg.setColor(ARROW_BG)
    lg.rectangle("fill", ra.x, ray, ra.w, ra.h, 5, 5)
    lg.setColor(ARROW_BD)
    lg.setLineWidth(1.5)
    lg.rectangle("line", ra.x, ray, ra.w, ra.h, 5, 5)
    lg.setFont(CS.fBtn)
    lg.setColor(TXT_NAME)
    local rstr = ">"
    lg.print(rstr, ra.x + floor((ra.w - CS.fBtn:getWidth(rstr)) * 0.5),
             ray + floor((ra.h - CS.fBtn:getHeight()) * 0.5))
  end

  -- "PICK N CARDS" label above the cards.
  lg.setFont(CS.fLabel)
  lg.setColor(LABEL_COL)
  local labelStr = "PICK UP TO " .. CS.maxPick .. " (" .. CS.count .. "/" .. CS.maxPick .. ")"
  lg.print(labelStr, BOARD_X + 4, CARD_LIFTED_Y - 14 + dY)

  -- LET'S GO! confirm button (does not move with slide). Always clickable —
  -- the player may start with 0 to maxPick cards selected.
  local b     = CS.confirmRect
  local by    = b.y + dY
  local ready = true
  local bc    = ready and BTN_GREEN or BTN_GREY
  lg.setColor(bc)
  lg.rectangle("fill", b.x, by, b.w, b.h, 7, 7)
  lg.setColor(ARROW_BD)
  lg.setLineWidth(1.5)
  lg.rectangle("line", b.x, by, b.w, b.h, 7, 7)
  lg.setFont(CS.fBtn)
  local label = "LET'S\nGO!"
  local lw = CS.fBtn:getWidth("LET'S")
  local lh = CS.fBtn:getHeight() * 2 + 2
  lg.setColor(BTN_TEXT_C[1], BTN_TEXT_C[2], BTN_TEXT_C[3], ready and 1.0 or 0.55)
  lg.printf(label, b.x, by + floor((b.h - lh) * 0.5), b.w, "center")

  lg.setColor(1, 1, 1, 1)
  lg.setFont(F.DEFAULT)
end

-- ---------- mousemoved ----------
-- Updates CS.hoveredSlot (0-based slot index, or -1). Called every frame the
-- mouse moves while the phase is "open".
function CS.mousemoved(gameState, x, y)
  if CS.phase ~= "open" then CS.hoveredSlot = -1; return end
  local pageBase = CS.pageIndex * SLOTS
  local found    = -1
  for s = 1, SLOTS do
    local cardIdx = pageBase + s
    if cardIdx <= #CS.collection then
      local sr = CS.slotRects[s]
      -- Hit test covers both resting peek zone and fully lifted zone since the
      -- card spans from CARD_LIFTED_Y to SCREEN_H at its widest extent.
      if x >= sr.x and x <= sr.x + CARD_W
         and y >= CARD_LIFTED_Y and y <= SCREEN_H then
        found = s
        break
      end
    end
  end
  CS.hoveredSlot = found
end

-- ---------- mousepressed ----------
-- Returns true if the event was consumed (board input must be suppressed).
function CS.mousepressed(gameState, x, y)
  if CS.phase ~= "open" then return false end

  local dY = CS.slideY

  -- Confirm button.
  local b  = CS.confirmRect
  local by = b.y + dY
  if x >= b.x and x <= b.x + b.w and y >= by and y <= by + b.h then
    confirm()   -- always allowed: 0..maxPick cards is fine
    return true
  end

  -- Left arrow.
  if CS.pageIndex > 0 then
    local la  = CS.leftArrow
    local lay = la.y + dY
    if x >= la.x and x <= la.x + la.w and y >= lay and y <= lay + la.h then
      CS.pageIndex   = CS.pageIndex - 1
      CS.hoveredSlot = -1
      return true
    end
  end

  -- Right arrow.
  if CS.pageIndex < CS.pageCount - 1 then
    local ra  = CS.rightArrow
    local ray = ra.y + dY
    if x >= ra.x and x <= ra.x + ra.w and y >= ray and y <= ray + ra.h then
      CS.pageIndex   = CS.pageIndex + 1
      CS.hoveredSlot = -1
      return true
    end
  end

  -- Card slots: select / deselect.
  local pageBase = CS.pageIndex * SLOTS
  for s = 1, SLOTS do
    local cardIdx = pageBase + s
    if cardIdx <= #CS.collection then
      local sr  = CS.slotRects[s]
      -- Use full-card hit box (covers peek zone + lifted zone).
      if x >= sr.x and x <= sr.x + CARD_W
         and y >= CARD_LIFTED_Y + dY and y <= SCREEN_H then
        -- Only owned cards toggle; unowned are inert. A 4th pick is a no-op.
        if CS.selected[cardIdx] then
          CS.selected[cardIdx] = false
          CS.count = CS.count - 1
        elseif CS.owned[cardIdx] and CS.count < CS.maxPick then
          CS.selected[cardIdx] = true
          CS.count = CS.count + 1
        end
        return true
      end
    end
  end

  -- Swallow any click in the card strip area so the board stays frozen.
  if y >= CARD_LIFTED_Y + dY then
    return true
  end

  return false
end

-- ---------- resize ----------
-- Re-project all rects onto the new window size. Safe to call any time (the
-- slide animation reads SCREEN_H live, so an in-flight slide keeps working).
function CS.resize(gameState, w, h)
  recomputeLayout()
end

return CS
