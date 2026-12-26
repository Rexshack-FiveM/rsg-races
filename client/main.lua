-- The starts on the map, the page, and the panel while waiting for a race. The server decides everything that matters.
Race = { run = nil }                  -- run: the race this player is in, see race.lua
local page, opening = false, false
local lobby                           -- the race this player waits for, with till = game time of the start
local blips, zones, waitBlip = {}, {}, nil
local loggedIn = exports['rsg-core']:GetPlayerData() ~= nil
local GENERIC = { ok = false, err = 'err_generic' }

function Race.notify(key, kind, ...) exports['rsg-core']:Notify({ description = L(key, ...), type = kind, icon = 'car' }) end
function Race.blip(pos, cfg, text, short)
    local b = AddBlipForCoord(pos.x, pos.y, pos.z)
    SetBlipSprite(b, cfg.sprite)
    SetBlipColour(b, cfg.colour)
    SetBlipScale(b, cfg.scale)
    SetBlipAsShortRange(b, short == true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandSetBlipName(b)
    return b
end
function Race.unblip(b) if b and DoesBlipExist(b) then RemoveBlip(b) end end
function Race.hud(data)
    data.action = 'hud'
    data.position = Config.PanelPosition
    SendNUIMessage(data)
end
local function startOf(i)
    local r = Config.Routes[i]
    return r.start or r.slots[1]
end
local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

---------------------------------------------------------------- the page and the mouse
local function closePage()
    if not page then return end
    page = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end
Race.closePage = closePage

-- What the page has to know about the routes; it does not change, so it is made once.
local routes
local function routeList()
    if routes then return routes end
    routes = {}
    for i, r in ipairs(Config.Routes) do
        local from, metres, line = r.top or r.slots[1], 0.0, {}
        from = vector3(from.x, from.y, from.z)
        line[1] = { math.floor(from.x), math.floor(from.y) }
        for n, p in ipairs(r.points) do
            metres = metres + #(p - from)
            from = p
            line[n + 1] = { math.floor(p.x), math.floor(p.y) }
        end
        local kind, at = Config.Kinds[r.kind], startOf(i)
        routes[i] = { kind = r.kind, name = r.name, metres = math.floor(metres), points = #r.points, line = line, circuit = r.circuit == true, laps = r.laps or 1,
            illegal = kind.illegal, lend = kind.lend ~= false, area = GetLabelText(GetNameOfZone(at.x, at.y, at.z)), max = r.slots and #r.slots or 8 }
    end
    return routes
end
-- The route whose start is here, or nil.
local function here(range)
    local pos, best, dist = GetEntityCoords(PlayerPedId()), nil, range
    for i in ipairs(Config.Routes) do
        local at = startOf(i)
        local d = #(vector2(pos.x, pos.y) - vector2(at.x, at.y))
        if d < dist and math.abs(pos.z - at.z) < 30.0 then best, dist = i, d end
    end
    return best
end

local function fetch()
    local res = Callback.await('page')
    if not res or not res.ok then return res or GENERIC end
    res.here = {}
    local pos = GetEntityCoords(PlayerPedId())
    for i in ipairs(Config.Routes) do
        local at = startOf(i)
        if #(vector2(pos.x, pos.y) - vector2(at.x, at.y)) <= Config.StartRange and math.abs(pos.z - at.z) < 30.0 then res.here[#res.here + 1] = i end
    end
    return res
end

local function open(route)
    if page or opening or not loggedIn or IsPauseMenuActive() or IsNuiFocused() or IsEntityDead(PlayerPedId()) or Race.run then return end
    opening = true
    local res = fetch()
    opening = false
    if not res.ok then return Race.notify(res.err or 'err_generic', 'error') end
    if page or IsNuiFocused() or Race.run then return end
    page = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    SendNUIMessage({ action = 'open', labels = LocaleTable(), routes = routeList(), data = res, route = route or res.here[1],
        config = { maxFee = Config.MaxFee, fee = math.min(Config.DefaultFee, Config.MaxFee), maxLaps = Config.MaxLaps, minutes = Config.StartMinutes,
            three = table.concat(Config.Prizes[3] or { 100 }, '/'), four = table.concat(Config.Prizes[4] or { 100 }, '/') } })
    CreateThread(function()
        while page do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true) -- push to talk
            if IsEntityDead(PlayerPedId()) or Race.run then closePage() end
            Wait(0)
        end
    end)
end
exports('Open', function() open() end)

RegisterNUICallback('close', function(_, cb) cb({}) closePage() end)
RegisterNUICallback('page', function(_, cb) cb(page and fetch() or GENERIC) end)
RegisterNUICallback('board', function(d, cb)
    local res = page and type(d) == 'table' and Callback.await('board', d.route, d.laps) or GENERIC
    for _, r in ipairs(res.list or {}) do
        local name = r.vehicle ~= 0 and GetLabelText(GetDisplayNameFromVehicleModel(r.vehicle)) or 'NULL'
        r.vehicle = name ~= 'NULL' and name ~= '' and name or nil
    end
    cb(res)
end)
RegisterNUICallback('waypoint', function(d, cb)
    cb({})
    local r = type(d) == 'table' and Config.Routes[d.route]
    if not r then return end
    local at = startOf(d.route)
    SetNewWaypoint(at.x, at.y)
    Race.notify('way_set', 'info', r.name)
end)
local ASKS = { host = { 'route', 'laps', 'fee', 'minutes' }, join = { 'id' }, leave = {}, begin = {}, solo = { 'route', 'laps' } }
for name, f in pairs(ASKS) do
    RegisterNUICallback(name, function(d, cb)
        if not page or type(d) ~= 'table' then return cb(GENERIC) end
        cb(Callback.await(name, d[f[1] or ''], d[f[2] or ''], d[f[3] or ''], d[f[4] or '']) or GENERIC)
    end)
end

---------------------------------------------------------------- the starts
local function forgetZones()
    if GetResourceState('rsg-target') == 'started' then for _, z in pairs(zones) do exports['rsg-target']:removeZone(z) end end
    zones = {}
end
local function makeZones()
    if next(zones) or not useTarget() then return end
    for i, r in ipairs(Config.Routes) do
        if r.kind ~= 'sea' then -- nobody stands on the water
            zones[i] = exports['rsg-target']:addSphereZone({ coords = startOf(i), radius = 2.0, name = 'rsg-races:' .. r.id, options = { {
                name = 'races_' .. r.id, label = L('target_start', r.name), icon = 'fa-solid fa-flag-checkered', distance = 4.0,
                canInteract = function() return not page and Race.run == nil end, onSelect = function() CreateThread(function() open(i) end) end } } })
        end
    end
end
AddEventHandler('onClientResourceStop', function(res) if res == 'rsg-target' then zones = {} end end)

local function prompt(key, ...)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(L(key, ...))
    EndTextCommandDisplayHelp(0, false, true, -1)
end

CreateThread(function()
    for i, r in ipairs(Config.Routes) do
        local cfg = Config.Kinds[r.kind].blip
        if cfg then blips[i] = Race.blip(startOf(i), cfg, L('blip_' .. r.kind), true) end
    end
    local i, lookAt = nil, 0 -- the start that is near, looked for twice a second
    while true do
        local wait, now = 1000, GetGameTimer()
        if now >= lookAt then
            lookAt = now + 500
            makeZones()
            i = here(50.0)
        end
        if not loggedIn or Race.run then i = nil end
        if i then
            wait = 0
            local at, r = startOf(i), Config.Routes[i]
            local water, me = r.kind == 'sea', PlayerPedId()
            DrawMarker(4, at.x, at.y, at.z + 1.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.4, 1.4, 1.4, 124, 196, 245, 170, true, true, 2, false, nil, nil, false)
            local pos = GetEntityCoords(me)
            local near = #(vector2(pos.x, pos.y) - vector2(at.x, at.y)) < (water and 15.0 or IsPedInAnyVehicle(me, false) and 8.0 or 2.5) and math.abs(pos.z - at.z) < 8.0
            if near and not page and (water or IsPedInAnyVehicle(me, false) or not useTarget()) then
                prompt('prompt_start', r.name)
                if IsControlJustPressed(0, 38) then
                    local n = i
                    CreateThread(function() open(n) end)
                end
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- waiting for a race
RegisterNetEvent('rsg-races:client:lobby', function(o)
    local fresh = o and (not lobby or lobby.id ~= o.id)
    if not o or fresh then Race.unblip(waitBlip) waitBlip = nil end
    lobby = o
    if not o then
        if not Race.run then Race.hud({}) end
        return
    end
    o.till = GetGameTimer() + o.left * 1000
    if fresh then
        local at = startOf(o.route)
        waitBlip = Race.blip(at, { sprite = 38, colour = 5, scale = 1.0 }, L('blip_wait'))
        if not here(Config.StartRange) then SetNewWaypoint(at.x, at.y) end
    end
end)
local function clock(ms)
    local s = math.max(0, ms // 1000)
    return ('%d:%02d'):format(s // 60, s % 60)
end
CreateThread(function()
    while true do
        Wait(500)
        if lobby and not Race.run then
            local r, at, pos = Config.Routes[lobby.route], startOf(lobby.route), GetEntityCoords(PlayerPedId())
            local there = #(vector2(pos.x, pos.y) - vector2(at.x, at.y)) <= Config.StartRange
            Race.hud({ title = r.name, status = L(there and 'wait_here' or 'wait_go'), rows = { { L('wait_start'), clock(lobby.till - GetGameTimer()) }, { L('racers'), ('%d / %d'):format(lobby.count, lobby.max) },
                { L('prize_pot'), '$' .. (lobby.count > 1 and lobby.count * lobby.fee or 0) } }, hidden = page or IsPauseMenuActive() })
        end
    end
end)
function Race.waiting() return lobby end

---------------------------------------------------------------- commands
if Config.Commands.page then RegisterCommand(Config.Commands.page, function() open(here(50.0)) end, false) end
if Config.Commands.leave then
    RegisterCommand(Config.Commands.leave, function()
        local res = Callback.await('leave') or GENERIC
        if not res.ok then Race.notify(res.err, 'error') end
    end, false)
end

---------------------------------------------------------------- coming and going
local function clean()
    closePage()
    Race.stop()
    lobby = nil
    Race.unblip(waitBlip)
    waitBlip = nil
    Race.hud({})
end
AddEventHandler('rsg-core:client:dataChanged', function(data)
    local was = loggedIn
    loggedIn = data ~= nil and data ~= false
    if was and not loggedIn then clean() end
end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    clean()
    forgetZones()
    for _, b in pairs(blips) do Race.unblip(b) end
end)
