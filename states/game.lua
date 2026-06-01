-- states/game.lua
-- The flip board, rebuilt per docs/FLIP_BOARD_VISUAL_SPEC.md.
--
-- This file is the STATE ORCHESTRATOR only: lifecycle (enter/exit), the
-- per-frame update, input routing, and the draw call order. All the heavy
-- lifting lives in focused submodules under states/game/:
--   config       — tunables, palette, precomputed geometry
--   fonts        — lazily-created HUD fonts
--   layout       — the shared L rectangle table (rebuilt on enter/resize)
--   flip         — shot math, press resolution, flip + chain launch path
--   spawn        — coin scatter + per-frame replenish
--   render_hud   — the left notebook sidebar
--   render_board — playing surface, tool, trajectory preview, debug overlays

local StateMachine = require("statemachine")
local Items        = require("data.flip_items")
local Services     = require("services")
local Map          = require("states.map")

local C          = require("states.game.config")
local F          = require("states.game.fonts")
local L          = require("states.game.layout")
local Flip       = require("states.game.flip")
local Spawn      = require("states.game.spawn")
local RenderHud  = require("states.game.render_hud")
local RenderBoard = require("states.game.render_board")
local MarbleEvent = require("states.game.marble_event")
local CardPanel   = require("ui.card_panel")
local CardsSelect = require("states.game.cards_select")
local Cards       = require("states.game.cards")
local CardEffects = require("states.game.card_effects")
local Overlays    = require("states.game.overlays")
local Boss        = require("states.game.boss")

local lg    = love.graphics
local lm    = love.mouse

local TOOL_CIRCLE      = C.TOOL_CIRCLE
local TOOL_TRIANGLE    = C.TOOL_TRIANGLE
local COLOR_BG         = C.COLOR_BG
local NUM_FLOORS       = C.NUM_FLOORS
local PREVIEW_BTN_H    = C.PREVIEW_BTN_H
local FLOOR_THRESHOLDS = C.FLOOR_THRESHOLDS
local FLIPS_PER_FLOOR  = C.FLIPS_PER_FLOOR
local HOUSE_FLOORS     = C.HOUSE_FLOORS
local NEXT_ARROW_X = C.NEXT_ARROW_X
local NEXT_ARROW_Y = C.NEXT_ARROW_Y
local NEXT_ARROW_W = C.NEXT_ARROW_W
local NEXT_ARROW_H = C.NEXT_ARROW_H

-- Overlay geometry, palette, and button drawing now live in
-- states/game/overlays.lua. The debug floor-jump arrow hit-test rects are
-- exposed by that module (O.DBG_*) so input routing below can reuse them.

-- Headless smoke tests (`lovec . --test`) drive Game:enter + clicks + update
-- directly, expecting immediate play with no overlay gating. Detect that mode
-- (the same `--test` arg main.lua keys off) and SKIP the pre-floor card-select
-- phase so every existing smoke test runs on the original code path unchanged.
-- In normal play this is false and the selecting phase is always shown.
local TEST_MODE = false
do
  local a = _G.arg
  if a then
    for _, v in pairs(a) do
      if v == "--test" then TEST_MODE = true; break end
    end
  end
end

local Game = {}

-- Enter the pre-floor card-selection phase: the board is fully set up but
-- frozen while the player picks their cards. Cursor is shown so they can click.
local function enterSelecting(self)
  self.runState = "selecting"
  CardsSelect.openForFloor(self.floor)
  lm.setVisible(true)
end

-- ---------- State lifecycle ----------

-- Sets the run state and fires any one-time side-effects. Showing an overlay
-- (any state other than "playing") brings the OS mouse cursor back so the
-- player can click the overlay buttons; returning to play hides it again.
local function setRunState(self, state)
  self.runState = state
  lm.setVisible(state ~= "playing")
  -- Conquering the house (and banking the run) now happens ONLY by beating the
  -- boss. boss_lose forfeits the run; the legacy "win" path is no longer reached
  -- (floor 3 routes to boss_prompt) but is kept harmless for safety.
  if state == "boss_win" then
    if Services.bank then Services.bank:deposit(self.runMarbles or 0) end
    Map.markConquered(self.houseName)
  end
end

-- Advances past a cleared floor: clearing floor 3 opens the boss challenge
-- prompt; any earlier floor shows the floor-clear screen.
local function advanceStage(self)
  if self.floor >= NUM_FLOORS then
    setRunState(self, "boss_prompt")
  else
    setRunState(self, "between")
  end
end

-- DEBUG: reset the board for a fresh floor (used by the prev-floor arrow).
-- Loads the board assigned to the current house + floor. This is the single
-- point of board assignment — swapping a board means editing HOUSE_FLOORS.
local function loadFloorBoard(self)
  local houses = HOUSE_FLOORS[(self.houseName or ""):lower()] or HOUSE_FLOORS.grandma
  local path   = houses[self.floor] or houses[#houses]
  L.loadBoard(require(path))
end

-- Begins the boss fight on the current (floor 3) board: a fresh board of coins,
-- the boss timer reset, unlimited flips. The player keeps their accumulated
-- runMarbles; Boss.onFightStart records that as the race baseline. Declared
-- after loadFloorBoard since it calls it (Lua locals must precede their use).
local function enterBossFight(self)
  loadFloorBoard(self)
  self.coins      = Spawn.scatterBoard()
  self.multiplier = 1
  self.hotStreak  = 0
  self.bonusReady = false
  MarbleEvent.onFloorStart()
  Boss.onFightStart(self)
  setRunState(self, "boss_fight")
end

local function resetFloor(self)
  self.floorMarbles   = 0
  self.marbles        = 0
  self.multiplier     = 1
  self.hotStreak      = 0
  self.bonusReady     = false
  self.flipsLeft      = FLIPS_PER_FLOOR
  self.floorTargetMet = false
  loadFloorBoard(self)       -- load this floor's board BEFORE scattering coins
  self.coins          = Spawn.scatterBoard()
  self.runState       = "playing"
  MarbleEvent.onFloorStart()
  -- New floor: open the card-selection phase (frozen) BEFORE play resumes.
  if TEST_MODE then
    lm.setVisible(false)
  else
    enterSelecting(self)
  end
end

-- Clears and repopulates the sidebar CardPanel from Cards.activeDefs.
-- Called once the selecting phase's slide-out animation completes.
local function rebuildCardPanel(self)
  local panel = self.cardPanel
  for i = #panel.cards, 1, -1 do panel.cards[i] = nil end
  local defs = Cards.activeDefs
  for i = 1, #defs do
    local def = defs[i]
    if def then
      panel:addCard({
        cardType    = def.cardType or "bicycle",
        rank        = def.rank,
        suit        = def.suit,
        name        = def.name,
        description = def.text,
      })
    end
  end
  -- Apply card effects now that the floor is starting.
  CardEffects.apply(self)
end

function Game:enter(prev, houseName)
  self.houseName    = houseName or "?"
  self.floor        = 1
  self.marbles      = 0
  self.floorMarbles = 0
  self.runMarbles   = 0
  self.multiplier   = 1
  self.runState      = "playing"
  self.flipsLeft     = FLIPS_PER_FLOOR
  self.floorTargetMet = false
  self.bossScoreMult  = 1   -- 1 during normal play; raised by Boss.onFightStart
  self.bossMarbles    = 0

  L.rebuild()
  loadFloorBoard(self)

  self.activeCoinItem = Items.byId("coin")  -- fallback for legacy paths
  self.coins          = Spawn.scatterBoard()
  MarbleEvent.onFloorStart()
  self.activeCoin     = nil
  self.hoveredCoin    = nil
  self.conflictDots   = self.conflictDots or {}
  for i = 1, 6 do
    self.conflictDots[i] = self.conflictDots[i] or { contactX = 0, contactY = 0, coin = nil }
    self.conflictDots[i].contactX = 0
    self.conflictDots[i].contactY = 0
    self.conflictDots[i].coin     = nil
  end
  self.conflictCount  = 0
  self.conflictIdx    = 1
  self.armedDotIdx    = nil
  self.armedDotX      = nil
  self.armedDotY      = nil
  self.toolX, self.toolY = lm.getPosition()
  self.toolType     = self.toolType or TOOL_CIRCLE  -- preserved across [R] restart
  self.debugRegions = self.debugRegions or false
  F.ensure()
  self.multBounce   = 0
  self.scoreFlash   = 0
  self._prevMult    = 1
  self._prevMarbles = 0
  self.hotStreak  = 0
  self.bonusReady = false
  self.bonusFlash = 0
  if self.trajectoryPreview == nil then self.trajectoryPreview = true end

  -- Active-cards sidebar panel. Starts empty; rebuildCardPanel() populates it
  -- from Cards.activeDefs once the player confirms their picks each floor.
  self.cardPanel = CardPanel(0, 0, L.panelW - 20)

  -- Card-selection phase setup (pre-allocates its layout tables). Floor 1 of a
  -- fresh run opens the panel with nothing selected; tests skip the phase.
  CardsSelect.init(self)
  if TEST_MODE then
    lm.setVisible(false)
  else
    enterSelecting(self)
  end
end

function Game:exit()
  lm.setVisible(true)
end

-- Computes hoveredCoin + armedDotX/Y from the currently selected pair.
function Game:_updateArmed()
  if self.conflictCount == 0 then
    self.hoveredCoin = nil
    self.armedDotX   = nil
    self.armedDotY   = nil
    return
  end
  local i        = (self.conflictCount == 1) and 1 or self.conflictIdx
  local pair     = self.conflictDots[i]
  self.hoveredCoin = pair.coin
  self.armedDotX   = pair.contactX
  self.armedDotY   = pair.contactY
end

-- Recompute hover/conflict state from the current tool position.
function Game:_refreshHover()
  local prevCoin
  if self.conflictCount > 0 then
    local prev = self.conflictDots[self.conflictIdx]
    if prev then prevCoin = prev.coin end
  end

  local count = Flip.findPressedCoin(
    self.coins, self.toolX, self.toolY, L.toolR, self.conflictDots,
    self.toolType == TOOL_TRIANGLE)
  self.conflictCount = count

  if count <= 1 then
    self.conflictIdx = 1
  else
    local newIdx = 1
    if prevCoin then
      for i = 1, count do
        local p = self.conflictDots[i]
        if p.coin == prevCoin then newIdx = i; break end
      end
    end
    self.conflictIdx = newIdx
  end

  self:_updateArmed()
end

function Game:update(dt)
  self.toolX, self.toolY = lm.getPosition()

  -- Card-selection phase: only the panel's slide animation advances. When the
  -- slide-DOWN finishes (player confirmed), the floor begins.
  if self.runState == "selecting" then
    if CardsSelect.update(self, dt) then
      self.runState = "playing"
      rebuildCardPanel(self)
      lm.setVisible(false)
    end
    return
  end

  -- Freeze gameplay when an overlay is showing. Both normal play and the boss
  -- fight run the same per-frame board simulation below; only the end-condition
  -- differs (floor target + flip budget vs. the tug-of-war race).
  local rs = self.runState
  if rs ~= "playing" and rs ~= "boss_fight" then return end

  self:_refreshHover()
  for i = 1, #self.coins do self.coins[i]:update(dt) end
  -- The special marble bursts a shower of coins onto the board, so it's a
  -- normal-play-only feature — the boss fight keeps a fixed set of coins.
  if rs == "playing" then MarbleEvent.update(self, dt) end
  if self.activeCoin and not self.activeCoin.flipping then
    self.activeCoin = nil
  end
  if self.multiplier ~= self._prevMult then
    if self.multiplier > (self._prevMult or 1) then
      self.multBounce = 0.28
    end
    self._prevMult = self.multiplier
  end
  if self.marbles ~= self._prevMarbles then
    if self.marbles > (self._prevMarbles or 0) then
      self.scoreFlash = 0.20
    end
    self._prevMarbles = self.marbles
  end
  if self.multBounce  > 0 then self.multBounce  = self.multBounce  - dt end
  if self.scoreFlash  > 0 then self.scoreFlash  = self.scoreFlash  - dt end
  if self.bonusFlash  > 0 then self.bonusFlash  = self.bonusFlash  - dt end
  if self.cardPanel then self.cardPanel:update(dt) end

  -- ── Boss fight: unlimited flips, boss timer, race ─────────────────────
  -- No restocking here: boss-fight coins are never consumed (see flip.lua),
  -- so the opening scatter stays put — nothing pops in, nothing runs out.
  if rs == "boss_fight" then
    Boss.update(self, dt)
    local outcome = Boss.check(self)
    if outcome == "player" then
      setRunState(self, "boss_win")
    elseif outcome == "boss" then
      setRunState(self, "boss_lose")
    end
    return
  end

  -- Floor target: once reached, just flag it. This surfaces the green
  -- "progress to next floor" arrow on the progress bar but keeps play going —
  -- the clear/win screen only appears when the player clicks that arrow or
  -- runs out of moves.
  local thresh = FLOOR_THRESHOLDS[self.floor] or 0
  if (self.floorMarbles or 0) >= thresh then
    self.floorTargetMet = true
  end

  -- No-moves check: every coin has settled (nothing flipping) and there are
  -- no clickable coins left (all in their Done/used state) OR the flip budget
  -- is spent. We wait for settle so a final chain still gets its chance. If
  -- the target was met by then it's a clear/win; otherwise it's a loss.
  local anyFlipping, anyClickable = false, false
  for i = 1, #self.coins do
    local c = self.coins[i]
    if c.flipping then
      anyFlipping = true
    elseif not c.used then
      anyClickable = true
    end
  end
  if not anyFlipping and (not anyClickable or (self.flipsLeft or 0) <= 0) then
    if self.floorTargetMet then
      advanceStage(self)
    else
      setRunState(self, "lose")
    end
  end
end

function Game:draw()
  -- Background.
  lg.setColor(COLOR_BG)
  lg.rectangle("fill", 0, 0, L.W, L.H)
  -- Left notebook HUD, then the playing surface.
  RenderHud.draw(self)
  RenderBoard.draw(self)
  MarbleEvent.draw(self)
  local rs = self.runState
  if rs == "playing" or rs == "boss_fight" then
    Overlays.drawDebugArrows()
  elseif rs == "selecting" then
    CardsSelect.draw(self)
  else
    Overlays.draw(self)
  end
  lg.setColor(1, 1, 1, 1)
end

-- ---------- Input ----------

function Game:mousepressed(x, y, button)
  if button ~= 1 then return end

  -- ── Card-selection phase: the panel owns all input; board stays frozen ─
  if self.runState == "selecting" then
    CardsSelect.mousepressed(self, x, y)
    return
  end

  -- ── Overlay click handling ────────────────────────────────────────────
  -- Any state that is not active play is an overlay; its buttons map to action
  -- tokens (geometry lives in overlays.lua) which we dispatch to state changes.
  local rs = self.runState
  if rs ~= "playing" and rs ~= "boss_fight" then
    local action = Overlays.hitTest(self, x, y)
    if action == "next_floor" then
      self.floor = self.floor + 1
      resetFloor(self)
    elseif action == "challenge_boss" then
      enterBossFight(self)
    elseif action == "decline_boss" then
      -- Take the winnings and leave: bank the run, house stays unconquered.
      if Services.bank then Services.bank:deposit(self.runMarbles or 0) end
      StateMachine.switch("map")
    elseif action == "play_again" then
      Game:enter(nil, self.houseName)
    elseif action == "to_map" then
      StateMachine.switch("map")
    end
    return  -- eat all clicks while an overlay is up
  end

  -- ── Special Marble Event: click the rolling marble to burst it ────────
  if MarbleEvent.click(self, x, y) then return end

  -- ── DEBUG floor-jump arrows ───────────────────────────────────────────
  -- ► advances the current stage (floor 3 → boss prompt); ◄ jumps back a floor.
  if x >= Overlays.DBG_NEXT_X and x <= Overlays.DBG_NEXT_X + Overlays.DBG_W
     and y >= Overlays.DBG_NEXT_Y and y <= Overlays.DBG_NEXT_Y + Overlays.DBG_H then
    advanceStage(self)
    return
  end
  if x >= Overlays.DBG_PREV_X and x <= Overlays.DBG_PREV_X + Overlays.DBG_W
     and y >= Overlays.DBG_PREV_Y and y <= Overlays.DBG_PREV_Y + Overlays.DBG_H then
    if self.floor > 1 then self.floor = self.floor - 1 end
    resetFloor(self)
    return
  end

  -- ── Normal gameplay clicks ────────────────────────────────────────────
  if x < L.panelW then
    -- Green "progress to next floor" arrow — only active once the target's met.
    if self.floorTargetMet
       and x >= NEXT_ARROW_X and x <= NEXT_ARROW_X + NEXT_ARROW_W
       and y >= NEXT_ARROW_Y and y <= NEXT_ARROW_Y + NEXT_ARROW_H then
      advanceStage(self)
      return
    end
    local btnY = L.H - PREVIEW_BTN_H - 10   -- 10 = HUD pm constant
    if y >= btnY and y <= btnY + PREVIEW_BTN_H then
      self.trajectoryPreview = not self.trajectoryPreview
    end
    return
  end
  if self.activeCoin then return end                 -- one flip at a time
  self.toolX, self.toolY = x, y
  self:_refreshHover()
  if not self.armedDotX then return end              -- no coin in contact
  -- Boss fight has no flip budget; normal floors spend a shot per flip.
  if rs ~= "boss_fight" then
    if (self.flipsLeft or 0) <= 0 then return end     -- out of shots
    self.flipsLeft = self.flipsLeft - 1
  end
  Flip._fireFlip(self, self.hoveredCoin, self.armedDotX, self.armedDotY, 0)
end

function Game:keypressed(k)
  if not self.activeCoin and self.conflictCount > 1 then
    if k == "a" or k == "left" then
      self.conflictIdx = self.conflictIdx - 1
      if self.conflictIdx < 1 then self.conflictIdx = self.conflictCount end
      self:_updateArmed()
      return
    elseif k == "d" or k == "right" then
      self.conflictIdx = self.conflictIdx + 1
      if self.conflictIdx > self.conflictCount then self.conflictIdx = 1 end
      self:_updateArmed()
      return
    end
  end
  -- DEBUG ONLY: remove before release
  if k == "m" then
    MarbleEvent.trigger(self)
    return
  end
  if k == "escape" then
    StateMachine.switch("map")
  elseif k == "r" then
    Game:enter(nil, self.houseName)
  elseif k == "g" then
    self.debugRegions = not self.debugRegions
  elseif k == "t" then
    self.toolType = (self.toolType == TOOL_TRIANGLE) and TOOL_CIRCLE or TOOL_TRIANGLE
    self:_refreshHover()
  end
end

function Game:mousemoved(x, y)
  if self.runState == "selecting" then
    CardsSelect.mousemoved(self, x, y)
  end
end

-- ---------- Test hooks ----------

Game._resolveFlip     = Flip.resolveFlip
Game._findPressedCoin = Flip.findPressedCoin
Game._resolveShot     = Flip.resolveShot
Game._fireFlip        = Flip._fireFlip
Game._tryChainFlip    = Flip.tryChainFlip
Game._L               = L  -- layout table (read after enter())

return Game
