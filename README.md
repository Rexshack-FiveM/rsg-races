# rsg-races
Races for the RSG FiveM framework (GTA V Enhanced): street, sea and off-road races, bicycle time trials and skydives through rings, with entry fees, prizes and leaderboards. 23 routes, taken from the game's own races.

## How it works
1. Open the page at a start (icons on the map), with the **Races** app on the phone, or with `/races`.
2. Pick a route and set up a race: laps, entry fee and when it starts. Everybody online gets a message (officers on duty do not hear about street races).
3. Others join from the page. Be at the start when the time is up; the host can also start earlier. The fee is taken when the race begins, not when you join.
4. After the countdown, go through the checkpoints in order. The panel shows place, checkpoint, lap and time.
5. The entry fees are the prize. Two racers: the winner takes all. Three: 70/30. Four or more: 60/30/10. When nobody finishes, everybody gets the fee back.

Or race the clock alone at the start: no fee, no police, and the time counts for the leaderboard.

- **Street races** are illegal. With two or more racers there is a 70% chance that the police are called, with up to three alerts that show where the leader is. Officers on duty cannot take part.
- **Sea races, off-road races, bicycles and skydives** are legal.
- **Vehicles:** bring your own car or motorcycle to street and off-road races. A jet ski or a racing bicycle is lent for free when you have none.
- **Skydives:** you get a parachute and are taken to the jump. Every ring you miss adds 10 seconds. The race ends when you land on the target.
- `/leaverace` gives up. The fee is lost then.

## Install
1. Put `rsg-races` in `resources` and add `ensure rsg-races` after `rsg-smuggling` in server.cfg. The table is made automatically; `sql/rsg-races.sql` can be imported by hand.
2. Needs rsg-core and oxmysql.
3. Optional: rsg-phone 1.17.0 (app), rsg-target, rsg-police, rsg-reputation 1.3.8, rsg-anticheat, rsg-fuel, rsg-chat 1.2.9.

All fees, prizes, times and police rules are in `shared/config.lua`, the routes in `shared/routes.lua`.

## Test
Staff (`rsg.admin`): `/raceadmin start 1` starts a route (1 to 23, or its id) alone, from anywhere, with a vehicle lent when you have none. These times do not count. `/raceadmin stop` ends all races and pays the fees back. `/raceadmin clear 1` empties a leaderboard.

Nothing has been tested in game yet. See "To check in game" in DOCS.md.

## Discord log
Channel `races`: `set rsg_webhook_races "https://discord.com/api/webhooks/..."` in server.cfg (or the default `set rsg_webhook`). Logged: results of races with an entry fee, new records and the staff command, and races that were set up when `Config.LogHosted` is on (`Config.LogHosted`, `LogResults`, `LogRecords`, `LogAdmin`).

## 1.0.1: fixes
- The page keeps the keyboard where it was, and no longer swallows a click, when it refreshes itself every 3 seconds.
- Less work for the game while standing near a start.

## 1.0.2: fix
Messages at the bottom of the page stay for 3.5 seconds instead of disappearing at once.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
