local settings = Config.VehiclePush
if not settings.enabled then return end

local SIDES = { front = true, back = true }
local pushes = {}

local function drive(id, side, steer, throttle)
    local vehicle = ZexM.GetNetworkVehicle(id)
    local owner = vehicle and math.tointeger(vehicle.owner)
    if owner and owner > 0 and DoesPlayerExist(owner) then
        TriggerClientEvent('os_tinyscripts:drive', owner, id, side, steer, throttle)
    end
end

local function stop(src)
    local id = pushes[src]
    pushes[src] = nil
    if id then drive(id) end
end

RegisterNetEvent('os_tinyscripts:push', function(id, side, steer, throttle)
    local src = source
    if side == nil then return stop(src) end
    if math.type(id) ~= 'integer' or not SIDES[side] or math.type(steer) ~= 'integer' or steer < -1 or steer > 1 or type(throttle) ~= 'boolean' then return end
    if not ZEX.GetPlayer(src) or ZEX.IsDead(src) or ZEX.IsCuffed(src) then return stop(src) end

    local vehicle, at = ZexM.GetNetworkVehicle(id), ZEX.GetPlayerCoords(src)
    if not vehicle or not at or #(at - vector3(vehicle.x + 0.0, vehicle.y + 0.0, vehicle.z + 0.0)) > 10.0 then return stop(src) end

    pushes[src] = id
    drive(id, side, steer, throttle)
end, { debit = 10 })

AddEventHandler('playerDropped', function() stop(source) end)
