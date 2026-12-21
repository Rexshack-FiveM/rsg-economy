local core = exports['rsg-core']
local E = Economy

local function wageOf(job)
    local by = Config.Payroll.Wages[job.name]
    return (by and by[job.grade]) or Config.Payroll.Default
end

local function payday()
    if E.V.payroll < 1 then return end
    local fromTreasury = Config.Payroll.Mode == 'treasury'
    local paid, gross, taxTotal, skipped = 0, 0, 0, 0
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        local d = src and core:GetPlayerData(src)
        if d and d.job and not d.metadata.dead then
            local wage = math.tointeger(wageOf(d.job))
            if wage and wage > 0 then
                local tax = math.floor(wage * E.V.tax_income / 100)
                local net = wage - tax
                if net > 0 then
                    if fromTreasury and not E.withdraw(net, 'payroll', 'rsg-economy') then
                        skipped = skipped + 1
                        exports['rsg-core']:Notify(src, { description = L('payroll_empty'), type = 'warn', icon = 'money' })
                    elseif core:AddMoney(src, Config.Payroll.Account, net, 'payroll') then
                        if not fromTreasury and tax > 0 then E.deposit(tax, 'income tax', 'rsg-economy') end
                        paid, gross, taxTotal = paid + 1, gross + wage, taxTotal + tax
                        exports['rsg-core']:Notify(src, { description = L('payroll_paid', net, tax), type = 'success', icon = 'money' })
                    elseif fromTreasury then
                        E.deposit(net, 'payroll returned', 'rsg-economy') -- the player could not receive it
                    end
                end
            end
        end
    end
    if Config.LogPayroll and (paid > 0 or skipped > 0) then
        exports['rsg-core']:Log('economy', 'payroll', {
            title = skipped > 0 and 'Payday: the treasury ran out' or 'Payday', level = skipped > 0 and 'warn' or 'success',
            fields = { { name = 'Paid', value = paid .. ' players' }, { name = 'Gross wages', value = '$' .. gross }, { name = 'Income tax', value = '$' .. taxTotal },
                { name = 'Mode', value = Config.Payroll.Mode }, { name = 'Not paid', value = tostring(skipped) }, { name = 'Treasury', value = '$' .. E.treasury() } },
        })
    end
end

CreateThread(function()
    while true do
        Wait(math.max(1, Config.Payroll.Minutes) * 60000)
        payday()
    end
end)
