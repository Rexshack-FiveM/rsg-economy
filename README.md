# rsg-economy
Economy for the whole RSG FiveM framework (GTA V Enhanced): prices, taxes, fees, payroll, a treasury and a money ledger. Everything is server side and can be changed live from the rsg-admin Economy tab.

## Features
- **Prices**: one global multiplier plus a multiplier each for shops, taxi fares and services. Item demand raises the price of items that sell a lot and falls back over time.
- **Sales tax**: included in shop and service prices. The tax part goes to the treasury.
- **Fees**: percentage fee (with a minimum and maximum) on phone transfers and optionally on bank withdrawals. Fees go to the treasury.
- **Payroll**: every 15 minutes online characters are paid by job and grade, minus income tax. Mode `printed` creates the wage money (only the tax goes to the treasury); mode `treasury` pays wages from the treasury.
- **Treasury**: a balance kept in the database; admins can add or remove money.
- **Ledger**: every money change with its reason and resource, so you can see how much money was created and removed. Kept for 30 days.
- **Statistics**: graphs in the rsg-admin Economy tab (money created and removed, money in circulation, treasury over time). A snapshot is saved every 15 minutes and kept for 90 days (`Config.History`).
- **Balance check**: every hour it compares the money created with the money removed over the last 24 hours and warns on Discord when it is out of balance, or when one character earns unusually fast (`Config.Watch`). It never changes prices or pay by itself.
- **Automatic balance**: once a day it looks at the last 7 days and suggests one change of 2% to the pay furthest from its target, or to shop prices. Never more than 20% from what you set, and it waits until there is enough play to judge. It starts in suggest mode: staff approve every change in rsg-admin > Economy, and can switch to automatic, lock, undo or turn it off (`Config.Auto`).
- 10 languages: en, de, el, es, fr, ja, nl, pl, pt-br, ro.

## Install
1. Put `rsg-economy` in `resources` and add `ensure rsg-economy` after `rsg-core` in server.cfg. Tables are created automatically; `sql/rsg-economy.sql` can be imported by hand.
2. Other resources use it through `@rsg-core/shared/economy.lua` and keep working when rsg-economy is not started.
3. Defaults that change gameplay: 5% sales tax inside shop and service prices, 1% phone transfer fee, 10% income tax on wages and wage payments. Change them in `shared/config.lua` or live in the admin panel.

## Commands
`/economy` (ACE `rsg.admin`, or the console) shows the treasury, multiplier and taxes.

## Discord log
Uses the shared webhook system of rsg-core, channel `economy`. Set `set rsg_webhook_economy "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Logged: setting changes, treasury changes (`Config.LogTreasury`) every payday (`Config.LogPayroll`) and the warnings of the balance check (`Config.Watch`).

## 1.2.20: job ranks
Wages for the new ranks of `taxi`, `pizza`, `tow`, `salvage`, `garbage` and `mechanic`: 25, 35 and 50. rsg-jobcentre reads the treasury to decide how many positions each job has; it does not take money from it.

## 1.4.7: garages
Documentation only. rsg-garages uses the service multiplier and tax: `service:garage` (taking a car out) and `service:impound` (the impound lot). A car that could not be made is paid back as `refund:garage` or `refund:impound`. Without rsg-garages the dealership still charges `shop:dealership` for a lost car.

## 1.4.8: security cameras
Documentation only. Repairing a private camera of rsg-cctv is `service:cctv_repair` (service multiplier and tax). The camera itself is sold by YouTool (`shop:tools`).

## 1.7.10: vending machines
Documentation only. rsg-vending sells drinks and snacks as `shop:vending`, with the shop price, demand and sales tax, given back as `refund:vending`. It pays nothing to players, so it is not in the automatic balance.

## 1.7.11: storage units
The stored money in the panel includes the bids of rsg-storage. Rent of a unit is `service:storage` (service price and tax). Bids are `transfer:storage_bid` and `transfer:storage_back`, both neutral; the winning bid leaves the economy as `service:storage_auction`. It pays nothing to players, so it is not in the automatic balance.


## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## Notifications (1.2.0)
Messages to the player now use rsg-core's notification system (needs rsg-core 2.11.0 or newer): each one has a type (info, success, warning or error) and, where it helps, an icon, and players can review them with `/notifications` or silence the quiet ones with `/dnd`. No settings or behaviour changed.

## 1.2.1: taxi driver wage
Added a wage for the job `taxi` to `Config.Payroll.Wages`. Fares and tips from rsg-taxi appear in the ledger as `job:taxi`.

## 1.2.2: pizza rider wage
Added a wage for the job `pizza` to `Config.Payroll.Wages`. Deliveries, tips and bonuses from rsg-pizza use the fare multiplier and appear in the ledger as `job:pizza`.

## 1.2.3: tow truck driver wage
Added a wage for the job `tow` to `Config.Payroll.Wages`. Pay and bonuses from rsg-tow use the fare multiplier and appear in the ledger as `job:tow`.

## 1.2.4: player owned businesses
Documentation only. Money from rsg-business appears in the ledger as `shop:business` (bought), `service:business_upgrade`, `business:bar` (earnings taken from the safe), `job:bar` (pay for a supply run) and `refund:business` (sold back). The price of a bar follows the shop multiplier and tax, its income the fare multiplier.

## 1.2.5: salvage diver wage
Added a wage for the job `salvage` to `Config.Payroll.Wages`. Pay from rsg-salvage uses the fare multiplier and appears in the ledger as `job:salvage`.

## 1.2.6: stash house raids
Documentation only. Money from rsg-stashhouse uses the fare multiplier and appears in the ledger as `crime:stashhouse`.

## 1.2.7: medic job
Documentation only. Pay from rsg-medic uses the fare multiplier and appears in the ledger as `job:medic`. The wage stays under `ambulance` in `Config.Payroll.Wages`.

## 1.2.8: garbage collector wage
Added a wage for the job `garbage` to `Config.Payroll.Wages`. Pay from rsg-garbage uses the fare multiplier and appears in the ledger as `job:garbage` (rounds, achievements and prizes) and `job:garbage_scrap` (finds sold).

## 1.2.9: store robberies
Documentation only. Money from rsg-storerobbery uses the fare multiplier and appears in the ledger as `crime:storerobbery`.

## 1.2.10: street dealers
Documentation only. Money from rsg-streetdealer uses the fare multiplier and appears in the ledger as `crime:streetdealer`.

## 1.2.11: security vans
Documentation only. Money from rsg-securityvan uses the fare multiplier and appears in the ledger as `crime:securityvan`. Sticky bombs are sold with the shop multiplier.

## 1.2.12: car theft to order
Documentation only. Money from rsg-cartheft uses the fare multiplier and appears in the ledger as `crime:cartheft`.

## 1.2.13: drinks and tips
Documentation only. In rsg-business, guests pay `service:bar_drink` (drinks, with the service multiplier and tax) and `service:club_tip` (money thrown on stage). The owner's part is counted again as `business:bar` when it is taken from the safe.

## 1.2.14: casino heist
Documentation only. Money from rsg-casinoheist uses the fare multiplier and appears in the ledger as `crime:casinoheist`, and what the crew pays for the plan as `crime:casinoheist_plan`.

## 1.2.15: jewel store heist
Documentation only. Money from rsg-jewelheist uses the fare multiplier and appears in the ledger as `crime:jewelheist`.

## 1.2.16: Paleto Bay bank heist
Documentation only. Money from rsg-paletoheist uses the fare multiplier and appears in the ledger as `crime:paletoheist`.

## 1.2.17: car customs
Documentation only. Money from rsg-customs uses the service multiplier and tax and appears in the ledger as `service:customs`, `service:repair`, `service:carwash` and `refund:customs`.

## 1.2.18: mechanic job
Wage for the `mechanic` job (`Config.Payroll.Wages`, 25). What customers pay in rsg-mechanic uses the service multiplier and tax and appears in the ledger as `service:repair`. What mechanics earn appears as `job:mechanic`; breakdowns and workshop cars use the fare multiplier.

## 1.2.19: police job
Documentation only. Pay from rsg-police uses the fare multiplier and appears in the ledger as `job:police`. Fines use the fare multiplier too, appear as `fine:police` and go to the treasury. The wage stays under `police` in `Config.Payroll.Wages`.

## 1.2.21: housing and estate agents
Wages for the `realestate` job: 25, 35 and 50. In the ledger: homes bought from the agency are `shop:housing` (shop multiplier and tax), rent is `service:rent` (service multiplier and tax), homes sold back are `sale:housing`, and what estate agents earn is `job:realestate`. Sales between players and the commission on them (`transfer:housing`, `transfer:commission`) only move money and are not counted.

## 1.2.22: drug labs
Documentation only. rsg-drugs uses the shop multiplier for labs and supplies (`shop:druglab`, `shop:druglab_supplies`), the service multiplier for upgrades (`service:druglab_upgrade`) and the fare multiplier for the pay of a raid (`job:police`). Money for a lab that is sold back is `refund:druglab`.

## 1.2.23: nightclubs
Documentation only. Money from rsg-nightclubs appears in the ledger as `shop:nightclub` (bought), `service:nightclub_upgrade` (upgrades and looks), `service:nightclub_entry` and `service:nightclub_drink` (what guests pay), `business:nightclub` (taken from the safe), `job:nightclub` (pay for posters) and `refund:nightclub` (sold back). Buying follows the shop multiplier and tax, looks, upgrades and drinks the service multiplier and tax, and the income the fare multiplier.

## 1.2.25: hunting
Documentation only. In rsg-hunting the catch uses the fare multiplier (`job:hunting`), the shop at the camp the shop multiplier and tax (`shop:hunting`), and the licence the service multiplier and tax (`service:hunting_licence`).

## 1.4.1: chop shop
Money from rsg-chopshop uses the fare multiplier and appears in the ledger as `crime:chopshop`. It is in the automatic balance (`Config.Auto.Sources`).

## 1.4.2: weapons plant
Documentation only. rsg-weaponplant uses `shop:weaponplant` (buying the plant, and state supplies at the desks), `service:weaponplant_upgrade`, `service:weapon_licence`, `shop:weaponplant_materials`, `fee:armory` (officers), `business:weaponplant` (export) and `business:weaponplant_police` (paid from the treasury). What buyers pay for goods of the plant goes to its safe as `transfer:weaponplant`, after sales tax. Like bars and nightclubs it is not in the automatic balance.

## 1.4.3: import and export company
Documentation only. rsg-importexport uses `shop:importexport` (buying the company), `shop:importexport_goods` (imports, from the safe), `service:importexport_upgrade`, `service:importexport_courier` (couriers, from the safe), `business:importexport` (exports) and `business:importexport_lost` (money of an order whose owner is gone). What customers pay goes to its safe as `transfer:importexport`, after sales tax, and what players get for their goods is `transfer:importexport_sale`. Like bars, nightclubs and the weapons plant it is not in the automatic balance.

## 1.4.4: fixes
- The warning about a character who earns very fast no longer counts what an owner takes out of a business (`business:`) and savings interest (`bank:interest`), the same as the automatic balance.

## 1.4.5: gangs
The stored money in the panel also counts the gang banks of rsg-gangs (table `rsg_gangs`). That resource uses `service:gang` (starting a gang), `service:gang_hideout`, `refund:gang`, `transfer:gang_bank` (paying in and taking out), `crime:gang_cut` (the share of the crime money made in a gang's zones, new money with a daily limit) and `crime:gang_lost` (the bank of a gang whose last member was deleted). The share is not in the automatic balance: it follows the pay of crimes that are already in it.

## 1.4.6: fishing
rsg-fishing is in the automatic balance (`job:fishing`, $900 an hour). Selling fish uses the fare multiplier (`job:fishing`, and `crime:fishing` for protected fish), the tackle shops the shop multiplier and tax (`shop:fishing`), the licence and boat rental the service multiplier and tax (`service:fishing_licence`, `service:boat_rental`). A boat that could not be made is paid back as `refund:boat_rental`.

## 1.4.9: Kortz Center heist
rsg-kortzheist is in the automatic balance (`crime:kortzheist`, $2,000 an hour). What a crew pays for the way in is `crime:kortzheist_plan` and does not follow the balance.

## 1.5.0: firefighter job
rsg-firefighter is in the automatic balance (`job:firefighter`, $900 an hour). Its pay uses the fare multiplier. The wage is `fire` in `Config.Payroll.Wages`, the same as for medics. A medic who treats somebody hurt in a fire is paid as `job:medic`.

## 1.5.1: getaway driver
rsg-getaway is in the automatic balance (`crime:getaway`, $1,200 an hour). The cut for driving a store robber away is `crime:storedriver`; it is a share of the robber's pay and is not judged by itself. An officer who arrests the thief is paid as `job:police`.

## 1.6.0: newspaper round and forklift jobs
rsg-newspaper (`job:newspaper`) and rsg-forklift (`job:forklift`) are in the automatic balance, both at $900 an hour. Their pay uses the fare multiplier. The wages are `newspaper` and `forklift` in `Config.Payroll.Wages`: 25, 35 and 50, like the other starter jobs.

## 1.7.0: dirty money and the car wash
Dirty money (rsg-core 2.22.0) counts as money in the ledger, the statistics and the automatic balance, so crimes are judged as before. It counts as money that exists, also in stashes and in the car wash. `Config.DirtyItem` is the name of its item.
rsg-carwash uses `shop:carwash`, `service:carwash_upgrade`, `refund:carwash`, `business:carwash` (out of the safe), `job:carwash` (in the automatic balance at $900 an hour), `transfer:launder`, `launder:loss` (lost while washing) and `launder:seized` (taken by the police; it goes to the treasury). With dirty money switched off, what is left turns into cash as `transfer:dirty_off`.

## 1.7.1: weed shop
rsg-weedshop uses `shop:weedshop` (the shop itself and joints), `service:weedshop_upgrade`, `refund:weedshop`, `business:weedshop` (into and out of the safe), `job:weedshop` (delivery rounds, in the automatic balance at $900 an hour) and `crime:weedshop` (bags of weed farms, paid in dirty money).

## 1.7.2: helicopter tours
rsg-helitours uses `shop:helitours` (the company itself), `service:helitours_upgrade`, `service:helitours` (a tour booked by a player), `refund:helitours`, `business:helitours` (into and out of the safe) and `job:helitours` (flown tours, in the automatic balance at $900 an hour).

## 1.7.3: armoured van and medicine courier jobs
rsg-armouredvan (`job:armouredvan`) and rsg-medcourier (`job:medcourier`) are in the automatic balance, both at $900 an hour. Their pay uses the fare multiplier. The wages are `armouredvan` and `medcourier` in `Config.Payroll.Wages`: 25, 35 and 50, like the other delivery jobs.

## 1.7.4: weapon smuggling
rsg-smuggling pays `crime:smuggling` for weapons sold to the buyer. It is in the automatic balance at $8,500 an hour with 40 minutes for each sale. That is before costs: the drop itself costs the player $2,000 to $8,000 (`shop:smuggling`, paid back as `refund:smuggling`), which leaves about $2,100 to $5,500 an hour, and a character can do it once a day. Whoever sells the weapons one by one makes the payments look small; keep that in mind before accepting a suggestion. An officer who seizes a crate is paid as `job:police`.

## 1.7.5: races
Documentation only. rsg-races moves the entry fees of the racers to the winners as `transfer:race`, and pays fees back as `transfer:race_back`. No money is made or lost, so both are neutral and races are not in the automatic balance.

## 1.7.6: car meet
Documentation only. rsg-carmeet takes the membership as `service:carmeet` (given back as `refund:carmeet`), and pays the car of the night as `prize:carmeet`: $1,500 with the fare multiplier, at most once in 20 hours for each character. The stakes of one-on-one races are `transfer:carmeet` and `transfer:carmeet_back`, which are neutral. The prize is not a job, so it is not in the automatic balance.

## 1.7.8: darts
Documentation only. rsg-darts moves the bet of the loser to the winner as `transfer:darts`, and gives bets back as `transfer:darts_back`. No money is made or lost, so both are neutral and darts are not in the automatic balance.

## 1.7.9: golf
Documentation only. rsg-golf moves the bets of a round to the winner as `transfer:golf`, and gives bets back as `transfer:golf_back`; both are neutral. The green fee is `service:golf`, with the service price and tax, given back as `refund:golf` when a round cannot start. Golf pays nothing, so it is not in the automatic balance.

## 1.7.12: shooting range
Documentation only. rsg-range moves the bets of a match to the winner as `transfer:range`, and gives bets back as `transfer:range_back`; both are neutral. The range pays nothing and costs nothing, so it is not in the automatic balance. The weapon licence is still `service:weapon_licence` of rsg-weaponplant.

## 1.7.13: arcades
Documentation only. rsg-arcade uses `shop:arcade` (an arcade or a cabinet), `service:arcade` (playing a machine), `service:arcade_decor` (another floor or wall painting), `refund:arcade` (selling an arcade or a cabinet) and `business:arcade` (out of the safe, and the pay for a repair). It has no job pay, so it is not in the automatic balance.

## 1.7.14: cars between players
Documentation only. rsg-dealership 1.17.0 lets players sell a car to each other. The price moves as `transfer:vehicle_out` and `transfer:vehicle_in` (`transfer:vehicle_back` when a sale fails), all neutral. A buyer who pays from the bank also pays the normal `fee:transfer`, given back as `refund:transfer` when the sale fails. No money is made, so it is not in the automatic balance.

## 1.7.15: outdoor weed
Documentation only. rsg-outdoorweed pays nothing itself: its harvest is `weed_bag`, sold to street dealers (`crime:streetdealer`) and the weed shop (`crime:weedshop`). Seeds, plant food and watering cans are sold by rsg-inventory as `shop:weedseeds`. It is not in the automatic balance.

## 1.7.16: ATM robberies
rsg-atmrobbery is in the automatic balance (`crime:atmrobbery`, $1,200 an hour). Each player is paid once per robbery, for all the cassettes they took.

## 1.7.17: bounty hunting job
rsg-bounty (`job:bounty`) is in the automatic balance at $900 an hour. Its pay uses the fare multiplier. The wage is `bountyhunter` in `Config.Payroll.Wages`: 25, 35 and 50, like the delivery jobs.

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
