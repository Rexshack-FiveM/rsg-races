-- A race under way: the grid, the checkpoints, the order, the results and the prizes.
local R, core = Races, Races.core
local running = {} -- [id] = { id, route, laps, fee, total, racers = { [src] = racer }, order = { src, ... }, go, till }
-- racer: { src, name, state = 'grid', 'racing', 'done' or 'out', next, lap, passed, at, extra, time, vehicle, slot }

local function points(o) return Config.Routes[o.route].points end
local function sky(o) return Config.Routes[o.route].kind == 'sky' end

-- Metres in a straight line from the grid to every checkpoint of the first lap, and the length of the laps after it.
local function lengths(route)
    local r = Config.Routes[route]
    local from, first, sum = r.top or r.slots[1], {}, 0.0
    from = vector3(from.x, from.y, from.z)
    for i, p in ipairs(r.points) do
        sum = sum + #(p - from)
        first[i], from = sum, p
    end
    local lap = sum - first[1] + #(r.points[1] - r.points[#r.points])
    return first, lap
end

-- The order right now: who finished first, then who is through most checkpoints, then who got there first.
local function standings(o)
    local list = {}
    for _, src in ipairs(o.order) do if o.racers[src].state ~= 'out' then list[#list + 1] = o.racers[src] end end
    table.sort(list, function(a, b)
        if a.time or b.time then return (a.time or math.huge) < (b.time or math.huge) end
        if a.passed ~= b.passed then return a.passed > b.passed end
        if a.at ~= b.at then return a.at < b.at end
        return a.slot < b.slot
    end)
    return list
end
local function tell(o)
    local list = standings(o)
    for i, r in ipairs(list) do TriggerClientEvent('rsg-races:client:place', r.src, o.id, i, #list) end
end

function R.slotOf(o, r)
    local route = Config.Routes[o.route]
    if route.slots then return route.slots[r.slot] end
    -- Jumpers hang in a row, 6 metres apart.
    local t, side = route.top, (r.slot - (R.room(o.route) + 1) / 2) * 6.0
    local a = math.rad(t.w)
    return vector4(t.x + math.cos(a) * side, t.y + math.sin(a) * side, t.z + 15.0, t.w)
end

-- What the server has to know to make a vehicle.
local function sortOf(model, kind)
    if kind.vehicles[1] == 'cycle' or model == 'sanchez' then return 'bike' end
    return kind.vehicles[1]
end

-- list: the players who take part; their fees are paid. staff: started by /raceadmin, from anywhere.
function R.begin(route, laps, fee, list, staff)
    local kind, cfg = R.kindOf(route), Config.Routes[route]
    R.nextId = R.nextId + 1
    local first, lap = lengths(route)
    local o = { id = R.nextId, route = route, laps = laps, fee = fee, paid = #list, racers = {}, order = {}, first = first, lapLength = lap, staff = staff }
    o.total = #cfg.points * laps
    running[o.id] = o
    for i, src in ipairs(list) do
        o.racers[src] = { src = src, cid = core:GetCitizenId(src), name = R.nameOf(src), state = 'grid', next = 1, lap = 1, passed = 0, at = 0, extra = 0, vehicle = 0, slot = i }
        o.order[i] = src
        R.where[src] = o
    end
    local lend = kind.lend or staff and kind.vehicles and Config.TestVehicles[cfg.kind] or false
    for _, src in ipairs(list) do
        local r = o.racers[src]
        local at, veh = R.slotOf(o, r), kind.vehicles and R.ride(src, kind) or nil
        if R.started('rsg-anticheat') then exports['rsg-anticheat']:Grace(src, Config.Countdown + 10) end
        if veh then
            if R.lent[src] and R.lent[src].ent == veh then R.lent[src].till = nil end
        elseif lend then
            veh = R.lend(src, lend, sortOf(lend, kind), at)
            if r.state ~= 'grid' then R.takeBack(src) end -- gave up while it was made
        end
        if r.state == 'grid' then
            if kind.vehicles and not veh then R.out(src, 'out_vehicle')
            else
                TriggerClientEvent('rsg-races:client:grid', src, { id = o.id, route = route, laps = laps, slot = at, count = Config.Countdown, net = veh and NetworkGetNetworkIdFromEntity(veh) or nil, racers = #list, prize = fee * #list })
            end
        end
    end
    SetTimeout(Config.Countdown * 1000, function() R.guard(R.go, o) end)
end

function R.go(o)
    if running[o.id] ~= o then return end
    local kind, now = R.kindOf(o.route), GetGameTimer()
    for _, src in ipairs(o.order) do
        local r = o.racers[src]
        if r.state == 'grid' then
            local pos, at = R.posOf(src), R.slotOf(o, r)
            -- Whoever is not standing in their place cannot have started with the others.
            if not pos or R.flat(pos, at) > 25.0 or kind.vehicles and not R.ride(src, kind) then R.out(src, 'out_grid')
            else
                r.state, r.at = 'racing', now
                TriggerClientEvent('rsg-races:client:go', src, o.id)
            end
        end
    end
    if running[o.id] ~= o then return end
    o.go = now
    local metres = o.first[#o.first] + o.lapLength * (o.laps - 1)
    o.till = now + math.floor((metres / kind.slow + Config.ExtraSeconds) * 1000)
    tell(o)
    if kind.illegal and o.paid > 1 then R.callPolice(o) end
end

---------------------------------------------------------------- checkpoints
local function back(src, o, r) TriggerClientEvent('rsg-races:client:back', src, o.id, r.next, r.lap) end

local function pass(src, id, n, missed)
    local o = R.where[src]
    local r = o and o.racers and o.id == id and o.go and o.racers[src]
    if not r or r.state ~= 'racing' or n ~= r.next or core:IsDead(src) ~= false or GetPlayerRoutingBucket(src) ~= 0 then return end
    local kind, list = R.kindOf(o.route), points(o)
    local p, pos, ped = list[n], R.posOf(src)
    if not pos then return end
    local last = n == #list
    if kind.vehicles then
        local veh = R.ride(src, kind)
        if not veh or R.flat(pos, p) > kind.radius + Config.Slack or math.abs(pos.z - p.z) > 40.0 then return back(src, o, r) end
        r.vehicle = GetEntityModel(veh) & 0xFFFFFFFF
    elseif missed == true and not last then
        if pos.z > p.z + 5.0 then return back(src, o, r) end
        r.extra = r.extra + Config.MissSeconds * 1000
    elseif #(pos - p) > kind.radius + Config.Slack or last and math.abs(pos.z - p.z) > 10.0 or GetVehiclePedIsIn(ped, false) ~= 0 then
        return back(src, o, r)
    end
    local now = GetGameTimer()
    local metres = o.first[n] + o.lapLength * (r.lap - 1) - kind.radius - Config.Slack
    if (now - o.go) / 1000 < metres / kind.top then
        if R.started('rsg-anticheat') then
            exports['rsg-anticheat']:Flag(src, 'race_speed', ('%s: %dm in %.1fs'):format(Config.Routes[o.route].id, math.floor(metres), (now - o.go) / 1000), 4)
        end
        return R.out(src, 'out_speed')
    end
    r.passed, r.at, r.next = r.passed + 1, now, n + 1
    if last then
        if r.lap >= o.laps then
            r.state, r.time = 'done', now - o.go + r.extra
            if not o.closing then
                o.closing = now + math.floor(math.max(Config.EndAfter.seconds * 1000, r.time * Config.EndAfter.percent / 100))
                o.till = math.min(o.till, o.closing)
            end
            TriggerClientEvent('rsg-races:client:finished', src, o.id, r.time, r.extra)
        else r.lap, r.next = r.lap + 1, 1 end
    end
    tell(o)
    R.check(o)
end
RegisterNetEvent('rsg-races:server:pass', function(id, n, missed)
    local src = source
    if math.type(n) == 'integer' then R.guard(pass, src, id, n, missed) end
end)

---------------------------------------------------------------- the end
local function letGo(o, r)
    if R.where[r.src] == o then R.where[r.src] = nil end
    local l = R.lent[r.src]
    if l and not l.till then l.till = os.time() + Config.KeepMinutes * 60 end
end

function R.out(src, why)
    local o = R.where[src]
    local r = o and o.racers and o.racers[src]
    if not r then return end
    if r.state == 'done' then return end -- waiting for the results
    r.state = 'out'
    letGo(o, r)
    TriggerClientEvent('rsg-races:client:over', src, o.id)
    R.notify(src, why, 'error')
    if o.go then tell(o) end
    R.check(o)
end

-- Over as soon as nobody is on the way any more.
function R.check(o)
    if running[o.id] ~= o then return end
    for _, r in pairs(o.racers) do if r.state == 'grid' or r.state == 'racing' then return end end
    running[o.id] = nil
    R.guard(R.results, o)
end

-- Dollars for every place that was reached; together exactly the whole prize.
function R.shares(pot, paid, finished)
    local split, out, left = nil, {}, pot
    for n = paid, 2, -1 do if Config.Prizes[n] then split = Config.Prizes[n] break end end
    split = split or { 100 }
    for i = 2, math.min(#split, finished) do
        out[i] = math.floor(pot * split[i] / 100)
        left = left - out[i]
    end
    out[1] = left
    return out
end

function R.results(o)
    local list, done = standings(o), {}
    for _, r in ipairs(list) do if r.time then done[#done + 1] = r end end
    local cfg, pot = Config.Routes[o.route], o.fee * o.paid
    local prizes = #done > 0 and pot > 0 and R.shares(pot, o.paid, #done) or {}
    if #done == 0 and pot > 0 then
        for _, src in ipairs(o.order) do
            local r = o.racers[src]
            if core:GetCitizenId(src) == r.cid and core:AddMoney(src, Config.PayWith, o.fee, 'transfer:race_back') then R.notify(src, 'fee_back', 'info', o.fee) end
        end
    end
    for _, r in pairs(o.racers) do letGo(o, r) end
    local rows, lines = {}, {}
    for i, r in ipairs(done) do
        -- Whoever left the server since they finished gets nothing: the id may belong to somebody else by now.
        local here = core:GetCitizenId(r.src) == r.cid
        local sum = prizes[i] or 0
        if sum > 0 and here and core:AddMoney(r.src, Config.PayWith, sum, 'transfer:race') then R.notify(r.src, 'prize', 'success', sum) end
        rows[i] = { name = r.name, time = r.time, prize = sum > 0 and sum or nil }
        lines[i] = ('%d. %s %.2fs $%d'):format(i, r.name, r.time / 1000, sum)
        r.here = here
    end
    for i, r in ipairs(done) do
        if r.here then
            local mine = {}
            for n, row in ipairs(rows) do mine[n] = { name = row.name, time = row.time, prize = row.prize, me = n == i } end
            TriggerClientEvent('rsg-races:client:results', r.src, o.id, mine)
        end
    end
    if pot > 0 then
        R.log(Config.LogResults, 'results', done[1] and done[1].here and done[1].src or nil, 'Race on ' .. cfg.name, 'success', { { name = 'Prize', value = '$' .. pot }, { name = 'Results', value = #lines > 0 and table.concat(lines, '\n') or 'nobody finished' } })
    end
    if R.kindOf(o.route).illegal and o.paid > 1 and type(Config.Reputation) == 'table' and R.started('rsg-reputation') then
        for _, r in ipairs(done) do
            for track, n in pairs(r.here and Config.Reputation or {}) do
                R.guard(function()
                    if n > 0 then exports['rsg-reputation']:Add(r.src, track, n, 'crime_race') elseif n < 0 then exports['rsg-reputation']:Remove(r.src, track, -n, 'crime_race') end
                end)
            end
        end
    end
    if o.staff then return end -- tests do not count
    for _, r in ipairs(done) do
        if core:GetCitizenId(r.src) == r.cid and R.record(r.src, o.route, o.laps, r.time, r.vehicle) then
            R.notify(r.src, 'record', 'success', cfg.name)
            R.log(Config.LogRecords, 'record', r.src, 'New record on ' .. cfg.name, 'success', { { name = 'Time', value = ('%.3f s'):format(r.time / 1000) }, { name = 'Laps', value = tostring(o.laps) } })
        end
    end
end

-- Ends everything without a result; the fees go back.
function R.stopAll()
    for id, o in pairs(running) do
        running[id] = nil
        for _, src in ipairs(o.order) do
            local r = o.racers[src]
            letGo(o, r)
            if core:GetCitizenId(src) == r.cid then
                TriggerClientEvent('rsg-races:client:over', src, o.id)
                if o.fee > 0 and core:AddMoney(src, Config.PayWith, o.fee, 'transfer:race_back') then R.notify(src, 'fee_back', 'info', o.fee) end
            end
        end
    end
end

-- Once a second (server/main.lua).
function R.tick()
    local now, list = GetGameTimer(), {}
    for _, o in pairs(running) do list[#list + 1] = o end
    for _, o in ipairs(list) do
        for _, src in ipairs(o.order) do
            local r = o.racers[src]
            if r.state == 'racing' or r.state == 'grid' then
                if core:IsDead(src) ~= false then R.out(src, 'out_dead')
                elseif o.till and now > o.till then R.out(src, 'out_late')
                elseif sky(o) and R.started('rsg-anticheat') then exports['rsg-anticheat']:Grace(src, 5) end -- they fall faster than anybody runs
            end
        end
        if running[o.id] == o and o.go then R.policeTick(o, now) end
    end
end

-- Where the leader is, for the police.
function R.leader(o)
    for _, r in ipairs(standings(o)) do if r.state == 'racing' then return R.posOf(r.src) end end
end
