-- states/game/event_card_effects.lua
-- Applies setup + ongoing effects for every EVENT card in the active loadout
-- (Cards.activeDefs entries that carry an .effectTag). Accepted event cards live
-- in the same loadout as bicycle cards, so their effects re-apply each floor.
--
-- Hooks (called by lifecycle / update / flip):
--   applyActive(self)    -- floor start: reset flags, apply every active event card
--   update(self, dt)     -- per-frame: gremlin nudge, magnet drift, coin rain
--   onFloorComplete(self)-- floor cleared: payout completion bonuses
--
-- Effect flags live on the game state `self` so they auto-reset each floor.

local L     = require("states.game.layout")
local Cards = require("states.game.cards")

local lg     = love.graphics    -- only used for debug in the future; safe to localize
local lmath  = love.math
local floor  = math.floor
local max    = math.max
local min    = math.min
local sqrt   = math.sqrt

local M = {}

-- ---------- Zone scaling (shared by zone_scale and zone_scale_penalised) ----------
local function scaleZones(factor)
  for i = 1, #L.zones do
    local z  = L.zones[i]
    local cx = z.x + z.w * 0.5
    local cy = z.y + z.h * 0.5
    z.w = z.w * factor
    z.h = z.h * factor
    z.x = cx - z.w * 0.5
    z.y = cy - z.h * 0.5
  end
end

-- ---------- Reset all per-floor event-card flags ----------
local function resetFlags(self)
  self.ecDoubleOrNothing   = false
  self.ecThresholdMult     = 1      -- multiplier on the floor threshold (2 = doubled)
  self.ecThresholdGamble   = false  -- triple run-marbles on floor completion
  self.ecChainCap          = nil    -- integer cap on self.multiplier, or nil
  self.ecChainCapBonus     = false  -- 5× base score per flip when chain is capped
  self.ecZonePenaltyBonus  = false  -- double floor-marbles on floor completion
  self.ecPreviewTripleBonus = false -- triple floor-marbles on floor completion
  self.ecGremlinTimer      = nil    -- seconds accumulator; non-nil = gremlin active
  self.ecGremlinInterval   = 5
  self.ecCoinRainTimer     = nil    -- countdown; non-nil = coin rain active
  self.ecCoinRainInterval  = 8
  self.ecMagnetDrift       = false
  self.ecForceBounce       = false  -- flip.lua reads this to boost shot power
end

-- ---------- Spawn a single extra food coin (for bonus_spawn and coin_rain) ----------
local function spawnOneFoodCoin(self)
  local Coin  = require("entities.coin")
  local Items = require("data.board_coins")
  local pool  = { Items.byId("toast"), Items.byId("egg"), Items.byId("skull") }
  local item  = pool[lmath.random(#pool)]
  local CR    = L.coinR
  local bx, by, bw, bh = L.boardX, L.boardY, L.boardW, L.boardH
  for _ = 1, 60 do
    local x = lmath.random(floor(bx + CR), floor(bx + bw - CR))
    local y = lmath.random(floor(by + CR), floor(by + bh - CR))
    local ok = true
    for _, z in ipairs(L.zones) do
      if x >= z.x-CR and x <= z.x+z.w+CR and y >= z.y-CR and y <= z.y+z.h+CR then
        ok = false; break
      end
    end
    if ok then
      for _, c in ipairs(self.coins) do
        local dx, dy = x - c.x, y - c.y
        if dx*dx + dy*dy < (CR + c.radius + 10)^2 then ok = false; break end
      end
    end
    if ok then
      local nc = Coin(x, y, CR)
      nc.itemType = item and item.id or "coin"
      self.coins[#self.coins + 1] = nc
      return
    end
  end
end

-- ---------- applyOne: apply a single event card's effect ----------
local function applyOne(self, card)
  local tag   = card.effectTag
  local param = card.param

  if tag == "zone_scale" then
    scaleZones(param or 2.0)

  elseif tag == "start_multiplier" then
    self.multiplier = param or 5

  elseif tag == "bonus_spawn_basic" then
    for k = 1, (param or 5) do spawnOneFoodCoin(self) end

  elseif tag == "golden_chance" then
    local chance = param or 0.33
    local Items  = require("data.board_coins")
    local gold   = Items.byId("gold_coin")
    for _, c in ipairs(self.coins) do
      if not c.isPlayerCoin and lmath.random() < chance then
        c.golden    = true
        c.tier      = 0
        c.scoreMult = gold and gold.score_mult or 5
      end
    end

  elseif tag == "double_or_nothing" then
    self.runMarbles        = (self.runMarbles or 0) * 2
    self.ecDoubleOrNothing = true

  elseif tag == "randomise_breakpoints" then
    for _, c in ipairs(self.coins) do
      if c.isPlayerCoin then
        c.breakPoint   = lmath.random(1, 6)
        c.scoringFlips = 0
      end
    end

  elseif tag == "force_type_glass" then
    local glassColor = { 0.70, 0.90, 0.95 }
    for _, c in ipairs(self.coins) do
      if c.isPlayerCoin then
        c.playerColor  = glassColor
        c.breakPoint   = 1
        c.scoringFlips = 0
      end
    end

  elseif tag == "threshold_gamble" then
    -- Double the effective threshold via a multiplier (never mutates config data).
    self.ecThresholdMult   = 2
    self.ecThresholdGamble = true

  elseif tag == "zone_scale_penalised" then
    scaleZones(param or 0.5)
    self.ecZonePenaltyBonus = true

  elseif tag == "chain_cap" then
    self.ecChainCap    = param or 3
    self.ecChainCapBonus = true

  elseif tag == "pre_damage_all" then
    for _, c in ipairs(self.coins) do
      if c.isPlayerCoin and c.tracker then
        if c.tracker:onScore() then c.broken = true end
      end
    end

  elseif tag == "disable_preview" then
    self.trajectoryPreview    = false
    self.ecPreviewTripleBonus = true

  elseif tag == "gremlin_timer" then
    self.ecGremlinTimer    = 0
    self.ecGremlinInterval = param or 5

  elseif tag == "magnet_drift" then
    self.ecMagnetDrift = true

  elseif tag == "force_bounce" then
    self.ecForceBounce = true

  elseif tag == "coin_rain_timer" then
    self.ecCoinRainTimer    = param or 8
    self.ecCoinRainInterval = param or 8
  end
end

-- ---------- applyActive (floor start): reset, then apply every active event card ----------
function M.applyActive(self)
  resetFlags(self)
  local defs = Cards.activeDefs
  for i = 1, #defs do
    local def = defs[i]
    if def and def.effectTag then applyOne(self, def) end
  end
end

-- ---------- update (per-frame ongoing effects) ----------
local GREMLIN_NUDGE = 18
local MAGNET_SPEED  = 14   -- px/s

function M.update(self, dt)
  -- Gremlin: nudge a random live coin every N seconds.
  if self.ecGremlinTimer ~= nil then
    self.ecGremlinTimer = self.ecGremlinTimer + dt
    if self.ecGremlinTimer >= self.ecGremlinInterval then
      self.ecGremlinTimer = self.ecGremlinTimer - self.ecGremlinInterval
      local live = {}
      for _, c in ipairs(self.coins) do
        if not c.flipping and not c.used and not c.broken then live[#live+1] = c end
      end
      if #live > 0 then
        local t  = live[lmath.random(#live)]
        local nx = t.x + lmath.random(-GREMLIN_NUDGE, GREMLIN_NUDGE)
        local ny = t.y + lmath.random(-GREMLIN_NUDGE, GREMLIN_NUDGE)
        nx = max(L.boardX + t.radius, min(L.boardX + L.boardW - t.radius, nx))
        ny = max(L.boardY + t.radius, min(L.boardY + L.boardH - t.radius, ny))
        t.x, t.y = nx, ny
        t.startX, t.startY = nx, ny
      end
    end
  end

  -- Magnet: drift non-flipping coins toward board center each frame.
  if self.ecMagnetDrift then
    local cx = L.boardX + L.boardW * 0.5
    local cy = L.boardY + L.boardH * 0.5
    for _, c in ipairs(self.coins) do
      if not c.flipping and not c.used and not c.broken then
        local dx, dy = cx - c.x, cy - c.y
        local dist   = sqrt(dx*dx + dy*dy)
        if dist > 1 then
          local move = min(MAGNET_SPEED * dt, dist)
          local inv  = move / dist
          c.x, c.y   = c.x + dx*inv, c.y + dy*inv
          c.startX, c.startY = c.x, c.y
        end
      end
    end
  end

  -- Coin rain: drop one new food coin every N seconds.
  if self.ecCoinRainTimer ~= nil then
    self.ecCoinRainTimer = self.ecCoinRainTimer - dt
    if self.ecCoinRainTimer <= 0 then
      self.ecCoinRainTimer = self.ecCoinRainInterval
      spawnOneFoodCoin(self)
    end
  end
end

-- ---------- onFloorComplete (call in advanceStage before transitioning) ----------
function M.onFloorComplete(self)
  if self.ecThresholdGamble then
    self.runMarbles = (self.runMarbles or 0) * 3
  end
  if self.ecZonePenaltyBonus then
    -- Zones were halved — add an extra floor-marble equal to what was earned.
    self.runMarbles = (self.runMarbles or 0) + (self.floorMarbles or 0)
  end
  if self.ecPreviewTripleBonus then
    -- No preview — add 2× more floor-marbles (total ×3 vs. without the card).
    self.runMarbles = (self.runMarbles or 0) + (self.floorMarbles or 0) * 2
  end
  -- Event cards now persist in the active loadout, so they are NOT cleared here;
  -- applyActive re-applies them at the next floor's start.
end

return M
