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
Add `'@rsg-core/shared/economy.lua'` to `server_scripts`, then use the global `Economy` with the same function names (`Price`, `Collect`, `Fee`, `Deposit`, `Demand`, `Treasury`). When rsg-economy is not started it returns the base price, a zero fee and does nothing. Always pass a `reason` to `AddMoney` / `RemoveMoney`: `shop:<id>`, `fare:taxi`, `service:<name>`, `fee:<kind>`, `payroll`, `job:<name>` (pay for work done, such as `job:taxi`), `fine:<name>` (fines, such as `fine:police`), `business:<kind>` (earnings of a player owned business, such as `business:bar`), `admin`, `loan:disburse`, `loan:repayment`. Reasons starting with `transfer` or `refund` are neutral (cash and bank moves, player transfers and refunds) and do not count as money created or removed.

## Payroll
Config `Payroll.Wages[job][grade]` (amount paid each payday). Players without a wage entry get `Payroll.Default`. Income tax goes to the treasury. In `treasury` mode an empty treasury means no wage and the player is told.

## Graph data
`Config.History`: `Enabled`, `IntervalMinutes` (default 15), `KeepDays` (default 90). The money flow graph needs no snapshots; the circulation and treasury graphs start filling after the first snapshot (30 seconds after start), so they have no history from before the update. Circulation is read from saved characters, so it lags a few minutes.

## Database
`rsg_economy_state` (settings and treasury), `rsg_economy_demand` (item demand) and `rsg_economy_ledger` (money changes, deleted after `Ledger.KeepDays`) and `rsg_economy_history` (a snapshot of money in circulation and the treasury every `History.IntervalMinutes`, deleted after `History.KeepDays`; used by the graphs). Money supply is read from saved characters, so it can be a few minutes behind.

## Discord log
Channel `economy`: `set rsg_webhook_economy "<url>"`. Setting changes (admin level), treasury changes, paydays. Switches: `Config.LogTreasury`, `Config.LogPayroll`.

## 1.2.20: job ranks
Wages for the new ranks of `taxi`, `pizza`, `tow`, `salvage`, `garbage` and `mechanic`: 25, 35 and 50. rsg-jobcentre reads the treasury to decide how many positions each job has; it does not take money from it.

## 1.2.24: offline characters
Money that staff give or take from an offline character in rsg-admin is in the ledger too, with the reason `admin`.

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
Documentation only. Money from rsg-securityvan uses the fare multiplier and appears in the ledger as `crime:securityvan`. Sticky bombs are sold with the shop multiplier like everything at Ammu-Nation.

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
