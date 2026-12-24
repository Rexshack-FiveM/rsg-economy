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
            created INT NOT NULL PRIMARY KEY, cash BIGINT NOT NULL, bank BIGINT NOT NULL, treasury BIGINT NOT NULL, characters INT NOT NULL)]])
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
-- Staff changed the money of a character nobody is playing (rsg-core 2.18.0).
AddEventHandler('rsg-core:server:offlineMoneyChanged', function(citizenid, account, amount, reason, by)
    record(amount > 0 and 'in' or 'out', account, math.abs(amount), by, reason, citizenid)
end)

---------------------------------------------------------------- prices, taxes and fees
local function price(category, base, item)
    base = tonumber(base)
    if not base or base <= 0 then return base end
    local m = V.multiplier * (V['cat_' .. tostring(category)] or 1.0)
    if item and Config.Demand.Enabled then m = m * (demand[item] or 1.0) end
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

exports('Price', price)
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

local supplyCache, supplyAt = nil, 0
local function supply()
    if supplyCache and os.time() - supplyAt < 30 then return supplyCache end
    local ok, row = pcall(MySQL.single.await, [[SELECT COUNT(*) AS n,
        COALESCE(SUM(CAST(JSON_UNQUOTE(JSON_EXTRACT(data, '$.money.cash')) AS DECIMAL(20,0))), 0) AS cash,
        COALESCE(SUM(CAST(JSON_UNQUOTE(JSON_EXTRACT(data, '$.money.bank')) AS DECIMAL(20,0))), 0) AS bank FROM rsg_characters]])
    if ok and row then
        supplyCache, supplyAt = { characters = tonumber(row.n) or 0, cash = tonumber(row.cash) or 0, bank = tonumber(row.bank) or 0 }, os.time()
    end
    return supplyCache or { characters = 0, cash = 0, bank = 0 }
end

local function neutralSql()
    local parts, params = {}, {}
    for _, p in ipairs(Config.Neutral) do
        parts[#parts + 1] = 'reason NOT LIKE ?'
        params[#params + 1] = p .. '%'
    end
    return #parts > 0 and (' AND ' .. table.concat(parts, ' AND ')) or '', params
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
    local since = os.time() - hours * 3600
    local extra, np = neutralSql()
    local params = { since }
    for _, p in ipairs(np) do params[#params + 1] = p end
    local rows = MySQL.query.await("SELECT source, reason, kind, SUM(amount) AS total, COUNT(*) AS n FROM rsg_economy_ledger WHERE created >= ? AND account IN ('cash', 'bank')" .. extra
        .. ' GROUP BY source, reason, kind ORDER BY total DESC LIMIT 80', params) or {}
    local totals = MySQL.query.await("SELECT kind, SUM(amount) AS total FROM rsg_economy_ledger WHERE created >= ? AND account IN ('cash', 'bank')" .. extra .. ' GROUP BY kind', params) or {}
    local created, removed = { rows = {}, total = 0 }, { rows = {}, total = 0 }
    for _, t in ipairs(totals) do
        if t.kind == 'in' then created.total = tonumber(t.total) or 0 else removed.total = tonumber(t.total) or 0 end
    end
    for _, r in ipairs(rows) do
        local list = r.kind == 'in' and created.rows or removed.rows
        if #list < 10 then list[#list + 1] = { source = r.source, reason = r.reason, total = tonumber(r.total) or 0, count = tonumber(r.n) or 0 } end
    end
    return { supply = supply(), settings = exports[GetCurrentResourceName()]:GetSettings(), created = created, removed = removed, hours = hours }
end)

-- Statistics for the graphs: money created and removed per time bucket (from the ledger) and the saved snapshots.
exports('GetStats', function(hours)
    flushLedger(true)
    hours = clamp(math.tointeger(hours) or 24, 1, 720)
    local bucket = hours <= 24 and 3600 or (hours <= 168 and 21600 or 86400)
    local now = os.time()
    local since = now - hours * 3600
    local extra, np = neutralSql()
    local params = { bucket, bucket, since }
    for _, p in ipairs(np) do params[#params + 1] = p end
    local rows = MySQL.query.await("SELECT FLOOR(created / ?) * ? AS b, kind, SUM(amount) AS total FROM rsg_economy_ledger WHERE created >= ? AND account IN ('cash', 'bank')" .. extra
        .. ' GROUP BY b, kind', params) or {}
    local by = {}
    for _, r in ipairs(rows) do
        local b = math.tointeger(tonumber(r.b))
        if b then
            by[b] = by[b] or { created = 0, removed = 0 }
            if r.kind == 'in' then by[b].created = tonumber(r.total) or 0 else by[b].removed = tonumber(r.total) or 0 end
        end
    end
    local flow = {}
    for b = math.floor(since / bucket) * bucket, now, bucket do
        local v = by[b] or { created = 0, removed = 0 }
        flow[#flow + 1] = { t = b, created = v.created, removed = v.removed }
    end
    local snaps = MySQL.query.await('SELECT created, cash, bank, treasury FROM rsg_economy_history WHERE created >= ? ORDER BY created', { since }) or {}
    local step = math.max(1, math.ceil(#snaps / 120)) -- at most about 120 points
    local history = {}
    for i = 1, #snaps, step do
        local s = snaps[i]
        history[#history + 1] = { t = s.created, cash = tonumber(s.cash) or 0, bank = tonumber(s.bank) or 0, treasury = tonumber(s.treasury) or 0 }
    end
    return { hours = hours, bucket = bucket, flow = flow, history = history, interval = Config.History.IntervalMinutes }
end)

-- Saves money in circulation and the treasury now and then, for the graphs.
CreateThread(function()
    if not Config.History.Enabled then return end
    while not ready do Wait(500) end
    Wait(30000)
    while true do
        local s = supply()
        pcall(MySQL.update.await, 'INSERT INTO rsg_economy_history (created, cash, bank, treasury, characters) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE cash = VALUES(cash), bank = VALUES(bank), treasury = VALUES(treasury), characters = VALUES(characters)',
            { os.time(), s.cash, s.bank, treasury, s.characters })
        Wait(math.max(1, Config.History.IntervalMinutes) * 60000)
    end
end)

RegisterCommand('economy', function(src)
    if src ~= 0 and not IsPlayerAceAllowed(src, Config.Ace) then return end
    local msg = L('economy_summary', treasury, V.multiplier, V.tax_sales, V.tax_income)
    if src == 0 then print('[rsg-economy] ' .. msg) else exports['rsg-core']:Notify(src, msg, 'info') end
end, false)

-- Exposed to payroll.lua.
Economy = { V = V, deposit = deposit, withdraw = withdraw, record = record, treasury = function() return treasury end }
