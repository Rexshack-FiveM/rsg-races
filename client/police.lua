-- For officers on duty: where a street race was seen.
local P = Config.Police
local blip

RegisterNetEvent('rsg-races:client:police', function(pos, first)
    exports['rsg-core']:Notify({ description = L(first and 'police_alert' or 'police_again', GetLabelText(GetNameOfZone(pos.x, pos.y, pos.z))), type = 'warn', icon = 'shield' })
    if not P.blip then return end
    Race.unblip(blip)
    local b = Race.blip(pos, P.blip, L('blip_police'))
    blip = b
    SetTimeout(P.blip.seconds * 1000, function()
        if blip ~= b then return end
        Race.unblip(b)
        blip = nil
    end)
end)
AddEventHandler('onResourceStop', function(res) if res == GetCurrentResourceName() then Race.unblip(blip) end end)
