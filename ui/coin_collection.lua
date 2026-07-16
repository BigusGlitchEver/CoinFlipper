-- ui/coin_collection.lua
-- The player's in-run coin POUCH overlay ("YOUR COINS"): lists every
-- player-ownable coin type and lets the player click up to 5 coins into a
-- selection tray. Clicking a tray slot returns the coin to the grid. The tray
-- persists across open/close so the player can review the board, reopen, and
-- adjust without losing picks. classic OOP (Object:extend); owned by
-- states/game/coins_select.lua.
--
-- This is the SELECTABLE sibling of the map's read-only COIN COLLECTION modal
-- (ui/coin_collection_modal.lua). Both share the grouped-row look + per-coin
-- hover (durability dots + flavor line) via ui/coin_group_view.lua; this screen
-- adds click-to-select on top, which still works while a coin is hovered.
--
-- API:
--   CoinCollection(inventory)   inventory = { {def=coinDef, count=N}, ... }
--   :open() / :close() / :isOpen()
--   :update(dt)
--   :draw()
--   :mousepressed(x, y)  -> bool
--   :mousemoved(x, y)
--   :wheelmoved(x, y)    -> bool
--   :keypressed(key)     -> bool
--   :getSelectedCoins()  -> ordered list of {def=, iid=, wear=} (tray contents)
--
-- Selection is INSTANCE-based: each owned coin is a distinct {iid, wear}, so the
-- specific coin the player picks (and its wear) follows it onto the board. The
-- inventory entries carry an `instances` list; when absent (e.g. unit tests pass
-- {def, count}) fresh instances are synthesized so count-only callers still work.

local Object        = require("lib.classic")
local Inventory     = require("components.coins.inventory")
local CoinGroupView = require("ui.coin_group_view")

local lg    = love.graphics
local floor = math.floor
local max   = math.max
local huge  = math.huge

local CoinCollection = Object:extend()

local SCREEN_W, SCREEN_H = 800, 600

local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local PANEL_BG   = rgb(0xF5, 0xE6, 0xC8)   -- parchment tan
local INK        = rgb(0x3A, 0x28, 0x12)   -- dark ink: border, X, title
local LABEL_COL  = rgb(0x5A, 0x48, 0x30)   -- tray ∞ label
local SLOT_DASH  = rgb(0x8A, 0x7A, 0x60)   -- empty tray slot dashed border
local DOT_FILL   = rgb(0x2A, 0x1A, 0x0A)   -- filled tray durability dot

local ICON_R    = 15     -- tray coin radius
local ICON_GAP  = 9      -- tray spacing
local TITLE_H   = 52
local TRAY_H    = 110    -- space reserved at panel bottom for the selection tray
local MAX_TRAY  = 5      -- maximum coins in the selection tray
local DOT_R     = 4      -- tray durability dot radius
local DOT_GAP   = 4

-- Lazy fonts (created once the window exists).
local F_TITLE, F_BADGE, F_DOT
local function ensureFonts()
  if F_TITLE then return end
  F_TITLE = lg.newFont(20)
  F_BADGE = lg.newFont(11)
  F_DOT   = lg.newFont(11)
end

-- ---------- Constructor ----------

-- Recomputes the centered panel + close button from the LIVE window size.
-- Called on construct and on resize so the modal re-flows to any resolution.
function CoinCollection:relayout()
  SCREEN_W, SCREEN_H = lg.getWidth(), lg.getHeight()

  -- Panel: ~85% wide, ~75% tall, centered.
  self.w = floor(SCREEN_W * 0.85)
  self.h = floor(SCREEN_H * 0.75)
  self.x = floor((SCREEN_W - self.w) / 2)
  self.y = floor((SCREEN_H - self.h) / 2)

  -- Close button (top-right).
  self.closeSize = 24
  self.closeX    = self.x + self.w - self.closeSize - 16
  self.closeY    = self.y + 16
end

function CoinCollection:resize(w, h) self:relayout() end

function CoinCollection:new(inventory)
  self.inventory = inventory or {}
  self.opened    = false
  self.view      = CoinGroupView()

  self:relayout()

  -- Tray: ordered array of {def, iid, wear, groupIdx} (up to MAX_TRAY). Persists
  -- across open/close so the player's picks survive checking the board.
  self.tray = {}

  -- self.instances[i] = the individual coins of inventory[i], each {iid, wear}.
  -- self.available[i] = how many of group i are NOT yet in the tray (a plain
  -- count, kept for callers that reason in counts). Both rebuilt on open.
  self.instances = {}
  self.available = {}
  self:_rebuildInstances()

  -- Tray slot center positions (static after construction).
  local slotSpan = MAX_TRAY * (ICON_R * 2) + (MAX_TRAY - 1) * ICON_GAP
  local sx0      = self.x + floor((self.w - slotSpan) * 0.5) + ICON_R
  local sy       = self.y + self.h - TRAY_H + floor(TRAY_H * 0.4)
  self.traySlots = {}
  for i = 1, MAX_TRAY do
    self.traySlots[i] = { cx = sx0 + (i - 1) * (ICON_R * 2 + ICON_GAP), cy = sy }
  end
end

-- ---------- Lifecycle ----------

-- (Re)reads the per-coin instances from the current inventory entries and
-- recomputes available counts, honouring whatever is already in the tray.
-- Entries may carry an `instances` list ({iid, wear}); when absent (count-only
-- callers / tests) fresh instances are synthesized with deterministic iids so
-- the same coins reappear identically across reopen.
function CoinCollection:_rebuildInstances()
  self.instances = {}
  for i = 1, #self.inventory do
    local entry = self.inventory[i]
    local list  = {}
    if entry.instances then
      for k = 1, #entry.instances do
        list[k] = { iid = entry.instances[k].iid, wear = entry.instances[k].wear or 0 }
      end
    else
      for k = 1, (entry.count or 0) do
        list[k] = { iid = "syn_" .. i .. "_" .. k, wear = 0 }
      end
    end
    self.instances[i] = list
  end

  -- Drop tray picks whose coin no longer exists, then recompute available.
  local exists = {}
  for i = 1, #self.instances do
    for _, inst in ipairs(self.instances[i]) do exists[inst.iid] = true end
  end
  for s = #self.tray, 1, -1 do
    if not exists[self.tray[s].iid] then table.remove(self.tray, s) end
  end

  self.available = {}
  for i = 1, #self.instances do
    local taken = 0
    for _, slot in ipairs(self.tray) do
      if slot.groupIdx == i then taken = taken + 1 end
    end
    self.available[i] = max(0, #self.instances[i] - taken)
  end
end

function CoinCollection:open()
  self:relayout()   -- re-centre in case the window changed size while closed
  self.opened = true
  self.view:reset()
  self:_rebuildInstances()
end

function CoinCollection:close()  self.opened = false end
function CoinCollection:isOpen() return self.opened end
function CoinCollection:update(dt) end

-- ---------- Selection helpers ----------

-- The instances of group i still available to pick (not in the tray), sorted
-- highest remaining-durability first — the same order they're displayed, so a
-- coin's display index lines up with this list.
function CoinCollection:_availablePool(groupIdx)
  local entry = self.inventory[groupIdx]
  local bp    = entry.def.breakPoint
  local taken = {}
  for _, slot in ipairs(self.tray) do
    if slot.groupIdx == groupIdx then taken[slot.iid] = true end
  end
  local pool = {}
  for _, inst in ipairs(self.instances[groupIdx] or {}) do
    if not taken[inst.iid] then
      pool[#pool + 1] = {
        iid = inst.iid, wear = inst.wear,
        remaining = bp and max(0, bp - inst.wear) or nil,
      }
    end
  end
  table.sort(pool, function(a, b)
    return (a.remaining or huge) > (b.remaining or huge)
  end)
  return pool
end

-- Moves one available coin of group `groupIdx` into the tray. `instanceIdx` (a
-- 1-based index into the available pool, as displayed) selects WHICH coin; it
-- defaults to the first (highest durability) so count-only callers/tests work.
function CoinCollection:_addToTray(groupIdx, instanceIdx)
  if #self.tray >= MAX_TRAY then return end
  local pool = self:_availablePool(groupIdx)
  local inst = pool[instanceIdx or 1]
  if not inst then return end
  self.available[groupIdx] = max(0, (self.available[groupIdx] or 0) - 1)
  self.tray[#self.tray + 1] = {
    def = self.inventory[groupIdx].def, iid = inst.iid, wear = inst.wear, groupIdx = groupIdx,
  }
end

function CoinCollection:_removeFromTray(slotIdx)
  local slot = self.tray[slotIdx]
  if not slot then return end
  self.available[slot.groupIdx] = (self.available[slot.groupIdx] or 0) + 1
  table.remove(self.tray, slotIdx)
end

-- Returns the tray contents (each {def, iid, wear}) — the coins carried into the
-- run, identity intact so their wear can be written back as they're flipped.
function CoinCollection:getSelectedCoins()
  local out = {}
  for i, slot in ipairs(self.tray) do
    out[i] = { def = slot.def, iid = slot.iid, wear = slot.wear }
  end
  return out
end

-- ---------- Group building ----------

-- Builds the display groups for the grouped-row view. One group per inventory
-- entry (so a hit's group index maps straight back to an inventory index for
-- selection). Each group shows the coins still AVAILABLE to pick (owned minus
-- whatever is already in the tray), sorted highest remaining-durability first.
function CoinCollection:_buildGroups()
  local groups = {}
  for i = 1, #self.inventory do
    local def   = self.inventory[i].def
    -- The displayed coins are exactly the ones still available to pick, in the
    -- same order the selection pool uses, so a clicked circle maps to the right
    -- instance.
    local coins = self:_availablePool(i)
    groups[i] = {
      name       = def.name,
      breakPoint = def.breakPoint,
      color      = def.color,
      id         = def.id,
      coins      = coins,
    }
  end
  return groups
end

function CoinCollection:_groupArea()
  local pad = 22
  return {
    x       = self.x + pad,
    y       = self.y + TITLE_H,
    w       = self.w - pad * 2,
    h       = self.h - TITLE_H - TRAY_H - 4,
    flavorX = self.x,
    flavorY = self.y + 37,
    flavorW = self.w,
  }
end

-- ---------- Tray ----------

-- Draws the 5-slot tray row at the bottom of the panel.
function CoinCollection:_drawTray()
  local sep = self.y + self.h - TRAY_H
  lg.setColor(INK[1], INK[2], INK[3], 0.25); lg.setLineWidth(1)
  lg.line(self.x + 16, sep, self.x + self.w - 16, sep)

  for i = 1, MAX_TRAY do
    local s  = self.traySlots[i]
    local cx, cy = s.cx, s.cy
    local slot = self.tray[i]
    if slot then
      -- Filled slot: coin circle.
      local col = (slot.def and slot.def.color) or { 0.8, 0.8, 0.8 }
      lg.setColor(col[1], col[2], col[3])
      lg.circle("fill", cx, cy, ICON_R)
      lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(2)
      lg.circle("line", cx, cy, ICON_R)
      -- Durability dot row below the coin.
      local bp = slot.def and slot.def.breakPoint
      local dotBaseY = cy + ICON_R + 8
      if not bp then
        -- No break point (Basic): show ∞ symbol.
        lg.setFont(F_DOT); lg.setColor(LABEL_COL[1], LABEL_COL[2], LABEL_COL[3])
        local inf = "\xe2\x88\x9e"  -- UTF-8 infinity
        lg.print(inf, cx - F_DOT:getWidth(inf) * 0.5, dotBaseY - 5)
      else
        -- Solid = remaining durability, hollow = flips already used, so a picked
        -- coin shows the same wear it carries onto the board.
        local remaining = max(0, bp - (slot.wear or 0))
        local dotSpan = bp * (DOT_R * 2) + (bp - 1) * DOT_GAP
        local dx0     = cx - floor(dotSpan * 0.5) + DOT_R
        for d = 1, bp do
          local dcx = dx0 + (d - 1) * (DOT_R * 2 + DOT_GAP)
          if d <= remaining then
            lg.setColor(DOT_FILL[1], DOT_FILL[2], DOT_FILL[3])
            lg.circle("fill", dcx, dotBaseY, DOT_R)
          else
            lg.setColor(DOT_FILL[1], DOT_FILL[2], DOT_FILL[3]); lg.setLineWidth(1)
            lg.circle("line", dcx, dotBaseY, DOT_R)
          end
        end
      end
    else
      -- Empty slot: dashed circle outline.
      lg.setColor(SLOT_DASH[1], SLOT_DASH[2], SLOT_DASH[3])
      lg.setLineWidth(1.5)
      -- Approximate dashed by drawing small arc segments.
      local segs = 10
      for d = 0, segs - 1 do
        if d % 2 == 0 then
          local a0 = (d / segs) * math.pi * 2
          local a1 = ((d + 0.7) / segs) * math.pi * 2
          lg.arc("line", "open", cx, cy, ICON_R, a0, a1)
        end
      end
    end
  end
end

-- ---------- Main draw ----------

function CoinCollection:draw()
  if not self.opened then return end
  ensureFonts()

  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", 0, 0, SCREEN_W, SCREEN_H)

  -- Panel.
  lg.setColor(PANEL_BG[1], PANEL_BG[2], PANEL_BG[3])
  lg.rectangle("fill", self.x, self.y, self.w, self.h, 12, 12)
  lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(3)
  lg.rectangle("line", self.x, self.y, self.w, self.h, 12, 12)

  -- Title + close X.
  lg.setFont(F_TITLE); lg.setColor(INK[1], INK[2], INK[3])
  lg.print("YOUR COINS", self.x + 20, self.y + 15)
  local cs = self.closeSize
  lg.setColor(INK[1], INK[2], INK[3]); lg.setLineWidth(3)
  lg.line(self.closeX, self.closeY, self.closeX + cs, self.closeY + cs)
  lg.line(self.closeX + cs, self.closeY, self.closeX, self.closeY + cs)

  -- Grouped coin rows + hover (durability dots + flavor line).
  self.view:draw(self:_buildGroups(), self:_groupArea())

  self:_drawTray()
  lg.setColor(1, 1, 1, 1)
end

-- ---------- Input ----------

function CoinCollection:mousepressed(x, y)
  if not self.opened then return false end

  -- Close X.
  local cs = self.closeSize
  if x >= self.closeX - 6 and x <= self.closeX + cs + 6
     and y >= self.closeY - 6 and y <= self.closeY + cs + 6 then
    self:close(); return true
  end

  -- Tray slots: click removes that coin and returns it to the grid.
  for i = 1, #self.tray do
    local s = self.traySlots[i]
    local dx, dy = x - s.cx, y - s.cy
    if dx*dx + dy*dy <= (ICON_R + 6)^2 then
      self:_removeFromTray(i)
      return true
    end
  end

  -- Grid circles: clicking any coin in a group adds one of that type to the
  -- tray. The view's hit boxes carry the group index, which maps 1:1 to the
  -- inventory index (groups are built in inventory order).
  for _, hb in ipairs(self.view.hits) do
    local dx, dy = x - hb.cx, y - hb.cy
    if dx*dx + dy*dy <= (hb.r + 2)^2 then
      self:_addToTray(hb.gi, hb.ci)
      return true
    end
  end

  return true   -- swallow all clicks inside the open panel
end

function CoinCollection:mousemoved(x, y)
  if not self.opened then return end
  self.view:mousemoved(x, y)
end

-- Mouse-wheel scroll (y > 0 = scroll up).
function CoinCollection:wheelmoved(x, y)
  if not self.opened then return false end
  self.view:wheelmoved(y)
  return true
end

function CoinCollection:keypressed(key)
  if self.opened and key == "escape" then
    self:close(); return true
  end
  return false
end

return CoinCollection
