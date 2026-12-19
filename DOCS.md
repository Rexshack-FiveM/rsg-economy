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

## Using it from a resource
Add `'@rsg-core/shared/economy.lua'` to `server_scripts`, then use the global `Economy` with the same function names (`Price`, `Collect`, `Fee`, `Deposit`, `Demand`, `Treasury`). When rsg-economy is not started it returns the base price, a zero fee and does nothing. Always pass a `reason` to `AddMoney` / `RemoveMoney`: `shop:<id>`, `fare:taxi`, `service:<name>`, `fee:<kind>`, `payroll`, `admin`. Reasons starting with `transfer` or `refund` are neutral (cash and bank moves, player transfers and refunds) and do not count as money created or removed.

## Payroll
Config `Payroll.Wages[job][grade]` (amount paid each payday). Players without a wage entry get `Payroll.Default`. Income tax goes to the treasury. In `treasury` mode an empty treasury means no wage and the player is told.

## Database
`rsg_economy_state` (settings and treasury), `rsg_economy_demand` (item demand) and `rsg_economy_ledger` (money changes, deleted after `Ledger.KeepDays`). Money supply is read from saved characters, so it can be a few minutes behind.

## Discord log
Channel `economy`: `set rsg_webhook_economy "<url>"`. Setting changes (admin level), treasury changes, paydays. Switches: `Config.LogTreasury`, `Config.LogPayroll`.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
