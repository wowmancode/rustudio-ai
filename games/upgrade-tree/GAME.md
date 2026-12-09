# Upgrade Tree

A very small idle game. Players earn Points over time and spend them by
stepping on upgrade pads on the ground. The only on-screen UI is a Points
counter at the top of the screen (also a `Points` leaderstat; the player list
is hidden on phones, so the counter is what mobile players see). Pad names
and prices are painted on the pads.

## How it plays

- Every player earns **1 point a second**.
- Four pads are laid out as a tree in front of the spawn, joined by lines:

  | Pad       | Cost | Effect      | Needs            |
  |-----------|------|-------------|------------------|
  | Boost     | 10   | +1 / sec    | –                |
  | Grind     | 40   | +2 / sec    | Boost            |
  | Booster   | 60   | x1.5        | Boost            |
  | Overdrive | 250  | x2          | Grind + Booster  |

  Rate = floor((1 + adds) × mults), so everything bought = (1+1+2)×1.5×2 = 12/s.
- Step on a pad to buy it. It works only if it's unlocked and you can afford it;
  each pad can be bought once.
- Pad colours are per player: grey = locked, orange = unlocked but too
  expensive, green = buy now, blue = owned.

## Files

- `UpgradeTree.rbxlx`: ready-to-open place file with all three scripts.
- `default.project.json`: Rojo project.
- `src/shared/Upgrades.luau` → ReplicatedStorage.Shared.Upgrades: the tree
  (costs, effects, prerequisites, pad positions) and the rate formula.
- `src/server/UpgradeTree.server.luau` → ServerScriptService: leaderstats,
  income loop, builds the pads and handles buying. Uses the place's
  `Baseplate` (makes one and a SpawnLocation if missing).
- `src/client/ButtonColors.client.luau` → StarterPlayerScripts: pad colours.
- `src/client/PointsDisplay.client.luau` → StarterPlayerScripts: the
  on-screen Points counter.

## Left to build / ideas

- Save Points and upgrades with DataStoreService (everything resets on rejoin).
- A sound or particle burst when a pad is bought.
- More tiers, or repeatable pads with rising costs.
- A rebirth/reset once the whole tree is owned.
