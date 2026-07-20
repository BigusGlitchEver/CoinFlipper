# Coin Flipper — Market Research & Competitive Positioning

Research date: July 2026. Compares the four pillars of the game against the
market and recommends concrete improvements. Every recommendation names the
system/file it would touch so it's actionable later.

The lens for everything below is the game's three design pillars:

1. **Backyard game nostalgia** — pogs, pitching pennies, marbles, crokinole.
2. **Skill and thoughtful strategy is rewarded** — deterministic aim, builds.
3. **Chaos is part of the equation** — chains, splits, bounces you didn't plan.

The magic is the *ratio*: you author the shot (skill), the board answers back
(chaos), and the whole thing smells like a driveway in 1998 (nostalgia).

---

## 1. Coin Style — flick/launch gameplay

### The market

| Game | What it does | What it teaches us |
|------|--------------|--------------------|
| **Peglin** (2022, ~1M+ owners) | Peggle-pachinko roguelite. You aim the drop, physics does the rest. | Aiming a launch into a chaos field is a proven roguelite core. Its weakness: after aiming, you're a spectator. |
| **Ballionaire** (2024) | Pachinko autobattler — you *can't* aim the drop at all; strategy is entirely board construction. | The far end of the chaos axis. Shows there's an audience for "build the machine, watch it go" — but also that players miss having a hand on the wheel. |
| **CloverPit** (2025) | Slot-machine roguelite (Luck be a Landlord lineage). | Pure-luck cores need enormous meta-strategy to compensate. You have something it doesn't: a *skill shot*. |
| **Cursed to Golf / Golfie** (2022) | Aim-and-launch golf roguelites. | Precision launching sustains a full roguelite, but pacing died when shots got punishing. Graded punishment (your off-board = zero, chain reset) is the right call; instant run-death is not. |
| **WHAT THE GOLF** (2019) | Every hole, the launched *object* changes and has a personality. | Per-item personality (your Toast/Egg/Skull, per-item tuning in `data/flip_items.lua`) is a comedy engine and a strategy layer at once. Lean in hard. |
| **Coin Dozer / coin pushers** | Massive casual audience for coin physics + jackpot juice, zero skill. | Proof the *fantasy* of coins tumbling and cascading prints engagement. That whole audience has no skill-based option. |
| **Crokinole / Carrom / pogs (physical)** | Flick discs, knock opponents' pieces, score rings. Skill-based tabletop is having a genuine resurgence. | Almost no good digital adaptations with progression. This is your nostalgia lane and it is **wide open**. |

### Where Coin Flipper sits

You occupy a spot nobody holds: **Peglin's roguelite structure + crokinole's
skill shot + a coin-pusher's cascade fantasy.** Peglin players aim then watch;
you aim *every* flip, and the tool system (circle vs. triangle, contact-point
launch direction in `states/game/flip.lua`) is a real dexterity skill with a
strategy layer (triangle's 3-tip multi-engage is a genuinely novel input).
Chain reactions + egg splits + golden coins give you the Ballionaire "machine
goes brrr" moment *after* a skill expression, which is the best of both ends
of that axis.

### Ideas to get ahead

- **Own the knock-off shot (crokinole's soul).** In crokinole, the best play
  isn't landing your disc — it's landing yours *while* smashing another piece
  somewhere better/worse. Your chain system already launches touched coins;
  make deliberately *aiming through* a coin to reposition a second coin a
  scored, named event ("COMBO SHOT!") so mastery is legible. Touches
  `tryChainFlip` in `states/game/flip.lua` + popup in the score pool.
- **Skull coins should be a weapon, not just small.** Give the skull a
  crokinole-negative role: knocking a skull *into* a zone hurts you, knocking
  it off the board pays you. Now every scatter is a puzzle. Data lives in
  `data/flip_items.lua`; resolution in `resolveFlip`.
- **Per-item personalities are your WHAT THE GOLF card — market them.** Toast
  flops, eggs split, house coins crumble/push/flex. Every new coin type is a
  content beat, a trailer moment, and a shop item all at once. Keep the
  pipeline data-driven (`data/house_coins/`, one file per coin) so a new coin
  stays a one-file add.
- **Watch the tier-degradation feel.** Tiers only go *down* (1.0→0.25×,
  `data/coin_tiers.lua`) — that's a Cursed-to-Golf-style punishment spiral,
  the exact thing its reviews dinged. Give one recovery path (a card, a
  bullseye resets tier, or golden touch upgrades a tier) so a bad stretch is
  a comeback story instead of a death spiral. Pillar 3 says chaos, but chaos
  should swing *both* ways.

---

## 2. Balatro Point Style — the scoring formula

### What Balatro actually teaches

- **Two numbers, one multiply.** Chips × Mult. LocalThunk kept base values
  tiny and boring; *all* growth lives in mult-scaling jokers. Players can do
  the math in their head *before* the hand — that pre-computation is the
  strategy game.
- **"Set up your Rube Goldberg machine and watch it go."** (LocalThunk's own
  framing — and he cites Luck be a Landlord as the spark.) The fun is the gap
  between committing to a plan and seeing the number. Your chain reactions
  are *literally* a physical Rube Goldberg machine. You have the embodied
  version of what Balatro renders as UI.
- **Feedback is the product.** Score events layer shake/particles/sound per
  multiplier tick. The number going up must be *performed*.

### Where Coin Flipper sits

Current formula (`resolveFlip`, `states/game/flip.lua`):

```
gain = zonePoints(1/2/3) × tierMult × multiplier × chainDepthBonus × scoreMult
```

Zone values are tight (1/2/3 — correctly Balatro-flavored, the CLAUDE.md
"best pocket is not 10× the worst" line held). But that's **five factors**,
and two of them (tierMult, chainDepthBonus `{1,2,10,100}`) are invisible at
aim time. Balatro's discipline is that the score is *predictable before
commit* — right now a flip can silently score 100× or 0.25× what the player
guessed. Also the hot-streak `×29` bonus is a magic number nobody will ever
reverse-engineer at the table.

### Ideas to get ahead

- **Collapse the mental model to "POINTS × MULT."** Keep the five factors
  internally, but *present* them as two: everything multiplicative
  (tier × chain × depth × golden) rolls into one on-screen MULT that visibly
  ticks up as the chain cascades. The HUD (`states/game/render_hud.lua`)
  already has the gold multiplier badge — make it the star. Every chain hop:
  badge bumps, pitch rises. That's Balatro's dopamine loop mapped onto your
  physics.
- **Preview the floor, not the ceiling.** With trajectory preview on
  (`render_board.lua`), show the *guaranteed* score of the landing zone
  (points × current mult). Chain/depth bonuses stay a surprise on top —
  skill sets the floor (pillar 2), chaos delivers the ceiling (pillar 3).
- **Depth bonuses are your exponential axis — protect them.** `{1,2,10,100}`
  is a great curve *because* deep chains are rare and physical. Never let a
  card grant flat depth bonuses; cards should make chains *more likely*
  (fatter coins, sticky landings, extra scatter) so the big number always
  traces back to a real cascade the player watched.
- **Make thresholds scale like blinds.** 20/60/120 (`config.lua`
  `FLOOR_THRESHOLDS`) is linear-ish; Balatro's blinds scale ~1.6–2× per ante
  *because* player scoring scales multiplicatively. Once cards compound,
  floors 2–3 will be trivial. Move thresholds into the per-house board files
  (`data/boards/`) so each house has its own curve — Grandma gentle, GymBro
  steep — and tune per-house instead of globally.
- **Perform the count-up.** On floor clear, replay the score as a Balatro
  cash-out: each factor lands with a thunk (POINTS… ×MULT… ×STREAK…). The
  overlay system (`states/game/overlays.lua`) is the natural home.

---

## 3. Cookie Clicker Meta — and the Candy scarcity problem

### What the idle-game literature says

- **The loop:** time → currency → spend → time becomes more productive.
  It only stays healthy if **sinks eat as fast as sources mint**. The classic
  failure: content maxes out, the sink runs dry, currency inflates into
  meaninglessness.
- **Three sink types:** *Progression* (permanent upgrades), *Engagement*
  (boosts/refills/consumables), *Prestige* (resets and status). Most indie
  idle layers ship only the first and inflate.
- **Egg Inc's hopper insight:** production halts when the **silo fills**.
  Offline earnings are *capped by storage*, and upgrading storage is itself
  a sink. The cap is what makes checking in feel rewarding instead of
  obligatory — you come back to a full hopper, not a bigger meaningless pile.
- **Exponential cost curves** keep the time-between-purchases constant even
  as income grows — that's the pacing knob, not income itself.

### Where Coin Flipper sits — you're closer than you think

Two decisions already in the code are *exactly right* and rarer than you'd
guess:

1. **Houses don't mint Candy.** Conquered houses produce their *house coin*
   (Grandma 30s / Cat 45s / GymBro 60s, `components/coins/production.lua`)
   into an inventory. Passive income pays in **ammunition, not money**.
2. **Candy only banks through risk.** The global bank grows only on boss win
   or walk-away (`states/map.lua` comment; `lifecycle.lua` / `input.lua`).
   Candy is *earned at the table*, Vegas-style.

That is already the answer to "scarce Candy but rewarding houses" — the
danger is the unwired `components/buildings/manager.lua`, which still has
`baseIncome` = passive **Candy**/sec from the old design. **Wiring that up
as-is would undo both good decisions.** Repurpose it (below) rather than
connecting it.

### The scarcity design, concretely

- **Houses pay in coins; make the hopper finite (Egg Inc move).** Cap each
  house's uncollected coins (e.g. 5). Production halts at cap; you collect
  by *visiting the map*. Upgrades (via the repurposed
  `BuildingManager.upgrade`, spending Candy) raise cap or speed. Result:
  houses reward ownership, create a check-in rhythm, cost Candy to improve —
  a source that is simultaneously a sink. Touches `production.lua` (cap
  check), `components/coins/inventory.lua`, map row UI.
- **House coins are consumable run-boosts, not permanents.** Bringing a
  cookie/cat/protein coin into a run *spends* it (there's already a
  `states/game/coins_select.lua` — the loadout screen is the natural gate).
  Now passive income is an *engagement sink*: houses keep giving, players
  keep spending, nothing inflates.
- **Repurpose building income as Candy *discounts*, not Candy.** Instead of
  `incomeOf()` minting currency, a conquered+upgraded house gives a shop
  discount, a starting-multiplier bump, or +1 hopper cap district-wide.
  Ownership compounds power without printing money.
- **Give the shop an exponential spine.** Nerdy Kid prices
  (`states/shop.lua`) should follow the idle-game cost curve — each repeat
  purchase of the same effect ~1.15–2× the last — so late-game Candy piles
  always have something worth eating.
- **One faucet-guard: the walk-away split.** Walking away before the boss
  currently banks 100% of run candy. Consider banking ~50–75% on walk-away
  vs. 100%+bonus on boss win — pushes the risk decision toward the boss
  fight (your best content) and throttles the safest faucet. Touches
  `input.lua` "decline_boss" + `overlays.lua` copy.
- **Later: prestige.** When the neighborhood is fully conquered, a
  Cookie-Clicker ascension ("move to a new neighborhood / start of the
  road-to-space in the README") resets houses for a permanent global perk.
  Don't build it now; just don't paint the save format
  (`BuildingManager.getSaveData`) into a corner — keep a version field.

### The pillar check

Scarce Candy is what makes pillar 2 (strategy) exist in the meta: if Candy
is abundant, shop choices are fake. Houses paying in coins keeps pillar 1
alive — your *stuff* is pogs and marbles in a shoebox, not a bank balance.

---

## 4. Map Expansion & Conquering

### The market

| Game | The loop | The lesson |
|------|----------|------------|
| **Bloons Monkey City** — your closest structural comp | Map of tiles; each tile is a TD minigame; captured tiles yield income/XP and unlock content; tile terrain modifies the fight. | Conquest works when each tile is (a) a *modified* version of the core game, (b) a visible income asset afterward, and (c) difficulty-legible before you commit (its dot rating). BMC sustained years of retention on exactly your skeleton. |
| **Cult of the Lamb** | Run ↔ base. Neither side demands full attention; you return from a run to *decisions*, not chores; you leave with a goal. | The map must give you something to *do* for 60–90 seconds between runs (collect, upgrade, choose), and a *reason* to pick the next house beyond "it's next." Also: don't punish absence — their forgiving base is why lapsed players return. Your offline catch-up in `Production.update()` already honors this. |
| **Slay the Spire / Peglin maps** | Branching route choice as strategy. | Route *choice* is strategy; your current map is sequential (Grandma→Cat→GymBro, `isUnlocked` in `states/map.lua`). Fine for 3 houses, a liability at 10. |
| **Kingdom Two Crowns / Moonlighter** | Territory/shop that visibly grows and can be threatened. | Owned turf you can *see* improve is the retention hook; light threat (not full loss) creates protective attachment. |

### Where Coin Flipper sits

The cul-de-sac + "MY TURF" panel + per-house boss + house-specific boards
(`data/boards/cat_floor1.lua` etc.) is a miniature Bloons Monkey City with a
much more charming fantasy — *conquering the neighborhood as a kid* is an
instantly legible power trip nobody is doing. The per-house coin drop
(cookie/cat/protein) already makes conquest feel like *loot*, which most
conquest metas miss.

### Ideas to get ahead

- **Branch at the second ring.** Keep the cul-de-sac linear (tutorial), then
  open 2–3 unlock paths per district so route choice becomes strategy
  (which house's coin/discount do I want first?). `houses` is already a
  data table in `states/map.lua`; move it to `data/` with an
  `unlockRequires` field and the map code stays dumb.
- **Steal BMC's difficulty dots.** Show 1–5 candy icons on each locked house
  so committing to a run is an informed bet (pillar 2). One field in the
  house data + a strip in the house draw call.
- **Terrain = boards (you already built this).** BMC's tile-terrain trick is
  your per-house board files — Grandma's table vs. GymBro floors. Push
  further per district: a house whose board is tilted, one with a moving
  target, one where skulls outnumber food. Each new `data/boards/` file is
  content; keep the pattern data-driven.
- **Make turf visibly *alive*.** Conquered houses should animate on the map:
  smoke from Grandma's chimney, the production-progress ring filling
  (`Production.getProgress` already returns 0–1 — draw it), the house sprite
  swapping to a "yours" variant with your flag/chalk graffiti. The map is
  currently the least juicy screen and it's the one players return to most.
- **Light reconquest, never loss.** A rare "the Cat took its house back!"
  event that *pauses production* until you replay one floor (not the boss)
  adds Kingdom-style protective attachment without roguelite cruelty.
  Gate it behind the full cul-de-sac so early game stays pure conquest.
- **A daily-ish jackpot visit.** The GDD's special-Marble jackpot maps
  perfectly to a map event: a glinting coin appears somewhere on the turf
  once per session; tapping it grants a house coin or small Candy. Cookie
  Clicker's golden cookie is the single most copied retention mechanic in
  the genre because it works — and on a *neighborhood map* it reads as
  "found a quarter on the sidewalk," which is pillar 1 in one image.

---

## Priority shortlist

If only five things get built from this doc:

1. **Roll the score display into POINTS × one visible MULT** with per-hop
   badge bumps (§2) — biggest juice-per-effort win in the game.
2. **Finite hoppers on house production + collect-on-visit** (§3) — solves
   the Candy scarcity/reward tension with one mechanic.
3. **House coins consumed as run loadout** via `coins_select` (§3) — turns
   passive income into an engagement sink permanently.
4. **Combo-shot scoring for deliberate knock-ons** (§1) — makes the skill
   ceiling legible and names your signature move.
5. **Production progress rings + conquered-house animation on the map** (§4)
   — cheapest possible "my turf is alive" retention hook.

And one thing **not** to build: do not wire
`BuildingManager.totalIncome()`-style passive Candy into the bank. The
economy's integrity depends on Candy staying table-earned.

---

## Sources

- Rogueliker — [Balatro interview with LocalThunk](https://rogueliker.com/balatro-interview/)
- LocalThunk — [The Balatro Timeline](https://localthunk.com/blog/balatro-timeline-3aarh)
- Blake Crosley — [Balatro: Juicy Feedback in a Poker Roguelike](https://blakecrosley.com/guides/design/balatro)
- GMTK — [Balatro's "Cursed" Design Problem](https://gmtk.substack.com/p/balatros-cursed-design-problem)
- Screen Rant — [Ballionaire review](https://screenrant.com/ballionaire-game-review-pc/)
- Kotaku — [Cursed to Golf review](https://kotaku.com/cursed-to-golf-review-switch-ps4-xbox-pc-1849456188)
- DEV — [Idle Game Economy Design: What Your Currency Sinks Actually Eat](https://dev.to/sam_novak_574b07811e18495/idle-game-economy-design-what-your-currency-sinks-actually-eat-1non)
- Eric Guan — [Idle Game Design Principles](https://ericguan.substack.com/p/idle-game-design-principles)
- Game Developer — [The Math of Idle Games, Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii)
- PocketGamer.biz — [Why Egg, Inc is the gold standard for idle monetization](https://www.pocketgamer.biz/egg-inc-idle-games-gold-standard/)
- Bloons Wiki — [Bloons Monkey City tiles](https://bloons.fandom.com/wiki/Tiles)
- Mega Cat Studios — [Roguelike Meta Series: Cult of the Lamb](https://megacatstudios.com/blogs/game-culture/the-roguelike-meta-series-cult-of-the-lamb-part-ii)
- Unity — [The recipe behind Cult of the Lamb](https://unity.com/blog/games/recipe-behind-smash-hit-cult-of-the-lamb)
- BGG — [Crokinole vs other flicking games](https://boardgamegeek.com/thread/2915904/crokinole-vs-other-flicking-games-catacombs-pitch)
