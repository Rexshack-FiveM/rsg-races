# rsg-races: documentation

## Routes
| No. | Id | Name | Kind | Laps | Length | Checkpoints |
|---|---|---|---|---|---|---|
| 1 | `south` | South Los Santos | Street (circuit) | 2 | 2.3 km | 18 |
| 2 | `city` | City Circuit | Street (circuit) | 1 | 8.0 km | 60 |
| 3 | `airport` | Airport | Street (circuit) | 2 | 3.7 km | 30 |
| 4 | `freeway` | Freeway | Street (circuit) | 2 | 2.4 km | 24 |
| 5 | `canals` | Vespucci Canals | Street (circuit) | 2 | 3.0 km | 25 |
| 6 | `eastcoast` | East Coast | Sea | - | 2.0 km | 19 |
| 7 | `northeast` | North East Coast | Sea | - | 2.8 km | 29 |
| 8 | `alamo` | Alamo Sea | Sea | - | 2.2 km | 14 |
| 9 | `docks` | Los Santos Docks | Sea | - | 2.5 km | 25 |
| 10 | `canyon` | Canyon Cliffs | Off-road | - | 2.2 km | 24 |
| 11 | `ridge` | Ridge Run | Off-road | - | 1.5 km | 16 |
| 12 | `valley` | Valley Trail | Off-road | - | 1.9 km | 22 |
| 13 | `lakeside` | Lakeside Splash | Off-road | - | 2.2 km | 23 |
| 14 | `eco` | Eco Friendly | Off-road | - | 2.9 km | 32 |
| 15 | `mine` | Mineward Spiral | Off-road | - | 1.9 km | 32 |
| 16 | `beachride` | Vespucci Beach | Bicycle | - | 1.2 km | 15 |
| 17 | `sandyride` | Sandy Shores | Bicycle | - | 1.3 km | 14 |
| 18 | `longride` | Alamo Sea to Vinewood | Bicycle | - | 17.9 km | 78 |
| 19 | `vinewooddrop` | East Vinewood | Skydive | - | 0.9 km | 4 |
| 20 | `windfarm` | Wind Farm | Skydive | - | 1.2 km | 5 |
| 21 | `ratondrop` | Raton Canyon | Skydive | - | 2.4 km | 8 |
| 22 | `grapeseed` | Grapeseed | Skydive | - | 2.9 km | 10 |
| 23 | `landact` | Land Act Reservoir | Skydive | - | 3.2 km | 11 |

Length is measured in straight lines between the checkpoints, for one lap. The `id` is stored in the database, so keep it when you change a route.

All checkpoints come from the game: street and sea races from `mission_race.c`, off-road races from `offroad_races.c`, the bicycle routes are the cycling parts of the triathlons (`triathlonsp.c`), and the skydives are the base jumps (`bj.c`). The starting places come from there too, with two exceptions that are **estimates**: the eight bicycle places on each bicycle route (rows behind the point where the game's cyclists set off), and the row in which skydivers wait (6 m apart, 15 m above the game's jump point). Some route names were made up.

## Configuration (`shared/config.lua`)
| Setting | What it does |
|---|---|
| `Kinds` | For each kind: allowed vehicles, the vehicle lent for free (`lend`), size of a checkpoint, top speed for the cheat check, time limit, whether it is illegal, icon |
| `MaxFee`, `DefaultFee`, `PayWith` | Entry fee up to $5,000, cash. `MaxFee = 0` turns fees off |
| `Prizes` | Percent for each place, by number of racers who paid. A place nobody reached goes to the winner |
| `StartMinutes`, `HostCooldown`, `StartRange`, `Announce`, `RemindSeconds` | Setting up a race |
| `Countdown`, `EndAfter`, `ExtraSeconds`, `MissSeconds`, `Slack`, `KeepMinutes` | During and after a race |
| `Police` | Chance (70%), number of alerts (3) and seconds between them (45) |
| `Reputation` | Points for finishing an illegal race of two or more: +1 `street`, -1 `citizen` |
| `BoardSize`, `PanelPosition`, `Commands`, `Ace`, `AdminCommand`, `TestVehicles`, `Log...` | Display, commands and log |

## Security
- A player's game only reports "I am through checkpoint 5". The server checks the order, the position, the vehicle and whether that is possible in the time. Too fast means out of the race and `race_speed` points in rsg-anticheat.
- Times are measured by the server. Fees, prizes, places and leaderboards are never sent by a player.
- Players who are dead, cuffed, in jail or in another routing bucket cannot race.
- Skydivers fall faster than rsg-anticheat allows on foot, so the movement check is paused for them during the race.
- Whoever leaves the server after finishing gets no prize; the id may already belong to somebody else.

## Money
Fees are taken as `transfer:race`, prizes paid as `transfer:race`, and fees paid back as `transfer:race_back`. No money is made or lost, so the automatic balance of rsg-economy does not count it.

## Table
`rsg_races_records`: the best time of each character for a route and number of laps, with the vehicle.

## Exports
- Server: `exports['rsg-races']:IsRacing(src)` is true while the player is in a race that has begun.
- Client: `exports['rsg-races']:Open()` opens the page (used by the phone).

## To check in game
Nothing has been tested in game. `/raceadmin start <route>` is the quickest way.
1. Every route: is each checkpoint reachable, and is the marker at a good height (on water too)?
2. The grid: cars stand on the road facing the right way; bicycles are not inside something.
3. Lent jet skis and bicycles: do you sit on them before the countdown ends?
4. Skydives: the jump, the parachute, the rings (big enough?) and the landing target. Afterwards the parachute is gone.
5. Meeting places of the skydives on the ground.
6. The countdown sounds, the route on the map in street races, and the police alerts.
7. A race with two or more players: places, prizes and results.

## Discord log
Channel `races` (`set rsg_webhook_races`). Events: `hosted` (off by default), results, `record`, `admin`. Switches: `Config.LogHosted`, `LogResults`, `LogRecords`, `LogAdmin`.

## 1.0.1: fixes
- The page keeps the keyboard where it was, and no longer swallows a click, when it refreshes itself every 3 seconds.
- Less work for the game while standing near a start.

## 1.0.2: fix
Messages at the bottom of the page stay for 3.5 seconds instead of disappearing at once.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
