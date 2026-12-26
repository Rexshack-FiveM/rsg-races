-- The race itself: the grid, the countdown, the checkpoints and the panel. The server checks every checkpoint that is reported here.
local PARACHUTE = joaat('GADGET_PARACHUTE')
local mark, blipNow, blipNext       -- the checkpoint and its icons
local gave = false                  -- the parachute came from here

local function route(run) return Config.Routes[run.route] end
local function sound(name) PlaySoundFrontend(-1, name, 'HUD_MINI_GAME_SOUNDSET', true) end

---------------------------------------------------------------- checkpoints
local function unmark()
    if mark then DeleteCheckpoint(mark) end
    mark = nil
    Race.unblip(blipNow)
    Race.unblip(blipNext)
    blipNow, blipNext = nil, nil
end

-- One, two or three arrows, by how sharp the turn is. The types and the size are the ones of the game.
local function arrows(a, b, c)
    local x, y = vector2(b.x - a.x, b.y - a.y), vector2(c.x - b.x, c.y - b.y)
    if #x < 1.0 or #y < 1.0 then return 6 end
    local turn = math.deg(math.acos(math.max(-1.0, math.min(1.0, (x.x * y.x + x.y * y.y) / (#x * #y)))))
    return turn > 80 and 8 or turn > 40 and 7 or 6
end

local function show(run)
    unmark()
    local list = route(run).points
    local n, total = run.next, #list
    local p, final = list[n], n == total and run.lap == run.laps
    local after = list[n + 1] or not final and list[1] or nil
    if not run.sky then
        local up, from = run.kind == 'sea' and 2.0 or 6.0, list[n - 1] or run.lap > 1 and list[total] or run.slot
        local size = run.kind == 'bike' and 7.0 or 11.3
        if run.kind == 'bike' then up = 4.0 end
        local to = after or p
        mark = CreateCheckpoint(final and 10 or arrows(from, p, to), p.x, p.y, p.z + up, to.x, to.y, to.z, size, 254, 207, 12, 170, 0)
        SetCheckpointCylinderHeight(mark, size * 0.6, size * 0.6, size)
        SetCheckpointRgba2(mark, 124, 196, 245, 170)
    end
    blipNow = Race.blip(p, { sprite = final and 38 or 1, colour = 5, scale = final and 1.0 or 1.1 }, L('checkpoint'))
    if after then blipNext = Race.blip(after, { sprite = 1, colour = 5, scale = 0.6 }, L('checkpoint')) end
end

local function draw(run)
    local list = route(run).points
    local p, last = list[run.next], run.next == #list
    if last then -- the landing place, flat on the ground, as in the game's base jumps
        for _, size in ipairs({ 4.0, 9.0, 14.0 }) do DrawMarker(6, p.x, p.y, p.z + 0.3, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, size, size, size, 240, 200, 80, 170, false, false, 2, false, nil, nil, false) end
        return
    end
    local me = GetEntityCoords(PlayerPedId())
    local d = p - me
    local len = math.max(0.1, #d)
    local size = Config.Kinds.sky.radius * 1.8
    DrawMarker(6, p.x, p.y, p.z, d.x / len, d.y / len, d.z / len, 0.0, 0.0, 0.0, size, size, size, 240, 200, 80, 200, false, false, 2, false, nil, nil, false)
    local q = list[run.next + 1]
    if q then DrawMarker(6, q.x, q.y, q.z, d.x / len, d.y / len, d.z / len, 0.0, 0.0, 0.0, size / 2, size / 2, size / 2, 240, 200, 80, 120, false, false, 2, false, nil, nil, false) end
end

local function gps(run)
    if run.kind ~= 'street' then return end
    ClearGpsMultiRoute()
    StartGpsMultiRoute(6, true, true)
    local list = route(run).points
    for i = run.next, math.min(#list, run.next + 5) do AddPointToGpsMultiRoute(list[i].x, list[i].y, list[i].z) end
    SetGpsMultiRouteRender(true)
end

---------------------------------------------------------------- panel
local function panel(run)
    local list = route(run).points
    local rows = { { L('place'), run.place and ('%d / %d'):format(run.place, run.of) or '-' }, { L(run.sky and 'rings' or 'checkpoint'), ('%d / %d'):format(math.min(run.next, #list), #list) } }
    if run.laps > 1 then rows[#rows + 1] = { L('lap'), ('%d / %d'):format(run.lap, run.laps) } end
    if run.prize > 0 then rows[#rows + 1] = { L('prize_pot'), '$' .. run.prize } end
    Race.hud({ title = route(run).name, status = run.done and L('waiting_others') or run.going and L('leave_hint', Config.Commands.leave or '-') or L('get_ready'),
        since = run.going and not run.done and GetGameTimer() - run.at or nil, time = run.done, rows = rows, hidden = IsPauseMenuActive() })
end

---------------------------------------------------------------- the end
function Race.stop()
    local run = Race.run
    Race.run = nil
    unmark()
    if not run then return end
    if run.kind == 'street' then ClearGpsMultiRoute() end
    SendNUIMessage({ action = 'count' })
    local ped = PlayerPedId()
    if not run.going then
        FreezeEntityPosition(ped, false)
        if run.veh and DoesEntityExist(run.veh) then FreezeEntityPosition(run.veh, false) end
        if IsScreenFadedOut() then DoScreenFadeIn(500) end
    end
    if gave then
        gave = false
        -- Not while they still hang on it.
        CreateThread(function()
            while not Race.run and not IsEntityDead(PlayerPedId()) and (IsPedInParachuteFreeFall(PlayerPedId()) or GetPedParachuteState(PlayerPedId()) > 0 or IsPedFalling(PlayerPedId())) do Wait(500) end
            if not Race.run then RemoveWeaponFromPed(PlayerPedId(), PARACHUTE) end
        end)
    end
end

---------------------------------------------------------------- the grid
local function toGrid(run)
    local ped, s = PlayerPedId(), run.slot
    if run.sky then
        DoScreenFadeOut(500)
        while not IsScreenFadedOut() do Wait(0) end
        if Race.run ~= run then return end
        if IsPedInAnyVehicle(ped, false) then ClearPedTasksImmediately(ped) end
        SetEntityCoordsNoOffset(ped, s.x, s.y, s.z, false, false, false)
        SetEntityHeading(ped, s.w)
        FreezeEntityPosition(ped, true)
        RequestCollisionAtCoord(s.x, s.y, s.z)
        GiveWeaponToPed(ped, PARACHUTE, 1, false, false)
        gave = true
        SetGameplayCamRelativeHeading(0.0)
        Wait(1500)
        DoScreenFadeIn(500)
        return
    end
    local veh = GetVehiclePedIsIn(ped, false)
    if run.net then
        local limit = GetGameTimer() + 6000
        while not NetworkDoesNetworkIdExist(run.net) and GetGameTimer() < limit do Wait(50) end
        local mine = NetworkDoesNetworkIdExist(run.net) and NetworkGetEntityFromNetworkId(run.net) or 0
        while mine ~= 0 and GetVehiclePedIsIn(ped, false) ~= mine and GetGameTimer() < limit and Race.run == run do
            TaskWarpPedIntoVehicle(ped, mine, -1)
            Wait(200)
        end
        veh = GetVehiclePedIsIn(ped, false)
    end
    if veh == 0 or Race.run ~= run then return end
    run.veh = veh
    -- Traffic that waits on the starting place; never somebody's car.
    for _, v in ipairs(GetGamePool('CVehicle')) do
        local kind = GetEntityPopulationType(v)
        if v ~= veh and kind >= 1 and kind <= 5 and #(GetEntityCoords(v) - vector3(s.x, s.y, s.z)) < 5.0 and not IsEntityAMissionEntity(v) then
            SetEntityAsMissionEntity(v, true, true)
            DeleteEntity(v)
        end
    end
    SetEntityCoords(veh, s.x, s.y, s.z + (run.kind == 'sea' and 0.5 or 0.0), false, false, false, false)
    SetEntityHeading(veh, s.w)
    SetEntityVelocity(veh, 0.0, 0.0, 0.0)
    if run.kind ~= 'sea' then
        SetVehicleOnGroundProperly(veh)
        Wait(200)
    end
    SetGameplayCamRelativeHeading(0.0)
    if Race.run == run and not run.going then FreezeEntityPosition(veh, true) end
    SetVehicleEngineOn(veh, true, true, false)
end

RegisterNetEvent('rsg-races:client:grid', function(d)
    Race.stop()
    Race.closePage()
    local r = Config.Routes[d.route]
    local run = { id = d.id, route = d.route, kind = r.kind, sky = r.kind == 'sky', laps = d.laps, slot = d.slot, net = d.net, prize = d.prize, next = 1, lap = 1, till = GetGameTimer() + d.count * 1000 }
    Race.run = run
    show(run)
    gps(run)
    CreateThread(function() toGrid(run) end)
    CreateThread(function()
        local shown
        while Race.run == run and not run.going do
            local left = math.max(1, math.ceil((run.till - GetGameTimer()) / 1000))
            if left ~= shown then
                shown = left
                if left <= 3 then
                    sound('3_2_1')
                    SendNUIMessage({ action = 'count', text = tostring(left) })
                end
                panel(run)
            end
            Wait(50)
        end
    end)
end)

---------------------------------------------------------------- under way
-- Through the checkpoint: tells the server and shows the next one at once. When the server disagrees it sends 'back'.
local function through(run, missed)
    TriggerServerEvent('rsg-races:server:pass', run.id, run.next, missed == true)
    local total = #route(run).points
    if run.next == total and run.lap == run.laps then
        run.wait = GetGameTimer() + 5000 -- until the server says it was the finish
        return
    end
    sound(missed and 'CHECKPOINT_MISSED' or 'CHECKPOINT_NORMAL')
    if missed then Race.notify('ring_missed', 'warn', Config.MissSeconds) end
    run.next = run.next + 1
    if run.next > total then run.next, run.lap = 1, run.lap + 1 end
    show(run)
    gps(run)
    panel(run)
end

local function step(run)
    local ped, p = PlayerPedId(), route(run).points[run.next]
    if run.sky then draw(run) end
    if run.wait and GetGameTimer() < run.wait then return end
    run.wait = nil
    local pos, radius = GetEntityCoords(ped), Config.Kinds[run.kind].radius
    if run.sky then
        local last = run.next == #route(run).points
        if #(pos - p) < radius then
            if not last or not IsEntityInAir(ped) and GetPedParachuteState(ped) <= 0 then through(run) end
        elseif not last and pos.z < p.z - radius then through(run, true) end
    elseif #(vector2(pos.x, pos.y) - vector2(p.x, p.y)) < radius and math.abs(pos.z - p.z) < 15.0 and IsPedInAnyVehicle(ped, false) then through(run) end
end

RegisterNetEvent('rsg-races:client:go', function(id)
    local run = Race.run
    if not run or run.id ~= id then return end
    run.going, run.at = true, GetGameTimer()
    local ped = PlayerPedId()
    if run.veh and DoesEntityExist(run.veh) then FreezeEntityPosition(run.veh, false) end
    FreezeEntityPosition(ped, false)
    if run.sky then
        if IsScreenFadedOut() then DoScreenFadeIn(200) end
        TaskSkyDive(ped, true)
    end
    sound('GO')
    SendNUIMessage({ action = 'count', text = L('go'), last = true })
    panel(run)
    CreateThread(function()
        while Race.run == run and not run.done do
            step(run)
            Wait(0)
        end
        if Race.run == run then unmark() end
    end)
    CreateThread(function()
        while Race.run == run do
            Wait(1000)
            if Race.run == run then panel(run) end
            -- rsg-inventory takes away weapons that are not items when it gives out the weapons of the player again.
            local me = PlayerPedId()
            if Race.run == run and run.sky and not run.done and IsEntityInAir(me) and not HasPedGotWeapon(me, PARACHUTE, false) then GiveWeaponToPed(me, PARACHUTE, 1, false, false) end
        end
    end)
end)

RegisterNetEvent('rsg-races:client:back', function(id, n, lap)
    local run = Race.run
    if not run or run.id ~= id or run.done then return end
    if run.next ~= n or run.lap ~= lap then
        run.next, run.lap = n, lap
        show(run)
        gps(run)
        panel(run)
    end
    run.wait = GetGameTimer() + 300
end)
RegisterNetEvent('rsg-races:client:place', function(id, place, of)
    local run = Race.run
    if not run or run.id ~= id then return end
    run.place, run.of = place, of
    panel(run)
end)
RegisterNetEvent('rsg-races:client:finished', function(id, time, extra)
    local run = Race.run
    if not run or run.id ~= id then return end
    run.done = time
    sound('CHECKPOINT_PERFECT')
    if extra > 0 then Race.notify('extra_time', 'info', extra // 1000) end
    if run.kind == 'street' then ClearGpsMultiRoute() end
    panel(run)
end)
RegisterNetEvent('rsg-races:client:over', function(id)
    if not Race.run or Race.run.id ~= id then return end
    Race.stop()
    Race.hud({})
end)
RegisterNetEvent('rsg-races:client:results', function(id, list)
    if not Race.run or Race.run.id ~= id then return end
    local name = route(Race.run).name
    Race.stop()
    Race.hud({ title = name, status = L('results'), results = list })
    SetTimeout(12000, function() if not Race.run and not Race.waiting() then Race.hud({}) end end)
end)
