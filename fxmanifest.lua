fx_version 'cerulean'
game 'gta5'
name 'rsg-cartheft'
author 'RexShack'
version '1.0.0'
repository 'https://github.com/Rexshack-FiveM/rsg-cartheft'
description 'RSG car theft to order for FiveM for GTA V Enhanced: take an order, find the car, pick its lock and bring it to the garage in one piece'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/locations.lua' }
client_scripts { 'client/main.lua', 'client/pick.lua', 'client/car.lua' }
server_scripts { '@rsg-core/shared/economy.lua', 'server/main.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'rsg-inventory' }
