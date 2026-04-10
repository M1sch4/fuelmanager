fx_version 'cerulean'
game 'gta5'

author 'M1scha'
description 'Fuel Management System'
version '1.0.0'

shared_scripts {
    'config.lua'
}

client_scripts {
    'client.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/zapf_benzin.png',
    'html/zapf_diesel.png',
    'html/zapf_elektro.png'
}

dependencies {
    'qb-core',
    'oxmysql',
    'ox_lib'
} 