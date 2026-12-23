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
        taxi = { [0] = 25, [1] = 35, [2] = 50 }, -- drivers earn most of their money from fares (rsg-taxi)
        pizza = { [0] = 25, [1] = 35, [2] = 50 }, -- riders earn most of their money from deliveries (rsg-pizza)
        tow = { [0] = 25, [1] = 35, [2] = 50 }, -- drivers earn most of their money from towing (rsg-tow)
        salvage = { [0] = 25, [1] = 35, [2] = 50 }, -- divers earn most of their money from salvage (rsg-salvage)
        garbage = { [0] = 25, [1] = 35, [2] = 50 }, -- collectors earn most of their money from rounds (rsg-garbage)
        mechanic = { [0] = 25, [1] = 35, [2] = 50 }, -- mechanics earn most of their money from repairs (rsg-mechanic)
        realestate = { [0] = 25, [1] = 35, [2] = 50 }, -- estate agents earn most of their money from viewings and commission (rsg-realestate)
    },
}

-- Money moves whose reason starts with one of these are not counted as money created or removed in the statistics
-- (moving cash to the bank, giving money to another player, refunds).
Config.Neutral = { 'transfer', 'refund' }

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

-- Discord log (rsg-core webhook channel "economy").
Config.LogPayroll = true -- one entry for each payday
Config.LogTreasury = true -- treasury changes made by admins
