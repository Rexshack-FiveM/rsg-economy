fx_version 'cerulean'
game 'gta5'
name 'rsg-economy'
author 'RexShack'
version '1.2.21'
repository 'https://github.com/Rexshack-FiveM/rsg-economy'
description 'RSG economy for FiveM for GTA V Enhanced: treasury, taxes and fees, price multipliers, demand pricing, payroll and a money ledger'
shared_scripts { '@rsg-core/shared/locale.lua', 'shared/config.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/main.lua', 'server/payroll.lua' }
files { 'locales/*.json' }
dependencies { 'rsg-core', 'oxmysql' }
