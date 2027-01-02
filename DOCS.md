# rsg-economy DOCS

## Prices
`price = base x Multiplier x Categories[category] x demand x (1 + sales tax)`; the sales tax is only applied to the `shop` and `service` categories and is already part of the price players see. Settings keys for `SetSetting`: `multiplier`, `cat_shop`, `cat_fare`, `cat_service`, `tax_sales`, `tax_income`, `fee_transfer`, `fee_withdraw`, `payroll` (0 or 1). Values outside their limits are refused.

## Server exports
| Export | Purpose |
| --- | --- |
| `Price(category, base, item)` | Final whole-number price. |
| `Collect(total, reason)` | After a sale: moves the sales-tax part of `total` to the treasury and returns it. |
| `Fee(kind, amount)` | Fee for `transfer` or `withdraw`, clamped to the min and max. Add it on top, then call `Deposit`. |
| `Deposit(amount, reason)`, `Withdraw(amount, reason)` | Treasury balance changes (Withdraw returns false if the treasury is short). |
| `Demand(item, count)` | Records sales so the item gets dearer. |
| `Treasury()` | Current balance. |
| `GetSettings()`, `SetSetting(key, value, by)` | Read or change settings; returns `true` or `false, errorKey`. |
| `AdjustTreasury(delta, reason, by)` | Admin change; returns `true` or `false, errorKey`. |
| `GetLedger(limit, offset)`, `GetOverview(hours)` | Recent transactions; money supply, money created and removed. |
| `GetStats(hours)` | Data for the graphs: money created and removed per time bucket (1 hour up to 24 h, 6 hours up to 7 days, 1 day above) from the ledger, and the saved snapshots (at most about 120 points). |

## Using it from a resource
Add `'@rsg-core/shared/economy.lua'` to `server_scripts`, then use the global `Economy` with the same function names (`Price`, `Collect`, `Fee`, `Deposit`, `Demand`, `Treasury`). When rsg-economy is not started it returns the base price, a zero fee and does nothing. Always pass a `reason` to `AddMoney` / `RemoveMoney`: `shop:<id>`, `fare:taxi`, `service:<name>`, `fee:<kind>`, `payroll`, `job:<name>` (pay for work done, such as `job:taxi`), `fine:<name>` (fines, such as `fine:police`), `business:<kind>` (earnings of a player owned business, such as `business:bar`), `admin`, `loan:disburse`, `loan:repayment`. Reasons starting with `transfer` are neutral (cash and bank moves, player transfers) and do not count as money created or removed. Reasons starting with `refund` (`Config.Refund`) lower the money removed: use them only to give back a payment that was counted, and `transfer:<name>_back` for one that was neutral. For money that appears or disappears outside the cash and bank of an online player, trigger the server event `rsg-core:server:offlineMoneyChanged (citizenid or '', 'cash' or 'bank', amount, reason, resource)` with a negative amount when it is gone.

## Payroll
Config `Payroll.Wages[job][grade]` (amount paid each payday). Players without a wage entry get `Payroll.Default`. Income tax goes to the treasury. In `treasury` mode an empty treasury means no wage and the player is told.

## Graph data
`Config.History`: `Enabled`, `IntervalMinutes` (default 15), `KeepDays` (default 90). The money flow graph needs no snapshots; the circulation and treasury graphs start filling after the first snapshot (30 seconds after start), so they have no history from before the update. Circulation is read from saved characters, so it lags a few minutes.

## Balance check
`Config.Watch` looks every `EveryMinutes` at the last `Hours` in the ledger and warns on Discord and in the server console. It never changes a price or a wage (the automatic balance below can).
- **Too much new money**: more than `MaxRatio` dollars created for every dollar removed. **Money is disappearing**: fewer than `MinRatio`. Both only when at least `MinCreated` was created or removed.
- **A character earns very fast**: more than `PlayerHour` of new money in the last 60 minutes, without the reasons in `IgnoreReasons`. Chips bought at the casino come off what it paid out.
- The same warning is not repeated within `RepeatHours`.

The limits are a starting point: let the server run for a week, look at the Economy tab, and set them around what is normal there.

`GetOverview` returns `watch = { min, max }` and `supply.held`: savings, company accounts, bank vaults, payments waiting for somebody to come online, and cash in saved stashes (refreshed every 5 minutes, only from tables that exist). It is not part of `cash` and `bank`.

## Automatic balance
`Config.Auto`, file `server/auto.lua`. Modes: `off`, `suggest` (staff approve every change; the default) and `auto` (changes are made at once). The mode chosen in the panel is saved and wins over the config.
1. Once every 24 hours (also over restarts) it adds up money created and removed in the last `Days`, without `IgnoreReasons`. `Check now` in the panel does it at once.
2. **It waits** until `MinPlayers` characters earned money on `MinDays` different days and `MinMoney` moved, and while one character has more than `MaxShare` of all earnings.
3. **It pauses** when one character got more than `PlayerHour` within one hour, with an alert on Discord. Staff look into it and press Resume; what happened before that moment is not held against anybody again.
4. Above `MaxRatio` it lowers the pay that is furthest above its `target`, or raises shop prices when no pay is too high. Below `MinRatio` it does the opposite. One change of `Step` a day, never more than `MaxTotal` from what you set.
5. A change that staff dismissed or undid is not suggested again for `RefusedDays`. Locked pay and prices are left as they are.

**Pay per hour is an estimate.** The ledger has payments, not hours worked: every block of `minutes` with a payment counts as worked, and the median of the characters is used. Set `minutes` and `target` for each source in `Config.Auto.Sources`.

The changes are factors on top of your settings: `Price('fare', ...)` is multiplied by the factor of the resource that asks, `Price('shop', ...)` by the factor `shop`. Mode `off` leaves them out at once. A resource that uses `fare` for something a player pays passes `'cost'` as the item, so it does not follow the pay (police fines, the plan of the casino heist, the AI taxi). A new job is added with a line in `Sources`; its money must have its own reason and come from its own resource.

Not changed by it: wages, services, taxes, fees, the income of bars and nightclubs, casino games, and single items.

Exports: `GetAuto()` (state for the panel) and `AutoAction(action, value, by)` with `mode`, `check`, `resume`, `approve`, `dismiss`, `undo`, `lock` or `reset`; returns `true` or `false, errorKey`.

## Database
`rsg_economy_auto` (suggestions and changes of the automatic balance), `rsg_economy_state` (settings and treasury), `rsg_economy_demand` (item demand) and `rsg_economy_ledger` (money changes, deleted after `Ledger.KeepDays`) and `rsg_economy_history` (a snapshot of money in circulation, stored money and the treasury every `History.IntervalMinutes`, deleted after `History.KeepDays`; used by the graphs). Money supply is read from saved characters, so it can be a few minutes behind.

## Discord log
Channel `economy`: `set rsg_webhook_economy "<url>"`. Setting changes (admin level), treasury changes, paydays, warnings of the balance check (`Config.Watch`), and everything the automatic balance suggests, changes or pauses for. Switches: `Config.LogTreasury`, `Config.LogPayroll`.

## 1.2.20: job ranks
Wages for the new ranks of `taxi`, `pizza`, `tow`, `salvage`, `garbage` and `mechanic`: 25, 35 and 50. rsg-jobcentre reads the treasury to decide how many positions each job has; it does not take money from it.

## 1.2.24: offline characters
Money that staff give or take from an offline character in rsg-admin is in the ledger too, with the reason `admin`.

## 1.4.0: automatic balance
New: `Config.Auto`, the table `rsg_economy_auto` (made on start, also in `sql/rsg-economy.sql`) and the exports `GetAuto` and `AutoAction`. The panel needs rsg-admin 1.11.0. Pay changes only after staff approve a suggestion or choose automatic.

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

## Changes in 1.1.1
- The ledger takes the citizen id from the `moneyChanged` event instead of copying the player record; removed unused code and the locale key `err_no_perm`.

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
Wages for the `realestate` job: 25, 35 and 50. In the ledger: homes bought from the agency are `shop:housing` (shop multiplier and tax), or `shop:housing_mortgage` for the deposit and the payments of a mortgage, rent is `service:rent` (service multiplier and tax), homes sold back are `sale:housing`, and what estate agents earn is `job:realestate`. Sales between players and the commission on them (`transfer:housing`, `transfer:commission`) only move money and are not counted.

## 1.2.22: drug labs
Documentation only. rsg-drugs uses the shop multiplier for labs and supplies (`shop:druglab`, `shop:druglab_supplies`), the service multiplier for upgrades (`service:druglab_upgrade`) and the fare multiplier for the pay of a raid (`job:police`). Money for a lab that is sold back is `refund:druglab`.

## 1.2.23: nightclubs
Documentation only. Money from rsg-nightclubs appears in the ledger as `shop:nightclub` (bought), `service:nightclub_upgrade` (upgrades and looks), `service:nightclub_entry` and `service:nightclub_drink` (what guests pay), `business:nightclub` (taken from the safe), `job:nightclub` (pay for posters) and `refund:nightclub` (sold back). Buying follows the shop multiplier and tax, looks, upgrades and drinks the service multiplier and tax, and the income the fare multiplier.

## 1.2.25: hunting
Documentation only. In rsg-hunting the catch uses the fare multiplier (`job:hunting`), the shop at the camp the shop multiplier and tax (`shop:hunting`), and the licence the service multiplier and tax (`service:hunting_licence`).

## 1.3.0: complete ledger and balance check
- New: the balance check (see above) and stored money (`held`), with the new column `held` in `rsg_economy_history`. It is added on start; with `Config.AutoDatabase = false` run `sql/update-1.3.0.sql` once.
- Refunds lower the money removed instead of being ignored, so a sale that was taken back no longer counts as spent.
- Now in the ledger: casino chips (`casino:chips`, `casino:cashout`, `casino:payout`), the money of new and deleted characters (`character:start`, `character:deleted`), interest (`bank:interest`), cash made or removed as an item (`item`), and cash lost with a drop (`lost:drop`).
- Needs rsg-core 2.18.3, rsg-casino 1.23.5, rsg-banking 2.1.1, rsg-housing 1.1.4, rsg-inventory 2.14.1, rsg-phone 1.12.1 and rsg-taxi 1.7.2 for all of it.
- Entries from before the update keep their old reasons, so the figures are only complete after a day (or 7 or 30, for the longer views).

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

## 1.7.7: custom number plates
Documentation only. In rsg-mechanic the owner of a car pays `service:plate` ($1,000 with the service multiplier and tax, paid back as `refund:plate`). The mechanic gets 40% of it as `job:mechanic`; the rest leaves the economy.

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
