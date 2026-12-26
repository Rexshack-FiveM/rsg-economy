-- Automatic balance: once a day it looks at the last days in the ledger and suggests (or makes) one small change to pay or shop prices.
-- The factors it changes (Auto.factor, used by the prices in main.lua) lie on top of the settings in Config and rsg-admin.
local C, E = Config.Auto, Economy
local DAY = 86400
local locked, order = {}, {}
local mode, paused, okSince, lastCheck, result = 'off', false, 0, 0, nil
local ready, busy = false, false
local rateCache, rateAt = nil, 0 -- for the panel

for name in pairs(C.Sources) do order[#order + 1] = name end
table.sort(order)
order[#order + 1] = 'shop'

local function factor(name) return Auto.factor[name] or 1.0 end
local function known(name) return name == 'shop' or C.Sources[name] ~= nil end
local function limited(f) return math.max(1 - C.MaxTotal, math.min(1 + C.MaxTotal, math.floor(f * 10000 + 0.5) / 10000)) end
local function percent(f) return ('%+.1f%%'):format((f - 1) * 100) end
local function title(name) return name == 'shop' and 'Shop prices' or 'Pay from ' .. name end

local function log(event, text, level, fields, by)
    if by then fields[#fields + 1] = { name = 'By', value = tostring(by) } end
    exports['rsg-core']:Log('economy', event, { title = 'Automatic balance', text = text, level = level, fields = fields })
end

local function setMode(value)
    mode = value
    Auto.on = value ~= 'off'
end

local function setFactor(name, f)
    f = limited(f)
    Auto.factor[name] = f
    E.saveState('auto_f:' .. name, f)
    return f
end

-- The last result in one short line (the column holds 100 characters).
local FIELDS = { 'code', 'at', 'created', 'removed', 'players', 'days', 'share', 'who', 'amount' }
local function saveResult()
    local out = {}
    for i, k in ipairs(FIELDS) do out[i] = tostring(result[k] or '') end
    E.saveState('auto_result', table.concat(out, '|'))
end
local function readResult(line)
    local out, i = {}, 0
    for v in (line .. '|'):gmatch('([^|]*)|') do
        i = i + 1
        if v ~= '' and FIELDS[i] then out[FIELDS[i]] = (FIELDS[i] == 'code' or FIELDS[i] == 'who') and v or math.tointeger(tonumber(v)) end
    end
    return out.code and out or nil
end

CreateThread(function()
    while not E.ready() do Wait(200) end
    if Config.AutoDatabase then
        MySQL.query.await([[CREATE TABLE IF NOT EXISTS rsg_economy_auto (
            id INT NOT NULL AUTO_INCREMENT PRIMARY KEY, created INT NOT NULL, name VARCHAR(40) NOT NULL, old DOUBLE NOT NULL, new DOUBLE NOT NULL,
            status VARCHAR(10) NOT NULL, info VARCHAR(255) NOT NULL, changed INT NOT NULL, who VARCHAR(60) NOT NULL DEFAULT '', KEY status (status))]])
    end
    local start = C.Mode
    for _, row in ipairs(MySQL.query.await("SELECT name, value FROM rsg_economy_state WHERE name LIKE 'auto%'") or {}) do
        local kind, name = row.name:match('^auto_([fl]):(.+)$')
        if kind == 'f' and known(name) and tonumber(row.value) then Auto.factor[name] = limited(tonumber(row.value))
        elseif kind == 'l' then locked[name] = row.value == '1' or nil
        elseif row.name == 'auto_mode' then start = row.value
        elseif row.name == 'auto_paused' then paused = row.value == '1'
        elseif row.name == 'auto_since' then okSince = tonumber(row.value) or 0
        elseif row.name == 'auto_last' then lastCheck = tonumber(row.value) or 0
        elseif row.name == 'auto_result' then
            result = readResult(row.value)
        end
    end
    setMode((start == 'suggest' or start == 'auto') and start or 'off')
    ready = true
end)

---------------------------------------------------------------- reading the ledger
-- ' AND reason NOT LIKE ?' for every start of a reason that does not count; adds the parameters.
local function without(params, ...)
    local sql = {}
    for _, list in ipairs({ ... }) do
        for _, p in ipairs(list) do
            sql[#sql + 1] = ' AND reason NOT LIKE ?'
            params[#params + 1] = p .. '%'
        end
    end
    return table.concat(sql)
end

local function median(list)
    table.sort(list)
    local n = #list
    if n == 0 then return 0 end
    return n % 2 == 1 and list[(n + 1) // 2] or (list[n // 2] + list[n // 2 + 1]) / 2
end

-- What each kind of work pays per hour of doing it. The ledger has payments, not hours: every block of `minutes` with a payment in it counts
-- as worked. The median of the characters is used, so one player cannot move it.
local function rates(since)
    local out = {}
    for name, s in pairs(C.Sources) do
        local block = s.minutes * 60
        local rows = MySQL.query.await("SELECT citizenid, SUM(amount) AS total, COUNT(*) AS n, COUNT(DISTINCT FLOOR(created / ?)) AS blocks FROM rsg_economy_ledger"
            .. " WHERE created >= ? AND kind = 'in' AND account IN ('cash', 'bank', 'dirty') AND source = ? AND reason LIKE ? AND citizenid <> '' GROUP BY citizenid",
            { block, since, name, s.reason .. '%' }) or {}
        local each, n = {}, 0
        for _, r in ipairs(rows) do
            each[#each + 1] = (tonumber(r.total) or 0) / (math.max(1, tonumber(r.blocks) or 1) * s.minutes / 60)
            n = n + (tonumber(r.n) or 0)
        end
        out[name] = { hour = math.floor(median(each) + 0.5), players = #each, payments = n, enough = #each >= C.SourcePlayers and n >= C.SourcePayments }
    end
    return out
end

local function starts(reason, list)
    for _, p in ipairs(list) do if reason:sub(1, #p) == p then return true end end
    return false
end

-- Money created and removed by play: without staff, loans and the money of new and deleted characters.
local function totals(since)
    local _, _, rows = E.flowSince(since)
    local inn, out, back = 0, 0, 0
    for _, r in ipairs(rows) do
        if not starts(r.reason, C.IgnoreReasons) then
            if E.isRefund(r.kind, r.reason) then back = back + r.total elseif r.kind == 'in' then inn = inn + r.total else out = out + r.total end
        end
    end
    return E.balance(inn, out, back)
end

-- Somebody who got too much in one hour: citizen ID, amount.
local function suspect(since)
    local params = { math.max(since, okSince) }
    local sql = without(params, Config.Neutral, { Config.Refund }, C.IgnoreReasons, C.SuspectIgnore)
    params[#params + 1] = C.PlayerHour
    local r = MySQL.single.await("SELECT citizenid, FLOOR(created / 3600) AS h, SUM(IF(kind = 'in', amount, -amount)) AS total FROM rsg_economy_ledger WHERE created >= ? AND account IN ('cash', 'bank', 'dirty')"
        .. " AND citizenid <> '' AND (kind = 'in' OR reason LIKE 'casino:%')" .. sql .. ' GROUP BY citizenid, h HAVING total > ? ORDER BY total DESC LIMIT 1', params)
    if r then return r.citizenid, math.floor(tonumber(r.total) or 0) end
end

-- Characters who earned something, days with play, and the part of all earnings that went to the one who got most.
local function spread(since)
    local params = { since }
    local sql = without(params, Config.Neutral, { Config.Refund }, C.IgnoreReasons)
    local where = " FROM rsg_economy_ledger WHERE created >= ? AND kind = 'in' AND account IN ('cash', 'bank', 'dirty') AND citizenid <> ''" .. sql
    local all = MySQL.single.await('SELECT COUNT(DISTINCT citizenid) AS players, COUNT(DISTINCT FLOOR(created / 86400)) AS days, COALESCE(SUM(amount), 0) AS total' .. where, params) or {}
    local top = MySQL.scalar.await('SELECT SUM(amount) AS total' .. where .. ' GROUP BY citizenid ORDER BY total DESC LIMIT 1', params)
    return tonumber(all.players) or 0, tonumber(all.days) or 0, (tonumber(top) or 0) / math.max(1, tonumber(all.total) or 0)
end

---------------------------------------------------------------- the decision
local function changedToday()
    return (tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM rsg_economy_auto WHERE status = 'applied' AND changed > ?", { os.time() - 20 * 3600 })) or 0) > 0
end

-- Staff said no to this direction lately.
local function refused(name, up)
    return (tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM rsg_economy_auto WHERE status IN ('dismissed', 'undone') AND changed > ? AND name = ? AND (new > old) = ?",
        { os.time() - C.RefusedDays * DAY, name, up and 1 or 0 })) or 0) > 0
end

local function free(name, up)
    if locked[name] then return false end
    local f = factor(name)
    if limited(f * (up and 1 + C.Step or 1 - C.Step)) == f then return false end -- at the limit
    return not refused(name, up)
end

-- high: too much new money. Returns the name of what to change and whether it goes up.
local function choose(high, rate)
    local best, far
    for name, s in pairs(C.Sources) do
        local r = rate[name]
        if r.enough and r.hour > 0 then
            local off = high and r.hour / s.target or s.target / r.hour
            if off > 1 + C.Tolerance and (not far or off > far) and free(name, not high) then best, far = name, off end
        end
    end
    if best then return best, not high end
    if free('shop', high) then return 'shop', high end
end

local function finish(code, data)
    data = data or {}
    data.code, data.at = code, os.time()
    result = data
    saveResult()
    return code
end

local function apply(row, by)
    -- worked out again from the factor of this moment, so two changes never overwrite each other
    local old = factor(row.name)
    local new = limited(old * (row.new > row.old and 1 + C.Step or 1 - C.Step))
    if MySQL.update.await("UPDATE rsg_economy_auto SET status = 'applied', old = ?, new = ?, changed = ?, who = ? WHERE id = ? AND status = 'pending'",
        { old, new, os.time(), tostring(by or ''):sub(1, 60), row.id }) ~= 1 then return false end
    setFactor(row.name, new)
    log('auto_applied', ('%s changed from %s to %s of what you set.'):format(title(row.name), percent(old), percent(new)), 'admin', { { name = 'Why', value = row.why or row.info } }, by)
    return true
end

local function check()
    local now = os.time()
    lastCheck, rateAt = now, 0
    E.saveState('auto_last', now)
    if paused then return finish('paused', result and result.code == 'paused' and result or nil) end
    if changedToday() then return finish('today') end
    E.flush()
    local since = now - C.Days * DAY
    local who, amount = suspect(since)
    if who then
        paused = true
        E.saveState('auto_paused', 1)
        MySQL.update.await("UPDATE rsg_economy_auto SET status = 'expired', changed = ? WHERE status = 'pending'", { now })
        log('auto_paused', ('Paused: %s got $%d of new money within one hour. Check it, then resume in rsg-admin > Economy.'):format(who, amount), 'alert', {})
        return finish('paused', { who = who, amount = amount })
    end
    local created, removed = totals(since)
    local players, days, share = spread(since)
    local data = { created = created, removed = removed, players = players, days = days }
    if players < C.MinPlayers or days < C.MinDays or math.max(created, removed) < C.MinMoney then return finish('wait', data) end
    if share > C.MaxShare then
        data.share = math.floor(share * 100 + 0.5)
        return finish('one', data)
    end
    local ratio = created / math.max(1, removed)
    -- A new day: the suggestion of yesterday is replaced or no longer needed.
    MySQL.update.await("UPDATE rsg_economy_auto SET status = 'expired', changed = ? WHERE status = 'pending'", { now })
    if ratio <= C.MaxRatio and ratio >= C.MinRatio then return finish('balanced', data) end
    local rate = rates(since)
    local name, up = choose(ratio > C.MaxRatio, rate)
    if not name then return finish('nothing', data) end
    local old = factor(name)
    local new = limited(old * (up and 1 + C.Step or 1 - C.Step))
    local info = { ratio = math.floor(math.min(ratio, 9999) * 100 + 0.5) / 100, hour = rate[name] and rate[name].hour, target = C.Sources[name] and C.Sources[name].target }
    local why = ('$%.2f was created for every $1 removed in %d days.'):format(info.ratio, C.Days)
    if info.hour then why = why .. (' It pays about $%d an hour, the target is $%d.'):format(info.hour, info.target) end
    local row = { name = name, old = old, new = new, info = json.encode(info), why = why }
    row.id = MySQL.insert.await("INSERT INTO rsg_economy_auto (created, name, old, new, status, info, changed) VALUES (?, ?, ?, ?, 'pending', ?, ?)", { now, name, old, new, row.info, now })
    if mode == 'auto' then
        apply(row, 'automatic')
        return finish('applied', data)
    end
    log('auto_suggested', ('Suggestion: %s from %s to %s of what you set. Approve it in rsg-admin > Economy.'):format(title(name), percent(old), percent(new)), 'info', { { name = 'Why', value = why } })
    return finish('suggested', data)
end

-- One at a time: a check, an approval and an undo all read and write the same factors.
local function alone(fn, ...)
    if not ready or busy then return false, 'err_auto_busy' end
    busy = true
    local ok, a, b = pcall(fn, ...)
    busy = false
    if not ok then
        print(('^1[rsg-economy] automatic balance failed: %s^0'):format(tostring(a)))
        return false, 'err_generic'
    end
    return a, b
end

CreateThread(function()
    if not Config.Ledger.Enabled then return print('^3[rsg-economy] the automatic balance needs Config.Ledger.Enabled^0') end
    while true do
        Wait(5 * 60000)
        if ready and mode ~= 'off' and os.time() - lastCheck >= DAY then alone(check) end
    end
end)

---------------------------------------------------------------- admin API (used by rsg-admin)
local ACTIONS = {}

function ACTIONS.mode(value, by)
    if value ~= 'off' and value ~= 'suggest' and value ~= 'auto' then return false, 'err_value' end
    local old = mode
    setMode(value)
    E.saveState('auto_mode', value)
    log('auto_mode', ('Mode changed from %s to %s.'):format(old, value), 'admin', {}, by)
    return true
end

function ACTIONS.check()
    if mode == 'off' or not Config.Ledger.Enabled then return false, 'err_value' end
    check()
    return true
end

function ACTIONS.resume(_, by)
    paused, okSince, result = false, os.time(), nil -- what happened before this moment has been looked at
    E.saveState('auto_paused', 0)
    E.saveState('auto_since', okSince)
    E.saveState('auto_result', '')
    log('auto_resumed', 'Resumed after a pause.', 'admin', {}, by)
    return true
end

function ACTIONS.approve(id, by)
    if paused or mode == 'off' then return false, 'err_auto_paused' end
    if changedToday() then return false, 'err_auto_today' end
    local row = MySQL.single.await("SELECT id, name, old, new, info FROM rsg_economy_auto WHERE id = ? AND status = 'pending'", { math.tointeger(id) or 0 })
    if not row or not known(row.name) or locked[row.name] or not apply(row, by) then return false, 'err_auto_gone' end
    return true
end

function ACTIONS.dismiss(id, by)
    id = math.tointeger(id) or 0
    if MySQL.update.await("UPDATE rsg_economy_auto SET status = 'dismissed', changed = ?, who = ? WHERE id = ? AND status = 'pending'", { os.time(), tostring(by or ''):sub(1, 60), id }) ~= 1 then
        return false, 'err_auto_gone'
    end
    return true
end

function ACTIONS.undo(id, by)
    id = math.tointeger(id) or 0
    local row = MySQL.single.await("SELECT name, old, new FROM rsg_economy_auto WHERE id = ? AND status = 'applied'", { id })
    if not row or not known(row.name) then return false, 'err_auto_gone' end
    if MySQL.update.await("UPDATE rsg_economy_auto SET status = 'undone', changed = ?, who = ? WHERE id = ? AND status = 'applied'", { os.time(), tostring(by or ''):sub(1, 60), id }) ~= 1 then return false, 'err_auto_gone' end
    local from = factor(row.name)
    local to = setFactor(row.name, from * row.old / row.new)
    log('auto_undone', ('%s back from %s to %s of what you set.'):format(title(row.name), percent(from), percent(to)), 'admin', {}, by)
    return true
end

function ACTIONS.lock(name, by)
    if not known(name) then return false, 'err_value' end
    locked[name] = not locked[name] or nil
    E.saveState('auto_l:' .. name, locked[name] and 1 or 0)
    if locked[name] then MySQL.update.await("UPDATE rsg_economy_auto SET status = 'expired', changed = ? WHERE status = 'pending' AND name = ?", { os.time(), name }) end
    log('auto_lock', title(name) .. (locked[name] and ' is locked.' or ' is no longer locked.'), 'admin', {}, by)
    return true
end

function ACTIONS.reset(_, by)
    for _, name in ipairs(order) do if factor(name) ~= 1.0 then setFactor(name, 1.0) end end
    MySQL.update.await("UPDATE rsg_economy_auto SET status = 'reset', changed = ? WHERE status IN ('applied', 'pending')", { os.time() })
    log('auto_reset', 'All pay and prices are back to what you set.', 'admin', {}, by)
    return true
end

-- Returns true, or false and an error key.
exports('AutoAction', function(action, value, by)
    local fn = type(action) == 'string' and ACTIONS[action]
    if not fn then return false, 'err_value' end
    return alone(fn, value, by)
end)

exports('GetAuto', function()
    if not ready then return nil end
    if not rateCache or os.time() - rateAt >= 60 then
        E.flush()
        rateCache, rateAt = rates(os.time() - C.Days * DAY), os.time()
    end
    local list = {}
    for _, name in ipairs(order) do
        local r = rateCache[name]
        list[#list + 1] = { name = name, factor = factor(name), locked = locked[name] == true, hour = r and r.enough and r.hour or nil, target = r and C.Sources[name].target or nil }
    end
    local pending, history = nil, {}
    for _, row in ipairs(MySQL.query.await("SELECT id, name, old, new, status, info, changed, who FROM rsg_economy_auto WHERE status <> 'expired' ORDER BY id DESC LIMIT 15") or {}) do
        local ok, info = pcall(json.decode, row.info)
        row.info = ok and type(info) == 'table' and info or {}
        if row.status == 'pending' then pending = pending or row else history[#history + 1] = row end
    end
    return { mode = mode, paused = paused, last = lastCheck, result = result, days = C.Days, step = C.Step * 100, max = C.MaxTotal * 100, minRatio = C.MinRatio, maxRatio = C.MaxRatio,
        minPlayers = C.MinPlayers, minDays = C.MinDays, minMoney = C.MinMoney, list = list, pending = pending, history = history }
end)
