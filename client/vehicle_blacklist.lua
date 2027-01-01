local settings = Config.VehicleBlacklist
if not settings.enabled then return end

local blocked = {}
for _, name in ipairs(settings.models) do blocked[GetHashKey(name)] = name end

local seen = {}

local function fromWorld(vehicle)
    if ZexM.GetVehicleNetworkId(vehicle) ~= 0 then return false end
    if IsEntityAMissionEntity and IsEntityAMissionEntity(vehicle) then return false end
    return GetVehiclePedIsIn(PlayerPedId(), false) ~= vehicle
end

local function remove(vehicle, name)
    SetEntityVisible(vehicle, false, false)
    if SetEntityAsMissionEntity then SetEntityAsMissionEntity(vehicle, true, true) end
    DeleteEntity(vehicle)
end

CreateThread(function()
    while true do
        if SetVehicleModelIsSuppressed then
            for model in pairs(blocked) do SetVehicleModelIsSuppressed(model, true) end
        end

        local found = {}
        for _, vehicle in ipairs(GetGamePool('CVehicle')) do
            local name = blocked[GetEntityModel(vehicle)]
            if name and fromWorld(vehicle) then
                found[vehicle] = (seen[vehicle] or 0) + 1
                if found[vehicle] >= 3 then remove(vehicle, name) end
            end
        end
        seen = found

        Wait(settings.interval)
    end
end)
