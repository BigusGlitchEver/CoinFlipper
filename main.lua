-- main.lua
-- Window setup, state registration, callback routing. NO game logic.
-- See CLAUDE.md.

local StateMachine = require("statemachine")
local Services     = require("services")

local Map       = require("states.map")
local Game      = require("states.game")
local Shop      = require("states.shop")
local CardOffer = require("states.card_offer")

function love.load(arg)
  -- Headless smoke test entry: `lovec . --test` runs assertions and exits.
  if arg then
    for i = 1, #arg do
      if arg[i] == "--test" then
        local failed = require("tests.smoke").run()
        love.event.quit(failed > 0 and 1 or 0)
        return
      end
    end
  end

  -- Window size + resizable flag come from conf.lua so the same settings drive
  -- desktop and mobile. Do NOT re-lock the mode here (that would override the
  -- resizable flag and break the mobile fill-screen / desktop resize reflow).
  love.window.setTitle("Coin Flipper")
  love.graphics.setBackgroundColor(0.10, 0.12, 0.16)

  StateMachine.register("map",        Map)
  StateMachine.register("game",       Game)
  StateMachine.register("shop",       Shop)
  StateMachine.register("card_offer", CardOffer)
  StateMachine.switch("map")
end

function love.update(dt)
  StateMachine.update(dt)
  Services.update(dt)
end

function love.draw()
  StateMachine.draw()
end

-- Fired when the window/device surface changes size (desktop resize, mobile
-- rotation/first layout). Forwarded like every other callback so the current
-- state re-runs its layout rebuild against the new resolution.
function love.resize(w, h)
  StateMachine.resize(w, h)
end

function love.keypressed(k)
  if k == "escape" then love.event.quit(); return end
  StateMachine.keypressed(k)
end

function love.mousepressed(x, y, button)
  StateMachine.mousepressed(x, y, button)
end

function love.mousemoved(x, y)
  StateMachine.mousemoved(x, y)
end

function love.wheelmoved(x, y)
  StateMachine.wheelmoved(x, y)
end
