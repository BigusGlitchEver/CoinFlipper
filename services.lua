-- services.lua
-- Persistent, session-spanning services (marble bank + buildings manager).
-- Relocated out of main.lua so main.lua stays tiny and contains no game logic.
-- States `require("services")` instead of reaching for globals.

local Bank      = require("components.marbles.bank")
local Buildings = require("components.buildings.manager")

local Services = {
  bank      = Bank.new(0),
  buildings = Buildings,
}

-- Per-house conquest flags, keyed by the house display name used in states/map.
-- The spawn pool reads these to decide whether a house's coin can appear on a
-- board; states/map.lua flips a flag (and grants coins) when a boss is beaten.
-- Not wired to anything else yet — this is the hook other systems read from.
Services.conqueredHouses = {
  Grandma = false,
  Cat     = false,
  GymBro  = false,
}

-- Timestamp (love.timer.getTime) recorded just before the player enters a
-- building run. production.lua reads this on map:enter to calculate catch-up
-- coins earned while the player was inside the game state.
Services.lastMapDeparture = nil

-- Per-frame tick: accrue passive Marbles from conquered buildings.
function Services.update(dt)
  Services.bank:accrue(Services.buildings.totalIncome(), dt)
end

return Services
