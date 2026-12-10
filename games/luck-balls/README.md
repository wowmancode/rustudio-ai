# Luck Balls

Balls fall from the sky every 1–2 seconds. Touch or tap one to collect it.
Eight rarity tiers, from Common (1/2) to Secret (1/25000). Rarer balls get
fancier patterns, VFX and sounds, and announce themselves to everyone.

## Layout

| Path | Becomes | What it does |
| --- | --- | --- |
| `src/shared/LuckConfig.luau` | `ReplicatedStorage.LuckConfig` | **All settings**: tiers, chances, colours, sizes, patterns, VFX levels, sounds, announcement size/time, spawn rate, area, lifetime |
| `ReplicatedStorage.LuckRemotes` | (in `default.project.json`) | `BallSpawned`, `BallCollected` RemoteEvents, `GetCounts` RemoteFunction |
| `src/server/BallBuilder.luau` | `ServerScriptService.BallBuilder` | Builds each ball's pattern + VFX from Parts; landing shockwave; collect burst |
| `src/server/BallSpawner.server.luau` | `ServerScriptService.BallSpawner` | Spawn loop, landing, touch/tap collection, 30 s despawn, per-player counts, `leaderstats.Balls` |
| `src/client/LuckClient.client.luau` | `StarterPlayerScripts.LuckClient` | Announcements, spawn/collect sounds, "+1 Tier" popup, Index window |

## Tiers

| Tier | Chance | Pattern | VFX level |
| --- | --- | --- | --- |
| Common | 1/2 | random material (Marble, Granite, Brick, Wood, Fabric, Slate…) | 0 |
| Uncommon | 1/5 | random material (DiamondPlate, Cobblestone, Ice, Foil…) | 0 |
| Rare | 1/25 | three neon stripes | 1: glow + trail |
| Epic | 1/100 | glossy glass with neon spots | 2: + sparkles |
| Legendary | 1/500 | gold foil wrapped in three crossing bands | 3: + spinning ring + Highlight |
| Mythic | 1/1000 | dark core in a colour-shifting neon shell | 4: + Beams + pulsing |
| Divine | 1/5000 | gold neon heart, glass shell, golden rays, halo | 5: + shockwave on land, burst on collect |
| Secret | 1/25000 | void core in a rainbow force-field, orbiting moons | 5 (plus rainbow cycling) |

Rolling checks the rarest tier first, then the next, and so on; Common is the
fallback, so its real share is a little above 1/2.

To test rare tiers quickly, temporarily lower their `Chance` in `LuckConfig`.

## Build

```sh
rojo build default.project.json -o luck-balls.rbxlx
```
