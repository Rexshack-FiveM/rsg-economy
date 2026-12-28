-- Live values. Admins change them from rsg-admin; they are saved in rsg_economy_state.
local V = {
    multiplier = Config.Multiplier, cat_shop = Config.Categories.shop or 1.0, cat_fare = Config.Categories.fare or 1.0, cat_service = Config.Categories.service or 1.0,
    tax_sales = Config.Taxes.sales, tax_income = Config.Taxes.income,
    fee_transfer = Config.Fees.transfer.rate, fee_withdraw = Config.Fees.withdraw.rate,
    payroll = Config.Payroll.Enabled and 1 or 0,
}
local LIMITS = {
    multiplier = { 0.1, 10 }, cat_shop = { 0.1, 10 }, cat_fare = { 0.1, 10 }, cat_service = { 0.1, 10 },
    tax_sales = { 0, 50 }, tax_income = { 0, 60 }, fee_transfer = { 0, 50 }, fee_withdraw = { 0, 50 }, payroll = { 0, 1 },
}
local treasury = math.tointeger(Config.Treasury.Start) or 0
local demand = {}            -- item -> price factor (1.0 = normal)
local ledger = {}            -- rows waiting to be written
local dirty = false          -- treasury or demand changed since the last save
local ready = false
Auto = { on = false, factor = {} } -- what the automatic balance changed: resource (or 'shop') -> factor. See auto.lua

local function round(n, places)
    local m = 10 ^ places
    return math.floor(n * m + 0.5) / m
end

local function clamp(n, lo, hi) return math.max(lo, math.min(hi, n)) end

---------------------------------------------------------------- database
local function saveState(name, value)
    MySQL.update('INSERT INTO rsg_economy_state (name, value) VALUES (?, ?) ON DUPLICATE KEY UPDATE value = VALUES(value)', { name, tostring(value) })
end

MySQL.ready(function()
    if Config.AutoDatabase then
        MySQL.query.await([[CREATE TABLE IF NOT EXISTS rsg_economy_state (name VARCHAR(40) NOT NULL PRIMARY KEY, value VARCHAR(100) NOT NULL)]])
        MySQL.query.await([[CREATE TABLE IF NOT EXISTS rsg_economy_demand (item VARCHAR(60) NOT NULL PRIMARY KEY, factor DOUBLE NOT NULL)]])
        MySQL.query.await([[CREATE TABLE IF NOT EXISTS rsg_economy_ledger (
            id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY, kind VARCHAR(3) NOT NULL, account VARCHAR(12) NOT NULL, amount BIGINT NOT NULL,
            source VARCHAR(60) NOT NULL, reason VARCHAR(60) NOT NULL, citizenid VARCHAR(12) NOT NULL, created INT NOT NULL,
            KEY created (created), KEY source (source))]])
        MySQL.query.await([[CREATE TABLE IF NOT EXISTS rsg_economy_history (
            created INT NOT NULL PRIMARY KEY, cash BIGINT NOT NULL, bank BIGINT NOT NULL, treasury BIGINT NOT NULL, characters INT NOT NULL, held BIGINT NOT NULL DEFAULT 0)]])
        -- added in 1.3.0
        local has = MySQL.scalar.await("SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'rsg_economy_history' AND COLUMN_NAME = 'held'")
        if (tonumber(has) or 0) == 0 then MySQL.query.await('ALTER TABLE rsg_economy_history ADD COLUMN held BIGINT NOT NULL DEFAULT 0') end
    end
    local hadTreasury = false
    for _, row in ipairs(MySQL.query.await('SELECT name, value FROM rsg_economy_state') or {}) do
        local n = tonumber(row.value)
        if row.name == 'treasury' and n then
            treasury, hadTreasury = math.tointeger(n) or math.floor(n), true
        elseif LIMITS[row.name] and n then
            V[row.name] = clamp(n, LIMITS[row.name][1], LIMITS[row.name][2])
        end
    end
    if not hadTreasury then saveState('treasury', treasury) end
    for _, row in ipairs(MySQL.query.await('SELECT item, factor FROM rsg_economy_demand') or {}) do
        if tonumber(row.factor) then demand[row.item] = clamp(row.factor, 1.0, Config.Demand.Max) end
    end
    if Config.Ledger.KeepDays > 0 then
        MySQL.update('DELETE FROM rsg_economy_ledger WHERE created < ?', { os.time() - Config.Ledger.KeepDays * 86400 })
    end
    if Config.History.KeepDays > 0 then
        pcall(MySQL.update.await, 'DELETE FROM rsg_economy_history WHERE created < ?', { os.time() - Config.History.KeepDays * 86400 })
    end
    ready = true
end)

-- Writes buffered ledger rows. sync: wait for the database (only from a thread that may yield).
local function flushLedger(sync)
    if #ledger == 0 then return end
    local rows = ledger
    ledger = {}
    for i = 1, #rows, 50 do
        local marks, params = {}, {}
        for j = i, math.min(i + 49, #rows) do
            local r = rows[j]
            marks[#marks + 1] = '(?, ?, ?, ?, ?, ?, ?)'
            -- One value per statement with a running index: several #params in one assignment can leave holes.
            local n = #params
            params[n + 1] = r.kind
            params[n + 2] = r.account
            params[n + 3] = r.amount
            params[n + 4] = r.source
            params[n + 5] = r.reason or ''
            params[n + 6] = r.citizenid or ''
            params[n + 7] = r.created or os.time()
        end
        local sql = 'INSERT INTO rsg_economy_ledger (kind, account, amount, source, reason, citizenid, created) VALUES ' .. table.concat(marks, ', ')
        if sync then MySQL.insert.await(sql, params) else MySQL.insert(sql, params) end
    end
end

local function flushState()
    if not dirty then return end
    dirty = false
    saveState('treasury', treasury)
    for item, f in pairs(demand) do
        MySQL.update('INSERT INTO rsg_economy_demand (item, factor) VALUES (?, ?) ON DUPLICATE KEY UPDATE factor = VALUES(factor)', { item, f })
    end
    MySQL.update('DELETE FROM rsg_economy_demand WHERE factor <= 1.0005')
end

local function record(kind, account, amount, source, reason, citizenid)
    if not Config.Ledger.Enabled or not ready or amount < Config.Ledger.MinAmount then return end
    if #ledger >= 5000 then table.remove(ledger, 1) end
    ledger[#ledger + 1] = { kind = kind, account = account, amount = amount, source = tostring(source or 'unknown'):sub(1, 60),
        reason = tostring(reason or ''):sub(1, 60), citizenid = citizenid or '', created = os.time() }
end

CreateThread(function()
    while true do
        Wait(math.max(2, Config.Ledger.FlushSeconds) * 1000)
        flushLedger(false)
        flushState()
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    dirty = true
    flushLedger(false)
    flushState()
end)

-- Every money change in the framework comes through here, with the reason and resource rsg-core recorded.
AddEventHandler('rsg-core:server:moneyChanged', function(src, account, _, amount, reason, by, citizenid)
    record(amount > 0 and 'in' or 'out', account, math.abs(amount), by, reason, citizenid)
end)
-- Money that changed outside the cash and bank of an online player: staff changing an offline character, the money of a new or deleted
-- character, interest on savings, cash lost with a drop.
AddEventHandler('rsg-core:server:offlineMoneyChanged', function(citizenid, account, amount, reason, by)
    record(amount > 0 and 'in' or 'out', account, math.abs(amount), by, reason, citizenid)
end)

---------------------------------------------------------------- prices, taxes and fees
-- by: the resource that asks. Its pay ('fare') can have a factor of the automatic balance; 'cost' as the item means that a player pays this amount.
local function price(category, base, item, by)
    base = tonumber(base)
    if not base or base <= 0 then return base end
    local m = V.multiplier * (V['cat_' .. tostring(category)] or 1.0)
    if item and Config.Demand.Enabled then m = m * (demand[item] or 1.0) end
    if Auto.on then
        if category == 'shop' then m = m * (Auto.factor.shop or 1.0) elseif category == 'fare' and by and item ~= 'cost' then m = m * (Auto.factor[by] or 1.0) end
    end
    if category == 'shop' or category == 'service' then m = m * (1 + V.tax_sales / 100) end
    return math.max(1, math.floor(base * m + 0.5))
end

local function deposit(amount, reason, by)
    amount = math.tointeger(amount)
    if not amount or amount < 1 then return false end
    treasury = treasury + amount
    dirty = true
    record('in', 'treasury', amount, by or 'rsg-economy', reason, '')
    return true
end

local function withdraw(amount, reason, by)
    amount = math.tointeger(amount)
    if not amount or amount < 1 or amount > treasury then return false end
    treasury = treasury - amount
    dirty = true
    record('out', 'treasury', amount, by or 'rsg-economy', reason, '')
    return true
end

exports('Price', function(category, base, item) return price(category, base, item, GetInvokingResource()) end)
exports('Treasury', function() return treasury end)
exports('Deposit', function(amount, reason) return deposit(amount, reason, GetInvokingResource()) end)
exports('Withdraw', function(amount, reason) return withdraw(amount, reason, GetInvokingResource()) end)

-- The sales tax is inside the price the player paid. This moves that part into the treasury and returns it.
exports('Collect', function(total, reason)
    total = math.tointeger(total)
    local rate = V.tax_sales / 100
    if not total or total < 1 or rate <= 0 then return 0 end
    local part = clamp(total - math.floor(total / (1 + rate) + 0.5), 0, total)
    if part > 0 then deposit(part, reason or 'sales tax', GetInvokingResource()) end
    return part
end)

exports('Fee', function(kind, amount)
    local cfg = Config.Fees[kind]
    amount = tonumber(amount)
    local rate = V['fee_' .. tostring(kind)]
    if not cfg or not amount or not rate or rate <= 0 then return 0 end
    return math.floor(clamp(math.ceil(amount * rate / 100), cfg.min, cfg.max))
end)

exports('Demand', function(item, count)
    if not Config.Demand.Enabled or type(item) ~= 'string' then return end
    count = math.tointeger(count) or 1
    if count < 1 then return end
    demand[item] = clamp((demand[item] or 1.0) + Config.Demand.Step * count, 1.0, Config.Demand.Max)
    dirty = true
end)

-- Demand falls back towards normal.
CreateThread(function()
    while true do
        Wait(math.max(1, Config.Demand.DecayMinutes) * 60000)
        for item, f in pairs(demand) do
            local n = 1.0 + (f - 1.0) * Config.Demand.Decay
            demand[item] = n > 1.0005 and n or nil
        end
        dirty = true
    end
end)

---------------------------------------------------------------- admin API (used by rsg-admin)
exports('GetSettings', function()
    local out = {}
    for k, v in pairs(V) do out[k] = v end
    out.treasury = treasury
    out.payrollMinutes, out.payrollMode = Config.Payroll.Minutes, Config.Payroll.Mode
    return out
end)

-- Returns true, or false and an error key.
exports('SetSetting', function(key, value, by)
    local lim = LIMITS[key]
    value = tonumber(value)
    if not lim or not value then return false, 'err_value' end
    if value < lim[1] or value > lim[2] then return false, 'err_value' end
    value = key == 'payroll' and (value >= 1 and 1 or 0) or round(value, 2)
    local old = V[key]
    V[key] = value
    saveState(key, value)
    exports['rsg-core']:Log('economy', 'setting', { title = 'Economy setting changed', level = 'admin', text = by and ('Changed by ' .. tostring(by)) or nil,
        fields = { { name = 'Setting', value = key }, { name = 'From', value = tostring(old) }, { name = 'To', value = tostring(value) } } })
    return true
end)

exports('AdjustTreasury', function(delta, reason, by)
    delta = math.tointeger(tonumber(delta))
    if not delta or delta == 0 then return false, 'err_value' end
    reason = tostring(reason or 'admin'):sub(1, 60)
    local ok
    if delta > 0 then ok = deposit(delta, reason, by or 'admin') else ok = withdraw(-delta, reason, by or 'admin') end
    if not ok then return false, 'err_treasury' end
    if Config.LogTreasury then
        exports['rsg-core']:Log('economy', 'treasury', { title = delta > 0 and 'Treasury increased' or 'Treasury decreased', level = 'admin',
            text = by and ('Changed by ' .. tostring(by)) or nil,
            fields = { { name = 'Amount', value = '$' .. math.abs(delta) }, { name = 'Reason', value = reason }, { name = 'Balance', value = '$' .. treasury } } })
    end
    return true
end)

-- Money that belongs to players but is not in their cash or bank: savings, company accounts, bank vaults, payments waiting for
-- somebody to come online, cash in stashes, trunks and houses, and dirty money wherever it is. The tables belong to other resources, so only those that exist are read.
local HELD = {
    rsg_banking_accounts = 'savings', rsg_banking_company = 'balance', rsg_banking_banks = 'vault', rsg_banking_pending = 'amount', rsg_housing_payouts = 'amount', rsg_gangs = 'bank', rsg_carwash_batches = 'back',
    rsg_storage_units = 'bid', rsg_storage_refunds = 'amount',
}
local function heldNow()
    local names, marks = {}, {}
    for name in pairs(HELD) do names[#names + 1] = name marks[#marks + 1] = '?' end
    names[#names + 1] = 'rsg_stashes'
    marks[#marks + 1] = '?'
    local total = 0
    for _, row in ipairs(MySQL.query.await('SELECT TABLE_NAME AS name FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN (' .. table.concat(marks, ', ') .. ')', names) or {}) do
        local column = HELD[row.name]
        if column then
            total = total + (tonumber(MySQL.scalar.await(('SELECT COALESCE(SUM(%s), 0) FROM %s'):format(column, row.name))) or 0)
        elseif row.name == 'rsg_stashes' then
            for _, item in ipairs({ Config.CashItem or '', Config.DirtyItem or '' }) do
                for _, stash in ipairs(item ~= '' and MySQL.query.await('SELECT items FROM rsg_stashes WHERE items LIKE ?', { '%"' .. item .. '"%' }) or {}) do
                    local ok, items = pcall(json.decode, stash.items)
                    for _, it in pairs(ok and type(items) == 'table' and items or {}) do
                        if type(it) == 'table' and it.name == item then total = total + (tonumber(it.count) or 0) end
                    end
                end
            end
        end
    end
    -- Dirty money in pockets cannot be spent, so it is not money in circulation yet.
    total = total + (tonumber(MySQL.scalar.await("SELECT COALESCE(SUM(CAST(JSON_UNQUOTE(JSON_EXTRACT(data, '$.money.dirty')) AS DECIMAL(20,0))), 0) FROM rsg_characters")) or 0)
    return math.floor(total)
end

local heldCache, heldAt = 0, nil
local function held()
    if heldAt and os.time() - heldAt < 300 then return heldCache end
    heldAt = os.time()
    local ok, total = pcall(heldNow)
    if ok then heldCache = total end
    return heldCache
end

local supplyCache, supplyAt = nil, 0
local function supply()
    if supplyCache and os.time() - supplyAt < 30 then return supplyCache end
    local ok, row = pcall(MySQL.single.await, [[SELECT COUNT(*) AS n,
        COALESCE(SUM(CAST(JSON_UNQUOTE(JSON_EXTRACT(data, '$.money.cash')) AS DECIMAL(20,0))), 0) AS cash,
        COALESCE(SUM(CAST(JSON_UNQUOTE(JSON_EXTRACT(data, '$.money.bank')) AS DECIMAL(20,0))), 0) AS bank FROM rsg_characters]])
    if ok and row then
        supplyCache, supplyAt = { characters = tonumber(row.n) or 0, cash = tonumber(row.cash) or 0, bank = tonumber(row.bank) or 0, held = held() }, os.time()
    end
    return supplyCache or { characters = 0, cash = 0, bank = 0, held = 0 }
end

local function neutralSql()
    local parts, params = {}, {}
    for _, p in ipairs(Config.Neutral) do
        parts[#parts + 1] = 'reason NOT LIKE ?'
        params[#params + 1] = p .. '%'
    end
    return #parts > 0 and (' AND ' .. table.concat(parts, ' AND ')) or '', params
end

local function isRefund(kind, reason) return kind == 'in' and tostring(reason):sub(1, #Config.Refund) == Config.Refund end

-- Refunds lower the money removed. More paid back than spent in that time (a business sold long after it was bought) is new money.
local function balance(created, removed, refunded)
    removed = removed - refunded
    if removed < 0 then return created - removed, 0 end
    return created, removed
end

-- Money created and removed since a time, and every source of it: { source, reason, kind, total, n }, largest first.
local function flowSince(since)
    local extra, np = neutralSql()
    local params = { since }
    for _, p in ipairs(np) do params[#params + 1] = p end
    local rows = MySQL.query.await("SELECT source, reason, kind, SUM(amount) AS total, COUNT(*) AS n FROM rsg_economy_ledger WHERE created >= ? AND account IN ('cash', 'bank', 'dirty')" .. extra
        .. ' GROUP BY source, reason, kind ORDER BY total DESC', params) or {}
    local inn, out, back = 0, 0, 0
    for _, r in ipairs(rows) do
        r.total, r.n = tonumber(r.total) or 0, tonumber(r.n) or 0
        if isRefund(r.kind, r.reason) then back = back + r.total elseif r.kind == 'in' then inn = inn + r.total else out = out + r.total end
    end
    local created, removed = balance(inn, out, back)
    return created, removed, rows
end

exports('GetLedger', function(limit, offset)
    flushLedger(true)
    limit, offset = clamp(math.tointeger(limit) or 25, 1, 100), math.max(0, math.tointeger(offset) or 0)
    local rows = MySQL.query.await('SELECT kind, account, amount, source, reason, citizenid, created FROM rsg_economy_ledger ORDER BY id DESC LIMIT ? OFFSET ?', { limit, offset }) or {}
    for _, r in ipairs(rows) do r.amount = tonumber(r.amount) end
    return rows
end)

exports('GetOverview', function(hours)
    flushLedger(true)
    hours = clamp(math.tointeger(hours) or 24, 1, 720)
    local createdTotal, removedTotal, rows = flowSince(os.time() - hours * 3600)
    local created, removed = { rows = {}, total = createdTotal }, { rows = {}, total = removedTotal }
    for _, r in ipairs(rows) do
        local list = r.kind == 'in' and created.rows or removed.rows
        -- refunds are part of the money removed (see balance), so they are not listed as money created
        if not isRefund(r.kind, r.reason) and #list < 15 then list[#list + 1] = { source = r.source, reason = r.reason, total = r.total, count = r.n } end
    end
    return { supply = supply(), settings = exports[GetCurrentResourceName()]:GetSettings(), created = created, removed = removed, hours = hours,
        watch = Config.Watch.Enabled and { min = Config.Watch.MinRatio, max = Config.Watch.MaxRatio } or nil }
end)

-- Statistics for the graphs: money created and removed per time bucket (from the ledger) and the saved snapshots.
exports('GetStats', function(hours)
    flushLedger(true)
    hours = clamp(math.tointeger(hours) or 24, 1, 720)
    local bucket = hours <= 24 and 3600 or (hours <= 168 and 21600 or 86400)
    local now = os.time()
    local since = now - hours * 3600
    local extra, np = neutralSql()
    local params = { bucket, bucket, Config.Refund .. '%', since }
    for _, p in ipairs(np) do params[#params + 1] = p end
    local rows = MySQL.query.await("SELECT FLOOR(created / ?) * ? AS b, kind, (reason LIKE ?) AS back, SUM(amount) AS total FROM rsg_economy_ledger WHERE created >= ? AND account IN ('cash', 'bank', 'dirty')" .. extra
        .. ' GROUP BY b, kind, back', params) or {}
    local by = {}
    for _, r in ipairs(rows) do
        local b = math.tointeger(tonumber(r.b))
        if b then
            by[b] = by[b] or { inn = 0, out = 0, back = 0 }
            local refund = r.back == true or (tonumber(r.back) or 0) > 0
            local key = r.kind ~= 'in' and 'out' or (refund and 'back' or 'inn')
            by[b][key] = by[b][key] + (tonumber(r.total) or 0)
        end
    end
    local flow = {}
    for b = math.floor(since / bucket) * bucket, now, bucket do
        local v = by[b] or { inn = 0, out = 0, back = 0 }
        local created, removed = balance(v.inn, v.out, v.back)
        flow[#flow + 1] = { t = b, created = created, removed = removed }
    end
    local snaps = MySQL.query.await('SELECT created, cash, bank, treasury, held FROM rsg_economy_history WHERE created >= ? ORDER BY created', { since }) or {}
    local step = math.max(1, math.ceil(#snaps / 120)) -- at most about 120 points
    local history = {}
    for i = 1, #snaps, step do
        local s = snaps[i]
        history[#history + 1] = { t = s.created, cash = tonumber(s.cash) or 0, bank = tonumber(s.bank) or 0, treasury = tonumber(s.treasury) or 0, held = tonumber(s.held) or 0 }
    end
    return { hours = hours, bucket = bucket, flow = flow, history = history, interval = Config.History.IntervalMinutes }
end)

---------------------------------------------------------------- balance check
local warned = {} -- warning -> when it was last given
local function warn(key, title, text, fields)
    if warned[key] and os.time() - warned[key] < Config.Watch.RepeatHours * 3600 then return end
    warned[key] = os.time()
    print(('^3[rsg-economy] %s: %s^0'):format(title, text))
    exports['rsg-core']:Log('economy', 'balance', { title = title, text = text, level = 'warn', fields = fields })
end

-- The biggest sources of one kind, as text for the log.
local function biggest(rows, kind)
    local out = {}
    for _, r in ipairs(rows) do
        if r.kind == kind and not isRefund(r.kind, r.reason) and #out < 5 then out[#out + 1] = ('%s $%d'):format(r.reason ~= '' and r.reason or r.source, r.total) end
    end
    return #out > 0 and table.concat(out, '\n') or '-'
end

local function watch()
    local W = Config.Watch
    flushLedger(true)
    for key, at in pairs(warned) do if os.time() - at >= W.RepeatHours * 3600 then warned[key] = nil end end
    local created, removed, rows = flowSince(os.time() - W.Hours * 3600)
    local ratio = created / math.max(1, removed)
    local high = ratio > W.MaxRatio
    if math.max(created, removed) >= W.MinCreated and (high or ratio < W.MinRatio) then
        warn(high and 'high' or 'low', high and 'Economy: too much new money' or 'Economy: money is disappearing',
            ('In the last %d hours $%d was created and $%d removed.'):format(W.Hours, created, removed),
            { { name = 'Created by', value = biggest(rows, 'in') }, { name = 'Removed by', value = biggest(rows, 'out') },
                { name = 'What helps', value = high and 'Raise prices or taxes, or lower the pay of the biggest source' or 'Lower prices or taxes, or raise pay' } })
    end
    if W.PlayerHour <= 0 then return end
    local extra, params = {}, { os.time() - 3600 }
    for _, list in ipairs({ Config.Neutral, W.IgnoreReasons }) do
        for _, p in ipairs(list) do
            extra[#extra + 1] = ' AND reason NOT LIKE ?'
            params[#params + 1] = p .. '%'
        end
    end
    params[#params + 1] = W.PlayerHour
    -- what the casino paid counts without the stake: chips bought come off
    for _, r in ipairs(MySQL.query.await("SELECT citizenid, SUM(IF(kind = 'in', amount, -amount)) AS total, COUNT(*) AS n FROM rsg_economy_ledger WHERE created >= ? AND account IN ('cash', 'bank', 'dirty')"
        .. " AND citizenid <> '' AND (kind = 'in' OR reason LIKE 'casino:%')" .. table.concat(extra) .. ' GROUP BY citizenid HAVING total > ? ORDER BY total DESC LIMIT 5', params) or {}) do
        local top = MySQL.single.await("SELECT reason, SUM(amount) AS total FROM rsg_economy_ledger WHERE created >= ? AND citizenid = ? AND kind = 'in' AND account IN ('cash', 'bank', 'dirty')"
            .. table.concat(extra) .. ' GROUP BY reason ORDER BY total DESC LIMIT 1', (function()
                local p = { params[1], r.citizenid }
                for i = 2, #params - 1 do p[#p + 1] = params[i] end
                return p
            end)())
        warn('player:' .. r.citizenid, 'Economy: a character earns very fast', ('%s got $%d of new money in the last hour.'):format(r.citizenid, tonumber(r.total) or 0),
            { { name = 'Payments', value = tostring(r.n) }, { name = 'Most of it', value = top and ('%s $%d'):format(top.reason, tonumber(top.total) or 0) or '-' } })
    end
end

CreateThread(function()
    if not Config.Watch.Enabled then return end
    if not Config.Ledger.Enabled then return print('^3[rsg-economy] the balance check needs Config.Ledger.Enabled^0') end
    while true do
        Wait(math.max(5, Config.Watch.EveryMinutes) * 60000)
        if ready then
            local ok, err = pcall(watch)
            if not ok then print(('^1[rsg-economy] balance check failed: %s^0'):format(tostring(err))) end
        end
    end
end)

-- Saves money in circulation and the treasury now and then, for the graphs.
CreateThread(function()
    if not Config.History.Enabled then return end
    while not ready do Wait(500) end
    Wait(30000)
    while true do
        local s = supply()
        pcall(MySQL.update.await, 'INSERT INTO rsg_economy_history (created, cash, bank, treasury, characters, held) VALUES (?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE cash = VALUES(cash), bank = VALUES(bank), treasury = VALUES(treasury), characters = VALUES(characters), held = VALUES(held)',
            { os.time(), s.cash, s.bank, treasury, s.characters, s.held })
        Wait(math.max(1, Config.History.IntervalMinutes) * 60000)
    end
end)

RegisterCommand('economy', function(src)
    if src ~= 0 and not IsPlayerAceAllowed(src, Config.Ace) then return end
    local msg = L('economy_summary', treasury, V.multiplier, V.tax_sales, V.tax_income)
    if src == 0 then print('[rsg-economy] ' .. msg) else exports['rsg-core']:Notify(src, msg, 'info') end
end, false)

-- Exposed to payroll.lua and auto.lua.
Economy = { V = V, deposit = deposit, withdraw = withdraw, record = record, treasury = function() return treasury end, ready = function() return ready end,
    saveState = saveState, flowSince = flowSince, isRefund = isRefund, balance = balance, flush = function() flushLedger(true) end }
