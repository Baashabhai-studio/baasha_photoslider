fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'baasha_photoslider'
description 'Baasha PhotoSlider - photo slideshow billboards with in-game editor'
version '1.0.1'
author 'Baasha Bhai Studio'

client_scripts { 'config.lua', 'client/client.lua' }
server_scripts { 'config.lua', 'server/server.lua' }

files {
    'html/editor.html',
    'html/index.html',
    'html/img/logo.png',
    'html/images/*.png',
    'html/images/*.jpg',
    'html/images/*.jpeg',
    'html/images/*.webp',
}

ui_page 'html/editor.html'
