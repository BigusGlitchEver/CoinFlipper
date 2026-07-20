-- tests/smoke.lua
-- Headless smoke test. Invoked via `lovec . --test`.
-- Verifies:
--   (1) every source file parses (loadfile == luajit -bl coverage)
--   (2) state machine + map basics
--   (3) Game state: coin scatter + 4-tier ring scoring + tap-on-coin input
--   (4) Coin:launch closed-form arc math (per FLIP_PHYSICS_SPEC)
--
-- Runs inside LOVE (lovec), so `love` is real. No stubs needed.

local M = {}

local function newCounter() return { pass = 0, fail = 0 } end

local function check(c, name, ok, info)
  if ok then
    c.pass = c.pass + 1
    print("  PASS  " .. name)
  else
    c.fail = c.fail + 1
    print("  FAIL  " .. name .. (info ~= nil and ("   " .. tostring(info)) or ""))
  end
end

local SOURCES = {
  "main.lua",
  "conf.lua",
  "statemachine.lua",
  "services.lua",
  "lib/classic.lua",
  "lib/tween.lua",
  "entities/coin.lua",
  "states/map.lua",
  "states/game.lua",
  "components/buildings/manager.lua",
  "components/marbles/bank.lua",
  "components/coins/production.lua",
  "data/buildings.lua",
  "data/cards.lua",
  "data/board_coins.lua",
  "data/coin_tiers.lua",
  "helpers/probability.lua",
  "states/game/boss.lua",
  "states/game/overlays.lua",
  "states/game/card_effects.lua",
  "states/game/hover.lua",
  "states/game/lifecycle.lua",
  "states/game/update.lua",
  "states/game/input.lua",
  "states/game/coins_select.lua",
  "ui/coin_collection.lua",
  "ui/coin_collection_modal.lua",
  "ui/coin_group_view.lua",
  "data/player_coins/coin_degradation.lua",
  "data/player_coins/basic_coin.lua",
  "data/player_coins/split_coin.lua",
  "data/player_coins/heavy_coin.lua",
  "data/player_coins/bomb_coin.lua",
  "data/player_coins/lucky_coin.lua",
  "data/player_coins/glass_coin.lua",
  "data/player_coins/sticky_coin.lua",
  "data/player_coins.lua",
  "entities/player_coin.lua",
}

function M.run()
  print("")
  print("===== COIN FLIPPER SMOKE TEST =====")
  local c = newCounter()

  -- ---------- (1) Syntax check every source file ----------
  print("\n[1/4] Syntax check (love.filesystem.load == luajit -bl coverage):")
  for _, src in ipairs(SOURCES) do
    local fn, err = love.filesystem.load(src)
    check(c, "parse " .. src, fn ~= nil, err)
  end
  if c.fail > 0 then
    print(string.format("\n%d parse failures -- aborting before logic tests.", c.fail))
    print(string.format("RESULT: %d passed, %d failed", c.pass, c.fail))
    return c.fail
  end

  -- ---------- (2) State machine + map basics ----------
  print("\n[2/4] State machine + map basics:")
  local StateMachine = require("statemachine")
  local Map          = require("states.map")
  local Game         = require("states.game")
  Map._reset()
  StateMachine._reset()
  StateMachine.register("map",  Map)
  StateMachine.register("game", Game)

  StateMachine.switch("map")
  check(c, "1a state == 'map'",       StateMachine.current() == "map")
  check(c, "1b three houses",         #Map._houses == 3)
  check(c, "1c house 1 unlocked",     Map._isUnlocked(1))
  check(c, "1d house 2 locked",       not Map._isUnlocked(2))
  check(c, "1e house 3 locked",       not Map._isUnlocked(3))

  local h2 = Map._houses[2]
  Map:mousepressed(h2.x, h2.y, 1)
  check(c, "2 locked-house click ignored", StateMachine.current() == "map")

  local h1 = Map._houses[1]
  Map:mousepressed(h1.x, h1.y, 1)
  check(c, "3a state == 'game'",            StateMachine.current() == "game")
  check(c, "3b houseName forwarded",        Game.houseName == "Grandma")
  check(c, "3c initial marbles == 0",       Game.marbles == 0)
  check(c, "3d initial multiplier == 1",    Game.multiplier == 1)
  check(c, "3e no active coin at start",    Game.activeCoin == nil)

  -- ---------- (3) Game: scatter + ring scoring + tap-on-coin ----------
  print("\n[3/4] Game: coin scatter + 4-tier scoring + tap-on-coin input:")
  local L = Game._L

  -- 3-layout) Post-restructure layout assertions.
  check(c, "3-layout-a boardX > PANEL_W (board right of panel)",
    L.boardX > 220)
  check(c, "3-layout-b boardH > boardW (taller than wide)",
    L.boardH > L.boardW)

  -- Scatter: spawn.lua's scatterBoard places up to 8 opening food tokens
  -- (rejection sampling may give fewer in tight layouts, but at least 1).
  check(c, "4a at least 1 coin scattered",  #Game.coins >= 1)
  check(c, "4b at most 8 coins scattered",  #Game.coins <= 8)
  -- All scattered coins start un-used and not flipping.
  local allFresh = true
  for i = 1, #Game.coins do
    if Game.coins[i].used or Game.coins[i].flipping then allFresh = false; break end
  end
  check(c, "4c all coins start unused and not flipping", allFresh)

  -- 4d) No scattered coin may overlap any scoring zone. spawn.lua keeps the
  --     opening tokens out of every point zone (edge-based, inflated by the
  --     coin radius), so the same edge test must hold for every placed coin.
  local function overlapsAnyZone4d(cx, cy, cr)
    for zi = 1, #L.zones do
      local z = L.zones[zi]
      if cx >= z.x - cr and cx <= z.x + z.w + cr and
         cy >= z.y - cr and cy <= z.y + z.h + cr then
        return true
      end
    end
    return false
  end
  local allClear = true
  for i = 1, #Game.coins do
    local c4 = Game.coins[i]
    if overlapsAnyZone4d(c4.x, c4.y, c4.radius) then allClear = false; break end
  end
  check(c, "4d no scattered coin overlaps any scoring zone", allClear)

  -- 4e-4g) Bounce: coin launched from 5px off the left wall, aimed left (pi),
  --        power 200. Should reflect off left wall and land inside the board.
  local CoinCls4 = require("entities.coin")
  local Items4   = require("data.board_coins")
  local coinItem4 = Items4.byId("coin")
  local bCoin = CoinCls4(L.boardX + 5, L.boardY + L.boardH / 2, 14)
  bCoin:launch(math.pi, 200, 60, coinItem4, nil,
    L.boardX, L.boardY, L.boardW, L.boardH)
  check(c, "4e bounce: targetX inside board",
    bCoin.targetX >= L.boardX and bCoin.targetX <= L.boardX + L.boardW,
    string.format("targetX=%.1f boardX=%.1f boardR=%.1f",
      bCoin.targetX, L.boardX, L.boardX + L.boardW))
  check(c, "4f bounce: targetY inside board",
    bCoin.targetY >= L.boardY and bCoin.targetY <= L.boardY + L.boardH,
    string.format("targetY=%.1f boardY=%.1f boardB=%.1f",
      bCoin.targetY, L.boardY, L.boardY + L.boardH))
  check(c, "4g bounce: bounceX is non-nil (wall was hit)",
    bCoin.bounceX ~= nil)

  -- 5: Data-driven ZONE resolution (current rectangular-zone scoring model).
  --    resolveFlip(self, coin, x, y, depth) scans L.zones in REVERSE so the
  --    highest-value / innermost zone wins on overlap, with edge-based (disc)
  --    detection inflated by the coin radius. It returns one of:
  --      "red"(3) / "yellow"(2) / "blue"(1) | "white_miss" | "off_board_miss"
  --    gain = max(1, floor(points * tierMult * multiplier * chainMult * scoreMult)).
  --
  --    To keep these assertions board-independent and deterministic, we swap in
  --    a CONTROLLED zone fixture (a red rect nested inside a blue rect to test
  --    reverse-scan precedence, plus a standalone yellow rect) and restore the
  --    real board zones afterwards. Tier multipliers (data/coin_tiers.lua):
  --      tier0 = 1.00, tier1 = 0.75, tier2 = 0.50, tier3 = 0.25.
  local CoinClass = require("entities.coin")
  local realZones = L.zones
  local bx, by    = L.boardX, L.boardY
  local blueZ   = { x = bx + 60,  y = by + 60,  w = 140, h = 140, points = 1, color = {0,0,0} }
  local redZ    = { x = bx + 110, y = by + 110, w = 40,  h = 40,  points = 3, color = {0,0,0} }  -- nested in blue
  local yellowZ = { x = bx + 300, y = by + 60,  w = 80,  h = 80,  points = 2, color = {0,0,0} }  -- standalone
  -- Order matters: reverse scan checks index #zones first, so redZ (last) wins.
  L.zones = { blueZ, yellowZ, redZ }

  local sCoin = CoinClass(0, 0, 14)  -- tier 0 (mult 1.0)
  Game.marbles, Game.floorMarbles, Game.runMarbles, Game.multiplier = 0, 0, 0, 1

  -- 5a) Point inside BOTH red and blue: reverse scan => red (3 pts) wins.
  local ring, gain = Game._resolveFlip(Game, sCoin, bx + 130, by + 130, 0)
  check(c, "5a overlap resolves to red (reverse scan precedence)",
    ring == "red", "ring=" .. tostring(ring))
  check(c, "5b red gain = floor(3*1*1*1) = 3", gain == 3, "gain=" .. gain)
  check(c, "5c marbles == 3",                  Game.marbles == 3)
  check(c, "5d floorMarbles tracked == 3",     Game.floorMarbles == 3)
  check(c, "5e runMarbles tracked == 3",       Game.runMarbles == 3)
  check(c, "5f scoring hit bumps multiplier to 2", Game.multiplier == 2)

  -- 5g) Blue-only (inside blue, clear of red's inflated rect) -> blue (1 pt).
  Game.multiplier = 1
  ring, gain = Game._resolveFlip(Game, sCoin, bx + 70, by + 70, 0)
  check(c, "5g blue-only landing scores blue", ring == "blue", "ring=" .. tostring(ring))
  check(c, "5h blue gain == 1",                gain == 1, "gain=" .. gain)

  -- 5i) Standalone yellow rect -> yellow (2 pts).
  Game.multiplier = 1
  ring, gain = Game._resolveFlip(Game, sCoin, bx + 340, by + 100, 0)
  check(c, "5i yellow landing scores yellow",  ring == "yellow", "ring=" .. tostring(ring))
  check(c, "5j yellow gain == 2",              gain == 2, "gain=" .. gain)

  -- 5k) Chain multiplier (depth 1 => CHAIN_BONUS[1] == 2): blue 1 -> 2.
  Game.multiplier = 1
  ring, gain = Game._resolveFlip(Game, sCoin, bx + 70, by + 70, 1)
  check(c, "5k chain depth-1 doubles gain (blue 1 -> 2)",
    ring == "blue" and gain == 2, "gain=" .. gain)

  -- 5l) On-board but outside every zone -> white_miss: no score, mult held,
  --     coin tier bumps. Use a fresh tier-0 coin to watch tier transitions.
  local missCoin = CoinClass(0, 0, 14)
  check(c, "5l.0 fresh coin starts at tier 0", missCoin.tier == 0)
  Game.multiplier = 1
  local marblesBefore = Game.marbles
  ring, gain = Game._resolveFlip(Game, missCoin, bx + 5, by + 5, 0)
  check(c, "5m on-board off-zone => white_miss",        ring == "white_miss")
  check(c, "5n white_miss: marbles unchanged",          Game.marbles == marblesBefore)
  check(c, "5o white_miss: multiplier unchanged (== 1)", Game.multiplier == 1)
  check(c, "5p white_miss bumps tier to 1",             missCoin.tier == 1)

  -- 5q) Off-board: off_board_miss, chain resets to 1, tier bumps further.
  Game.multiplier = 5
  marblesBefore = Game.marbles
  ring, gain = Game._resolveFlip(Game, missCoin, bx - 100, by - 100, 0)
  check(c, "5q off-board => off_board_miss",     ring == "off_board_miss")
  check(c, "5r off-board: marbles unchanged",    Game.marbles == marblesBefore)
  check(c, "5s off-board resets multiplier to 1", Game.multiplier == 1)
  check(c, "5t off-board bumps tier to 2",       missCoin.tier == 2)
  -- One more miss -> tier 3, then prove it caps.
  Game._resolveFlip(Game, missCoin, bx + 5, by + 5, 0)
  check(c, "5u third miss bumps tier to 3", missCoin.tier == 3)
  Game._resolveFlip(Game, missCoin, bx + 5, by + 5, 0)
  Game._resolveFlip(Game, missCoin, bx - 100, by - 100, 0)
  check(c, "5v tier caps at 3 (no overflow)", missCoin.tier == 3)

  -- 5w) Tier-aware scoring + min-1 floor. tier-2 (0.50) red at multiplier 3:
  --     floor(3 * 0.5 * 3) = 4.
  local t2Coin = CoinClass(0, 0, 14); t2Coin.tier = 2
  Game.marbles, Game.multiplier = 0, 3
  ring, gain = Game._resolveFlip(Game, t2Coin, bx + 130, by + 130, 0)
  check(c, "5w tier-2 red at mult 3: gain == floor(3*0.5*3) == 4",
    ring == "red" and gain == 4, "gain=" .. gain)

  -- 5x) Min-1 floor: tier-3 (0.25) blue at mult 1 -> floor(1*0.25) == 0 -> 1.
  local t3Coin = CoinClass(0, 0, 14); t3Coin.tier = 3
  Game.marbles, Game.multiplier = 0, 1
  ring, gain = Game._resolveFlip(Game, t3Coin, bx + 70, by + 70, 0)
  check(c, "5x tier-3 blue at mult 1: min-1 floor applies (gain == 1)",
    ring == "blue" and gain == 1, "gain=" .. gain)

  -- 5y) Scoring hits do NOT degrade the coin (tier stays put).
  local stayCoin = CoinClass(0, 0, 14); stayCoin.tier = 1
  Game.marbles, Game.multiplier = 0, 1
  Game._resolveFlip(Game, stayCoin, bx + 130, by + 130, 0)
  check(c, "5y scoring hit does NOT increment tier (stays at 1)",
    stayCoin.tier == 1)

  -- 5z) Edge-based DISC detection: a landing cr-1 past a zone edge still clips
  --     (scores); cr+1 past is fully outside (white_miss). cr = 14, yellow rect
  --     right edge is bx+380, vertical centre by+100.
  Game.multiplier = 1
  local clipIn = CoinClass(0, 0, 14)
  ring = Game._resolveFlip(Game, clipIn, bx + 380 + 13, by + 100, 0)
  check(c, "5z disc clips zone edge (cr-1 past): scores yellow",
    ring == "yellow", "ring=" .. tostring(ring))
  Game.multiplier = 1
  local clipOut = CoinClass(0, 0, 14)
  ring = Game._resolveFlip(Game, clipOut, bx + 380 + 15, by + 100, 0)
  check(c, "5z.1 disc fully outside zone (cr+1 past): white_miss",
    ring == "white_miss", "ring=" .. tostring(ring))

  -- 5z.2) displayMult: a scoring hit publishes the flip's combined multiplier
  --       for the HUD badge (POINTS x MULT consolidation; presentation only).
  --       tier-0 red at multiplier 3, depth-1 chain (x2) -> floor(1*3*2) == 6.
  local dmCoin = CoinClass(0, 0, 14)
  Game.marbles, Game.multiplier = 0, 3
  Game.displayMult, Game.displayMultTimer = 1, 0
  Game._resolveFlip(Game, dmCoin, bx + 130, by + 130, 1)
  check(c, "5z.2 scoring publishes displayMult (mult 3 x chain 2 == 6)",
    Game.displayMult == 6 and Game.displayMultTimer > 0,
    "displayMult=" .. tostring(Game.displayMult))
  -- Misses leave displayMult alone; the HUD timer just expires.
  Game.multiplier = 5
  Game._resolveFlip(Game, dmCoin, bx - 100, by - 100, 0)
  check(c, "5z.3 a miss does not touch displayMult", Game.displayMult == 6)

  -- Restore the real board zones before the input/flip tests below.
  L.zones = realZones

  -- 6: tap-on-coin input model.
  -- Re-enter to get a fresh scatter and clean state.
  Game:enter(nil, "Grandma")
  check(c, "6a fresh enter: no active coin",  Game.activeCoin == nil)

  -- Tap somewhere with no coin -> nothing happens.
  Game:mousepressed(1, 1, 1)
  check(c, "6b tap off any coin: no active",  Game.activeCoin == nil)

  -- Controlled coin at the board centre (deterministic: avoids random food-
  -- token positions / flight times). Disc-overlap model: a click within
  -- toolR + radius of a coin engages it, with the contact point on the coin's
  -- NEAR side toward the tool, so a click directly BELOW centre (and not
  -- exactly toolR away, which would be degenerate) pushes the coin straight up.
  local L6    = Game._L
  local Coin6 = require("entities.coin")
  local cx6   = L6.boardX + L6.boardW * 0.5
  local cy6   = L6.boardY + L6.boardH * 0.5
  local toolR = L6.toolR
  local firstCoin = Coin6(cx6, cy6, 24)
  Game.coins = { firstCoin }
  -- Click toolR+4 below centre => contact 4px below centre => straight-up shot.
  Game:mousepressed(cx6, cy6 + toolR + 4, 1)
  check(c, "6c click within reach flips the coin",  firstCoin.flipping)
  check(c, "6d activeCoin == that coin",            Game.activeCoin == firstCoin)
  check(c, "6e contact below centre launches straight up",
    math.abs(firstCoin.targetX - cx6) < 1e-6 and firstCoin.targetY < cy6)

  -- While a coin is in flight, contacting another coin should do nothing.
  local secondCoin = Coin6(cx6 + 200, cy6, 24)
  Game.coins = { firstCoin, secondCoin }
  Game:mousepressed(secondCoin.x, secondCoin.y + toolR + 4, 1)
  check(c, "6f contact during flight: ignored", not secondCoin.flipping)
  check(c, "6g activeCoin unchanged",           Game.activeCoin == firstCoin)

  -- Tick time forward past the flight duration to let it land.
  for i = 1, 30 do Game:update(0.05) end   -- 1.5s
  check(c, "6h after landing: coin no longer flipping", not firstCoin.flipping)
  check(c, "6j after landing: activeCoin cleared",      Game.activeCoin == nil)
  -- coin.used is only set on a scoring zone hit (red/yellow/blue). Derive
  -- whether this shot scored by edge-testing the landing point against the
  -- live board zones (same edge-based, radius-inflated rule resolveFlip uses).
  local cr_first   = firstCoin.radius
  local shotScored = false
  for zi = 1, #L.zones do
    local z = L.zones[zi]
    if firstCoin.targetX >= z.x - cr_first and firstCoin.targetX <= z.x + z.w + cr_first and
       firstCoin.targetY >= z.y - cr_first and firstCoin.targetY <= z.y + z.h + cr_first then
      shotScored = true; break
    end
  end
  check(c, "6i scored -> coin.used; miss -> coin still live",
    firstCoin.used == shotScored)
  check(c, "6k contains() is inverse of used",
    firstCoin:contains(firstCoin.x, firstCoin.y) == (not firstCoin.used))

  -- 7: disc-overlap collider + CROSS-COIN conflict cycling.
  --    findPressedCoin returns ONE contact (contactX, contactY, coin) per coin
  --    whose disc the tool disc overlaps (1 < dist < toolR + coin.radius). The
  --    contact sits on the coin's NEAR side toward the tool, so the launch
  --    direction (contact -> centre) always pushes the coin away from the tool.
  --    A "conflict" is now multiple DIFFERENT coins under the tool, cycled with
  --    A/D / arrow keys; there is no per-coin multi-dot model any more.
  Game:enter(nil, "Grandma")
  local toolR2 = Game._L.toolR    -- == L.coinR * 1.5 == 36
  local Coin   = require("entities.coin")
  -- Conflict slots are {contactX, contactY, coin} (no per-dot index).
  local scratchConflict = {}
  for i = 1, 6 do scratchConflict[i] = { contactX = 0, contactY = 0, coin = nil } end

  -- 7a) One coin under the tool -> count 1, contact on the near side.
  --     Coin (400, 350, 24), tool (400, 400): dist 50 < toolR + r (60) -> in.
  --     off = |50 - 36| = 14, f = 14/50 -> contact (400, 350 + 14) = (400, 364).
  local lone = { Coin(400, 350, 24) }
  local hitCount = Game._findPressedCoin(lone, 400, 400, toolR2, scratchConflict)
  check(c, "7a one coin under tool -> count == 1", hitCount == 1)
  check(c, "7a.1 slot[1].coin == that coin, contact on near side",
    scratchConflict[1].coin == lone[1]
    and math.abs(scratchConflict[1].contactX - 400) < 1e-6
    and math.abs(scratchConflict[1].contactY - 364) < 1e-6)

  -- 7b) Tool far from any coin -> 0.
  local farCount = Game._findPressedCoin(lone, 800, 800, toolR2, scratchConflict)
  check(c, "7b tool far from any coin -> count == 0", farCount == 0)

  -- 7b.1) Tool centred EXACTLY on a coin engages 0 (dist <= 1 guard), so the
  --       tool can never fire a coin it perfectly covers.
  local centered = { Coin(400, 400, 24) }
  local centerCount = Game._findPressedCoin(centered, 400, 400, toolR2, scratchConflict)
  check(c, "7b.1 tool centred on coin -> 0 engaged", centerCount == 0)

  -- 7c/7d) CROSS-COIN conflict: two coins straddle the tool. coinA (400,360),
  --        coinB (400,440), tool (400,400): each dist 40 < 60 -> both engaged.
  local coinA7 = Coin(400, 360, 24)
  local coinB7 = Coin(400, 440, 24)
  local pair   = { coinA7, coinB7 }
  local cCount = Game._findPressedCoin(pair, 400, 400, toolR2, scratchConflict)
  check(c, "7c cross-coin conflict: count == 2", cCount == 2)
  check(c, "7d slots in array order: [coinA, coinB]",
    scratchConflict[1].coin == coinA7 and scratchConflict[2].coin == coinB7)

  -- 7d.3/7d.4) findPressedCoin skips flipping / used coins.
  local skipFlip = Coin(400, 350, 24); skipFlip.flipping = true
  check(c, "7d.3 findPressedCoin skips flipping coins",
    Game._findPressedCoin({skipFlip}, 400, 400, toolR2, scratchConflict) == 0)
  local skipUsed = Coin(400, 350, 24); skipUsed.used = true
  check(c, "7d.4 findPressedCoin skips used coins",
    Game._findPressedCoin({skipUsed}, 400, 400, toolR2, scratchConflict) == 0)

  -- 7e/7f) End-to-end: a click that engages exactly one coin fires it.
  Game:enter(nil, "Grandma")
  local edgeCoin = Coin(400, 350, 24)
  Game.coins = { edgeCoin }
  Game:mousepressed(400, 400, 1)
  check(c, "7e single-coin click flips the coin",  edgeCoin.flipping)
  check(c, "7f single-coin click sets activeCoin", Game.activeCoin == edgeCoin)

  -- 7g) Click with no coin in reach does nothing.
  Game:enter(nil, "Grandma")
  local lonely = Coin(400, 350, 24)
  Game.coins = { lonely }
  Game:mousepressed(800, 800, 1)
  check(c, "7g click far from any coin does NOT flip",
    not lonely.flipping and Game.activeCoin == nil)

  -- 7h..7j) Cross-coin conflict via _refreshHover. Default selection = slot 1.
  Game:enter(nil, "Grandma")
  local hA = Coin(400, 360, 24)
  local hB = Coin(400, 440, 24)
  Game.coins = { hA, hB }
  Game.toolX, Game.toolY = 400, 400
  Game:_refreshHover()
  check(c, "7h conflict established: count == 2, idx == 1 (default)",
    Game.conflictCount == 2 and Game.conflictIdx == 1)
  check(c, "7i conflictDots carry the coins in order",
    Game.conflictDots[1].coin == hA and Game.conflictDots[2].coin == hB)
  check(c, "7j armed = slot 1 contact; hoveredCoin == coinA",
    Game.hoveredCoin == hA
    and math.abs(Game.armedDotX - 400) < 1e-6
    and math.abs(Game.armedDotY - 364) < 1e-6)

  -- 7k..7o) A/D and arrow keys cycle the selected coin.
  Game:keypressed("d")
  check(c, "7k D: idx 1 -> 2, hoveredCoin == coinB",
    Game.conflictIdx == 2 and Game.hoveredCoin == hB)
  Game:keypressed("d")
  check(c, "7l D wraps: idx 2 -> 1", Game.conflictIdx == 1)
  Game:keypressed("a")
  check(c, "7m A wraps backward: idx 1 -> 2", Game.conflictIdx == 2)
  Game:keypressed("left")
  check(c, "7n left arrow: idx 2 -> 1", Game.conflictIdx == 1)
  Game:keypressed("right")
  check(c, "7o right arrow: idx 1 -> 2", Game.conflictIdx == 2)

  -- 7p/7q) Click fires the SELECTED coin (idx 2 = coinB). Its contact is just
  --        above coinB's centre (near side toward the tool) -> it flies DOWN.
  Game:mousepressed(400, 400, 1)
  check(c, "7p click fires the selected coin (coinB flipping)",
    hB.flipping and Game.activeCoin == hB)
  check(c, "7q selected coinB flies straight down",
    math.abs(hB.targetX - hB.x) < 1e-6 and hB.targetY > hB.y)

  -- 7r/7s) A/D with no conflict are ignored.
  Game:enter(nil, "Grandma")
  local stillCoin = Coin(400, 400, 14)
  Game.coins = { stillCoin }
  Game.toolX, Game.toolY = 50, 50
  Game:_refreshHover()
  check(c, "7r far-away tool: no hover, no conflict",
    Game.hoveredCoin == nil and Game.conflictCount == 0)
  Game:keypressed("a"); Game:keypressed("d")
  Game:keypressed("left"); Game:keypressed("right")
  check(c, "7s A/D outside conflict: no flip, no state change",
    not stillCoin.flipping and Game.activeCoin == nil)

  -- 7t/7u) Conflict that EVAPORATES (tool moves away) clears without firing.
  Game:enter(nil, "Grandma")
  local mA = Coin(400, 360, 24)
  local mB = Coin(400, 440, 24)
  Game.coins = { mA, mB }
  Game.toolX, Game.toolY = 400, 400
  Game:_refreshHover()
  check(c, "7t in conflict before move", Game.conflictCount == 2)
  Game.toolX, Game.toolY = 50, 50
  Game:_refreshHover()
  check(c, "7u after move: conflict cleared, no auto-fire",
    Game.hoveredCoin == nil and Game.conflictCount == 0
    and Game.armedDotX == nil and not mA.flipping and not mB.flipping)

  -- 7v/7w) Selection PRESERVATION: jitter that keeps the same two coins under
  --        the tool preserves the player's A/D choice (matched by coin identity).
  Game:enter(nil, "Grandma")
  local jA = Coin(400, 360, 24)
  local jB = Coin(400, 440, 24)
  Game.coins = { jA, jB }
  Game.toolX, Game.toolY = 400, 400
  Game:_refreshHover()
  Game:keypressed("d")  -- select coinB (idx 2)
  check(c, "7v pre-jitter: idx == 2 (player chose coinB)", Game.conflictIdx == 2)
  Game.toolX, Game.toolY = 401, 400
  Game:_refreshHover()
  check(c, "7w post-jitter: idx STILL == 2, hoveredCoin == coinB",
    Game.conflictCount == 2 and Game.conflictIdx == 2 and Game.hoveredCoin == jB)

  -- 7x..7ee) End-to-end cross-coin: default arms coin1; D arms coin2; click
  --          fires the selected one; left arrow returns to coin1.
  Game:enter(nil, "Grandma")
  Game.coins = { Coin(400, 360, 24), Coin(400, 440, 24) }
  Game.toolX, Game.toolY = 400, 400
  Game:_refreshHover()
  check(c, "7x cross-coin in-game: count 2, idx 1, hoveredCoin == coin1",
    Game.conflictCount == 2 and Game.conflictIdx == 1
    and Game.hoveredCoin == Game.coins[1])
  Game:keypressed("d")
  check(c, "7y D cycles to coin2", Game.hoveredCoin == Game.coins[2])
  local coin1Ref, coin2Ref = Game.coins[1], Game.coins[2]
  Game:mousepressed(400, 400, 1)
  check(c, "7z click fires the SELECTED coin (coin2)",
    coin2Ref.flipping and Game.activeCoin == coin2Ref)
  check(c, "7aa coin1 untouched (not selected)", not coin1Ref.flipping)
  Game:enter(nil, "Grandma")
  Game.coins = { Coin(400, 360, 24), Coin(400, 440, 24) }
  Game.toolX, Game.toolY = 400, 400
  Game:_refreshHover()
  Game:keypressed("right")  -- idx 1 -> 2
  Game:keypressed("left")   -- idx 2 -> 1
  check(c, "7ee left arrow returns selection to coin1 (idx 1)",
    Game.conflictIdx == 1 and Game.hoveredCoin == Game.coins[1])

  -- ---------- (Chain reaction tests) ----------
  print("\n[7+] Chain reaction (leading edge -> pressedBy -> two-zone):")

  -- 7ch-a) Chain trigger: a landing coin whose disc overlaps a target coin's
  --        disc flips that target. Coin A at (400, 400) gets a contact 5px
  --        BELOW centre, so it fires straight UP (offDist 0.357 -> power ~107)
  --        and lands at ~(400, 293). Coin B sits there, so A's landing disc
  --        overlaps B and the chain fires.
  Game:enter(nil, "Grandma")
  local chainA = require("entities.coin")(400, 400, 14)
  local chainB = require("entities.coin")(400, 293, 14)
  Game.coins = { chainA, chainB }
  Game._fireFlip(Game, chainA, chainA.x, chainA.y + 5, 0)
  check(c, "7ch-a during player flight: gate engaged",
    Game.activeCoin == chainA)
  -- Tick past A's flight to land it and trigger the chain.
  for i = 1, 12 do Game:update(0.05) end   -- 0.6s
  check(c, "7ch-b A landed (not flipping)", not chainA.flipping)
  check(c, "7ch-c chain fired on B (B is flipping)", chainB.flipping)
  check(c, "7ch-d player gate RELEASED while chain mid-air",
    Game.activeCoin == nil)

  -- 7ch-e..g) Knock-on chain is UNLIMITED (only egg spawn-multiplication is
  --        depth-capped). Firing at depth 3 onto an overlapping target STILL
  --        flips it, and a non-player-depth flight never engages the gate.
  Game:enter(nil, "Grandma")
  local depthA = require("entities.coin")(400, 400, 14)
  local depthB = require("entities.coin")(400, 293, 14)
  Game.coins = { depthA, depthB }
  Game._fireFlip(Game, depthA, depthA.x, depthA.y + 5, 3)
  for i = 1, 12 do Game:update(0.05) end
  check(c, "7ch-e depth-3 fire: A landed",                 not depthA.flipping)
  check(c, "7ch-f depth-3 fire: knock-on chain STILL fires on B", depthB.flipping)
  check(c, "7ch-g depth-3 fire: player gate never engaged", Game.activeCoin == nil)

  -- 7ch-h) Leading-edge FALLBACK: landing coin moves RIGHT (angle = 0) and
  --        overlaps a target to its LEFT. Leading edge (314, 300) is well
  --        outside target B (290, 300, r=14) -- dist 24 > 14 -- so the
  --        primary leading-edge contact misses. The fallback picks the
  --        landing coin's perimeter point toward the target center:
  --          dir = ((290-300)/10, 0) = (-1, 0)
  --          edgeX, edgeY = 300 + (-1)*14, 300 = (286, 300)
  --        which is strictly inside B (dist 4 < 14). Chain fires.
  Game:enter(nil, "Grandma")
  local fbA = require("entities.coin")(300, 300, 14); fbA.launchAngle = 0
  local fbB = require("entities.coin")(290, 300, 14)
  Game.coins = { fbA, fbB }
  Game._tryChainFlip(Game, fbA, 300, 300, 1)
  check(c, "7ch-h leading-edge fallback fires chain on B",
    fbB.flipping)

  -- 7ch-i) Player gate is NOT released for a chain-only flight. If we
  --        manually trigger a chain (depth 1) without ever doing a depth-0
  --        player flip, activeCoin should remain nil throughout.
  Game:enter(nil, "Grandma")
  local cgA = require("entities.coin")(300, 300, 14); cgA.launchAngle = 0
  local cgB = require("entities.coin")(295, 300, 14)
  Game.coins = { cgA, cgB }
  Game._tryChainFlip(Game, cgA, 300, 300, 1)
  check(c, "7ch-i chain (non-player) flight does NOT engage player gate",
    Game.activeCoin == nil and cgB.flipping)

  -- 7ch-j) Player gate blocks subsequent clicks while player coin in air.
  Game:enter(nil, "Grandma")
  local gateA = require("entities.coin")(400, 400, 14)
  local gateB = require("entities.coin")(400, 420, 14)  -- separate, no overlap at A's landing
  Game.coins = { gateA, gateB }
  Game._fireFlip(Game, gateA, gateA.x, gateA.y, 0)
  check(c, "7ch-j player coin mid-air -> activeCoin set",
    Game.activeCoin == gateA)
  -- Try to click on gateB while gateA is in the air. The mousepressed gate
  -- should reject it. Use a synthetic dot position via mousepressed.
  Game:mousepressed(gateB.x, gateB.y + Game._L.toolR, 1)
  check(c, "7ch-k second click during player flight is IGNORED",
    not gateB.flipping)

  -- ---------- (4) Region map + circle press + power/arc curves ----------
  print("\n[4/4] Coin:regionAt + Coin:pressedBy + Coin:launch:")
  local Coin   = require("entities.coin")
  local Items  = require("data.board_coins")
  local cos    = math.cos
  local sin    = math.sin
  local abs    = math.abs
  local pi     = math.pi
  local coinItem = Items.byId("coin")
  local panItem  = Items.byId("pancakes")
  check(c, "items: Coin tuning loaded",     coinItem ~= nil)
  check(c, "items: Pancakes tuning loaded", panItem  ~= nil)
  check(c, "items: Coin has regions table", coinItem and coinItem.regions ~= nil)
  check(c, "items: Coin has 9 regions (3x3 grid)",
    coinItem and #coinItem.regions == 9)
  -- Two-zone invariants: outer launches outpace inner pops; pops out-arc launches.
  check(c, "items: Coin zone_threshold == 0.65",
    coinItem.zone_threshold == 0.65)
  check(c, "items: Coin outer_power_edge > inner_power_edge (launch > pop)",
    coinItem.outer_power_edge > coinItem.inner_power_edge)
  check(c, "items: Coin inner_arc_center > outer_arc_edge (pop > launch arc)",
    coinItem.inner_arc_center > coinItem.outer_arc_edge)
  check(c, "items: Coin SNAP -- outer_power_center > inner_power_edge",
    coinItem.outer_power_center > coinItem.inner_power_edge)
  check(c, "items: Pancakes outer_power_edge > inner_power_edge",
    panItem.outer_power_edge > panItem.inner_power_edge)
  check(c, "items: Pancakes inner_arc_center > outer_arc_edge",
    panItem.inner_arc_center > panItem.outer_arc_edge)

  local function makeCoin() return Coin(200, 600, 14) end
  local function approxEq(a, b) return abs(a - b) < 1e-6 end

  -- 8a) Center region -> straight UP.
  local k = makeCoin()
  local r = k:regionAt(0, 0, coinItem)
  check(c, "8a center region: angle = -pi/2 (up)",
    r and approxEq(r.angle, -pi/2))

  -- 8b) Left column -> fly RIGHT.
  r = k:regionAt(-0.7, 0, coinItem)
  check(c, "8b left-column region: angle = 0 (right)",
    r and approxEq(r.angle, 0))

  -- 8c) Right column -> fly LEFT.
  r = k:regionAt(0.7, 0, coinItem)
  check(c, "8c right-column region: angle = pi (left)",
    r and approxEq(r.angle, pi))

  -- 8d) Bottom row -> fly UP.
  r = k:regionAt(0, 0.7, coinItem)
  check(c, "8d bottom-center region: angle = -pi/2 (up)",
    r and approxEq(r.angle, -pi/2))

  -- 8e) Top row -> fly DOWN.
  r = k:regionAt(0, -0.7, coinItem)
  check(c, "8e top-center region: angle = pi/2 (down)",
    r and approxEq(r.angle, pi/2))

  -- 8f) Corners combine: bottom-left tap -> up-right.
  r = k:regionAt(-0.7, 0.7, coinItem)
  check(c, "8f bottom-left region: angle = -pi/4 (up-right)",
    r and approxEq(r.angle, -pi/4))

  -- 8g) Out-of-disc clamp.
  r = k:regionAt(5, 0, coinItem)
  check(c, "8g out-of-disc tap clamps to a valid region (left direction)",
    r and approxEq(r.angle, pi))

  -- 8h) pressedBy at coin center -> offDist == 0.
  k = makeCoin()
  local ox, oy, od = k:pressedBy(200, 600)
  check(c, "8h pressedBy at center: offDist == 0",
    ox and approxEq(od, 0))

  -- 8i) pressedBy off-center inside coin -> valid (offX, offY, offDist).
  --     7px right of center, R=14 -> offX=0.5, offY=0, offDist=0.5.
  k = makeCoin()
  ox, oy, od = k:pressedBy(207, 600)
  check(c, "8i pressedBy off-center inside: returns (0.5, 0, 0.5)",
    ox and approxEq(ox, 0.5) and approxEq(oy, 0) and approxEq(od, 0.5))

  -- 8j) pressedBy is now a PURE OFFSET CALCULATOR. Outside-coin points clamp
  --     to offDist = 1 instead of returning nil. (The "is this dot engaged?"
  --     decision now lives in findPressedCoin's grab-zone math.)
  k = makeCoin()
  ox, oy, od = k:pressedBy(220, 600)  -- 20px right of center, R=14
  check(c, "8j pressedBy outside coin clamps to offDist == 1 (no nil)",
    ox and approxEq(od, 1) and approxEq(ox, 1) and approxEq(oy, 0))

  -- 8k) pressedBy at the EXACT edge (d == r) -> offDist == 1 (clamped).
  k = makeCoin()
  ox, oy, od = k:pressedBy(214, 600)
  check(c, "8k pressedBy at exact edge -> offDist == 1 (clamped)",
    ox and approxEq(od, 1))

  -- 8k.1) Just inside the edge -> not clamped, offDist near 1.
  k = makeCoin()
  ox, oy, od = k:pressedBy(213.5, 600)
  check(c, "8k.1 pressedBy just inside edge -> offDist near 1 (not clamped)",
    ox and od and od < 1 and od > 0.95)

  -- 8l) pressedBy now returns offsets EVEN for flipping coins (flipping/used
  --     filter moved to findPressedCoin -- pressedBy is pure math).
  k = makeCoin(); k.flipping = true
  ox, oy, od = k:pressedBy(200, 600)
  check(c, "8l pressedBy on flipping coin still returns offsets",
    ox and approxEq(od, 0))
  -- 8m) Same for used coins.
  k = makeCoin(); k.used = true
  ox, oy, od = k:pressedBy(200, 600)
  check(c, "8m pressedBy on used coin still returns offsets",
    ox and approxEq(od, 0))

  -- 8n) launch(angle, power, arc, item, cb) lands at coin + (cos*power, sin*power).
  k = makeCoin()
  local lx, ly = k:launch(0, 200, 60, coinItem)
  check(c, "8n launch(angle=0, power=200) lands 200px right",
    abs(lx - 400) < 0.01 and abs(ly - 600) < 0.01)

  -- 8o) Explicit arc is stored on the coin (not pulled from item.base_arc).
  k = makeCoin(); k:launch(0, 200, 60,  coinItem)
  check(c, "8o launch stores passed arc (60)",  approxEq(k.arcHeight, 60))
  k = makeCoin(); k:launch(0, 200, 222, coinItem)
  check(c, "8p launch stores passed arc (222)", approxEq(k.arcHeight, 222))

  -- 8q) Determinism: same args -> same landing.
  k = makeCoin(); local a1, b1 = k:launch(1.234, 175, 90, coinItem)
  k = makeCoin(); local a2, b2 = k:launch(1.234, 175, 90, coinItem)
  check(c, "8q determinism: same (angle, power, arc) -> same landing",
    a1 == a2 and b1 == b2)

  -- 8r) Per-item flight_time still drives flight duration.
  k = makeCoin(); k:launch(0, 100, 60, coinItem); local coinFt = k.flightDuration
  k = makeCoin(); k:launch(0, 100, 60, panItem);  local panFt  = k.flightDuration
  check(c, "8r Pancakes flight_time > Coin flight_time", panFt > coinFt)

  -- 8s) NO AUTO-AIM: launch offset depends only on (angle, power).
  local kA = Coin(100, 100, 14); local ax, ay = kA:launch(pi/4, 100, 60, coinItem)
  local kB = Coin(500, 300, 14); local bx, by = kB:launch(pi/4, 100, 60, coinItem)
  check(c, "8s no auto-aim: launch offset is identical regardless of coin pos",
    abs((ax - 100) - (bx - 500)) < 1e-6 and abs((ay - 100) - (by - 300)) < 1e-6)

  -- 8t) Coin:contains() hit detection (unchanged behavior).
  k = makeCoin()
  check(c, "8t contains: center tap hits",       k:contains(200, 600))
  check(c, "8u contains: near-edge tap hits",    k:contains(212, 600))
  check(c, "8v contains: distant tap misses",    not k:contains(300, 600))
  k.flipping = true
  check(c, "8w contains: false while flipping",  not k:contains(200, 600))
  k.flipping = false; k.used = true
  check(c, "8x contains: false when used",       not k:contains(200, 600))

  -- 9: Two-zone power/arc model with hard discontinuity at zone_threshold.
  --    Dead center pops short and high; just inside threshold still pops;
  --    just outside threshold snaps to a long, flat launch.
  print("\n[bonus] resolveShot two-zone model (snap at 0.65):")
  local rp, ra = Game._resolveShot(coinItem, 0.0)
  check(c, "9a dead center: power == 80, arc == 220",
    rp == 80 and ra == 220,
    string.format("got power=%.2f arc=%.2f", rp, ra))

  rp, ra = Game._resolveShot(coinItem, 0.64)
  check(c, "9b just inside threshold (0.64): power ~ 129, arc ~ 161",
    abs(rp - 129.23) < 0.5 and abs(ra - 160.92) < 0.5,
    string.format("got power=%.2f arc=%.2f", rp, ra))

  rp, ra = Game._resolveShot(coinItem, 0.65)
  check(c, "9c snap at threshold (0.65): power == 180, arc == 70",
    rp == 180 and ra == 70,
    string.format("got power=%.2f arc=%.2f", rp, ra))

  -- 9d) Edge: maximum launch.
  rp, ra = Game._resolveShot(coinItem, 1.0)
  check(c, "9d at edge (1.0): power == 340, arc == 25",
    rp == 340 and ra == 25)

  -- 9e) The snap is a real discontinuity: across the threshold, power JUMPS
  --     up by >= 40 (from ~130 to 180) and arc DROPS by >= 80 (from ~160 to 70).
  local p_below, a_below = Game._resolveShot(coinItem, 0.6499)
  local p_above, a_above = Game._resolveShot(coinItem, 0.6500)
  check(c, "9e snap: power jumps up across threshold (>= 40px)",
    (p_above - p_below) >= 40,
    string.format("below=%.2f above=%.2f", p_below, p_above))
  check(c, "9f snap: arc drops across threshold (>= 80px)",
    (a_below - a_above) >= 80,
    string.format("below=%.2f above=%.2f", a_below, a_above))

  -- ---------- (Boss fight) ----------
  print("\n[boss] Boss AI timer + tug-of-war race + score multiplier:")
  local Boss = require("states.game.boss")

  -- Derived flip value: floor(20000 * (19/6)/300 + 0.5) = 211. Never hand-tuned.
  check(c, "boss flipValue derived == 211", Boss.flipValue() == 211,
    "flipValue=" .. tostring(Boss.flipValue()))

  -- onFightStart seeds race state from the current run.
  local bg = { runMarbles = 1234 }
  Boss.onFightStart(bg)
  check(c, "boss onFightStart: bossMarbles == 0",        bg.bossMarbles == 0)
  check(c, "boss onFightStart: player base recorded",    bg.bossPlayerBase == 1234)
  check(c, "boss onFightStart: scoreMult == 3",          bg.bossScoreMult == 3)
  check(c, "boss onFightStart: first interval == 3s",    bg.bossTimer == 3)

  -- A full first interval fires one boss flip and advances the sequence (→4s).
  Boss.update(bg, 3.0)
  check(c, "boss update: one flip scores flipValue",     bg.bossMarbles == 211)
  check(c, "boss update: seq advances to index 2 (4s)",  bg.bossTimer == 4)

  -- A sub-interval tick does not fire.
  local bossBefore = bg.bossMarbles
  Boss.update(bg, 1.0)
  check(c, "boss update: partial tick does not score",   bg.bossMarbles == bossBefore)

  -- playerScore measures points earned since the fight began.
  bg.runMarbles = 1234 + 500
  check(c, "boss playerScore == run delta since fight start",
    Boss.playerScore(bg) == 500)

  -- check(): nil mid-fight, then resolves when a side reaches BOSS_TARGET.
  check(c, "boss check: nil while both below target",    Boss.check(bg) == nil)
  bg.bossMarbles = 20000
  check(c, "boss check: boss wins at target",            Boss.check(bg) == "boss")
  bg.bossMarbles = 0
  bg.runMarbles  = bg.bossPlayerBase + 20000
  check(c, "boss check: player wins at target",          Boss.check(bg) == "player")
  bg.bossMarbles = 20000
  check(c, "boss check: simultaneous reach favours player", Boss.check(bg) == "player")

  -- bossScoreMult flows into resolveFlip gain: red(3) * tier0(1) * mult1 *
  -- chain1 * bossMult(3) = 9. Reuse the controlled single-zone fixture.
  local realZonesB = L.zones
  local bxB, byB   = L.boardX, L.boardY
  L.zones = { { x = bxB + 110, y = byB + 110, w = 40, h = 40, points = 3, color = {0,0,0} } }
  local bCoinB = require("entities.coin")(0, 0, 14)
  Game.marbles, Game.floorMarbles, Game.runMarbles, Game.multiplier = 0, 0, 0, 1
  Game.bossScoreMult = 3
  local rzone, rgain = Game._resolveFlip(Game, bCoinB, bxB + 130, byB + 130, 0)
  check(c, "boss scoreMult triples gain (red 3 -> 9)",
    rzone == "red" and rgain == 9, "gain=" .. tostring(rgain))
  Game.bossScoreMult = 1
  L.zones = realZonesB

  -- Boss flip grabs a live board coin and banks FLIP_VALUE when it lands (the
  -- score is the schedule; the visible flip is flavour). Points are pending
  -- until the coin lands, then the coin is retired.
  Game:enter(nil, "Grandma")
  Game.runState = "boss_fight"
  Boss.onFightStart(Game)
  local victim = require("entities.coin")(Game._L.boardX + 30, Game._L.boardY + 30, 14)
  victim.isBossCoin = true                    -- the boss only flips its OWN coins
  Game.coins = { victim }
  Boss.update(Game, 3.0)                      -- fire the first interval
  check(c, "boss flip launches a live coin",            victim.flipping)
  check(c, "boss points pending until the coin lands",  Game.bossMarbles == 0)
  for i = 1, 30 do victim:update(0.05) end
  check(c, "boss banks flipValue when its coin lands",  Game.bossMarbles == 211)
  check(c, "boss flip retires the coin (used)",         victim.used)
  check(c, "boss-flipped coin lands inside the board",
    victim.x >= Game._L.boardX and victim.x <= Game._L.boardX + Game._L.boardW and
    victim.y >= Game._L.boardY and victim.y <= Game._L.boardY + Game._L.boardH)

  -- With no eligible coin the boss still scores (stays on its 5-minute pace).
  local emptyBg = { coins = {} }
  Boss.onFightStart(emptyBg)
  Boss.update(emptyBg, 3.0)
  check(c, "boss with empty board scores abstractly", emptyBg.bossMarbles == 211)

  -- Running out of coins mid-fight ends it as a loss: with every coin retired
  -- and nothing in flight, the player can no longer score.
  Game:enter(nil, "Grandma")
  Game.runState = "boss_fight"
  Boss.onFightStart(Game)
  for i = 1, #Game.coins do Game.coins[i].used = true end
  Game:update(0.016)
  check(c, "boss fight: out of coins -> boss_lose", Game.runState == "boss_lose")

  -- Integration: challenging the boss from the prompt must enter boss_fight
  -- without error (regression guard for the loadFloorBoard call-order bug).
  -- CHALLENGE is the left button of the prompt's two-button box (219,408,175,38).
  Game:enter(nil, "Grandma")
  Game.floor      = 3
  Game.runMarbles = 777
  Game.runState   = "boss_prompt"
  Game:mousepressed(306, 427, 1)
  check(c, "boss prompt CHALLENGE -> boss_fight", Game.runState == "boss_fight")
  check(c, "boss fight: player base captured from run", Game.bossPlayerBase == 777)
  check(c, "boss fight: board scattered",               #Game.coins >= 1)

  -- ---------- (Boss-owned coins) ----------
  print("\n[boss-coins] Boss flips only its own coins; player can't touch them:")
  local Spawn    = require("states.game.spawn")
  local PCoinB   = require("entities.player_coin")
  local BasicDef = require("data.player_coins.basic_coin")

  -- scatterBossCoins tags every coin it places as a boss coin.
  Game:enter(nil, "Grandma")
  local bossPool = {}
  Spawn.scatterBossCoins(bossPool, 4)
  local allBossFlagged = #bossPool >= 1
  for i = 1, #bossPool do if not bossPool[i].isBossCoin then allBossFlagged = false end end
  check(c, "scatterBossCoins places boss-flagged coins",
    allBossFlagged, "n=" .. #bossPool)

  -- The boss flips ITS coin and leaves the food coin alone.
  Game:enter(nil, "Grandma")
  Game.runState = "boss_fight"
  Boss.onFightStart(Game)
  local foodC2 = require("entities.coin")(Game._L.boardX + 40, Game._L.boardY + 40, 14)
  local bossC2 = require("entities.coin")(Game._L.boardX + 90, Game._L.boardY + 90, 14)
  bossC2.isBossCoin = true
  Game.coins = { foodC2, bossC2 }
  Boss.update(Game, 3.0)
  check(c, "boss flips its own coin, not the food coin",
    bossC2.flipping and not foodC2.flipping)

  -- The player's tool can never engage a boss coin (same geometry as the
  -- broken-coin skip test: dist 40 < toolR+radius, so it WOULD engage if live).
  local bossUnderTool = require("entities.coin")(400, 360, 24)
  bossUnderTool.isBossCoin = true
  local scratchBoss = {}
  for i = 1, 6 do scratchBoss[i] = { contactX = 0, contactY = 0, coin = nil } end
  check(c, "findPressedCoin skips boss coins",
    Game._findPressedCoin({ bossUnderTool }, 400, 400, 36, scratchBoss) == 0)

  -- Chain reactions never activate a boss coin.
  Game:enter(nil, "Grandma")
  local chainLand = require("entities.coin")(400, 400, 14)
  local bossChainTgt = require("entities.coin")(400, 405, 24)
  bossChainTgt.isBossCoin = true
  Game.coins = { bossChainTgt }
  Game._tryChainFlip(Game, chainLand, 400, 400, 1)
  check(c, "tryChainFlip does not activate boss coins", bossChainTgt.flipping == false)

  -- A player coin that LANDS touching a boss coin is fully degraded (broken).
  -- Fire it, read its landing, drop a boss coin exactly there, then let it land.
  Game:enter(nil, "Grandma")
  Game.runState = "boss_fight"
  local touchPc = PCoinB(BasicDef, Game._L.boardX + 120, Game._L.boardY + 120, 24)
  Game.coins = {}
  Game._fireFlip(Game, touchPc, touchPc.x - touchPc.radius, touchPc.y, 0)  -- launch → sets landing
  local bossAtLanding = require("entities.coin")(touchPc.targetX, touchPc.targetY, 24)
  bossAtLanding.isBossCoin = true
  Game.coins = { bossAtLanding }
  for i = 1, 40 do touchPc:update(0.05) end
  check(c, "player coin landing on a boss coin is fully degraded",
    touchPc.broken == true)
  -- Control: the same flip with NO boss coin at the landing leaves a basic coin
  -- intact (basic never breaks on its own).
  Game:enter(nil, "Grandma")
  Game.runState = "boss_fight"
  local safePc = PCoinB(BasicDef, Game._L.boardX + 120, Game._L.boardY + 120, 24)
  Game.coins = {}
  Game._fireFlip(Game, safePc, safePc.x - safePc.radius, safePc.y, 0)
  for i = 1, 40 do safePc:update(0.05) end
  check(c, "player coin not touching a boss coin survives", safePc.broken == false)


  -- Winning by clearing the boss supply: if the player has more points and the
  -- boss has no coins left (and none in flight), the fight resolves as a win.
  do
    Game:enter(nil, "Grandma")
    Game.runState = "boss_fight"
    Boss.onFightStart(Game)
    -- Give player a score lead.
    Game.runMarbles     = Game.bossPlayerBase + 5000
    Game.bossMarbles    = 100
    -- Wipe every boss coin so the boss is out of stock.
    for i = 1, #Game.coins do
      local cc = Game.coins[i]
      if cc.isBossCoin then cc.used = true end
    end
    Game:update(0.016)
    check(c, "player wins when boss supply wiped and player leads", Game.runState == "boss_win")
  end

  -- If the boss leads when its coins run out, the fight continues (restock).
  do
    Game:enter(nil, "Grandma")
    Game.runState = "boss_fight"
    Boss.onFightStart(Game)
    -- Boss leads.
    Game.runMarbles  = Game.bossPlayerBase + 100
    Game.bossMarbles = 5000
    local countBefore = 0
    for i = 1, #Game.coins do if Game.coins[i].isBossCoin then countBefore = countBefore + 1 end end
    -- Wipe boss coins.
    for i = 1, #Game.coins do
      local cc = Game.coins[i]
      if cc.isBossCoin then cc.used = true end
    end
    Game:update(0.016)
    local countAfter = 0
    for i = 1, #Game.coins do
      if Game.coins[i].isBossCoin and not Game.coins[i].used then countAfter = countAfter + 1 end
    end
    check(c, "boss restocks when it leads and runs out",
      Game.runState == "boss_fight" and countAfter > 0,
      "state=" .. Game.runState .. " newCoins=" .. countAfter)
  end

  -- ---------- (Player-coin degradation + broken state) ----------
  print("\n[coins] Player-coin degradation trackers + broken state:")
  local Basic  = require("data.player_coins.basic_coin")
  local Split  = require("data.player_coins.split_coin")
  local Heavy  = require("data.player_coins.heavy_coin")
  local Glass  = require("data.player_coins.glass_coin")
  local Sticky = require("data.player_coins.sticky_coin")
  local Lucky  = require("data.player_coins.lucky_coin")
  local PlayerCoin = require("entities.player_coin")

  -- basic: never breaks across many flips.
  local bt = Basic.newTracker()
  local basicEverBreaks = false
  for _ = 1, 12 do if bt:onScore() then basicEverBreaks = true end end
  check(c, "basic tracker never breaks", not basicEverBreaks)

  -- glass: breaks on the very first scoring flip (grace disabled, breakPoint 1).
  local gt = Glass.newTracker()
  check(c, "glass breaks on first scoring flip", gt:onScore() == true)

  -- heavy: grace on call 1, then wear+2 vs breakPoint 3 => breaks on call 2.
  local ht = Heavy.newTracker()
  check(c, "heavy safe on first flip",       ht:onScore() == false)
  check(c, "heavy breaks on second flip",    ht:onScore() == true)

  -- split: first flip safe, breaks on the 4th scoring flip (breakPoint 4).
  local st = Split.newTracker()
  check(c, "split safe on flips 1-3",
    st:onScore() == false and st:onScore() == false and st:onScore() == false)
  check(c, "split breaks on 4th flip",       st:onScore() == true)

  -- sticky: breaks on the 5th scoring flip (breakPoint 5).
  local kt = Sticky.newTracker()
  local stickyFifth = false
  for i = 1, 5 do stickyFifth = kt:onScore() end
  check(c, "sticky breaks on 5th flip",      stickyFifth == true)

  -- lucky: break point is rolled per instance (2-8); sample several, expect
  -- at least two distinct values (1/7 collision chance per pair => ~0 over 12).
  local first = Lucky.newTracker().breakPoint
  local sawDifferent = false
  for _ = 1, 12 do
    if Lucky.newTracker().breakPoint ~= first then sawDifferent = true; break end
  end
  check(c, "lucky breakPoint varies across instances", sawDifferent)
  local lp = Lucky.newTracker().breakPoint
  check(c, "lucky breakPoint within 2..8", lp >= 2 and lp <= 8, "bp=" .. tostring(lp))

  -- entity: instantiates, starts unbroken, and flips to broken on the breaking
  -- score (glass => first onScore breaks it).
  local pc = PlayerCoin(Basic, 100, 100, 24)
  check(c, "player_coin instantiates unbroken", pc.broken == false)
  local gc = PlayerCoin(Glass, 100, 100, 24)
  check(c, "player_coin breaks via onScore", gc:onScore() == true and gc.broken == true)

  -- Crack visual condition: one scoring flip from breaking (data-driven).
  local Bomb = require("data.player_coins.bomb_coin")
  check(c, "crack: glass coin cracked on entry (breakPoint 1)",
    PlayerCoin(Glass, 0, 0, 24):isCracked() == true)
  check(c, "crack: basic coin never cracks (no break point)",
    PlayerCoin(Basic, 0, 0, 24):isCracked() == false)
  local bombCrack = PlayerCoin(Bomb, 0, 0, 24)   -- breakPoint 3, +1/flip
  check(c, "crack: bomb not cracked fresh",          bombCrack:isCracked() == false)
  bombCrack:onScore()
  check(c, "crack: bomb not cracked after 1 flip",   bombCrack:isCracked() == false)
  bombCrack:onScore()
  check(c, "crack: bomb cracked after 2nd flip (1 left)", bombCrack:isCracked() == true)
  bombCrack:onScore()
  check(c, "crack: broken coin is not cracked",
    bombCrack.broken == true and bombCrack:isCracked() == false)

  -- Tool ignores broken coins. Coin at (400,360), tool at (400,400): dist 40 is
  -- inside toolR+radius (60) and clear of the dist>1 guard, so it WOULD engage
  -- when live — but a broken coin engages 0.
  local brokenUnderTool = PlayerCoin(Glass, 400, 360, 24)
  brokenUnderTool.broken = true
  local scratchB = {}
  for i = 1, 6 do scratchB[i] = { contactX = 0, contactY = 0, coin = nil } end
  check(c, "findPressedCoin skips broken coins",
    Game._findPressedCoin({ brokenUnderTool }, 400, 400, 36, scratchB) == 0)
  -- Sanity: the same coin un-broken WOULD engage.
  brokenUnderTool.broken = false
  check(c, "findPressedCoin engages the same coin when not broken",
    Game._findPressedCoin({ brokenUnderTool }, 400, 400, 36, scratchB) == 1)

  -- Chain reactions skip broken coins.
  Game:enter(nil, "Grandma")
  local landing  = require("entities.coin")(400, 400, 14)
  local brokenTgt = PlayerCoin(Sticky, 400, 405, 24)
  brokenTgt.broken = true
  Game.coins = { brokenTgt }
  Game._tryChainFlip(Game, landing, 400, 400, 1)
  check(c, "tryChainFlip does not activate broken coins", brokenTgt.flipping == false)

  -- Player-coin registry: aggregates all 7 player coins and looks them up by id
  -- (the data hook the loadout / picking UI will read from).
  local PlayerCoins = require("data.player_coins")
  check(c, "player_coins registry lists 7 coins", #PlayerCoins.coins == 7,
    "count=" .. #PlayerCoins.coins)
  check(c, "player_coins byId finds split_coin",
    PlayerCoins.byId("split_coin") ~= nil
    and PlayerCoins.byId("split_coin").breakPoint == 4)
  check(c, "player_coins byId unknown id -> nil", PlayerCoins.byId("nope") == nil)
  -- Board coins are still reachable under the new board_coins registry name.
  local BoardCoins = require("data.board_coins")
  check(c, "board_coins registry still resolves egg",
    BoardCoins.byId("egg") ~= nil)

  -- ---------- (Run-start coin-select placeholder) ----------
  print("\n[coins-select] Placeholder coin screen (run start only):")
  local CoinsSelect = require("states.game.coins_select")
  CoinsSelect.init({})
  CoinsSelect.open({})
  check(c, "coins_select: update false during slide-in",
    CoinsSelect.update({}, 0.05) == false)
  for _ = 1, 10 do CoinsSelect.update({}, 0.05) end   -- finish slide-in (phase "open")
  local b = CoinsSelect.btn
  -- A click off the CONTINUE button is swallowed but does NOT confirm.
  check(c, "coins_select: off-button click swallowed",
    CoinsSelect.mousepressed({}, b.x - 60, b.y - 60) == true)
  check(c, "coins_select: not confirmed after off-click",
    CoinsSelect.update({}, 0.05) == false)
  -- Clicking CONTINUE slides out, then update returns true once (start Floor 1).
  CoinsSelect.mousepressed({}, b.x + 1, b.y + 1)
  local coinConfirmed = false
  for _ = 1, 12 do if CoinsSelect.update({}, 0.05) then coinConfirmed = true end end
  check(c, "coins_select: CONTINUE confirms -> starts Floor 1", coinConfirmed)

  -- CHECK COIN COLLECTION opens the overlay; CONTINUE is inert while it's open;
  -- the X / Escape close it; then CONTINUE works again.
  CoinsSelect.init({})
  CoinsSelect.open({})
  for _ = 1, 10 do CoinsSelect.update({}, 0.05) end   -- reach phase "open"
  local coll = CoinsSelect.collection
  local cbtn = CoinsSelect.checkBtn
  local kbtn = CoinsSelect.btn
  check(c, "coins_select: overlay starts closed", coll:isOpen() == false)
  CoinsSelect.mousepressed({}, cbtn.x + 1, cbtn.y + 1)
  check(c, "coins_select: CHECK opens overlay", coll:isOpen() == true)
  CoinsSelect.mousepressed({}, kbtn.x + 1, kbtn.y + 1)   -- CONTINUE inert
  check(c, "coins_select: CONTINUE inert while overlay open",
    CoinsSelect.update({}, 0.05) == false and coll:isOpen() == true)
  CoinsSelect.mousepressed({}, coll.closeX + coll.closeSize * 0.5,
                               coll.closeY + coll.closeSize * 0.5)
  check(c, "coins_select: X closes overlay", coll:isOpen() == false)
  CoinsSelect.mousepressed({}, cbtn.x + 1, cbtn.y + 1)   -- re-open
  check(c, "coins_select: Escape closes overlay",
    CoinsSelect.keypressed({}, "escape") == true and coll:isOpen() == false)
  CoinsSelect.mousepressed({}, kbtn.x + 1, kbtn.y + 1)   -- CONTINUE now works
  local conf2 = false
  for _ = 1, 12 do if CoinsSelect.update({}, 0.05) then conf2 = true end end
  check(c, "coins_select: CONTINUE confirms after overlay closed", conf2)

  -- CoinCollection widget in isolation.
  local CoinCollection = require("ui.coin_collection")
  local defA = { id = "test_a", name = "Test A", color = { 1, 0, 0 }, breakPoint = 3 }
  local defB = { id = "test_b", name = "Test B", color = { 0, 1, 0 }, breakPoint = nil }
  local widget = CoinCollection({
    { def = defA, count = 6 },   -- enough to fill the 5-slot tray alone
    { def = defB, count = 2 },
  })
  check(c, "coin_collection: starts closed", widget:isOpen() == false)
  check(c, "coin_collection: click ignored while closed",
    widget:mousepressed(10, 10) == false)
  widget:open()
  check(c, "coin_collection: open()", widget:isOpen() == true)
  check(c, "coin_collection: tray empty on open", #widget.tray == 0)
  check(c, "coin_collection: available matches inventory on open",
    widget.available[1] == 6 and widget.available[2] == 2)

  -- Adding via _addToTray (direct, since draw must run for hit boxes).
  widget:_addToTray(1)
  check(c, "coin_collection: add to tray",          #widget.tray == 1)
  check(c, "coin_collection: available decrements", widget.available[1] == 5)
  widget:_addToTray(1); widget:_addToTray(1); widget:_addToTray(1); widget:_addToTray(1)
  check(c, "coin_collection: tray fills to 5",      #widget.tray == 5)
  widget:_addToTray(2)   -- 6th add should be ignored (tray full)
  check(c, "coin_collection: tray capped at 5",     #widget.tray == 5)
  check(c, "coin_collection: defB not added when full", widget.available[2] == 2)

  -- getSelectedCoins returns a snapshot.
  local sel = widget:getSelectedCoins()
  check(c, "coin_collection: getSelectedCoins length", #sel == 5)
  check(c, "coin_collection: getSelectedCoins has defs", sel[1].def == defA)

  -- Removing from tray restores available.
  local avBefore = widget.available[1]
  widget:_removeFromTray(1)
  check(c, "coin_collection: remove from tray",      #widget.tray == 4)
  check(c, "coin_collection: remove restores avail", widget.available[1] == avBefore + 1)

  -- Tray persists across close/open; available is recalculated correctly.
  widget:close()
  widget:open()
  check(c, "coin_collection: tray persists across close/open", #widget.tray == 4)
  -- 4 of defA in tray → available[1] = 6 - 4 = 2
  check(c, "coin_collection: available recalculated on reopen",
    widget.available[1] == widget.inventory[1].count - 4)

  -- X and Escape.
  check(c, "coin_collection: X click closes",
    widget:mousepressed(widget.closeX + widget.closeSize * 0.5,
                        widget.closeY + widget.closeSize * 0.5) == true
    and widget:isOpen() == false)
  widget:open()
  check(c, "coin_collection: Escape closes",
    widget:keypressed("escape") == true and widget:isOpen() == false)
  widget:open()
  check(c, "coin_collection: non-Escape key not consumed",
    widget:keypressed("a") == false and widget:isOpen() == true)

  -- ---------- (Player coin spawn wiring) ----------
  print("\n[player-spawn] spawnPlayerCoins wires selection to the board:")
  local Spawn       = require("states.game.spawn")
  local PlayerCoins = require("data.player_coins")
  local basicDef    = PlayerCoins.byId("basic_coin")
  local glassDef    = PlayerCoins.byId("glass_coin")

  -- Simulate a game state with food coins already scattered.
  Game:enter(nil, "Grandma")
  local foodCount = #Game.coins

  -- Inject a two-coin selection into selectedPlayerCoins.
  Game.selectedPlayerCoins = {
    { def = basicDef },
    { def = glassDef },
  }
  Spawn.spawnPlayerCoins(Game)

  check(c, "spawnPlayerCoins appends to existing coins",
    #Game.coins == foodCount + 2)

  local pc1, pc2
  for i = foodCount + 1, #Game.coins do
    local cc = Game.coins[i]
    if cc.itemType == "basic_coin" then pc1 = cc end
    if cc.itemType == "glass_coin" then pc2 = cc end
  end
  check(c, "player coin has isPlayerCoin flag",   pc1 ~= nil and pc1.isPlayerCoin == true)
  check(c, "basic breakPoint is nil",             pc1 ~= nil and pc1.breakPoint == nil)
  check(c, "glass breakPoint == 1",               pc2 ~= nil and pc2.breakPoint == 1)
  check(c, "scoringFlips starts at 0",            pc1 ~= nil and pc1.scoringFlips == 0)
  check(c, "player coin is a live, flippable coin",
    pc1 ~= nil and pc1.used == false and pc1.flipping == false)

  -- Empty selection spawns nothing.
  Game:enter(nil, "Grandma")
  local countBefore2 = #Game.coins
  Game.selectedPlayerCoins = {}
  Spawn.spawnPlayerCoins(Game)
  check(c, "empty selection spawns nothing", #Game.coins == countBefore2)

  print("")
  print(string.format("RESULT: %d passed, %d failed", c.pass, c.fail))
  print("===================================")
  return c.fail
end

return M
