# rsg-cartheft documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
Cars stolen to order. The server makes the lists, creates the car, unlocks it, checks where it is and pays. The client shows the buyer, the map, the panel and the lock.

## Requirements
rsg-core 2.13.4 or newer (Discord channel `cartheft`) and rsg-inventory (item `lockpick`). Optional: rsg-target (without it prompts and the E key are used), rsg-economy, rsg-fuel, rsg-reputation.

## The list
Every character has their own list (`Config.List`, one entry for each car). It stays the same until an order is taken or it is `ListMinutes` old, so opening it again gives no other cars. Two kinds of car (`Config.Kinds`): `standard` (40 models, 50 places) and `premium` (60 models, 50 places). `level` is the level needed in the reputation track `street`; without rsg-reputation nothing is needed.

## An order
| Stage | What happens |
|---|---|
| `find` | A circle on the map with the car somewhere in it. The car is made when the player is within `SpawnDistance`. It is locked |
| `drive` | The lock was picked. The car has to be hotwired, as in the game, and brought to the garage |

- Parked traffic on the place is removed. If a player's or a script's vehicle stands there, the car moves to another place and the circle changes.
- One order at a time, `OrderMinutes` to finish it, and `PlayerCooldown` minutes from taking one order to the next.
- The order ends when the player is knocked out, leaves, runs out of time, or when the car is a wreck or gone. The buyer also takes an order back.
- A friend may drive. Whoever has the order has to sit in the car when it is handed in.
- A car that is left behind is removed when nobody is near, or after 10 minutes when nobody drives it.

## The lock
`Config.Pick`. `pins` in `Config.Kinds` is the number of pins. Every miss breaks one lockpick and sets off the alarm with a chance of `alarm` percent. Success keeps the lockpick. The bar is drawn by the game, so no page takes the mouse and push-to-talk works.

## Pay
A random amount from the kind, plus `PerKm` for the straight distance between the car and the garage, times rsg-economy's fare multiplier. It is on the list before the order is taken. The condition is the average of engine and body health; a complete wreck loses `DamageLoss` percent, and less damage loses less in proportion. Ledger reason: `crime:cartheft`.

## Configuration
`shared/config.lua`:
| Option | Purpose |
|---|---|
| `Garage` | Where cars are handed in (`drop`, `radius`), where the buyer stands, their model and the blip |
| `UseTarget`, `Distance` | Talking to the buyer |
| `ListMinutes`, `List`, `Kinds` | The list, and pay, level, pins and police chance for each kind |
| `PerKm`, `DamageLoss`, `PayTo` | The pay |
| `OrderMinutes`, `PlayerCooldown`, `MinPolice`, `BlockedJobs` | Who gets orders, and how often |
| `AreaRadius`, `SpotDistance`, `SpawnDistance` | Finding the car |
| `Pick`, `AlarmSeconds` | The lock and the alarm |
| `Police` | Job, blip, and how long and how often the car's place is sent |
| `Reputation` | Points per track, negative to take them, or `false`. Needs rsg-reputation 1.2.10 for the text |
| `ImageUrl` | Car pictures, `false` for none |
| `PanelPosition` | `right`, `left`, `top-left` or `top` |
| `Ace`, `TestCommand` | Staff command and its permission |
| `LogTaken`, `LogPaid`, `LogLost`, `LogAdmin` | Discord log switches |

`shared/locations.lua` holds the models and places for each kind. Models can be added or taken out.

## Commands
`/cartheft <car 1-100> [place 1-50]` (`Config.TestCommand`, permission `Config.Ace`): replaces your order with that car, clears your cooldown and marks the place. Without a place, a random one.

## Exports
Server: `HasOrder(src)`, `IsOrderedCar(entity)` (true for a car made for an order that is still open).

## Database
None. Nothing to import. Lists, orders and cooldowns are not kept after a restart.

## Security
- Only the entity that the server made for the order is accepted, so a player's own car, a dealership car or traffic of the same model is refused.
- Distance, routing bucket, job, cooldown, level and being alive are checked on the server.
- The client only gets the circle, not the exact place, until the car exists.
- The game with the pins runs on the client. The server checks that the player is at the car with a lockpick and that opening it did not go faster than 0.3 seconds a pin. A cheat could open the lock without a miss, which saves lockpicks and avoids the alarm.
- The order is closed before it is paid. Bringing the car faster than 70 m/s in a straight line is refused and reported to rsg-anticheat as `cartheft_delivery`.

## Notes
- Check in game: where the buyer stands and faces, whether there is room in front of the garage, whether the cars stand well on their places, the lock animation, the alarm and the hotwiring.
- The buyer is a local character in each player's game.
- Languages: en, de, el, es, fr, ja, nl, pl, pt-br, ro.

## Discord log
Uses the shared webhook system of rsg-core, channel `cartheft`. Set `set rsg_webhook_cartheft "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Events: `taken`, `paid`, `lost`, `admin` (`Config.LogTaken`, `LogPaid`, `LogLost`, `LogAdmin`). Use `/webhooktest cartheft` to check it.

## 1.0.1: number plate recognition
With rsg-anpr running, a car that was reported to the police is on their watch list for 20 minutes (`Config.Police.anpr`), or until it is handed in. Cameras along the roads and patrol cars recognise its plate. Avoid the cameras: they stand next to main roads.

## Support
https://buymeacoffee.com/rexshack · https://rexshack.tebex.store
