-- states/game/lifecycle.lua
-- Run/floor lifecycle for the game state: entering the state, resetting a
-- floor, the run-state transitions (selecting / playing / between / boss_* /
-- win / lose), board assignment, and the boss-fight entry. Pure functions over
-- the game state `self`; game.lua delegates Game:enter / Game:exit here and the
-- update/input modules call these transitions.

local StateMachine = require("statemachine")
local Services    = require("services")
local Map         = require("states.map")
local Items       = require("data.board_coins")
local C           = require("states.game.config")
local F           = require("states.game.fonts")
local L           = require("states.game.layout")
local Spawn       = require("states.game.spawn")
local MarbleEvent = require("states.game.marble_event")
local Boss        = require("states.game.boss")
local CardsSelect = require("states.game.cards_select")
local CoinsSelect = require("states.game.coins_select")
local Cards            = require("states.game.cards")
local CardEffects      = require("states.game.card_effects")
local EventCardEffects = require("states.game.event_card_effects")
local CardPanel        = require("ui.card_panel")

local lm = love.mouse

local TOOL_CIRCLE     = C.TOOL_CIRCLE
local NUM_FLOORS      = C.NUM_FLOORS
local FLIPS_PER_FLOOR = C.FLIPS_PER_FLOOR
local HOUSE_FLOORS    = C.HOUSE_FLOORS

-- Headless smoke tests (`lovec . --test`) drive enter + clicks + update
-- directly, expecting immediate play with no overlay gating. Detect that mode
-- and SKIP the pre-floor card-select phase so existing tests run unchanged.
local TEST_MODE = false
do
  local a = _G.arg
  if a then
    for _, v in pairs(a) do
      if v == "--test" then TEST_MODE = true; break end
    end
  end
end

local M = {}

-- Exposed so other game modules (input.lua) can match the headless-test gate.
M.TEST_MODE = TEST_MODE

-- Hand-off set by states/shop.lua on LEAVE: { runMarbles, runState }. When
-- present, the next M.enter restores the in-progress run (board/coins/floor are
-- still intact on the Game singleton) and drops back to the given overlay
-- (default "between") instead of starting a fresh run.
M.pendingShopReturn = nil

-- Hand-off set by M.returnToGame: a function(self) run once the game state is
-- active again, WITHOUT resetting the run. Used to resume a transition after a
-- sub-state (the card offer) hands control back.
M.pendingResume = nil

-- Called by a sub-state (e.g. card_offer) to return control to the game state
-- and run `fn(self)` once it is active again, skipping the normal run reset.
function M.returnToGame(fn)
  M.pendingResume = fn
  StateMachine.switch("game")
end

-- Shows the pre-floor event-card offer, then runs `continueFn(self)` when the
-- player takes or skips it. VISIT SHOP (floors 2+) jumps to the shop; leaving
-- the shop runs the SAME continuation, so shopping just advances into the floor
-- afterwards. In headless tests the offer is skipped so transition tests run
-- unchanged.
function M.offerThenContinue(self, floorCtx, continueFn)
  if M.TEST_MODE then continueFn(self); return end
  StateMachine.switch("card_offer", {
    floor    = floorCtx,
    onTakeIt = function() M.returnToGame(continueFn) end,
    onSkip   = function() M.returnToGame(continueFn) end,
    onShop   = (floorCtx == 1) and nil or function()
      StateMachine.switch("shop", { runMarbles = self.runMarbles, resume = continueFn })
    end,
  })
end

-- Enter the pre-floor card-selection phase: the board is fully set up but
-- frozen while the player picks their cards. Cursor is shown so they can click.
function M.enterSelecting(self)
  self.runState = "selecting"
  CardsSelect.openForFloor(self.floor)
  lm.setVisible(true)
end

-- Run-start COIN selection: opens AFTER the player confirms their cards
-- ("LET'S GO!"). The board stays frozen until they confirm coins ("CONTINUE"),
-- then Floor 1 begins. This is the only place coin selection appears — never
-- between floors. (Placeholder screen; see coins_select.lua.)
function M.enterCoinSelect(self, target)
  self.coinSelectTarget = target or "floor"
  self.runState = "coins_selecting"
  CoinsSelect.open(self)
  lm.setVisible(true)
end

-- The actual floor/boss start: spawn the chosen coins onto the board, then
-- begin play (or the boss fight). Split out so the Floor 1 card offer can run
-- between coin-select CONTINUE and this.
function M._beginFloorAfterCoins(self)
  self.selectedPlayerCoins = CoinsSelect.getSelectedCoins()
  Spawn.spawnPlayerCoins(self)
  if self.coinSelectTarget == "boss" then
    Boss.onFightStart(self)
    M.setRunState(self, "boss_fight")
  else
    self.runState = "playing"
    M.rebuildCardPanel(self)       -- rebuild sidebar + apply all active card effects
    lm.setVisible(false)
  end
end

-- Runs when the coin select confirms (CONTINUE). Floor 1's event-card offer is
-- shown here (right after coin select, per the offer flow); floors 2/3 and the
-- boss already saw their offer at the transition click, so they begin directly.
function M.startAfterCoinSelect(self)
  if self.coinSelectTarget == "floor" and self.floor == 1 then
    M.offerThenContinue(self, 1, M._beginFloorAfterCoins, nil)
    return
  end
  M._beginFloorAfterCoins(self)
end

-- Sets the run state and fires any one-time side-effects. Showing an overlay
-- (any state other than "playing") brings the OS mouse cursor back so the
-- player can click the overlay buttons; returning to play hides it again.
function M.setRunState(self, state)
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
-- prompt; any earlier floor goes STRAIGHT to the pre-floor event-card offer
-- (the single between-floor screen — no separate "shop or skip" overlay).
function M.advanceStage(self)
  -- Floor-completion bonuses fire before transitioning (threshold_gamble triple,
  -- zone penalty double, lights-out triple). Also clears activeEventCard.
  EventCardEffects.onFloorComplete(self)
  if self.floor >= NUM_FLOORS then
    M.setRunState(self, "boss_prompt")
  else
    M.offerThenContinue(self, self.floor + 1, function(s)
      s.floor = s.floor + 1
      M.resetFloor(s)
    end)
  end
end

-- Loads the board assigned to the current house + floor. This is the single
-- point of board assignment — swapping a board means editing HOUSE_FLOORS.
function M.loadFloorBoard(self)
  local houses = HOUSE_FLOORS[(self.houseName or ""):lower()] or HOUSE_FLOORS.grandma
  local path   = houses[self.floor] or houses[#houses]
  L.loadBoard(require(path))
end

-- Begins the boss fight on the current (floor 3) board: a fresh board of coins,
-- the boss timer reset, unlimited flips. The player keeps their accumulated
-- runMarbles; Boss.onFightStart records that as the race baseline.
function M.enterBossFight(self)
  M.loadFloorBoard(self)
  self.coins      = Spawn.scatterBoard()
  -- The boss brings its own coins to the board (black/white, boss-only). They
  -- sit alongside the player's food/board coins from frame one; update.lua tops
  -- them up whenever the boss runs out.
  Spawn.scatterBossCoins(self.coins, C.BOSS_COIN_COUNT)
  self.multiplier = 1
  self.hotStreak  = 0
  self.bonusReady = false
  MarbleEvent.onFloorStart()
  -- Coin selection appears before the boss too. In tests we skip it and start
  -- the fight immediately; in normal play CONTINUE runs startAfterCoinSelect,
  -- which calls Boss.onFightStart + enters boss_fight.
  if TEST_MODE then
    Boss.onFightStart(self)
    M.setRunState(self, "boss_fight")
  else
    M.enterCoinSelect(self, "boss")
  end
end

function M.resetFloor(self)
  self.floorMarbles   = 0
  self.marbles        = 0
  self.multiplier     = 1
  self.hotStreak      = 0
  self.bonusReady     = false
  self.flipsLeft      = FLIPS_PER_FLOOR
  self.floorTargetMet = false
  M.loadFloorBoard(self)       -- load this floor's board BEFORE scattering coins
  self.coins          = Spawn.scatterBoard()
  MarbleEvent.onFloorStart()
  -- Coin selection appears before EVERY floor (card select stays a run-start
  -- one-off). On CONTINUE the floor begins and the run's card effects re-apply
  -- to the freshly loaded board. Tests skip the screen and start immediately.
  if TEST_MODE then
    self.runState = "playing"
    M.rebuildCardPanel(self)
    lm.setVisible(false)
  else
    M.enterCoinSelect(self, "floor")
  end
end

-- Clears and repopulates the sidebar CardPanel from Cards.activeDefs, then
-- applies the active cards' effects. Called once the selecting phase's
-- slide-out animation completes (the floor is starting).
function M.rebuildCardPanel(self)
  local panel = self.cardPanel
  for i = #panel.cards, 1, -1 do panel.cards[i] = nil end
  local defs = Cards.activeDefs
  for i = 1, #defs do
    local def = defs[i]
    if def and def.effectTag then
      -- Accepted event card (boost/gamble/chaos/curse).
      panel:addCard({
        cardType    = "event",
        eventType   = def.type,
        name        = def.name,
        description = def.description,
      })
    elseif def then
      -- Bicycle / monster loadout card.
      panel:addCard({
        cardType    = def.cardType or "bicycle",
        rank        = def.rank,
        suit        = def.suit,
        name        = def.name,
        description = def.text,
      })
    end
  end
  CardEffects.apply(self)           -- bicycle onApply effects
  EventCardEffects.applyActive(self)  -- event-card effectTag effects
end

function M.enter(self, houseName)
  -- Shop-return: restore the in-progress run and show the between overlay. The
  -- Game singleton kept its board/coins/floor while the shop was up; we only
  -- update the spent run-Marble total and re-arm the transient input state.
  if M.pendingShopReturn then
    local data = M.pendingShopReturn
    M.pendingShopReturn = nil
    self.runMarbles = data.runMarbles or self.runMarbles
    L.rebuild()
    F.ensure()
    self.activeCoin    = nil
    self.hoveredCoin    = nil
    self.conflictCount  = 0
    self.conflictIdx    = 1
    self.armedDotX      = nil
    self.armedDotY      = nil
    self.toolX, self.toolY = lm.getPosition()
    -- After the offer's VISIT SHOP, leaving the shop runs the stashed
    -- continuation (advance into the floor); otherwise just show the overlay.
    if data.resume then
      data.resume(self)
    else
      M.setRunState(self, data.runState or "between")
    end
    return
  end

  -- Resume-from-sub-state (card offer): the run is intact on the singleton; just
  -- re-arm transient input and run the stashed continuation (start floor / boss).
  if M.pendingResume then
    local fn = M.pendingResume
    M.pendingResume = nil
    L.rebuild()
    F.ensure()
    self.activeCoin    = nil
    self.hoveredCoin    = nil
    self.conflictCount  = 0
    self.conflictIdx    = 1
    self.armedDotX      = nil
    self.armedDotY      = nil
    self.toolX, self.toolY = lm.getPosition()
    if fn then fn(self) end
    return
  end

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
  self.activeEventCard = nil  -- set when the player accepts a pre-floor event card

  L.rebuild()
  M.loadFloorBoard(self)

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
  self.displayMult      = 1   -- combined per-landing multiplier shown on the badge
  self.displayMultTimer = 0
  self._prevMult    = 1
  self._prevMarbles = 0
  self.hotStreak  = 0
  self.bonusReady = false
  self.bonusFlash = 0
  if self.trajectoryPreview == nil then self.trajectoryPreview = true end

  -- Active-cards sidebar panel. Starts empty; rebuildCardPanel() populates it
  -- from Cards.activeDefs once the player confirms their picks each floor.
  self.cardPanel = CardPanel(0, 0, L.panelW - 20)

  -- Run start: the player picks their card loadout first (up to 3 owned cards),
  -- then coin select, then Floor 1. The chosen cards populate the ACTIVE CARDS
  -- sidebar and their effects apply when the floor begins.
  CardsSelect.init(self)
  CoinsSelect.init(self)
  if TEST_MODE then
    lm.setVisible(false)
  else
    M.enterSelecting(self)
  end
end

function M.exit(self)
  lm.setVisible(true)
end

return M
