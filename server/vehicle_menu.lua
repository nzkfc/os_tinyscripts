local settings = Config.VehicleMenu
if not settings.enabled then return end

local DOOR_OF_SEAT = { [0] = 0, [1] = 2, [2] = 1, [3] = 3 }
local stopped = {}

local function aboard(src, id)
    if math.type(id) ~= 'integer' or ZEX.IsDead(src) or not ZexM.GetNetworkVehicle then return end
    local vehicle = ZexM.GetNetworkVehicle(id)
    if not vehicle then return end
    local occupants = ZexM.GetVehicleOccupants(id) or {}
    for seat = 0, 3 do
        if occupants[seat] == src then return vehicle, seat end
    end
end

local function note(src, key)
    TriggerClientEvent('os_tinyscripts:menuNote', src, key)
end

local function restricted(seat)
    return settings.passengersOwnOnly and seat ~= 0
end

local function windowStates(id)
    local vehicle = ZexM.GetNetworkVehicle(id)
    local states = {}
    for window = 0, 3 do states[window] = vehicle and vehicle.windows and vehicle.windows[window] == true or false end
    return states
end

local function sendWindows(id)
    local states = windowStates(id)
    for _, player in pairs(ZexM.GetVehicleOccupants(id) or {}) do
        TriggerClientEvent('os_tinyscripts:windows', player, states)
    end
end

RegisterNetEvent('os_tinyscripts:door', function(id, door, open)
    local src = source
    local vehicle, seat = aboard(src, id)
    if not vehicle or math.type(door) ~= 'integer' or door < 0 or door > 5 or not ZexM.SetVehicleDoor then return end
    if restricted(seat) and door ~= DOOR_OF_SEAT[seat] then return note(src, 'menu_driver') end
    if not ZexM.SetVehicleDoor(id, door, open == true) then note(src, 'menu_unavailable') end
end, { debit = 6 })

RegisterNetEvent('os_tinyscripts:window', function(id, window)
    local src = source
    local vehicle, seat = aboard(src, id)
    if not vehicle or math.type(window) ~= 'integer' or window < 0 or window > 3 or not ZexM.SetVehicleWindow then return end
    if restricted(seat) and window ~= seat then return note(src, 'menu_driver') end
    local down = vehicle.windows and vehicle.windows[window]
    if not ZexM.SetVehicleWindow(id, window, not down) then return note(src, 'menu_unavailable') end
    sendWindows(id)
end, { debit = 6 })

RegisterNetEvent('os_tinyscripts:allWindows', function(id)
    local src = source
    local vehicle, seat = aboard(src, id)
    if not vehicle or not ZexM.SetVehicleWindow then return end
    if restricted(seat) then return note(src, 'menu_driver') end
    local anyDown = false
    for window = 0, 3 do anyDown = anyDown or (vehicle.windows and vehicle.windows[window]) == true end
    for window = 0, 3 do ZexM.SetVehicleWindow(id, window, not anyDown) end
    sendWindows(id)
end, { debit = 2 })

RegisterNetEvent('os_tinyscripts:engine', function(id)
    local src = source
    local vehicle, seat = aboard(src, id)
    if not vehicle or not ZexM.SetVehicleEngine then return end
    if seat ~= 0 then return note(src, 'menu_driver') end
    local on = vehicle.engineOn == false
    if vehicle.engineOn == nil then on = stopped[id] ~= nil and stopped[id] == vehicle.key end
    if not ZexM.SetVehicleEngine(id, on) then return note(src, 'menu_unavailable') end
    stopped[id] = not on and vehicle.key or nil
end, { debit = 2 })

RegisterNetEvent('os_tinyscripts:leave', function(id, engine)
    local src = source
    local vehicle, seat = aboard(src, id)
    if not vehicle or seat ~= 0 or type(engine) ~= 'boolean' or not ZexM.SetVehicleEngine then return end

    CreateThread(function()
        for _ = 1, 60 do
            Wait(100)
            if (ZexM.GetVehicleOccupants(id) or {})[0] ~= src then break end
        end
        Wait(500)
        local after = ZexM.GetNetworkVehicle(id)
        if not after or (ZexM.GetVehicleOccupants(id) or {})[0] then return end
        if ZexM.SetVehicleEngine(id, engine) then stopped[id] = not engine and after.key or nil end
    end)
end, { debit = 2 })
