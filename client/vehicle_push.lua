local settings = Config.VehiclePush
if not settings.enabled then return end

local pushing
local driven = {}

local function allowed(vehicle)
    if not DoesEntityExist(vehicle) or not IsVehicleSeatFree(vehicle, -1) then return false end
    if GetVehicleClass then
        local class = GetVehicleClass(vehicle)
        for _, blocked in ipairs(settings.blockedClasses) do
            if class == blocked then return false end
        end
    end
    return not settings.onlyBroken or GetVehicleEngineHealth(vehicle) < settings.brokenBelow
end

local function atEnd(vehicle)
    local low, high = GetModelDimensions(GetEntityModel(vehicle))
    local at = GetEntityCoords(PlayerPedId())
    local offset = GetOffsetFromEntityGivenWorldCoords(vehicle, at.x, at.y, at.z)
    if offset.x < low.x - settings.sideSlack or offset.x > high.x + settings.sideSlack then return false end
    return offset.y >= high.y - settings.endDepth or offset.y <= low.y + settings.endDepth
end

local function free()
    local ped = PlayerPedId()
    return not ZEX.IsDead() and not ZEX.IsCuffed() and not IsPedInAnyVehicle(ped, false)
end

local function networkId(vehicle)
    local id = ZexM.GetVehicleNetworkId(vehicle)
    if id ~= 0 or not ZexM.NetworkRegisterVehicle or not ZexM.NetworkRegisterVehicle(vehicle) then return id end
    local limit = GetGameTimer() + 5000
    repeat
        Wait(100)
        id = ZexM.GetVehicleNetworkId(vehicle)
    until id ~= 0 or GetGameTimer() > limit
    return id
end

local BLOCKED = { 21, 22, 30, 31, 32, 33, 34, 35 }
local canBlock = DisableControlAction ~= nil and IsDisabledControlPressed ~= nil

local function held(control)
    if canBlock and IsDisabledControlPressed(0, control) then return true end
    return IsControlPressed(0, control) and true or false
end

local function playAnim(ped, anim)
    if not DoesAnimDictExist or DoesAnimDictExist(anim.dict) then
        RequestAnimDict(anim.dict)
        local limit = GetGameTimer() + 2000
        while not HasAnimDictLoaded(anim.dict) and GetGameTimer() < limit do Wait(0) end
    end
    if not HasAnimDictLoaded(anim.dict) then
        return print('os_tinyscripts: push animation did not load: ' .. anim.dict)
    end
    TaskPlayAnim(ped, anim.dict, anim.clip, 4.0, -4.0, -1, 1, 0.0)
end

local function probe(from, to, ignore)
    local cast = StartExpensiveSynchronousShapeTestLosProbe or StartShapeTestLosProbe or StartShapeTestRay
    if not cast or not GetShapeTestResult then return end
    local handle = cast(from.x, from.y, from.z, to.x, to.y, to.z, 2, ignore, 7)
    local limit = GetGameTimer() + 500
    local state, hit, at, _, entity = GetShapeTestResult(handle)
    while state == 1 and GetGameTimer() < limit do
        Wait(0)
        state, hit, at, _, entity = GetShapeTestResult(handle)
    end
    if state == 2 and hit and hit ~= 0 then return at, entity end
end

local function surface(vehicle, ped, front, low, high)
    local detect = settings.detect
    local side = front and 1 or -1
    local edge = front and high.y or low.y
    local outer, upper = nil, nil
    for _, height in ipairs(detect.heights) do
        local z = low.z + height
        local from = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, edge + side * detect.reach, z)
        local to = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, 0.0, z)
        local at, entity = probe(from, to, ped)
        if at and entity == vehicle then
            local y = GetOffsetFromEntityGivenWorldCoords(vehicle, at.x, at.y, at.z).y * side
            if not outer or y > outer then outer = y end
            upper = { y = y, height = height }
        end
    end
    local lean = 0.0
    if outer and upper.height > detect.heights[1] then
        lean = math.min(detect.maxLean, math.deg(math.atan((outer - upper.y) / (upper.height - detect.heights[1]))))
    end
    return (outer or edge * side) * side, lean
end

local function start(vehicle)
    if pushing or not free() or not atEnd(vehicle) then return end
    if not allowed(vehicle) then return ZEX.Notify(ZEX.Text('push_cannot'), 'error') end

    local ped = PlayerPedId()
    local id = networkId(vehicle)
    if id == 0 then return ZEX.Notify(ZEX.Text('push_cannot'), 'error') end

    local low, high = GetModelDimensions(GetEntityModel(vehicle))
    local at = GetEntityCoords(ped)
    local front = GetOffsetFromEntityGivenWorldCoords(vehicle, at.x, at.y, at.z).y > 0
    local edge, lean = surface(vehicle, ped, front, low, high)
    local y = edge + (front and settings.attach.gap or -settings.attach.gap)
    if pushing or not free() then return end

    local function attach(pitch)
        AttachEntityToEntity(ped, vehicle, 0, 0.0, y, low.z + settings.attach.height, pitch, 0.0, front and 180.0 or 0.0, false, false, false, true, 2, true)
    end

    attach(0.0)
    if not IsEntityAttached(ped) then return ZEX.Notify(ZEX.Text('push_attach_failed'), 'error') end

    local push = { vehicle = vehicle, id = id, side = front and 'front' or 'back' }
    pushing = push
    ZEX.Notify(ZEX.Text('push_help'), 'info')

    CreateThread(function()
        local steer, throttle, sent = nil, false, 0
        local pressed, posed = false, false

        local function pose(pushPose)
            if pushPose == posed then return end
            posed = pushPose
            if lean ~= 0.0 then
                DetachEntity(ped, true, true)
                attach(pushPose and -lean or 0.0)
            end
            if pushPose then playAnim(ped, settings.anim.walk) else ClearPedTasks(ped) end
        end

        pose(true)
        while pushing == push and free() and allowed(vehicle) and IsEntityAttached(ped) do
            if canBlock then
                for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
            end
            local now = (held(35) and 1 or 0) - (held(34) and 1 or 0)
            local forward = held(32)
            if settings.stopOnBack and held(33) then break end
            if forward then
                pressed = true
                pose(true)
            elseif pressed and GetEntitySpeed(vehicle) <= settings.stillSpeed then
                pressed = false
                pose(false)
            end
            if now ~= steer or forward ~= throttle or GetGameTimer() - sent > 500 then
                steer, throttle, sent = now, forward, GetGameTimer()
                TriggerServerEvent('os_tinyscripts:push', push.id, push.side, steer, throttle)
            end
            Wait(0)
        end
        if pushing == push then pushing = nil end
        DetachEntity(ped, true, true)
        ClearPedTasks(ped)
        FreezeEntityPosition(ped, false)
        TriggerServerEvent('os_tinyscripts:push')
    end)
end

local function releaseBrakes(vehicle)
    if SetVehicleHandbrake then SetVehicleHandbrake(vehicle, false) end
    if SetVehicleBrake then SetVehicleBrake(vehicle, false) end
end

local function move(vehicle, speed, steer, elapsed)
    releaseBrakes(vehicle)
    if SetVehicleSteeringAngle then
        SetVehicleSteeringAngle(vehicle, -steer * settings.steerAngle)
    end
    if steer ~= 0 and speed ~= 0 then
        local direction = speed > 0 and -1 or 1
        local share = math.abs(speed) / settings.speed
        SetEntityHeading(vehicle, (GetEntityHeading(vehicle) + direction * steer * settings.turnRate * share * elapsed) % 360.0)
    end

    if SetVehicleForwardSpeed and (settings.method ~= 'velocity' or not SetEntityVelocity) then
        SetVehicleForwardSpeed(vehicle, speed)
    else
        local forward = GetEntityForwardVector(vehicle)
        SetEntityVelocity(vehicle, forward.x * speed, forward.y * speed, GetEntityVelocity(vehicle).z)
    end
end

RegisterNetEvent('os_tinyscripts:drive', function(id, side, steer, throttle)
    local state = driven[id]
    if not side then
        driven[id] = nil
        return
    end
    if state then
        state.side, state.steer, state.throttle, state.seen = side, steer, throttle, GetGameTimer()
        return
    end
    if not SetVehicleForwardSpeed and not SetEntityVelocity then
        return print('os_tinyscripts: this ZexM has no function to move a vehicle')
    end

    state = { side = side, steer = steer, throttle = throttle, speed = 0.0, seen = GetGameTimer() }
    driven[id] = state

    CreateThread(function()
        local last = GetGameTimer()
        while driven[id] == state and GetGameTimer() - state.seen < 1500 do
            local vehicle = ZexM.GetVehicleFromNetworkId(id)
            if vehicle == 0 or not IsVehicleSeatFree(vehicle, -1) then break end
            local now = GetGameTimer()
            local elapsed = (now - last) / 1000
            local rolling = state.speed > 0
            if state.throttle then
                state.speed = math.min(settings.speed, state.speed + settings.acceleration * elapsed)
            else
                state.speed = math.max(0.0, state.speed - settings.slowdown * elapsed)
            end
            if state.speed > 0 or rolling then
                local front = state.side == 'front'
                move(vehicle, front and -state.speed or state.speed, front and -state.steer or state.steer, elapsed)
            elseif SetVehicleSteeringAngle then
                SetVehicleSteeringAngle(vehicle, (state.side == 'front' and 1 or -1) * state.steer * settings.steerAngle)
            end
            last = now
            Wait(0)
        end
        if driven[id] == state then driven[id] = nil end
    end)
end)

ZEX.AddTarget({ type = 'vehicle' }, {
    text = ZEX.Text('push_vehicle'),
    icon = settings.icon,
    distance = settings.distance,
    condition = function(t) return not pushing and free() and atEnd(t.entity) and allowed(t.entity) end,
    action = function(t) CreateThread(function() start(t.entity) end) end,
})

RegisterCommand(settings.command, function()
    if pushing then
        pushing = nil
        return
    end
    if not free() or IsNuiFocused() or IsPedInAnyVehicle(PlayerPedId(), false) then return end
    local at, nearest, best = GetEntityCoords(PlayerPedId()), nil, settings.distance
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        local distance = #(at - GetEntityCoords(vehicle))
        if distance < best then nearest, best = vehicle, distance end
    end
    if nearest then CreateThread(function() start(nearest) end) end
end, false)

CreateThread(function()
    while not ZEX.HasTexts() do Wait(500) end
    RegisterKeyMapping(settings.command, ZEX.Text('push_key'), 'keyboard', settings.key)
end)
