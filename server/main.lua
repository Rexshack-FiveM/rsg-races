-- Races. The server owns all of it: who takes part, the fees, the order, the times and the leaderboards. A player's game only says
-- "I am through checkpoint 5"; server/race.lua checks that. This file: helpers, races that wait for their start, leaderboards, staff.
Races = {
    core = exports['rsg-core'],
    ready = false,
    lobbies = {},  -- [id] = { id, route, laps, fee, host, at, list = { src, ... } }: waiting for the start
    where = {},    -- [src] = the lobby or the race they are in
    lent = {},     -- [src] = { ent, net, kind, till }: till is set after the race
    nextId = 0,
}
local R, core = Races, Races.core
local boards, hostedAt, busy = {}, {}, {}
local cycles = {}
for _, m in ipairs(Config.Cycles) do cycles[joaat(m) & 0xFFFFFFFF] = true end

function R.fail(err, arg) return { ok = false, err = err, arg = arg } end
local fail = R.fail
function R.notify(src, key, kind, ...) core:Notify(src, { description = L(key, ...), type = kind or 'info', icon = 'car' }) end
function R.log(on, event, src, title, level, fields) if on then core:Log('races', event, { src = src, title = title, level = level or 'info', fields = fields }) end end
function R.started(name) return GetResourceState(name) == 'started' end
function R.flat(a, b) return #(vector2(a.x, a.y) - vector2(b.x, b.y)) end
function R.int(v, min, max)
    v = math.tointeger(v)
    return v and v >= min and v <= max and v or nil
end
function R.posOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then return GetEntityCoords(ped), ped end
end
function R.guard(fn, ...)
    local ok, res = pcall(fn, ...)
    if not ok then print(('^1[rsg-races] %s^0'):format(tostring(res))) end
    return ok, res
end
function R.nameOf(src)
    local d = core:GetPlayerData(src)
    local ci = d and d.charinfo or {}
    return (('%s %s'):format(ci.firstname or '', ci.lastname or ''):gsub('^%s+', ''):gsub('%s+$', '')):sub(1, 60)
end
-- Cuffed or in jail (rsg-police).
local function held(src)
    if not R.started('rsg-police') then return false end
    local ok, yes = pcall(function() return exports['rsg-police']:IsCuffed(src) or exports['rsg-police']:IsJailed(src) end)
    return ok and yes == true
end
-- With rsg-police only officers on duty count.
function R.officer(src)
    local j = core:GetJob(src)
    if not j or j.name ~= Config.Police.job then return false end
    if not R.started('rsg-police') then return true end
    local ok, yes = pcall(function() return exports['rsg-police']:IsOnDuty(src) end)
    return ok and yes == true
end
function R.kindOf(route) return Config.Kinds[Config.Routes[route].kind] end
function R.startOf(route)
    local r = Config.Routes[route]
    return r.start or r.slots[1]
end
function R.room(route)
    local r = Config.Routes[route]
    return r.slots and #r.slots or 8
end

-- The vehicle this player drives, when it fits the kind of race.
function R.ride(src, kind)
    local _, ped = R.posOf(src)
    local veh = ped and GetVehiclePedIsIn(ped, false) or 0
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    local cycle, sort = cycles[GetEntityModel(veh) & 0xFFFFFFFF] == true, GetVehicleType(veh)
    for _, v in ipairs(kind.vehicles or {}) do
        if v == 'cycle' and cycle or v == sort and not cycle then return veh end
    end
end

-- Whether this player may take part in a race on this route. Returns what is wrong, or nil.
function R.unfit(src, route)
    if not core:GetCitizenId(src) or core:IsDead(src) ~= false or GetPlayerRoutingBucket(src) ~= 0 then return 'err_now' end
    if held(src) then return 'err_cuffed' end
    if R.kindOf(route).illegal and R.officer(src) then return 'err_police' end
end
function R.atStart(src, route)
    local pos, at = R.posOf(src), R.startOf(route)
    return pos ~= nil and R.flat(pos, at) <= Config.StartRange and math.abs(pos.z - at.z) < 30.0
end

---------------------------------------------------------------- lent vehicles
function R.takeBack(src)
    local l = R.lent[src]
    R.lent[src] = nil
    if l and DoesEntityExist(l.ent) and NetworkGetNetworkIdFromEntity(l.ent) == l.net then DeleteEntity(l.ent) end
end
function R.lend(src, model, sort, at)
    R.takeBack(src)
    local veh, tries = CreateVehicleServerSetter(joaat(model), sort, at.x, at.y, at.z + 0.5, at.w), 0
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and tries < 40 do Wait(50) tries = tries + 1 end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    if not GetPlayerName(src) then DeleteEntity(veh) return end -- left while it was made
    SetVehicleNumberPlateText(veh, ('%s%04d'):format(Config.Plate:sub(1, 4), math.random(0, 9999)))
    if R.started('rsg-fuel') then R.guard(function() exports['rsg-fuel']:SetFuel(veh, 100) end) else Entity(veh).state:set('fuel', 100, true) end
    R.lent[src] = { ent = veh, net = NetworkGetNetworkIdFromEntity(veh) }
    return veh
end

---------------------------------------------------------------- races that wait for their start
local function view(o, src)
    return { id = o.id, route = o.route, laps = o.laps, fee = o.fee, host = o.hostName, mine = o.host == src, left = math.max(0, o.at - os.time()), count = #o.list, max = R.room(o.route) }
end
-- What the members see on their screen. nil: no longer in one.
local function send(o)
    for _, id in ipairs(o.list) do TriggerClientEvent('rsg-races:client:lobby', id, view(o, id)) end
end
local function indexOf(list, v) for i, x in ipairs(list) do if x == v then return i end end end

local function close(o, key, ...)
    R.lobbies[o.id] = nil
    for _, id in ipairs(o.list) do
        if R.where[id] == o then R.where[id] = nil end
        TriggerClientEvent('rsg-races:client:lobby', id, nil)
        if key then R.notify(id, key, 'warn', ...) end
    end
end
function R.quitLobby(src)
    local o = R.where[src]
    if not o or not o.list then return false end
    table.remove(o.list, indexOf(o.list, src))
    R.where[src] = nil
    TriggerClientEvent('rsg-races:client:lobby', src, nil)
    if #o.list == 0 then R.lobbies[o.id] = nil return true end
    if o.host == src then -- the next one takes over
        o.host = o.list[1]
        o.hostName = R.nameOf(o.host)
        R.notify(o.host, 'now_host', 'info')
    end
    send(o)
    return true
end

local function announce(o)
    if not Config.Announce then return end
    local r, list = Config.Routes[o.route], {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= o.host and core:GetCitizenId(id) and not (R.kindOf(o.route).illegal and R.officer(id)) then list[#list + 1] = id end
    end
    for _, id in ipairs(list) do R.notify(id, 'announce', 'info', o.hostName, r.name, L('kind_' .. r.kind), math.ceil((o.at - os.time()) / 60), o.fee) end
end

-- One request at a time for each player.
local function on(name, fn)
    Callback.register(name, function(src, ...)
        if not R.ready or busy[src] then return fail('err_wait') end
        busy[src] = true
        local ok, res = R.guard(fn, src, ...)
        busy[src] = nil
        return ok and res or fail('err_generic')
    end)
end
local function lapsFor(route, laps)
    if not Config.Routes[route].circuit then return 1 end
    return R.int(laps, 1, Config.MaxLaps)
end

local function board(route, laps)
    local key = Config.Routes[route].id .. '|' .. laps
    if not boards[key] then
        boards[key] = MySQL.query.await('SELECT citizenid, name, time, vehicle FROM rsg_races_records WHERE route = ? AND laps = ? ORDER BY time, created LIMIT ?', { Config.Routes[route].id, laps, Config.BoardSize }) or {}
    end
    return boards[key]
end

on('page', function(src)
    local list = {}
    for _, o in pairs(R.lobbies) do list[#list + 1] = view(o, src) end
    table.sort(list, function(a, b) return a.left < b.left end)
    local o = R.where[src]
    return { ok = true, races = list, mine = o and { id = o.id, racing = o.racers ~= nil } or nil, money = core:GetMoney(src, Config.PayWith) or 0 }
end)

on('board', function(src, route, laps)
    route = R.int(route, 1, #Config.Routes)
    laps = route and lapsFor(route, laps)
    if not laps then return fail('err_generic') end
    local cid, list = core:GetCitizenId(src), {}
    for i, r in ipairs(board(route, laps)) do list[i] = { name = r.name, time = r.time, vehicle = r.vehicle, me = r.citizenid == cid } end
    local mine = cid and MySQL.scalar.await('SELECT time FROM rsg_races_records WHERE route = ? AND laps = ? AND citizenid = ?', { Config.Routes[route].id, laps, cid })
    return { ok = true, list = list, mine = mine }
end)

on('host', function(src, route, laps, fee, minutes)
    route, fee, minutes = R.int(route, 1, #Config.Routes), R.int(fee, 0, Config.MaxFee), R.int(minutes, 1, 120)
    laps = route and lapsFor(route, laps)
    if not laps or not fee then return fail('err_fee', Config.MaxFee) end
    if not minutes or not indexOf(Config.StartMinutes, minutes) then return fail('err_generic') end
    if R.where[src] then return fail('err_busy') end
    local bad = R.unfit(src, route)
    if bad then return fail(bad) end
    for _, o in pairs(R.lobbies) do if o.route == route then return fail('err_taken') end end
    local wait = (hostedAt[src] or 0) + Config.HostCooldown - os.time()
    if wait > 0 then return fail('err_cooldown', wait) end
    if fee > (core:GetMoney(src, Config.PayWith) or 0) then return fail('err_money') end
    hostedAt[src] = os.time()
    R.nextId = R.nextId + 1
    local o = { id = R.nextId, route = route, laps = laps, fee = fee, host = src, hostName = R.nameOf(src), at = os.time() + minutes * 60, list = { src } }
    R.lobbies[o.id], R.where[src] = o, o
    send(o)
    announce(o)
    R.log(Config.LogHosted, 'hosted', src, 'Race set up', 'info', { { name = 'Route', value = Config.Routes[route].name }, { name = 'Fee', value = '$' .. fee } })
    return { ok = true }
end)

on('join', function(src, id)
    local o = R.lobbies[R.int(id, 1, 0x7FFFFFFF) or 0]
    if not o then return fail('err_gone') end
    if R.where[src] then return fail('err_busy') end
    local bad = R.unfit(src, o.route)
    if bad then return fail(bad) end
    if #o.list >= R.room(o.route) then return fail('err_full') end
    if o.fee > (core:GetMoney(src, Config.PayWith) or 0) then return fail('err_money') end
    o.list[#o.list + 1] = src
    R.where[src] = o
    for _, other in ipairs(o.list) do if other ~= src then R.notify(other, 'joined', 'info', R.nameOf(src), #o.list) end end
    send(o)
    return { ok = true }
end)

on('leave', function(src)
    if R.quitLobby(src) then return { ok = true } end
    if R.where[src] then R.out(src, 'out_left') return { ok = true } end
    return fail('err_none')
end)

-- The host does not want to wait any longer.
on('begin', function(src)
    local o = R.where[src]
    if not o or not o.list or o.host ~= src then return fail('err_generic') end
    if not R.atStart(src, o.route) then return fail('err_far') end
    R.fire(o)
    return { ok = true }
end)

-- Alone against the clock: no fee, no police, no waiting.
on('solo', function(src, route, laps)
    route = R.int(route, 1, #Config.Routes)
    laps = route and lapsFor(route, laps)
    if not laps then return fail('err_generic') end
    if R.where[src] then return fail('err_busy') end
    if not R.atStart(src, route) then return fail('err_far') end
    local bad = R.unfit(src, route)
    if bad then return fail(bad) end
    local kind = R.kindOf(route)
    if kind.vehicles and not kind.lend and not R.ride(src, kind) then return fail('err_vehicle') end
    R.begin(route, laps, 0, { src })
    return { ok = true }
end)

-- Everybody who is there and ready races; the others are told why not.
function R.fire(o)
    if o.fired then return end
    o.fired = true
    R.lobbies[o.id] = nil
    local kind, ready = R.kindOf(o.route), {}
    for _, src in ipairs(o.list) do
        R.where[src] = nil
        TriggerClientEvent('rsg-races:client:lobby', src, nil)
        local bad = R.unfit(src, o.route) or not R.atStart(src, o.route) and 'err_far' or kind.vehicles and not kind.lend and not R.ride(src, kind) and 'err_vehicle'
            or o.fee > (core:GetMoney(src, Config.PayWith) or 0) and 'err_money' or nil
        if bad then R.notify(src, 'without_you', 'error', L(bad)) else ready[#ready + 1] = src end
    end
    if #ready == 0 then return end
    -- An entry fee needs somebody to win it from.
    local paid = {}
    if o.fee > 0 and #ready > 1 then
        for _, src in ipairs(ready) do
            if core:RemoveMoney(src, Config.PayWith, o.fee, 'transfer:race') then paid[#paid + 1] = src else R.notify(src, 'without_you', 'error', L('err_money')) end
        end
        if #paid == 1 then
            core:AddMoney(paid[1], Config.PayWith, o.fee, 'transfer:race_back')
            R.notify(paid[1], 'fee_back', 'info', o.fee)
            return R.begin(o.route, o.laps, 0, paid)
        elseif #paid == 0 then return end
        return R.begin(o.route, o.laps, o.fee, paid)
    end
    R.begin(o.route, o.laps, 0, ready)
end

---------------------------------------------------------------- leaderboards
-- Returns true when it is the best time of everybody.
function R.record(src, route, laps, ms, vehicle)
    local cid, id = core:GetCitizenId(src), Config.Routes[route].id
    if not cid then return false end
    local best = MySQL.scalar.await('SELECT MIN(time) FROM rsg_races_records WHERE route = ? AND laps = ?', { id, laps })
    -- created and vehicle first: they compare with the old time.
    MySQL.query.await([[INSERT INTO rsg_races_records (route, laps, citizenid, name, time, vehicle, created) VALUES (?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE created = IF(VALUES(time) < time, VALUES(created), created), vehicle = IF(VALUES(time) < time, VALUES(vehicle), vehicle), name = VALUES(name), time = LEAST(time, VALUES(time))]],
        { id, laps, cid, R.nameOf(src), ms, vehicle, os.time() })
    boards[id .. '|' .. laps] = nil
    return not best or ms < best
end

---------------------------------------------------------------- once a second
CreateThread(function()
    if Config.AutoDatabase then
        MySQL.query.await([[CREATE TABLE IF NOT EXISTS rsg_races_records (route VARCHAR(20) NOT NULL, laps TINYINT UNSIGNED NOT NULL DEFAULT 1, citizenid VARCHAR(20) NOT NULL, name VARCHAR(60) NOT NULL, time INT UNSIGNED NOT NULL, vehicle INT UNSIGNED NOT NULL DEFAULT 0, created INT UNSIGNED NOT NULL, PRIMARY KEY (route, laps, citizenid), KEY best (route, laps, time))]])
    end
    R.ready = true
    while true do
        Wait(1000)
        local now, due = os.time(), {}
        for _, o in pairs(R.lobbies) do
            if now >= o.at then due[#due + 1] = o
            elseif not o.reminded and Config.RemindSeconds > 0 and o.at - now <= Config.RemindSeconds then
                o.reminded = true
                for _, id in ipairs(o.list) do if not R.atStart(id, o.route) then R.notify(id, 'remind', 'warn', Config.Routes[o.route].name, o.at - now) end end
            end
        end
        for _, o in ipairs(due) do CreateThread(function() R.guard(R.fire, o) end) end
        for _, o in ipairs(due) do R.lobbies[o.id] = nil end
        R.tick()
        for src, l in pairs(R.lent) do
            if not DoesEntityExist(l.ent) or NetworkGetNetworkIdFromEntity(l.ent) ~= l.net then R.lent[src] = nil
            elseif l.till then
                local pos = R.posOf(src)
                if now > l.till or not pos or #(pos - GetEntityCoords(l.ent)) > 150.0 then R.takeBack(src) end
            end
        end
    end
end)

---------------------------------------------------------------- staff
local function findRoute(text)
    local n = R.int(tonumber(text), 1, #Config.Routes)
    if n then return n end
    for i, r in ipairs(Config.Routes) do if r.id == text then return i end end
end
if Config.AdminCommand then
    RegisterCommand(Config.AdminCommand, function(src, args)
        if src ~= 0 and not IsPlayerAceAllowed(src, Config.Ace) then return R.notify(src, 'err_access', 'error') end
        local function say(key, ...) if src == 0 then print(L(key, ...)) else R.notify(src, key, 'info', ...) end end
        local what, route = args[1], findRoute(args[2])
        if what == 'start' and route and src ~= 0 then
            if R.where[src] then return R.notify(src, 'err_busy', 'error') end
            local bad = R.unfit(src, route)
            if bad then return R.notify(src, bad, 'error') end
            R.begin(route, Config.Routes[route].laps or 1, 0, { src }, true)
        elseif what == 'stop' then
            for _, o in pairs(R.lobbies) do close(o, 'stopped') end
            R.stopAll()
            say('admin_stopped')
        elseif what == 'clear' and route then
            local r = Config.Routes[route]
            MySQL.query('DELETE FROM rsg_races_records WHERE route = ?', { r.id })
            for key in pairs(boards) do if key:match('^(.-)|') == r.id then boards[key] = nil end end
            say('admin_cleared', r.name)
        else return say('usage', Config.AdminCommand, #Config.Routes) end
        R.log(Config.LogAdmin, 'admin', src ~= 0 and src or nil, 'Race command: ' .. what, 'admin', route and { { name = 'Route', value = Config.Routes[route].name } } or nil)
    end, false)
end

---------------------------------------------------------------- coming and going
local function gone(src)
    if not R.quitLobby(src) and R.where[src] then R.out(src, 'out_left') end
    R.takeBack(src)
    hostedAt[src], busy[src], R.where[src] = nil, nil, nil
end
AddEventHandler('rsg-core:server:playerUnloaded', function(src) gone(src) end)
AddEventHandler('playerDropped', function() gone(source) end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    R.stopAll()
    for src in pairs(R.lent) do R.takeBack(src) end
end)

exports('IsRacing', function(src)
    local o = R.where[tonumber(src)]
    return o ~= nil and o.racers ~= nil
end)
