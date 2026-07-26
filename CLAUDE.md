# CLAUDE.md — Coin Flipper

This file is read automatically at the start of every session. It defines how this
project is built. Follow it on every change unless I explicitly say otherwise.

## ACTIVE CODEBASE: the HTML prototype — NOT the LÖVE2D build

**All development happens in `prototype/coin_flipper3.html`. Never edit, run,
or build against the LÖVE2D/Lua version** (`main.lua`, `states/`, `entities/`,
`components/`, `tests/smoke.lua`, etc.) — it is frozen. Treat the Lua tree and
its docs as historical reference for design intent only. If a task seems to
require touching the Lua code, stop and ask first. The Lua-specific rules below
(LuaJIT performance, 300-line cap, smoke tests, classic.lua) apply only to that
frozen tree; for the HTML prototype, follow the conventions in the
"HTML prototype" section.

## What this is

A hand-drawn 2D kids-conquest game in LÖVE2D (Lua / LuaJIT). You flip items
(coins, toast, pancakes) onto a board of pocket-style scoring zones, chain
multipliers, earn Marbles, and conquer houses boss-by-boss. Roguelite run
structure with a Cookie-Clicker-style idle meta-layer. Tone: schoolyard swagger,
Slay the Spire's casual cool. Single player for the prototype.

The design bible is the GDD. When a gameplay decision is ambiguous, check the GDD
before inventing something; if the GDD is silent, ask me rather than guessing.

## Architecture — non-negotiable

**State machine.** LÖVE is a framework, not an engine; it has no scene manager,
so we built one. `main.lua` is deliberately tiny and contains NO game logic — it
only sets up the window, registers states, and forwards LÖVE callbacks to
`statemachine.lua`. Every screen is its own file in `states/`.

- A state is a table implementing any of: `enter(prev, ...)`, `exit()`,
  `update(dt)`, `draw()`, `mousepressed(x,y,button)`, `keypressed(key)`.
  Missing methods are skipped — states only define what they use.
- To add a screen: create `states/<name>.lua`, register it with one line in
  `main.lua`, and switch to it via `StateMachine.switch("<name>", ...)`.
- Extra args to `switch` are forwarded to the new state's `enter`. This is how
  the map passes the house name into the game state. Use this pattern for
  state-to-state data; do NOT reach for globals.

**Entities use classic.lua.** Lua has no native classes. Player, Coin, Pocket,
Enemy, etc. are classic classes in `entities/`, with `:new()`, `:update(dt)`,
`:draw()`. Use inheritance for shared behavior (e.g. an Item base for flip items).
`require("lib.classic")` at the top of each entity file.

## LuaJIT performance rules — apply automatically

- **Localize hot functions** at the top of any file with loops:
  `local sin = math.sin`, `local lg = love.graphics`, etc. No global lookups
  inside update/draw.
- **Never create tables inside `update` or `draw`.** Pre-allocate in the state's
  `enter` (our equivalent of `love.load`) and reuse. This is the most common way
  to tank framerate — watch for it in every change.
- **Call `rebuildLayout()` in `Game:enter`**, not only on window resize. Layout
  values (`L.boardX`, `L.toolR`, etc.) depend on the window size; always
  recompute them at enter time so tests and in-game logic see consistent values.
- **Object pooling** for anything spawned repeatedly: score popups, the Marble
  shower, particles, multiple flip items. Recycle from a fixed-size pool; never
  create/destroy on the fly. The score-popup pool in `states/game.lua` is the
  reference pattern — copy it.
- Prefer numerical `for i = 1, #t` and `ipairs` over `pairs` so LuaJIT can
  compile the loop. Reserve `pairs` for genuine hash maps.

## Collision / landing

Landing detection is a squared-distance point-in-circle check against pockets
(`Pocket:contains`). Do NOT pull in `love.physics`/Box2D for the flip — it's
overkill and makes things floaty. Keep detection (is it inside?) separate from
any response logic. The coin's "flip" is faked 3D: an x,y board position plus a
fake z height driving a vertical draw offset, a shadow, and a scale/squash
tumble — no animation frames, which suits the hand-drawn-asset pipeline.

## Design docs (read these before touching flip-board code)

- `docs/FLIP_BOARD_FEEL.md` — how the flip board should *feel* and the mental
  model (tap the **coin**, never a zone; deterministic; per-item personalities;
  graded punishment up to off-board zero).
- `docs/FLIP_PHYSICS_SPEC.md` — concrete numbers: closed-form parametric arc,
  the per-item tuning table, sensitivity falloff, floor-shrink lever.
- `docs/FLIP_BOARD_VISUAL_SPEC.md` — exactly how the board looks: portrait
  layout, white board on grey, 3-ring target (red/amber/green), HUD strip,
  bottom launch zone, juice layer.

### Prototype board model

- **Portrait orientation.** HUD strip on top, white board rectangle fills
  everything below it on a light grey background.
- **One target** in the upper half of the board, made of **three concentric
  rings** (red bullseye / amber middle / green outer). The whole target is
  mutable: cards / items / floor effects can grow it, shrink it, or move it.
  Size and position are state, not constants.
- **Multiple coins scattered** on the board at the start of a flip sequence.
  Each floor is a sequence of flips, one coin per flip, tap-to-flip. While a
  flip is in flight, no other coin is tappable.
- **Hand sprite** reaches in from the **nearest screen edge** to whichever
  coin is being interacted with — contextual, not fixed-position.
- **4-tier landing resolution**:
  - Bullseye (red) → high points × multiplier, advance the chain
  - Middle ring (amber) → mid points × multiplier, advance the chain
  - Outer ring (green) → low points × multiplier, advance the chain
  - Off the board entirely → zero, chain resets (visible miss juice)
- HUD label is **"POINTS"** for in-run score (internally `marbles`, transfers
  to the global Marble bank when the run completes per the GDD).
- The closed-form parametric arc, tap-offset input model, and per-item tuning
  table all apply unchanged.

## Design principles (from the GDD + reference math)

- **Tight zone values; the multiplier is the source of big numbers.** Per the
  Balatro lesson in the notes: the best pocket should NOT be ~10x the worst at
  base (center is 5, others 2–3). Big scores come from the multiplier chain and,
  later, Bicycle cards — not from fat zone values. Hold this line.
- **Multiplier chain:** consecutive pocket hits stack the multiplier; a miss
  (landing in empty board) resets it to 1. This risk/reward tension is core.
- **Difficulty lever is shrinking pockets, not obstacles.** Floors 2 and 3 reuse
  the Floor 1 pocket layout with smaller radii and higher pass thresholds.
  Obstacles are out of scope for the prototype.
- **"More pockets / bigger pockets" is the card-and-stage lever.** Adding a
  pocket or fattening radii is exactly what cards and stage effects should do.
  Keep pocket setup data-driven so this stays a one-liner.
- **Hand-drawn art is the aesthetic.** All sprites are drawn by the developer
  and imported as-is — rough lines on purpose. UI chrome stays minimal so the
  art carries personality. Animations are simple: scale bounce, shake, slide.
  The colored placeholder shapes in code are stand-ins for sprites; keep draw
  code easy to swap a sprite into.
- **One currency: Marbles.** Run Marbles and global Marbles are the same.
  Losing a boss flip costs the run's Marbles; the global bank is untouched.

## Coding Standards — non-negotiable

**File length cap: 300 lines.** If a file exceeds this, split it. No exceptions.
The existing submodule pattern under `states/game/` is the reference: one file
per concern (`flip.lua`, `spawn.lua`, `render_hud.lua`, etc.).

**One concern per file.**
- State orchestrators (`states/game.lua`) route input, sequence phases, and call
  submodules — they do NOT contain scoring math, rendering, or spawn logic.
- Submodules do work; they do not orchestrate each other directly.
- If a file both drives logic AND draws UI, that is a split signal.

**Logic lives with its data.**
- Card effects belong in the card's own file (`data/cards/<id>.lua`) as an
  `onApply(self, L)` function. The dispatcher (`card_effects.lua`) only loops and
  calls — it never contains per-card logic.
- Follow this same pattern for any future data-driven system: coin item
  personalities, board modifiers, boss effects. The data file owns the behavior;
  the coordinator just calls it.

**Thin coordinators.**
- A coordinator file that aggregates calls from other modules should be ~20–30
  lines. If it grows, logic has leaked in and needs to move back to its owner.

**Effect flags on `self`, never globals.**
- Per-floor state (`doubleNextFlip`, `safetyNetCharges`, `cursedChainMult`) lives
  on the game state table so it resets cleanly each floor and is trivially testable.
- Module-level variables in submodules are for constants and pre-allocated
  geometry only — never mutable game state.

**Data layer stays pure.**
- Files under `data/` may hold functions (e.g. `onApply`) but must NOT
  `require` from `states/`. If they need layout or state values, those are
  passed in as parameters. This keeps the data layer loadable in isolation
  (critical for the smoke test harness).

**Run smoke tests after every logic change.**
```
& "C:\Program Files\LOVE\lovec.exe" "C:\Users\shmoo\OneDrive\Documents\GitHub\CoinFlipper" --test
```
All 158 tests must stay green. If a change breaks tests, fix the tests OR the
code — do not skip or delete tests to make them pass.

## Conventions

- One class/state per file. `states/` for screens, `entities/` for game objects,
  `lib/` for third-party (`classic.lua` lives here).
- 2-space indent, matching existing files.
- Comment the why, especially around `dt` usage and any perf-sensitive loop.
- Keep placeholder visuals clearly marked so it's obvious what's awaiting real
  art.

## Verifying changes

You can't open a LÖVE window in this environment, so you can't judge feel —
that's the developer's job by running `love .`. But you CAN and SHOULD verify
logic headlessly: stub the `love` global (`love.graphics` as a no-op metatable,
etc.), require the modules, drive the state machine, and assert on outcomes
(scoring, lock/unlock, multiplier reset, pool recycling). There are reference
smoke tests in the project's test approach — write one for any non-trivial logic
change before calling it done. Also byte-check syntax with `luajit -bl <file>`.

## HTML prototype — `prototype/coin_flipper3.html`

A single-file playable web prototype (canvas + vanilla JS, no build step — open
it in a browser). It is the **design playtest bed**: gameplay/economy ideas land
here first, get felt out, then the ones that stick are ported to the LÖVE2D
build. It is AHEAD of the Lua build in several systems: playground tutorial
duels, entry fees, Bicycle + special cards, coin wear/breakage, pocket tricks,
trick shots, and the empire production economy.

Orientation (all in the one file — search these function names):
- `scoreLanding` — the scoring formula and all landing juice (combo popups,
  golden strikes, card readouts). `flashMult` shows the landing's combined
  multiplier on the `#chain` badge.
- `catchUp` / `collectProp` / `hopperOf` — conquered-property production.
  **Hopper model:** each property banks at most `HOPPER_CYCLES` payouts;
  production stalls while full; the player collects by clicking the house on
  the map or its row in the empire panel. Do NOT return to auto-minting into
  `SAVE.bank` — candy scarcity is a core economy decision
  (see `docs/MARKET_RESEARCH.md` §3).
- `drawMap` / `drawNeighborhood` / `drawHouse` / `drawProduction` — the map,
  including conquered-house idle bob, production dial, and collect beacon.
- `updateEcon` / `econFloat` — the empire sidebar. `updateHUD` — main HUD.
- `BAGS` / `gainBank` / `bagCap` — the candy-bag bank cap (pockets 150 →
  Slide King's bag 500 → Gym Bro's gym bag 2000 → the twins' red wagon 10000;
  all story rewards). ALL bank inflows go through `gainBank`; overflow spills.
  Dev toolbox bypasses (`DEV.candy`, `DEV.bagUp`).
- `COIN_UPS` / `PROP_UPS` / `MENU.tinker` — the Wrench Kid (Bloons-style
  upgrades, paid from the bank; he's on every map page except the tutorial).
  Coin tiers grant real {bp}/{mult} effects via `coinUpBP`/`coinUpMult`;
  house tiers speed production and grow hoppers. Next two tiers readable,
  rest blacked out, prices escalate.
- Map page 3 = MAPLE STREET (`drawStreet2`, `tryStreet2` toll gate,
  `SAVE.street2`): Lemonade Lucy 🍋 (sour push-away), Biscuit 🐶 (bone
  fetch), the Treehouse Twins 👯 (star aura). Zone-size defaults are the
  playtested all×2 / 3×0.5 / 2×0.8 / 1×1; full-span runner rects always span
  the board with height capped ×1.5.
- `applyWear` — the ONE durability path (scoring flips, bare-table landings,
  grinding on the Heavy rock all funnel through it). Never add a second.
- `MENU.genShopStock` / `MENU.reroll` — the nerd's limited random spread
  (4 coin types ×2 + card + item); nothing restocks without the paid button.
- `tutorialSetup` / `tutorTip` — the guided kid1 duel (find → equip → loadout
  phases, staged Tommy chatter). `linger`/`RESULT_LINGER` — outcome screens
  wait so the board is seen; the 👀 peek button hides any message card.
- Coins render as bold icons in a thin click circle (`drawCoin`) — no filled
  discs.
- **Touch shot flow** (`#shotBar` / `doFlip` / `cancelShot` / `updateShotBar`):
  tapping the board PLACES a striker disc at the tap point (drawn by
  `drawTool`, with a short dashed direction line); the real HTML **FLIP IT!**
  button under the board accepts the shot and **✗** waves it off. Never
  canvas-drawn confirm buttons — they must stay in a fixed thumb spot.
  `G.preview` (the aimer) defaults to **off**; only a card/item effect or the
  dev toggle turns it on.
- **Trick Shot must be EARNED**: `G.trickCharge` lights the big red button only
  after 3 scoring turns in a row (`G.trickChargeStreak`, set in `finishSettle`);
  using it spends the charge. Dark + "Zones n/3" until then.
- **PORTRAIT** (`const PORTRAIT`): phone-only (tall viewport AND
  `pointer:coarse`) — canvas becomes 640×880 with a tall board, panels reflow
  via the `@media (orientation:portrait)` block. Desktop is untouched. Map
  pages are authored in a fixed 900×640 virtual space (`MAPW/MAPH/MAPT`) and
  letterboxed onto whatever canvas exists; `hotspotAt` inverse-transforms taps.
- **Style rule: no cursive fonts, no gradient buttons.** Body font is the
  blocky rounded stack; every button is a flat solid fill with a fat dark
  outline and a hard offset shadow. Candy-stripe *patterns* on progress bars
  and the shop awning are intentional decoration, not gradients.
- `CFG` (top of the script) — all tuning numbers. `SAVE` persists to
  localStorage key `coinflipper_save` (`bagLevel` = candy-bag size).

Verifying changes headlessly: syntax-check the script block with node
(`new Function(...)` over the extracted `<script>`), then drive the page with
Playwright + the preinstalled Chromium (`/opt/pw-browsers/chromium`) — call the
game's functions directly via `page.evaluate` and assert on `SAVE`/`G`/DOM.
The two missing `elevator_music` audio files 404 harmlessly.

## Current state of the build

**Working (this session):** state machine (`statemachine.lua`) + `main.lua`
routing; neighborhood map (`states/map.lua`) with a cul-de-sac and three houses
(Grandma playable/red, Cat + Gym Bro locked/grey, conquered = green),
sequential lock/unlock, click-to-enter passing the house name; an initial
prototype flip board (`states/game.lua`) with one Coin entity, five discrete
pockets, click-to-launch arc, multiplier chain, score-popup object pool, HUD.
**M** returns to map, **R** resets the run, **Esc** quits. A headless smoke
test lives at `tests/smoke.lua` and is invoked with `lovec . --test`.

**Layout (current):** left score panel (220 px) + 10 px dark border frame +
inner white board; portrait-ish (boardH > boardW at 800x600). Target randomises
position each `Game:enter` within a margin from the board edges. Coins bounce
off walls with a two-phase arc. Scatter rejects positions overlapping the target
exclusion zone. Tool draws interior sliver tabs (9 deg, r—5) + 3—4 px contact dots.

**Predates this prototype work (preserved, not yet wired into the loop):**
the buildings manager (`components/buildings/manager.lua`) — conquered-house
model with passive income and per-building + district upgrades; the Marble
bank (`components/marbles/bank.lua`) — global currency with accrue/spend; the
`services.lua` module that owns both and ticks passive accrual every frame
(this is the "idle layer plumbing" — UI/exposure to come); data files in
`data/` (`buildings.lua`, `cards.lua`, `flip_items.lua`) holding GDD reference
data for the card system and multi-item flipping that aren't in scope yet.

**Not built yet:** real win/lose flow, floors 2–3 (shrinking pockets reusing
the same layout), shop with the Nerdy Kid, Bicycle card system on top of
`data/cards.lua`, boss flip + tug-of-war bar, multi-item flipping using
`data/flip_items.lua`, the Angel/Demon event, the special Marble jackpot,
and persistence of the global bank across runs.
