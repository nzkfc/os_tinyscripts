local settings = Config.VehicleMenu
if not settings.enabled then return end

local opened = false
local closedAt = 0
local lights = {}
local headlights = {}
local held = {}
local keepOnExit = {}
local forcedOff = {}
local indicators = {}
local flashing = {}
local windows = {}

local function currentVehicle()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return 0 end
    return GetVehiclePedIsIn(ped, false)
end

local function canUse()
    return currentVehicle() ~= 0 and not ZEX.IsDead() and not ZEX.IsCuffed() and not IsPauseMenuActive()
end

local function seatOf(vehicle)
    local ped = PlayerPedId()
    for seat = -1, 2 do
        if GetPedInVehicleSeat(vehicle, seat) == ped then return seat end
    end
end

local function sharedId(vehicle)
    if not ZexM.GetVehicleNetworkId then return 0 end
    local id = ZexM.GetVehicleNetworkId(vehicle)
    if id ~= 0 or not ZexM.NetworkRegisterVehicle or not ZexM.NetworkRegisterVehicle(vehicle) then return id end
    local limit = GetGameTimer() + 5000
    repeat
        Wait(100)
        id = ZexM.GetVehicleNetworkId(vehicle)
    until id ~= 0 or GetGameTimer() > limit
    return id
end

local function doorOpen(vehicle, door)
    return GetVehicleDoorAngleRatio ~= nil and (GetVehicleDoorAngleRatio(vehicle, door) or 0.0) > 0.1
end

local REAR_DOOR_OF_SEAT = { [1] = 1, [2] = 3 }

local function doorList(vehicle)
    return ZexM.GetVehicleDoors and ZexM.GetVehicleDoors(vehicle) or {}
end

local function hasSeat(vehicle, seat)
    if seat < 0 then return true end
    local passengers = GetVehicleMaxNumberOfPassengers and GetVehicleMaxNumberOfPassengers(vehicle)
    if passengers and passengers > 0 and seat >= passengers then return false end

    local needed = REAR_DOOR_OF_SEAT[seat]
    local doors = doorList(vehicle)
    if not needed or #doors == 0 then return true end
    for _, door in ipairs(doors) do
        if door == needed then return true end
    end
    return false
end

local function missingRear(vehicle)
    local left, right = not hasSeat(vehicle, 1), not hasSeat(vehicle, 2)
    return { seat1 = left, door1 = left, window2 = left, seat2 = right, door3 = right, window3 = right }
end

local function state()
    local vehicle = currentVehicle()
    local active = {}
    for door = 0, 5 do active['door' .. door] = doorOpen(vehicle, door) end
    for window = 0, 3 do active['window' .. window] = windows[window] == true end
    local mine = seatOf(vehicle)
    for seat = -1, 2 do active['seat' .. seat] = seat == mine end
    active.light = lights[vehicle] == true
    active.headlights = headlights[vehicle] == 1
    active.high = headlights[vehicle] == 2
    for _, name in ipairs({ 'left', 'hazard', 'right' }) do active[name] = indicators[vehicle] == name end
    return active
end

local camera

local function releaseCamera()
    if not camera then return end
    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(camera.handle, false)
    camera = nil
end

local function holdCamera(vehicle)
    if not camera then return end
    local at = GetOffsetFromEntityInWorldCoords(vehicle, camera.offset.x, camera.offset.y, camera.offset.z)
    if not camera.attached and GetEntityVelocity and GetFrameTime then
        local velocity, frame = GetEntityVelocity(vehicle), GetFrameTime()
        at = vector3(at.x + velocity.x * frame, at.y + velocity.y * frame, at.z + velocity.z * frame)
    end
    local function place()
        if not camera.attached then SetCamCoord(camera.handle, at.x, at.y, at.z) end
    end
    if camera.rotation then
        place()
        SetCamRot(camera.handle, camera.rotation.x, camera.rotation.y, camera.rotation.z + GetEntityHeading(vehicle), 2)
        return
    end
    local target = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, 0.0, settings.cameraLookHeight)
    local x, y, z = target.x - at.x, target.y - at.y, target.z - at.z
    local pitch = math.deg(math.atan(z, math.sqrt(x * x + y * y)))
    local yaw = math.deg(math.atan(-x, y))
    place()
    SetCamRot(camera.handle, pitch, 0.0, yaw, 2)
end

local function lockCamera(vehicle)
    if not (settings.lockCamera and CreateCamWithParams and GetGameplayCamCoord and RenderScriptCams) then return end
    local at = GetGameplayCamCoord()
    local reported = GetGameplayCamFov and GetGameplayCamFov()
    local fov = type(reported) == 'number' and reported > 1.0 and reported or settings.cameraFov
    print(('os_tinyscripts: menu camera fov %s, game reports %s'):format(fov, tostring(reported)))
    local rotation = GetGameplayCamRot and GetGameplayCamRot(2)
    if rotation and rotation.x == 0.0 and rotation.z == 0.0 then rotation = nil end
    if rotation then rotation = { x = rotation.x, y = rotation.y, z = rotation.z - GetEntityHeading(vehicle) } end
    print(('os_tinyscripts: menu camera %s'):format(rotation and 'copies your view angle' or 'aims at the car'))
    camera = {
        rotation = rotation,
        handle = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', at.x, at.y, at.z, 0.0, 0.0, 0.0, fov, true, 2),
        offset = GetOffsetFromEntityGivenWorldCoords(vehicle, at.x, at.y, at.z),
    }
    if AttachCamToEntity then
        AttachCamToEntity(camera.handle, vehicle, camera.offset.x, camera.offset.y, camera.offset.z, true)
        camera.attached = true
    end
    print(('os_tinyscripts: menu camera %s'):format(camera.attached and 'attached to the car' or 'moved by the script'))
    holdCamera(vehicle)
    RenderScriptCams(true, false, 0, true, true)
end

local function close()
    if not opened then return end
    opened = false
    closedAt = GetGameTimer()
    releaseCamera()
    if settings.toggle or settings.mouseFocus then SetNuiFocus(false, false) end
    SendNUIMessage({ action = 'menu', show = false })
end

local function labels()
    local list = {}
    for _, name in ipairs({ 'left', 'hazard', 'right', 'leaverunning', 'leavelights', 'headlights', 'engine', 'hood', 'allwindows', 'light', 'trunk', 'door', 'window', 'seat' }) do
        list[name] = ZEX.Text('menu_' .. name)
    end
    return list
end

local function blockMouse()
    if DisableAllControlActions and EnableControlAction then
        DisableAllControlActions(0)
        for _, control in ipairs(settings.allowedControls) do EnableControlAction(0, control, true) end
    else
        for _, control in ipairs({ 1, 2, 24, 25 }) do DisableControlAction(0, control, true) end
    end
end

local function cursor()
    local read = GetDisabledControlNormal or GetControlNormal
    return read(0, 239), read(0, 240)
end

local function show()
    if opened or IsNuiFocused() or not canUse() then return end
    opened = true
    lockCamera(currentVehicle())
    SendNUIMessage({ action = 'menu', show = true, native = settings.toggle or settings.mouseFocus, closeKey = settings.toggle and settings.key or false, scale = settings.scale, labels = labels(), active = state(), disabled = missingRear(currentVehicle()), soon = not settings.seatSwap and ZEX.Text('menu_soon') or false })
    print(('os_tinyscripts: doors %s, passenger seats %s'):format(table.concat(doorList(currentVehicle()), ','), tostring(GetVehicleMaxNumberOfPassengers and GetVehicleMaxNumberOfPassengers(currentVehicle()))))
    if settings.toggle then
        SetNuiFocus(true, true)
    elseif settings.mouseFocus then
        SetNuiFocus(false, true)
    end

    CreateThread(function()
        local nextUpdate = GetGameTimer()
        local wasDown, lastX, lastY = true, nil, nil
        while opened do
            if not canUse() then return close() end
            blockMouse()
            holdCamera(currentVehicle())
            if SetMouseCursorActiveThisFrame then SetMouseCursorActiveThisFrame() end

            local x, y = cursor()
            local down = IsDisabledControlPressed(0, 24) or IsControlPressed(0, 24)
            local click = down and not wasDown
            wasDown = down
            if not (settings.toggle or settings.mouseFocus) and (click or x ~= lastX or y ~= lastY) then
                lastX, lastY = x, y
                if click then print(('os_tinyscripts: menu click at %.2f, %.2f'):format(x or -1, y or -1)) end
                SendNUIMessage({ action = 'menuCursor', x = x, y = y, click = click })
            end

            if GetGameTimer() >= nextUpdate then
                nextUpdate = GetGameTimer() + 250
                SendNUIMessage({ action = 'menu', active = state() })
            end
            Wait(0)
        end
    end)
end

local function note(key)
    ZEX.Notify(ZEX.Text(key), 'error')
end

local SHUFFLE_PARTNER = { [-1] = 0, [0] = -1, [1] = 2, [2] = 1 }
local swapping = false

local function waitFor(done, time)
    local limit = GetGameTimer() + time
    while not done() and GetGameTimer() < limit do Wait(50) end
    return done()
end

local function moveToSeat(vehicle, from, seat)
    local ped = PlayerPedId()
    local function arrived()
        if seatOf(vehicle) ~= seat then return false end
        if seat ~= -1 and SetPedConfigFlag then SetPedConfigFlag(ped, 184, true) end
        return true
    end

    if SetPedConfigFlag then SetPedConfigFlag(ped, 184, false) end
    if seat == -1 and TaskShuffleToNextVehicleSeat and SHUFFLE_PARTNER[from] == seat then
        TaskShuffleToNextVehicleSeat(ped, vehicle)
        if waitFor(arrived, 2500) then return 'shuffle' end
    end

    if TaskWarpPedIntoVehicle then
        TaskWarpPedIntoVehicle(ped, vehicle, seat)
        if waitFor(arrived, 300) then return 'warp' end
    end

    TaskLeaveVehicle(ped, vehicle, 16)
    local limit = GetGameTimer() + 4000
    while not arrived() and GetGameTimer() < limit do
        if not IsPedInAnyVehicle(ped, false) then
            if ClearPedTasksImmediately then ClearPedTasksImmediately(ped) end
            SetPedIntoVehicle(ped, vehicle, seat)
        end
        Wait(0)
    end
    if arrived() then return 'placed' end

    if TaskEnterVehicle then
        TaskEnterVehicle(ped, vehicle, 5000, seat, 2.0, 16)
        if waitFor(arrived, 3000) then return 'entered' end
    end
end

local function stayInSeat(vehicle, seat)
    if seat == -1 or not SetPedConfigFlag then return end
    CreateThread(function()
        local ped = PlayerPedId()
        local since, flag = GetGameTimer(), nil
        while not swapping and seatOf(vehicle) == seat do
            SetPedConfigFlag(ped, 184, true)
            if GetPedConfigFlag then flag = GetPedConfigFlag(ped, 184, true) end
            Wait(0)
        end
        print(('os_tinyscripts: left seat %s after %s ms, now in %s, no-shuffle flag read %s'):format(seat, GetGameTimer() - since, tostring((seatOf(vehicle))), tostring(flag)))
        if not swapping then SetPedConfigFlag(ped, 184, false) end
    end)
end

local function changeSeat(vehicle, seat)
    if not settings.seatSwap then return end
    local from = seatOf(vehicle)
    if swapping or seat == from then return end
    if not hasSeat(vehicle, seat) then return note('menu_unavailable') end
    if IsSeatbeltOn and IsSeatbeltOn() then return note('menu_belt') end
    if GetEntitySpeed(vehicle) * 3.6 > settings.seatSwapMaxSpeed then return note('menu_moving') end
    if not IsVehicleSeatFree(vehicle, seat) then return note('menu_taken') end

    swapping = true
    local method = moveToSeat(vehicle, from, seat)
    swapping = false
    if method then stayInSeat(vehicle, seat) end
    print(('os_tinyscripts: seat %s to %s by %s, now in %s'):format(from, seat, method or 'nothing', (seatOf(vehicle))))
end

local function applyLights(vehicle)
    local mode = headlights[vehicle]
    if not mode or not SetVehicleLights then return end
    SetVehicleLights(vehicle, mode == 0 and 1 or 2)
    if SetVehicleFullbeam and seatOf(vehicle) == -1 then SetVehicleFullbeam(vehicle, mode == 2) end
end

local function holdLights(vehicle)
    if held[vehicle] then return end
    held[vehicle] = true
    CreateThread(function()
        while DoesEntityExist(vehicle) and (headlights[vehicle] or 0) > 0 do
            applyLights(vehicle)
            Wait(0)
        end
        held[vehicle] = nil
    end)
end

local function cycleHeadlights(vehicle)
    if seatOf(vehicle) ~= -1 then return note('menu_driver') end
    if not SetVehicleLights then return note('menu_unavailable') end
    local mode = ((headlights[vehicle] or 0) + 1) % 3
    headlights[vehicle] = mode
    applyLights(vehicle)
    holdLights(vehicle)
    print(('os_tinyscripts: headlights %s'):format(mode == 0 and 'off' or mode == 1 and 'on' or 'high beam'))
    SendNUIMessage({ action = 'menu', active = state() })
end

local function runHazards(vehicle)
    if flashing[vehicle] then return end
    flashing[vehicle] = true
    CreateThread(function()
        local side = 0
        while DoesEntityExist(vehicle) and indicators[vehicle] == 'hazard' do
            local finish = GetGameTimer() + settings.hazardOnTime
            while indicators[vehicle] == 'hazard' and GetGameTimer() < finish do
                side = 1 - side
                SetVehicleIndicatorLights(vehicle, 1 - side, false)
                SetVehicleIndicatorLights(vehicle, side, true)
                Wait(settings.hazardSwapTime)
            end
            if indicators[vehicle] ~= 'hazard' then break end
            SetVehicleIndicatorLights(vehicle, 1 - side, false)
            SetVehicleIndicatorLights(vehicle, side, false)
            Wait(settings.hazardOffTime)
        end
        flashing[vehicle] = nil
    end)
end

local function setIndicators(vehicle, name)
    if seatOf(vehicle) ~= -1 then return note('menu_driver') end
    if not SetVehicleIndicatorLights then return note('menu_unavailable') end
    local mode = indicators[vehicle] ~= name and name or nil
    indicators[vehicle] = mode
    if mode == 'hazard' then
        runHazards(vehicle)
    else
        SetVehicleIndicatorLights(vehicle, 1, mode == 'left')
        Wait(150)
        SetVehicleIndicatorLights(vehicle, 0, mode == 'right')
    end
    print(('os_tinyscripts: indicators %s'):format(mode or 'off'))
    SendNUIMessage({ action = 'menu', active = state() })
end

local function leaveVehicle(vehicle, engine, keepLights)
    if seatOf(vehicle) ~= -1 then return note('menu_driver') end
    if IsSeatbeltOn and IsSeatbeltOn() then return note('menu_belt') end
    if GetEntitySpeed(vehicle) * 3.6 > settings.seatSwapMaxSpeed then return note('menu_moving') end

    local id = sharedId(vehicle)
    if id ~= 0 then TriggerServerEvent('os_tinyscripts:leave', id, engine) end
    close()
    keepOnExit[vehicle] = true

    local mode = headlights[vehicle]
    if keepLights and (mode or 0) == 0 then mode = 1 end

    local ped = PlayerPedId()
    TaskLeaveVehicle(ped, vehicle, 0)
    local limit = GetGameTimer() + 5000
    while IsPedInAnyVehicle(ped, false) and GetGameTimer() < limit do Wait(50) end
    if IsPedInAnyVehicle(ped, false) then
        keepOnExit[vehicle] = nil
        return
    end

    headlights[vehicle] = mode
    applyLights(vehicle)
    holdLights(vehicle)

    local finish = GetGameTimer() + 2000
    while GetGameTimer() < finish and DoesEntityExist(vehicle) do
        if SetVehicleEngineOn then SetVehicleEngineOn(vehicle, engine, true, false) end
        applyLights(vehicle)
        Wait(100)
    end
    print(('os_tinyscripts: left with engine %s, headlight mode %s'):format(engine and 'on' or 'off', tostring(mode)))
end

local function press(button)
    local vehicle = currentVehicle()
    local kind, number = button:match('^(%a+)(%-?%d*)$')
    number = tonumber(number)

    if kind == 'seat' then return changeSeat(vehicle, number) end
    if kind == 'headlights' then return cycleHeadlights(vehicle) end
    if kind == 'left' or kind == 'right' or kind == 'hazard' then return setIndicators(vehicle, kind) end
    if kind == 'leaverunning' then return leaveVehicle(vehicle, true, false) end
    if kind == 'leavelights' then return leaveVehicle(vehicle, false, true) end
    if kind == 'light' then
        if not SetVehicleInteriorlight then return note('menu_unavailable') end
        lights[vehicle] = not lights[vehicle]
        return SetVehicleInteriorlight(vehicle, lights[vehicle])
    end

    local id = sharedId(vehicle)
    if id == 0 then return note('menu_unavailable') end
    if kind == 'engine' then
        TriggerServerEvent('os_tinyscripts:engine', id)
    elseif kind == 'door' then
        TriggerServerEvent('os_tinyscripts:door', id, number, not doorOpen(vehicle, number))
    elseif kind == 'window' then
        TriggerServerEvent('os_tinyscripts:window', id, number)
    elseif kind == 'allwindows' then
        TriggerServerEvent('os_tinyscripts:allWindows', id)
    end
end

CreateThread(function()
    local driving, awaySince
    while settings.lightsOffOnExit and SetVehicleLights do
        local vehicle = currentVehicle()
        if vehicle ~= 0 and seatOf(vehicle) == -1 then
            driving, awaySince = vehicle, nil
            if forcedOff[vehicle] then
                forcedOff[vehicle] = nil
                SetVehicleLights(vehicle, 2)
                Wait(300)
                SetVehicleLights(vehicle, 0)
                print('os_tinyscripts: headlights handed back to the game')
            end
        elseif driving and vehicle ~= driving and not swapping then
            awaySince = awaySince or GetGameTimer()
            if GetGameTimer() - awaySince > 500 then
                if keepOnExit[driving] then
                    keepOnExit[driving] = nil
                elseif DoesEntityExist(driving) then
                    headlights[driving] = nil
                    forcedOff[driving] = true
                    if SetVehicleFullbeam then SetVehicleFullbeam(driving, false) end
                    SetVehicleLights(driving, 1)
                    print('os_tinyscripts: got out, headlights off')
                end
                driving, awaySince = nil, nil
            end
        else
            awaySince = nil
        end
        Wait(100)
    end
end)

RegisterNUICallback('menuPress', function(data, answer)
    answer('ok')
    if opened and canUse() and type(data.button) == 'string' then CreateThread(function() press(data.button) end) end
end)

RegisterNetEvent('os_tinyscripts:windows', function(states)
    windows = states
end)

RegisterNetEvent('os_tinyscripts:menuNote', function(key)
    note(key)
end)

RegisterNUICallback('menuClose', function(_, answer)
    answer('ok')
    close()
end)

RegisterCommand('+' .. settings.command, function()
    if not settings.toggle then return show() end
    if opened then return close() end
    if GetGameTimer() - closedAt > 300 then show() end
end, false)

RegisterCommand('-' .. settings.command, function()
    if not settings.toggle then close() end
end, false)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then close() end
end)

CreateThread(function()
    while not ZEX.HasTexts() do Wait(500) end
    RegisterKeyMapping('+' .. settings.command, ZEX.Text('menu_key'), 'keyboard', settings.key)
end)
