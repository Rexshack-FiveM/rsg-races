-- Somebody calls the police about a street race.
local R, P = Races, Config.Police

local function alert(pos, first)
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if R.officer(id) then TriggerClientEvent('rsg-races:client:police', id, pos, first) end
    end
end

function R.callPolice(o)
    if math.random(100) > P.chance then return end
    local at = R.startOf(o.route)
    alert(vector3(at.x, at.y, at.z), true)
    o.calls, o.callAt = 1, GetGameTimer() + P.every * 1000
end

function R.policeTick(o, now)
    if not o.calls or o.calls >= P.calls or now < o.callAt then return end
    local pos = R.leader(o)
    if not pos then return end
    o.calls, o.callAt = o.calls + 1, now + P.every * 1000
    alert(pos, false)
end
