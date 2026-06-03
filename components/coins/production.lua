-- components/coins/production.lua
-- Passive coin production for conquered houses. Each conquered house generates
-- its associated coin at a fixed rate. State is stored as the timestamp when
-- the current cycle began; elapsed time (including time spent inside a game
-- run) is computed on demand, so no per-frame ticking is needed in game state.
--
-- Call update() once on map:enter (catch-up) and once per frame in map:update.
-- Call getProgress(house) to read 0.0-1.0 fill fraction for the UI icon.
-- Call isConquered(house) to check conquest state.

local Services   = require("services")
local HouseCoins = require("data.house_coins")
local Inventory  = require("components.coins.inventory")

-- Seconds per coin produced. Adjust during playtesting.
local RATES = {
  Grandma = 30,
  Cat     = 45,
  GymBro  = 60,
}

-- Timestamp (love.timer.getTime) when the current production cycle began for
-- each house. Nil means the house has not started a cycle yet (not yet
-- conquered, or first update since conquest).
local cycleStart = {}

local M = {}

function M.isConquered(houseName)
  return Services.conqueredHouses[houseName] == true
end

-- Credits complete production cycles for all conquered houses and resets the
-- cycle start time. Call on map:enter (catch-up for time spent in game) and
-- once per frame while on the map (real-time tick).
function M.update()
  local now = love.timer.getTime()
  for name, rate in pairs(RATES) do
    if M.isConquered(name) then
      if not cycleStart[name] then
        -- Initialize cycle start: use the recorded departure time so any coins
        -- earned while inside a building run are credited on return. Fall back
        -- to now if no departure has been recorded yet (first session load).
        cycleStart[name] = Services.lastMapDeparture or now
      end
      local elapsed   = now - cycleStart[name]
      local completed = math.floor(elapsed / rate)
      if completed > 0 then
        local coinId = HouseCoins.coinIdForHouse(name)
        if coinId then Inventory.add(coinId, completed) end
        -- Preserve the partial cycle so it continues from where it left off.
        cycleStart[name] = now - (elapsed % rate)
      end
    end
  end
end

-- Returns the fill fraction (0.0–1.0) for the current in-progress production
-- cycle of houseName. Returns 0 if the house is not conquered.
function M.getProgress(houseName)
  if not M.isConquered(houseName) then return 0 end
  local cs = cycleStart[houseName]
  if not cs then return 0 end
  local rate    = RATES[houseName] or 1
  local elapsed = love.timer.getTime() - cs
  return math.min(1.0, elapsed / rate)
end

-- Test hook: wipe all cycle state so tests start clean.
function M._reset()
  for k in pairs(cycleStart) do cycleStart[k] = nil end
end

return M
