fx_version 'cerulean'
game 'gta5'
name 'rsg-races'
author 'RexShack'
version '1.0.1'
repository 'https://github.com/Rexshack-FiveM/rsg-races'
description 'RSG races for FiveM for GTA V Enhanced: street, sea and off-road races, bicycle time trials and skydives, with entry fees and leaderboards'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/routes.lua' }
client_scripts { 'client/main.lua', 'client/race.lua', 'client/police.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/main.lua', 'server/race.lua', 'server/police.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'oxmysql' }
