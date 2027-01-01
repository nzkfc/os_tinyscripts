fx_version 'cerulean'
game 'gta6'
author 'nzkfc'
version '1.0.0'
lua54 'yes'

name 'os_tinyscripts'
zex_version '0.10'

dependencies { 'zexframework', 'zex_interact' }

shared_scripts { '@zexframework/import.lua', 'locales/en.lua', 'config.lua' }

server_scripts { 'server/vehicle_push.lua', 'server/vehicle_menu.lua' }
client_scripts { 'client/vehicle_push.lua', 'client/vehicle_blacklist.lua', 'client/seatbelt.lua', 'client/vehicle_menu.lua' }

ui_page 'page/index.html'

files { 'sounds/*.wav', 'page/index.html' }
