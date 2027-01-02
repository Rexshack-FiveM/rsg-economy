Config = {}

Config.AutoDatabase = true -- false: import sql/rsg-economy.sql yourself
Config.Ace = 'rsg.admin' -- permission for /economy (the panel in rsg-admin uses its own levels)

-- Starting values. Admins change them live in rsg-admin > Economy; changes are saved in the database and win over these.
Config.Multiplier = 1.0 -- global price multiplier: 1.0 is normal, 1.2 makes everything 20% dearer (inflation)
Config.Categories = { shop = 1.0, fare = 1.0, service = 1.0 } -- extra multiplier per kind of price: shops, taxi fares, paid services (clothing, tattoos)
Config.Taxes = {
    sales = 5.0,  -- percent, already included in shop and service prices; goes to the treasury
    income = 10.0, -- percent of every wage; goes to the treasury
}
-- Fees are added on top of what the player moves, and go to the treasury. rate is a percent; the fee is kept between min and max.
Config.Fees = {
    transfer = { rate = 1.0, min = 1, max = 500 }, -- rsg-phone bank transfers
    withdraw = { rate = 0.0, min = 1, max = 500 }, -- rsg-banking withdrawals (0 = free)
}
Config.Treasury = { Start = 100000 } -- what the treasury holds the first time the economy starts

-- Shop prices follow demand: every item bought raises that item's price a little, and it falls back to normal over time.
Config.Demand = {
    Enabled = true,
    Step = 0.002,       -- price rise for each item bought (0.002 = 0.2%)
    Max = 1.5,          -- the price never goes above 150% from demand
    DecayMinutes = 5,   -- how often demand falls back
    Decay = 0.95,       -- each time, the rise is multiplied by this (0.95 = 5% of the rise goes away)
}

-- Wages are paid to every online character, every few minutes, into the account below.
Config.Payroll = {
    Enabled = true,
    Minutes = 15,
    Account = 'bank',
    -- 'printed': wages are new money, only the income tax goes to the treasury.
    -- 'treasury': wages are paid out of the treasury, and nobody is paid when it runs out.
    Mode = 'printed',
    Default = 0, -- wage for a job or grade that is not listed
    -- [job] = { [grade] = wage per payday, before tax }. Names and grades are the ones in rsg-core Config.Jobs.
    Wages = {
        unemployed = { [0] = 25 },
        police = { [0] = 60, [1] = 90, [2] = 140 },
        ambulance = { [0] = 55, [1] = 85, [2] = 130 },
        fire = { [0] = 55, [1] = 85, [2] = 130 }, -- rsg-firefighter
        taxi = { [0] = 25, [1] = 35, [2] = 50 }, -- drivers earn most of their money from fares (rsg-taxi)
        pizza = { [0] = 25, [1] = 35, [2] = 50 }, -- riders earn most of their money from deliveries (rsg-pizza)
        newspaper = { [0] = 25, [1] = 35, [2] = 50 }, -- riders earn most of their money from rounds (rsg-newspaper)
        forklift = { [0] = 25, [1] = 35, [2] = 50 }, -- drivers earn most of their money from loaded vans (rsg-forklift)
        armouredvan = { [0] = 25, [1] = 35, [2] = 50 }, -- drivers earn most of their money from deliveries (rsg-armouredvan)
        medcourier = { [0] = 25, [1] = 35, [2] = 50 }, -- couriers earn most of their money from deliveries (rsg-medcourier)
        bountyhunter = { [0] = 25, [1] = 35, [2] = 50 }, -- hunters earn most of their money from contracts (rsg-bounty)
        tow = { [0] = 25, [1] = 35, [2] = 50 }, -- drivers earn most of their money from towing (rsg-tow)
        salvage = { [0] = 25, [1] = 35, [2] = 50 }, -- divers earn most of their money from salvage (rsg-salvage)
        garbage = { [0] = 25, [1] = 35, [2] = 50 }, -- collectors earn most of their money from rounds (rsg-garbage)
        mechanic = { [0] = 25, [1] = 35, [2] = 50 }, -- mechanics earn most of their money from repairs (rsg-mechanic)
        realestate = { [0] = 25, [1] = 35, [2] = 50 }, -- estate agents earn most of their money from viewings and commission (rsg-realestate)
    },
}

-- Money moves whose reason starts with one of these are not counted as money created or removed in the statistics
-- (moving cash to the bank, giving money to another player).
Config.Neutral = { 'transfer' }
-- Money paid back. It lowers the money removed, because the purchase before it was counted there.
Config.Refund = 'refund'

Config.CashItem = 'money' -- the cash item of rsg-inventory (its Config.CashItem), to count cash kept in stashes; false when it is not used

Config.DirtyItem = 'dirty_money' -- the same for dirty money (its Config.DirtyItem)

Config.Ledger = {
    Enabled = true, -- record every money change (who, how much, which resource, why)
    KeepDays = 30,
    FlushSeconds = 10,
    MinAmount = 1, -- do not record changes smaller than this
}

-- Snapshots for the graphs in the rsg-admin Economy tab: money in circulation and the treasury over time.
-- The money flow graph uses the ledger and needs no snapshots.
Config.History = {
    Enabled = true,
    IntervalMinutes = 15,
    KeepDays = 90,
}

-- Balance check: compares the money created with the money removed and warns on Discord (channel "economy") and in the server
-- console. It changes nothing by itself (Config.Auto below can).
Config.Watch = {
    Enabled = true,
    EveryMinutes = 60,       -- how often it looks
    Hours = 24,              -- the time it looks back
    MinCreated = 50000,      -- no warning about the balance while less than this was created in that time (a quiet server)
    MaxRatio = 3.0,          -- warn when more than this many dollars were created for every dollar removed
    MinRatio = 0.5,          -- warn when fewer than this were: players are getting poorer
    PlayerHour = 15000,      -- warn when one character got more new money than this in the last 60 minutes (0: never)
    IgnoreReasons = { 'admin', 'loan:disburse', 'refund', 'character', 'sale:housing', 'business:', 'bank:interest' }, -- not counted for one character (starts with)
    RepeatHours = 12,        -- the same warning again after this long at the earliest
}

-- Automatic balance: once a day it compares money created with money removed over the last days, and changes one thing a little:
-- the pay that is furthest from its target or, when no pay is, the shop prices. Staff use it in rsg-admin > Economy.
Config.Auto = {
    Mode = 'suggest',        -- until staff change it in the panel. 'off', 'suggest': staff approve every change, 'auto': changes are made at once
    Days = 7,                -- the days it looks back
    Step = 0.02,             -- one change: 2%. There is at most one change a day
    MaxTotal = 0.20,         -- never further than 20% from the pay and prices you set
    MinRatio = 0.8,          -- below this many dollars created for every dollar removed, players are getting poorer
    MaxRatio = 1.5,          -- above this, too much new money comes in
    MinPlayers = 5,          -- it does nothing until this many characters earned money in those days,
    MinDays = 5,             -- on this many different days,
    MinMoney = 100000,       -- and this much was created or removed
    MaxShare = 0.35,         -- it does nothing while one character has more than this part of all money earned
    PlayerHour = 15000,      -- it pauses, and tells you, when one character got more than this within an hour: possibly an exploit
    IgnoreReasons = { 'admin', 'loan:', 'character' }, -- not counted in the balance (starts with)
    SuspectIgnore = { 'sale:housing', 'business:', 'bank:interest' }, -- also not counted for PlayerHour
    Tolerance = 0.10,        -- pay within 10% of its target is left alone
    SourcePlayers = 3,       -- pay is only judged when this many characters did the work,
    SourcePayments = 20,     -- and it was paid this often
    RefusedDays = 7,         -- a change that staff dismissed or undid is not suggested again for this long
    -- [resource] = its pay in the ledger. target: dollars per hour of doing it. minutes: how long one payment usually takes; the hours are
    -- estimated from the payments with it. Remove a line to leave that pay alone.
    Sources = {
        ['rsg-taxi'] = { reason = 'job:taxi', minutes = 15, target = 900 },
        ['rsg-pizza'] = { reason = 'job:pizza', minutes = 15, target = 900 },
        ['rsg-newspaper'] = { reason = 'job:newspaper', minutes = 9, target = 900 },
        ['rsg-forklift'] = { reason = 'job:forklift', minutes = 7, target = 900 },
        ['rsg-armouredvan'] = { reason = 'job:armouredvan', minutes = 6, target = 900 },
        ['rsg-medcourier'] = { reason = 'job:medcourier', minutes = 17, target = 900 },
        ['rsg-bounty'] = { reason = 'job:bounty', minutes = 14, target = 900 },
        ['rsg-carwash'] = { reason = 'job:carwash', minutes = 9, target = 900 },
        ['rsg-weedshop'] = { reason = 'job:weedshop', minutes = 10, target = 900 },
        ['rsg-helitours'] = { reason = 'job:helitours', minutes = 8, target = 900 },
        ['rsg-tow'] = { reason = 'job:tow', minutes = 15, target = 900 },
        ['rsg-medic'] = { reason = 'job:medic', minutes = 15, target = 900 },
        ['rsg-firefighter'] = { reason = 'job:firefighter', minutes = 10, target = 900 },
        ['rsg-mechanic'] = { reason = 'job:mechanic', minutes = 15, target = 900 },
        ['rsg-police'] = { reason = 'job:police', minutes = 15, target = 900 },
        ['rsg-realestate'] = { reason = 'job:realestate', minutes = 15, target = 900 },
        ['rsg-garbage'] = { reason = 'job:garbage', minutes = 30, target = 900 },
        ['rsg-salvage'] = { reason = 'job:salvage', minutes = 30, target = 900 },
        ['rsg-hunting'] = { reason = 'job:hunting', minutes = 30, target = 900 },
        ['rsg-fishing'] = { reason = 'job:fishing', minutes = 30, target = 900 },
        ['rsg-streetdealer'] = { reason = 'crime:streetdealer', minutes = 30, target = 1200 },
        ['rsg-storerobbery'] = { reason = 'crime:storerobbery', minutes = 30, target = 1200 },
        ['rsg-atmrobbery'] = { reason = 'crime:atmrobbery', minutes = 35, target = 1200 },
        ['rsg-cartheft'] = { reason = 'crime:cartheft', minutes = 40, target = 1200 },
        ['rsg-getaway'] = { reason = 'crime:getaway', minutes = 20, target = 1200 },
        ['rsg-smuggling'] = { reason = 'crime:smuggling', minutes = 40, target = 8500 }, -- before the $2,000 to $8,000 the drop itself costs
        ['rsg-chopshop'] = { reason = 'crime:chopshop', minutes = 15, target = 1200 },
        ['rsg-stashhouse'] = { reason = 'crime:stashhouse', minutes = 40, target = 1200 },
        ['rsg-securityvan'] = { reason = 'crime:securityvan', minutes = 40, target = 1500 },
        ['rsg-jewelheist'] = { reason = 'crime:jewelheist', minutes = 60, target = 2000 },
        ['rsg-paletoheist'] = { reason = 'crime:paletoheist', minutes = 60, target = 2000 },
        ['rsg-casinoheist'] = { reason = 'crime:casinoheist', minutes = 120, target = 2000 },
        ['rsg-kortzheist'] = { reason = 'crime:kortzheist', minutes = 120, target = 2000 },
    },
}

-- Discord log (rsg-core webhook channel "economy").
Config.LogPayroll = true -- one entry for each payday
Config.LogTreasury = true -- treasury changes made by admins
