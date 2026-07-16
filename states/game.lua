-- states/game.lua
-- The flip board, rebuilt per docs/FLIP_BOARD_VISUAL_SPEC.md.
--
-- This file is the STATE ORCHESTRATOR only: it wires the LÖVE/StateMachine
-- callbacks to focused submodules and owns the draw call order. It holds NO
-- game logic itself. All the work lives under states/game/:
--   config       — tunables, palette, precomputed geometry
--   fonts        — lazily-created HUD fonts
--   layout       — the shared L rectangle table (rebuilt on enter/resize)
--   lifecycle    — enter/exit, floor flow, run-state transitions, board setup
--   hover        — armed/conflict resolution (which coin the tool is on)
--   update       — the per-frame game update
--   input        — mouse + keyboard routing
--   flip         — shot math, press resolution, flip + chain launch path
--   spawn        — coin scatter + per-frame replenish
--   render_hud   — the left notebook sidebar
--   render_board — playing surface, tool, trajectory preview, debug overlays
--   overlays     — full-screen overlays (clear/win/lose/boss) + button geometry
--   boss         — the boss-fight opponent AI
--   cards / card_effects / cards_select — the card system
--
-- The Game methods below are deliberately tiny: each forwards `self` (the game
-- state table) to the matching submodule. Tests and the StateMachine call these
-- methods, so the public surface stays stable while the bodies live in modules.

local C           = require("states.game.config")
local L           = require("states.game.layout")
local Flip        = require("states.game.flip")
local RenderHud   = require("states.game.render_hud")
local RenderBoard = require("states.game.render_board")
local MarbleEvent = require("states.game.marble_event")
local Overlays    = require("states.game.overlays")
local CardsSelect = require("states.game.cards_select")
local CoinsSelect = require("states.game.coins_select")
local Hover       = require("states.game.hover")
local Lifecycle   = require("states.game.lifecycle")
local Update      = require("states.game.update")
local Input       = require("states.game.input")

local lg = love.graphics

local COLOR_BG = C.COLOR_BG

local Game = {}

-- ---------- State lifecycle ----------
function Game:enter(prev, houseName) Lifecycle.enter(self, houseName) end
function Game:exit()                 Lifecycle.exit(self) end

-- Re-flow the board + all overlay/select geometry to the new window size.
-- L.rebuild re-projects the board/zones; the select submodules re-centre their
-- own rects; overlays.lua computes its geometry live at draw/hit-test time.
function Game:resize(w, h)
  L.rebuild()
  CardsSelect.resize(self, w, h)
  CoinsSelect.resize(self, w, h)
end

-- ---------- Per-frame ----------
function Game:update(dt) Update.run(self, dt) end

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
  elseif rs == "coins_selecting" then
    CoinsSelect.draw(self)
  else
    Overlays.draw(self)
  end
  lg.setColor(1, 1, 1, 1)
end

-- ---------- Input ----------
function Game:mousepressed(x, y, button) Input.mousepressed(self, x, y, button) end
function Game:keypressed(k)               Input.keypressed(self, k) end
function Game:mousemoved(x, y)            Input.mousemoved(self, x, y) end
function Game:wheelmoved(x, y)            Input.wheelmoved(self, x, y) end

-- Hover helpers exposed as methods (the smoke tests drive these directly).
function Game:_updateArmed()  Hover.updateArmed(self) end
function Game:_refreshHover() Hover.refreshHover(self) end

-- ---------- Test hooks ----------
Game._resolveFlip     = Flip.resolveFlip
Game._findPressedCoin = Flip.findPressedCoin
Game._resolveShot     = Flip.resolveShot
Game._fireFlip        = Flip._fireFlip
Game._tryChainFlip    = Flip.tryChainFlip
Game._L               = L  -- layout table (read after enter())

return Game
