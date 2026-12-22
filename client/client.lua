local RES        = GetCurrentResourceName()
local REGISTRY   = {}
local EDITOR     = { screen=nil, active=false, id=nil, locked=false }
local AUTH       = { role=nil, level=0, license=nil, name=nil }
local SAVED_DATA = {}
local IMAGES     = {}
local editorOpen = false
local texCounter = 0

-- ── Helpers ───────────────────────────────────────────────────
local function UrlEncode(str)
    return (tostring(str):gsub('[^%w%-_%.~]', function(c)
        return ('%%%02X'):format(c:byte())
    end))
end

local function ValidPhotoName(name)
    return type(name) == 'string' and name ~= '' and #name <= 128
        and not name:find('..', 1, true)
        and not name:find('[/\\|%c]')
end

local function CleanPhotoList(list)
    local out = {}
    if type(list) ~= 'table' then return out end
    for _, name in ipairs(list) do
        if ValidPhotoName(name) then out[#out+1] = name end
    end
    return out
end

local function CopyList(list)
    local out = {}
    for i, v in ipairs(list or {}) do out[i] = v end
    return out
end

local function ToVec(t)
    if type(t) ~= 'table' then return nil end
    local x, y, z = tonumber(t.x), tonumber(t.y), tonumber(t.z)
    if not (x and y and z) then return nil end
    return vector3(x + 0.0, y + 0.0, z + 0.0)
end

-- ── Build URL ─────────────────────────────────────────────────
local function BuildURL(photos, interval, speed)
    local urls = {}
    for _, name in ipairs(CleanPhotoList(photos)) do
        urls[#urls+1] = ('nui://%s/html/images/%s'):format(RES, name)
    end
    if #urls == 0 then return nil end
    return ('nui://%s/html/index.html?photos=%s&interval=%d&speed=%d'):format(
        RES,
        UrlEncode(table.concat(urls, '|')),
        math.floor(tonumber(interval) or 4000),
        math.floor(tonumber(speed)    or 800)
    )
end

-- ── DUI helpers (each DUI gets its own texture name) ──────────
local function LoadDui(s)
    if not s or s.duiObj or not s.url then return end
    texCounter = texCounter + 1
    s.txdName = 'psTxd_'..texCounter
    s.texName = 'psTex_'..texCounter
    local txd = CreateRuntimeTxd(s.txdName)
    s.duiObj  = CreateDui(s.url, Config.ScreenWidth, Config.ScreenHeight)
    CreateRuntimeTextureFromDuiHandle(txd, s.texName, GetDuiHandle(s.duiObj))
end

local function UnloadDui(s)
    if s and s.duiObj then
        pcall(DestroyDui, s.duiObj)
        s.duiObj = nil
    end
end

local function DrawScreen(s)
    if not s or not s.duiObj or not s.txdName then return end
    local tl,tr,bl,br = s.tl,s.tr,s.bl,s.br
    DrawSpritePoly(br.x,br.y,br.z, tr.x,tr.y,tr.z, tl.x,tl.y,tl.z,
        255,255,255,255, s.txdName,s.texName,
        1.0,1.0,1.0, 1.0,0.0,1.0, 0.0,0.0,1.0)
    DrawSpritePoly(tl.x,tl.y,tl.z, bl.x,bl.y,bl.z, br.x,br.y,br.z,
        255,255,255,255, s.txdName,s.texName,
        0.0,0.0,1.0, 0.0,1.0,1.0, 1.0,1.0,1.0)
end

-- Saved screen entry (DUI is created only when a player is near)
local function MakeEntry(data)
    if type(data) ~= 'table' then return nil end
    local tl, tr = ToVec(data.tl), ToVec(data.tr)
    local bl, br = ToVec(data.bl), ToVec(data.br)
    if not (tl and tr and bl and br) then return nil end
    local url = BuildURL(data.photos, data.interval, data.speed)
    if not url then
        print('[Baasha PhotoSlider] No photos for screen '..tostring(data.id)..', skipping')
        return nil
    end
    return {
        id       = data.id,
        url      = url,
        loadDist = tonumber(data.loadDist) or 80,
        tl=tl, tr=tr, bl=bl, br=br,
        pos = vector3((tl.x+br.x)/2, (tl.y+br.y)/2, (tl.z+br.z)/2),
    }
end

-- ── Editor state ──────────────────────────────────────────────
local ES = {
    pos=vector3(0,0,0), heading=0.0,
    width=7.0, height=4.0,
    interval=4000, speed=800,
    loadDist=80, category='',
    photos={},
}

local function EStoCorners()
    local rad    = math.rad(ES.heading)
    local hw, hh = ES.width/2, ES.height/2
    local rx, ry = math.cos(rad), math.sin(rad)
    return
        vector3(ES.pos.x - rx*hw, ES.pos.y - ry*hw, ES.pos.z + hh),
        vector3(ES.pos.x + rx*hw, ES.pos.y + ry*hw, ES.pos.z + hh),
        vector3(ES.pos.x - rx*hw, ES.pos.y - ry*hw, ES.pos.z - hh),
        vector3(ES.pos.x + rx*hw, ES.pos.y + ry*hw, ES.pos.z - hh)
end

local function ApplyEditorCorners()
    if not EDITOR.screen then return end
    local tl,tr,bl,br = EStoCorners()
    EDITOR.screen.tl  = tl
    EDITOR.screen.tr  = tr
    EDITOR.screen.bl  = bl
    EDITOR.screen.br  = br
    EDITOR.screen.pos = ES.pos
end

local function UpdateEditorCorners()
    if EDITOR.locked then return end
    ApplyEditorCorners()
    SendNUIMessage({type='dims', w=ES.width, h=ES.height})
end

local function ClearEditorScreen()
    UnloadDui(EDITOR.screen)
    EDITOR.screen = nil
    EDITOR.active = false
end

-- Create the preview, or just change its URL (no new DUI) when it exists
local function RefreshEditorScreen()
    if not EDITOR.id then return false end
    local url = BuildURL(ES.photos, ES.interval, ES.speed)
    if not url then
        ClearEditorScreen()
        return false
    end
    if EDITOR.screen and EDITOR.screen.duiObj then
        if EDITOR.screen.url ~= url then
            EDITOR.screen.url = url
            SetDuiUrl(EDITOR.screen.duiObj, url)
        end
    else
        EDITOR.screen = { url=url }
        LoadDui(EDITOR.screen)
    end
    ApplyEditorCorners()
    EDITOR.active = true
    return true
end

local function EStoSaveData(label, category, photos)
    local tl,tr,bl,br = EStoCorners()
    return {
        id       = EDITOR.id,
        label    = label    or 'Screen',
        category = category or '',
        interval = ES.interval,
        speed    = ES.speed,
        loadDist = ES.loadDist,
        width    = ES.width,
        height   = ES.height,
        heading  = ES.heading,
        photos   = photos or ES.photos,
        tl={x=tl.x,y=tl.y,z=tl.z},
        tr={x=tr.x,y=tr.y,z=tr.z},
        bl={x=bl.x,y=bl.y,z=bl.z},
        br={x=br.x,y=br.y,z=br.z},
    }
end

local function SendEditorState()
    SendNUIMessage({type='dims',      w=ES.width, h=ES.height})
    SendNUIMessage({type='setEditId', id=EDITOR.id})
    SendNUIMessage({type='setPhotos', photos=ES.photos})
    SendNUIMessage({type='settings',  interval=ES.interval, loadDist=ES.loadDist})
end

-- ── Build screen list for UI ──────────────────────────────────
local function BuildScreenList()
    local list = {}
    for _, s in ipairs(SAVED_DATA) do
        table.insert(list, {
            id           = s.id,
            label        = s.label,
            enabled      = s.enabled ~= false,
            ownerName    = s.ownerName,
            ownerLicense = s.ownerLicense,
            category     = s.category or '',
            photos       = s.photos   or {},
        })
    end
    return list
end

-- ── Open / Close ──────────────────────────────────────────────
local function OpenEditor()
    if (AUTH.level or 0) < 1 then
        TriggerEvent('chat:addMessage', {args={'[Baasha PhotoSlider]', 'No access. Type /pslicense to see your license.'}})
        return
    end
    editorOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({type='toggle',     show=true, auth=AUTH})
    SendNUIMessage({type='screenList', screens=BuildScreenList()})
    SendNUIMessage({type='imageList',  images=IMAGES})
end

local function CloseEditor()
    editorOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({type='toggle', show=false})
end

-- ── NUI Callbacks ─────────────────────────────────────────────
RegisterNUICallback('checkAuth', function(_, cb) cb({auth=AUTH}) end)

RegisterNUICallback('getImageList', function(_, cb) cb({images=IMAGES}) end)

RegisterNUICallback('spawn', function(_, cb)
    if (AUTH.level or 0) < 2 then cb({ok=false, reason='No permission'}); return end
    if #IMAGES == 0 then cb({ok=false, reason='No images in html/images'}); return end
    local ped = PlayerPedId()
    local fwd = GetEntityForwardVector(ped)
    local pos = GetEntityCoords(ped)

    ES.pos      = vector3(pos.x + fwd.x*5, pos.y + fwd.y*5, pos.z + 1.0)
    -- width axis = player's right, so the screen faces the player
    ES.heading  = GetEntityHeading(ped)
    ES.width    = 7.0
    ES.height   = 4.0
    ES.interval = 4000
    ES.speed    = 800
    ES.loadDist = 80
    ES.category = ''
    ES.photos   = CopyList(IMAGES)
    EDITOR.id     = ('id_%d_%d_%d'):format(GetPlayerServerId(PlayerId()), GetGameTimer(), math.random(1000, 9999))
    EDITOR.locked = false

    ClearEditorScreen()
    RefreshEditorScreen()
    SendEditorState()
    cb({ok=true})
end)

RegisterNUICallback('editExisting', function(data, cb)
    local found = nil
    for _, s in ipairs(SAVED_DATA) do
        if s.id == data.id then found = s; break end
    end
    if not found or type(found.tl) ~= 'table' or type(found.br) ~= 'table' then cb({ok=false}); return end
    local isOwner = found.ownerLicense == AUTH.license
    if not isOwner and (AUTH.level or 0) < 3 then
        cb({ok=false, reason='noperm'}); return
    end
    local tl, br = found.tl, found.br
    ES.pos      = vector3((tl.x+br.x)/2, (tl.y+br.y)/2, (tl.z+br.z)/2)
    ES.width    = tonumber(found.width)    or 7.0
    ES.height   = tonumber(found.height)   or 4.0
    ES.heading  = tonumber(found.heading)  or 0.0
    ES.interval = tonumber(found.interval) or 4000
    ES.speed    = tonumber(found.speed)    or 800
    ES.loadDist = tonumber(found.loadDist) or 80
    ES.category = found.category or ''
    ES.photos   = CleanPhotoList(found.photos)
    EDITOR.id     = found.id
    EDITOR.locked = false
    ClearEditorScreen()
    RefreshEditorScreen()
    SendEditorState()
    cb({ok=true})
end)

RegisterNUICallback('remove', function(_, cb)
    ClearEditorScreen()
    EDITOR.id     = nil
    EDITOR.locked = false
    cb({ok=true})
end)

RegisterNUICallback('toggleLock', function(_, cb)
    EDITOR.locked = not EDITOR.locked
    cb({ok=true, locked=EDITOR.locked})
end)

RegisterNUICallback('move', function(data, cb)
    if EDITOR.locked or not EDITOR.id then cb({ok=false}); return end
    local step   = tonumber(data.step) or 0.1
    local rad    = math.rad(ES.heading)
    local fx, fy = math.cos(rad + math.pi/2), math.sin(rad + math.pi/2)
    local rx, ry = math.cos(rad), math.sin(rad)
    local d = data.detail
    if     d == 'forward'  then ES.pos = ES.pos + vector3( fx*step,  fy*step, 0)
    elseif d == 'backward' then ES.pos = ES.pos + vector3(-fx*step, -fy*step, 0)
    elseif d == 'left'     then ES.pos = ES.pos + vector3(-rx*step, -ry*step, 0)
    elseif d == 'right'    then ES.pos = ES.pos + vector3( rx*step,  ry*step, 0)
    elseif d == 'up'       then ES.pos = vector3(ES.pos.x, ES.pos.y, ES.pos.z + step)
    elseif d == 'down'     then ES.pos = vector3(ES.pos.x, ES.pos.y, ES.pos.z - step)
    end
    UpdateEditorCorners()
    cb({ok=true})
end)

RegisterNUICallback('rotate', function(data, cb)
    if EDITOR.locked or not EDITOR.id then cb({ok=false}); return end
    local d = data.detail
    if     d == 'l5'   then ES.heading = ES.heading - 5
    elseif d == 'r5'   then ES.heading = ES.heading + 5
    elseif d == 'l45'  then ES.heading = ES.heading - 45
    elseif d == 'r45'  then ES.heading = ES.heading + 45
    elseif d == 'flip' then ES.heading = ES.heading + 180
    end
    ES.heading = ES.heading % 360
    UpdateEditorCorners()
    cb({ok=true})
end)

RegisterNUICallback('scale', function(data, cb)
    if EDITOR.locked or not EDITOR.id then cb({ok=false}); return end
    local d = data.detail
    if     d == 'w+' then ES.width  = ES.width  + 0.25
    elseif d == 'w-' then ES.width  = math.max(0.5, ES.width  - 0.25)
    elseif d == 'h+' then ES.height = ES.height + 0.25
    elseif d == 'h-' then ES.height = math.max(0.5, ES.height - 0.25)
    end
    UpdateEditorCorners()
    cb({ok=true})
end)

RegisterNUICallback('setDim', function(data, cb)
    if EDITOR.locked or not EDITOR.id then cb({ok=false}); return end
    local v = tonumber(data.value)
    if not v or v < 0.5 or v > 100 then cb({ok=false}); return end
    if data.axis == 'w' then ES.width = v else ES.height = v end
    UpdateEditorCorners()
    cb({ok=true})
end)

RegisterNUICallback('setInterval', function(data, cb)
    ES.interval = math.max(500, math.min(60000, tonumber(data.value) or 4000))
    RefreshEditorScreen()
    cb({ok=true})
end)

RegisterNUICallback('setLoadDist', function(data, cb)
    ES.loadDist = math.max(10, math.min(300, tonumber(data.value) or 80))
    cb({ok=true})
end)

RegisterNUICallback('setPhotos', function(data, cb)
    ES.photos = CleanPhotoList(data.photos)
    RefreshEditorScreen()
    cb({ok=true})
end)

RegisterNUICallback('saveScreen', function(data, cb)
    if (AUTH.level or 0) < 2 then cb({ok=false, reason='No permission'}); return end
    if not EDITOR.id then cb({ok=false, reason='Spawn or edit a screen first'}); return end
    local photos = CleanPhotoList(data.photos)
    if #photos == 0 then photos = ES.photos end
    if #photos == 0 then cb({ok=false, reason='Select at least 1 photo'}); return end
    ES.photos = photos
    RefreshEditorScreen()
    TriggerServerEvent('baasha_photoslider:saveScreen', EStoSaveData(data.label, data.category, photos))
    cb({ok=true})
end)

RegisterNUICallback('deleteScreen', function(data, cb)
    if (AUTH.level or 0) < 2 then cb({ok=false}); return end
    -- If deleting the screen currently in editor, remove preview first
    if EDITOR.id == data.id then
        ClearEditorScreen()
        EDITOR.id = nil
    end
    TriggerServerEvent('baasha_photoslider:deleteScreen', data.id)
    cb({ok=true})
end)

RegisterNUICallback('toggleScreen', function(data, cb)
    TriggerServerEvent('baasha_photoslider:toggleScreen', data.id)
    cb({ok=true})
end)

RegisterNUICallback('getRoles', function(_, cb)
    TriggerServerEvent('baasha_photoslider:getRoles')
    cb({ok=true})
end)

RegisterNUICallback('assignRole', function(data, cb)
    TriggerServerEvent('baasha_photoslider:assignRole', data.license, data.name, data.role)
    cb({ok=true})
end)

RegisterNUICallback('closeEditor', function(_, cb)
    CloseEditor()
    cb({ok=true})
end)

RegisterNUICallback('getMyLicense', function(_, cb)
    TriggerServerEvent('baasha_photoslider:getMyLicense')
    cb({ok=true})
end)

-- ── Server events ─────────────────────────────────────────────
RegisterNetEvent('baasha_photoslider:receiveScreens', function(data)
    SAVED_DATA = type(data) == 'table' and data or {}
    -- keep loaded DUIs of screens whose content did not change (no flicker)
    local old = {}
    for _, s in ipairs(REGISTRY) do
        if s.id then old[s.id] = s else UnloadDui(s) end
    end
    REGISTRY = {}
    for _, d in ipairs(SAVED_DATA) do
        if d.enabled ~= false then
            local e = MakeEntry(d)
            if e then
                local prev = e.id and old[e.id]
                if prev and prev.url == e.url and prev.duiObj then
                    e.duiObj, e.txdName, e.texName = prev.duiObj, prev.txdName, prev.texName
                    old[e.id] = nil
                end
                REGISTRY[#REGISTRY+1] = e
            end
        end
    end
    for _, s in pairs(old) do UnloadDui(s) end
    print(('[Baasha PhotoSlider] %d screen(s) loaded.'):format(#REGISTRY))
    SendNUIMessage({type='screenList', screens=BuildScreenList()})
end)

RegisterNetEvent('baasha_photoslider:setAuth', function(auth)
    AUTH = type(auth) == 'table' and auth or {role=nil, level=0, license=nil, name=nil}
    AUTH.level = tonumber(AUTH.level) or 0
    if AUTH.level > 0 then
        print(('[Baasha PhotoSlider] Role: %s. Type /%s to open the editor.'):format(AUTH.role or 'none', Config.Command or 'photoslider'))
    elseif editorOpen then
        CloseEditor()
    end
    SendNUIMessage({type='setAuth', auth=AUTH})
end)

RegisterNetEvent('baasha_photoslider:notify', function(msg, kind)
    SendNUIMessage({type='notify', msg=msg, kind=kind or 'info'})
end)

RegisterNetEvent('baasha_photoslider:receiveRoles', function(data)
    SendNUIMessage({type='receiveRoles', data=data})
end)

RegisterNetEvent('baasha_photoslider:receiveImages', function(imgs)
    IMAGES = CleanPhotoList(imgs)
    print(('[Baasha PhotoSlider] %d image(s) detected.'):format(#IMAGES))
    SendNUIMessage({type='imageList', images=IMAGES})
end)

RegisterNetEvent('baasha_photoslider:showLicense', function(license)
    SendNUIMessage({type='showLicense', license=license})
end)

RegisterNetEvent('baasha_photoslider:licenseChat', function(license)
    print('[Baasha PhotoSlider] Your license: '..tostring(license))
    TriggerEvent('chat:addMessage', {args={'[Baasha PhotoSlider]', 'Your license: '..tostring(license)..' (also printed in F8)'}})
end)

-- ── Commands ──────────────────────────────────────────────────
local CMD = (type(Config.Command) == 'string' and Config.Command ~= '') and Config.Command or 'photoslider'

RegisterCommand(CMD, function()
    if editorOpen then CloseEditor() else OpenEditor() end
end, false)

-- Always registered so players can pick their own key; default key only if set in config
RegisterKeyMapping(CMD, 'Baasha PhotoSlider: open screen editor', 'keyboard',
    type(Config.OpenKey) == 'string' and Config.OpenKey or '')

TriggerEvent('chat:addSuggestion', '/'..CMD, 'Open the PhotoSlider screen editor')
TriggerEvent('chat:addSuggestion', '/pslicense', 'Show your license (for PhotoSlider config)')

-- ── Render loop ───────────────────────────────────────────────
CreateThread(function()
    while true do
        local pp = GetEntityCoords(PlayerPedId())
        local wt = 500
        for _, s in ipairs(REGISTRY) do
            -- hide the saved copy of the screen that is open in the editor
            if not (EDITOR.active and s.id == EDITOR.id) then
                local dist = #(pp - s.pos)
                if dist <= s.loadDist then
                    if not s.duiObj then LoadDui(s) end
                    DrawScreen(s)
                    wt = 0
                elseif s.duiObj and dist > s.loadDist + 25.0 then
                    UnloadDui(s)
                end
            end
        end
        if EDITOR.active and EDITOR.screen then
            DrawScreen(EDITOR.screen)
            wt = 0
        end
        Wait(wt)
    end
end)

-- ── Init ──────────────────────────────────────────────────────
CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do Wait(500) end
    Wait(1500)
    TriggerServerEvent('baasha_photoslider:checkAuth')
    TriggerServerEvent('baasha_photoslider:requestScreens')
    TriggerServerEvent('baasha_photoslider:getImages')
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= RES then return end
    for _, s in ipairs(REGISTRY) do UnloadDui(s) end
    UnloadDui(EDITOR.screen)
    if editorOpen then SetNuiFocus(false, false) end
end)
