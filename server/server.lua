local RES     = GetCurrentResourceName()
local screens = {}
local roles   = {}
local IMAGE_CACHE = {}
local IMAGE_SET   = {}

-- ── File helpers ──────────────────────────────────────────────
local function LoadJSON(file)
    local raw = LoadResourceFile(RES, file)
    if raw and raw ~= '' then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == 'table' then return data end
    end
    return {}
end

local function SaveJSON(file, data)
    local ok, str = pcall(json.encode, data)
    if ok and str then SaveResourceFile(RES, file, str, -1) end
end

-- ── Small validators ──────────────────────────────────────────
local function Num(v, def, min, max)
    v = tonumber(v)
    if not v or v ~= v then return def end
    if min and v < min then v = min end
    if max and v > max then v = max end
    return v
end

local function Text(s, maxLen, def)
    if type(s) ~= 'string' then return def end
    s = s:gsub('%c', ''):sub(1, maxLen)
    if s == '' then return def end
    return s
end

local function Vec(t)
    if type(t) ~= 'table' then return nil end
    local x, y, z = tonumber(t.x), tonumber(t.y), tonumber(t.z)
    if not (x and y and z) or x ~= x or y ~= y or z ~= z then return nil end
    return {x=x, y=y, z=z}
end

local function NewId()
    return ('id_srv_%d_%d'):format(os.time(), math.random(100000, 999999))
end

-- ── Role helpers ──────────────────────────────────────────────
local function GetLicense(src)
    return GetPlayerIdentifierByType(tostring(src), 'license')
end

local function IsConfigSuperAdmin(lic)
    if not lic then return false end
    for _, sl in ipairs(Config.SuperAdmins or {}) do
        if sl == lic then return true end
    end
    return false
end

local function GetRole(src)
    local lic = GetLicense(src)
    if IsConfigSuperAdmin(lic) then return 'superadmin' end
    if Config.AdminAce and Config.AdminAce ~= '' and IsPlayerAceAllowed(tostring(src), Config.AdminAce) then
        return 'superadmin'
    end
    if lic and roles[lic] and Config.Roles[roles[lic].role] then return roles[lic].role end
    return nil
end

local function GetRoleLevel(role)
    if not role then return 0 end
    return Config.Roles[role] and Config.Roles[role].level or 0
end

local function HasPerm(src, perm)
    local role = GetRole(src)
    if not role then return false end
    local allowed = Config.Permissions[perm]
    if not allowed then return false end
    for _, r in ipairs(allowed) do
        if r == role then return true end
    end
    return false
end

local function Notify(src, msg, kind)
    TriggerClientEvent('baasha_photoslider:notify', src, msg, kind or 'info')
end

local function BroadcastScreens()
    TriggerClientEvent('baasha_photoslider:receiveScreens', -1, screens)
end

local function SendAuth(src)
    local role = GetRole(src)
    TriggerClientEvent('baasha_photoslider:setAuth', src, {
        role    = role,
        level   = GetRoleLevel(role),
        license = GetLicense(src),
        name    = GetPlayerName(src),
    })
end

-- simple per-player cooldown against event spam
local lastAction = {}
local function RateLimited(src, key, ms)
    local now = GetGameTimer()
    lastAction[src] = lastAction[src] or {}
    local last = lastAction[src][key]
    if last and now - last < ms then return true end
    lastAction[src][key] = now
    return false
end

AddEventHandler('playerDropped', function()
    lastAction[source] = nil
end)

local function FindScreen(id)
    if type(id) ~= 'string' then return nil end
    for i, s in ipairs(screens) do
        if s.id == id then return i, s end
    end
    return nil
end

-- ── Image auto-detect ─────────────────────────────────────────
local imageExts = {'png','jpg','jpeg','webp'}

local function ValidImageName(name)
    return type(name) == 'string' and name ~= '' and #name <= 128
        and not name:find('..', 1, true)
        and not name:find('[/\\|%c]')
        and name:lower():match('%.([%w]+)$') ~= nil
end

local function ScanImages()
    local found, seen = {}, {}
    local function add(name)
        if seen[name] or not ValidImageName(name) then return end
        local data = LoadResourceFile(RES, 'html/images/'..name)
        if data and #data > 0 then
            seen[name] = true
            found[#found+1] = name
        end
    end
    -- photo1..photo200 are found automatically
    for i = 1, 200 do
        for _, ext in ipairs(imageExts) do add('photo'..i..'.'..ext) end
    end
    -- other names come from html/images/list.txt (one per line)
    local list = LoadResourceFile(RES, 'html/images/list.txt')
    if list then
        for rawLine in list:gmatch('[^\r\n]+') do
            local line = rawLine:match('^%s*(.-)%s*$')
            if line ~= '' and not line:find('^#') and not line:find('^%-%-') then
                local ext = line:lower():match('%.(%w+)$')
                local okExt = false
                for _, e in ipairs(imageExts) do if e == ext then okExt = true end end
                if okExt then add(line) end
            end
        end
    end
    IMAGE_CACHE, IMAGE_SET = found, seen
    return found
end

-- ── Init ──────────────────────────────────────────────────────
local function Init()
    screens = LoadJSON('screens.json')
    roles   = LoadJSON('roles.json')
    ScanImages()
    print(('[Baasha PhotoSlider] %d screen(s), %d image(s) loaded.'):format(#screens, #IMAGE_CACHE))
end

Init()

-- ── Auth ──────────────────────────────────────────────────────
RegisterNetEvent('baasha_photoslider:checkAuth', function()
    local src = source
    SendAuth(src)
end)

RegisterNetEvent('baasha_photoslider:requestScreens', function()
    local src = source
    TriggerClientEvent('baasha_photoslider:receiveScreens', src, screens)
end)

-- ── Screens ───────────────────────────────────────────────────
RegisterNetEvent('baasha_photoslider:saveScreen', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    if RateLimited(src, 'save', 1000) then return end
    local lic = GetLicense(src)

    local tl, tr, bl, br = Vec(data.tl), Vec(data.tr), Vec(data.bl), Vec(data.br)
    if not (tl and tr and bl and br) then Notify(src, '❌ Bad screen position', 'error'); return end

    local photos = {}
    if type(data.photos) == 'table' then
        for _, name in ipairs(data.photos) do
            if IMAGE_SET[name] and #photos < 100 then photos[#photos+1] = name end
        end
    end
    if #photos == 0 then Notify(src, '❌ Select at least 1 existing photo', 'error'); return end

    local id = data.id
    if type(id) ~= 'string' or #id > 64 or not id:match('^[%w_%-]+$') then id = NewId() end

    local clean = {
        id       = id,
        label    = Text(data.label, 48, 'Screen'),
        category = Text(data.category, 32, ''),
        interval = Num(data.interval, 4000, 500, 60000),
        speed    = Num(data.speed, 800, 0, 5000),
        loadDist = Num(data.loadDist, 80, 10, 300),
        width    = Num(data.width, 7.0, 0.5, 100),
        height   = Num(data.height, 4.0, 0.5, 100),
        heading  = Num(data.heading, 0.0, -100000, 100000),
        photos   = photos,
        tl=tl, tr=tr, bl=bl, br=br,
    }

    local idx, existing = FindScreen(id)
    if existing then
        local isOwner = existing.ownerLicense == lic
        local perm    = isOwner and 'canEditOwn' or 'canEditOthers'
        if not HasPerm(src, perm) then
            Notify(src, isOwner and '⛔ No permission' or '⛔ Can only edit your own screens', 'error'); return
        end
        -- keep owner and on/off state
        clean.ownerLicense = existing.ownerLicense
        clean.ownerName    = existing.ownerName
        clean.createdAt    = existing.createdAt
        clean.enabled      = existing.enabled
        screens[idx] = clean
    else
        if not HasPerm(src, 'canSpawn') then Notify(src, '⛔ No permission', 'error'); return end
        clean.ownerLicense = lic
        clean.ownerName    = GetPlayerName(src)
        clean.createdAt    = os.time()
        clean.enabled      = true
        table.insert(screens, clean)
    end

    SaveJSON('screens.json', screens)
    BroadcastScreens()
    Notify(src, '✅ Screen saved!', 'success')
end)

RegisterNetEvent('baasha_photoslider:deleteScreen', function(screenId)
    local src = source
    if RateLimited(src, 'delete', 500) then return end
    local lic = GetLicense(src)
    local idx, s = FindScreen(screenId)
    if not idx then return end
    local isOwner = s.ownerLicense == lic
    if not HasPerm(src, isOwner and 'canDeleteOwn' or 'canDeleteOthers') then
        Notify(src, '⛔ No permission', 'error'); return
    end
    table.remove(screens, idx)
    SaveJSON('screens.json', screens)
    BroadcastScreens()
    Notify(src, '🗑 Screen deleted!', 'success')
end)

RegisterNetEvent('baasha_photoslider:toggleScreen', function(screenId)
    local src = source
    if RateLimited(src, 'toggle', 500) then return end
    local lic = GetLicense(src)
    local idx, s = FindScreen(screenId)
    if not idx then return end
    local isOwner = s.ownerLicense == lic
    if not HasPerm(src, isOwner and 'canEditOwn' or 'canEditOthers') then
        Notify(src, '⛔ No permission', 'error'); return
    end
    s.enabled = not (s.enabled ~= false)
    SaveJSON('screens.json', screens)
    BroadcastScreens()
end)

-- ── Roles ─────────────────────────────────────────────────────
local function SendRoles(src)
    local online = {}
    for _, pid in ipairs(GetPlayers()) do
        local role = GetRole(pid)
        table.insert(online, {
            id=pid, name=GetPlayerName(pid),
            license=GetLicense(pid), role=role, level=GetRoleLevel(role),
        })
    end
    local saved = {}
    for lic, data in pairs(roles) do
        table.insert(saved, {license=lic, name=data.name, role=data.role})
    end
    TriggerClientEvent('baasha_photoslider:receiveRoles', src, {online=online, saved=saved})
end

RegisterNetEvent('baasha_photoslider:assignRole', function(targetLicense, targetName, newRole)
    local src = source
    if RateLimited(src, 'role', 300) then return end
    if not HasPerm(src, 'canManageRoles') then
        Notify(src, '⛔ Only Super Admins can manage roles', 'error'); return
    end
    if type(targetLicense) ~= 'string' or not targetLicense:match('^license:%w+$') then
        Notify(src, '❌ Bad license', 'error'); return
    end
    if newRole ~= 'none' and not Config.Roles[newRole] then
        Notify(src, '❌ Unknown role', 'error'); return
    end
    if IsConfigSuperAdmin(targetLicense)
        or (roles[targetLicense] and roles[targetLicense].role == 'superadmin' and targetLicense ~= GetLicense(src)) then
        Notify(src, '⛔ Cannot modify a Super Admin', 'error'); return
    end
    targetName = Text(targetName, 64, 'Unknown')
    if newRole == 'none' then
        roles[targetLicense] = nil
    else
        roles[targetLicense] = {role=newRole, name=targetName, assignedBy=GetLicense(src)}
    end
    SaveJSON('roles.json', roles)
    Notify(src, '✅ Role updated: '..targetName..' → '..newRole, 'success')
    -- Refresh auth for target if online
    for _, pid in ipairs(GetPlayers()) do
        if GetLicense(pid) == targetLicense then
            SendAuth(tonumber(pid))
            break
        end
    end
    SendRoles(src)
end)

RegisterNetEvent('baasha_photoslider:getRoles', function()
    local src = source
    if not HasPerm(src, 'canManageRoles') then return end
    SendRoles(src)
end)

RegisterNetEvent('baasha_photoslider:getMyLicense', function()
    local src = source
    TriggerClientEvent('baasha_photoslider:showLicense', src, GetLicense(src) or 'not found')
end)

-- Works for everyone, also without a role: shows the license to put in config.lua
RegisterCommand('pslicense', function(src)
    if src == 0 then print('[Baasha PhotoSlider] Use this command in game.'); return end
    TriggerClientEvent('baasha_photoslider:licenseChat', src, GetLicense(src) or 'not found')
end, false)

RegisterNetEvent('baasha_photoslider:getImages', function()
    local src = source
    TriggerClientEvent('baasha_photoslider:receiveImages', src, IMAGE_CACHE)
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= RES then return end
    Wait(2000)
    BroadcastScreens()
    TriggerClientEvent('baasha_photoslider:receiveImages', -1, IMAGE_CACHE)
    for _, pid in ipairs(GetPlayers()) do SendAuth(tonumber(pid)) end
end)
