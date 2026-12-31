# rsg-cartheft

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

Car theft to order. A buyer at the docks wants certain cars: find one, pick its lock and bring it in without a scratch. The 100 cars, the 100 places they are parked at and the garage come from GTA Online.

1. **Get lockpicks.** YouTool sells them for $10, and the workbench makes them from scrap metal.
2. **Talk to the buyer** at the import and export garage at the docks (marked on the map). They have three cars on their list, each with what it pays and where it was seen. Take one.
3. **Find the car.** A circle on the map shows the area. The panel shows the make, the model and the plate. The car itself is marked when you are within 25 metres.
4. **Pick the lock.** A marker runs along a bar: press `E` while it is in the light part, once for each pin. A miss breaks the lockpick and can set off the alarm. `X` stops.
5. **Drive it to the garage** and press `E`. You are paid for the condition of the car.

An ordinary car pays $250 to $400, a premium one $450 to $700, plus $30 for every kilometre between the car and the garage. A damaged car pays less, down to half. Premium cars need Street level 1 (rsg-reputation).

**Cars that belong to players are never wanted.** Only the car that was put there for your order counts, not another one of the same model.

## Install
1. Requires rsg-core 2.13.4 or newer (Discord channel) and rsg-inventory (the item `lockpick`, which it already has). rsg-target, rsg-economy, rsg-fuel and rsg-reputation (1.2.10 adds the text) are used when they run.
2. Add `ensure rsg-cartheft` to server.cfg after rsg-core and rsg-inventory.
3. No tables and no new items.

Settings: `shared/config.lua`. The cars and places are in `shared/locations.lua`. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

To try it: `/cartheft 41 5` (car 1 to 100, place 1 to 50, permission `rsg.admin`) gives you that order, clears your cooldown and marks the car. Cars 1 to 40 are ordinary, 41 to 100 premium. `/giveitem <your id> lockpick 5` gives you lockpicks.

See DOCS.md for details.

## Police and reputation
- **Police alert:** when a car alarm goes off, or somebody sees the theft (half of the time for ordinary cars, always for premium ones), everybody working as police gets the car, the plate and the area, and sees the car on their map for 2 minutes.
- Whoever is working as police or medic gets no orders.
- **Reputation:** a car handed in gives 3 Street points and takes 3 Citizen points, when rsg-reputation is running. Change it with `Config.Reputation`, or set it to `false`.

## Discord log
Uses the shared webhook system of rsg-core, channel `cartheft`. Set `set rsg_webhook_cartheft "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: cars handed in with the pay (`Config.LogPaid`), the staff command (`Config.LogAdmin`) and, off by default, orders taken (`Config.LogTaken`) and orders that failed (`Config.LogLost`).

## 1.0.1: number plate recognition
With rsg-anpr running, a car that was reported to the police is on their watch list for 20 minutes (`Config.Police.anpr`), or until it is handed in. Cameras along the roads and patrol cars recognise its plate. Avoid the cameras: they stand next to main roads.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
