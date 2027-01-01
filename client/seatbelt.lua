local settings = Config.Seatbelt
if not settings.enabled then return end

print('os_tinyscripts: seatbelt script loaded (build 15)')

local belted = false
local current

function IsSeatbeltOn()
    return belted
end

local function usable(vehicle)
    if vehicle == 0 then return false end
    if GetVehicleClass then
        local class = GetVehicleClass(vehicle)
        for _, blocked in ipairs(settings.blockedClasses) do
            if class == blocked then return false end
        end
    end
    return true
end

local function currentVehicle()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return 0 end
    return GetVehiclePedIsIn(ped, false)
end

local function hideKey(hidden)
    if SixM and SixM.SetKeyMappingHidden then SixM.SetKeyMappingHidden(settings.command, hidden) end
end

local held = false

local function holdInSeat(hold)
    if not hold and not held then return end
    held = hold
    local ped = PlayerPedId()
    if SetPedCanRagdoll then SetPedCanRagdoll(ped, not hold) end
    if SetPedConfigFlag then SetPedConfigFlag(ped, 32, not hold) end
    if SetEntityProofs then SetEntityProofs(ped, false, false, false, hold, false, false, false, false) end
    if hold and SetPedRagdollOnCollision then SetPedRagdollOnCollision(ped, false) end
end

local function hurt(ped, range)
    local amount = math.random(range[1], range[2])
    local health = GetEntityHealth(ped)
    if health > settings.minHealth then
        SetEntityHealth(ped, math.max(settings.minHealth, health - amount))
    end
end

local function eject(ped, vehicle, speed)
    local eject = settings.ejection
    local forward = GetEntityForwardVector(vehicle)
    local out = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, 1.0, 1.3)

    TaskLeaveVehicle(ped, vehicle, 16)
    local started = GetGameTimer()
    while IsPedInAnyVehicle(ped, false) and GetGameTimer() - started < 1500 do
        if GetGameTimer() - started >= 100 then
            if ClearPedTasksImmediately then ClearPedTasksImmediately(ped) end
            SetEntityCoords(ped, out.x, out.y, out.z, false, false, false, false)
        end
        Wait(0)
    end
    if IsPedInAnyVehicle(ped, false) then
        return print('os_tinyscripts: could not eject from the vehicle')
    end

    if SetEntityNoCollisionEntity then SetEntityNoCollisionEntity(ped, vehicle, false) end
    SetEntityCoords(ped, out.x, out.y, out.z, false, false, false, false)
    SetPedToRagdoll(ped, eject.ragdoll, eject.ragdoll, 0, false, false, false)

    local velocity = speed * eject.force
    local finish = GetGameTimer() + eject.push
    while GetGameTimer() < finish do
        local left = (finish - GetGameTimer()) / eject.push
        if SetEntityVelocity then SetEntityVelocity(ped, forward.x * velocity, forward.y * velocity, eject.lift * left) end
        Wait(0)
    end
end

local function crash(ped, speed)
    print(('os_tinyscripts: crash at %.0f km/h, seatbelt %s'):format(speed * 3.6, belted and 'on' or 'off'))
    if belted then
        hurt(ped, settings.beltedDamage)
    elseif settings.ejection.enabled then
        hurt(ped, settings.ejection.damage)
    else
        hurt(ped, settings.unbeltedDamage)
    end
end

local function thrown(vehicle)
    if currentVehicle() ~= vehicle then return true end
    local ped, car = GetEntityCoords(PlayerPedId()), GetEntityCoords(vehicle)
    return #(ped - car) > 4.0
end

local function seatOf(vehicle)
    local ped = PlayerPedId()
    for seat = -1, 6 do
        if GetPedInVehicleSeat(vehicle, seat) == ped then return seat end
    end
end

local function waitForLanding()
    local started = GetGameTimer()
    while GetGameTimer() - started < settings.putBack.maxWait do
        if GetGameTimer() - started >= settings.putBack.minWait and GetEntitySpeed(PlayerPedId()) < 1.0 then return end
        Wait(100)
    end
end

local function getUp()
    CreateThread(function()
        local options = settings.ejection.getUp
        local started = GetGameTimer()
        local last, lastTime = GetEntityCoords(PlayerPedId()), started
        local stillSince

        while GetGameTimer() - started < options.maxWait do
            Wait(100)
            local now, position = GetGameTimer(), GetEntityCoords(PlayerPedId())
            local speed = #(position - last) / math.max(now - lastTime, 1) * 1000
            last, lastTime = position, now

            if speed > options.stillSpeed then
                stillSince = nil
            else
                stillSince = stillSince or now
                if now - stillSince >= options.stillFor then break end
            end
        end

        local ped = PlayerPedId()
        if ZEX.IsDead() or IsPedInAnyVehicle(ped, false) then return end

        print('os_tinyscripts: getting you up')
        if SetPedCanRagdoll then SetPedCanRagdoll(ped, false) end
        if ClearPedTasksImmediately then ClearPedTasksImmediately(ped) end
        Wait(500)
        if SetPedCanRagdoll then SetPedCanRagdoll(PlayerPedId(), true) end
    end)
end

local function ride(vehicle)
    local samples, quietUntil, guardUntil = {}, 0, 0
    local seat, ejectAt, ejectSpeed
    local crashedAt
    hideKey(true)

    while true do
        local now = GetGameTimer()
        local out = thrown(vehicle)

        if out and seat and now < guardUntil and DoesEntityExist(vehicle) and not ZEX.IsDead() then
            print('os_tinyscripts: thrown out, waiting to put you back')
            waitForLanding()
            if DoesEntityExist(vehicle) and not ZEX.IsDead() then
                if ClearPedTasksImmediately then ClearPedTasksImmediately(PlayerPedId()) end
                SetPedIntoVehicle(PlayerPedId(), vehicle, seat)
                print('os_tinyscripts: put back in your seat')
            end
            guardUntil = 0
            samples = {}
            samples[1] = { time = GetGameTimer(), speed = 0.0 }
            Wait(100)
        elseif currentVehicle() ~= vehicle then
            print(('os_tinyscripts: left the vehicle, seatbelt %s'):format(belted and 'on' or 'off'))
            local justCrashed = crashedAt and now - crashedAt < 3000
            local thrownAtSpeed = samples[1] and samples[1].speed >= settings.crash.minSpeed
            if not belted and (justCrashed or thrownAtSpeed) then getUp() end
            break
        else
            seat = seatOf(vehicle) or seat
            holdInSeat(belted or not settings.ejection.enabled)

            local speed = GetEntitySpeed(vehicle) * 3.6
            samples[#samples + 1] = { time = now, speed = speed }
            while samples[1].time < now - settings.crash.window do table.remove(samples, 1) end

            local before = samples[1].speed
            if belted and before >= 30.0 then guardUntil = now + 3000 end

            if now >= quietUntil and usable(vehicle) and before >= settings.crash.minSpeed and before - speed >= settings.crash.speedDrop then
                quietUntil = now + 2000
                crashedAt = now
                if not belted and not settings.ejection.enabled then guardUntil = now + 3000 end
                crash(PlayerPedId(), before / 3.6)
                if not belted and settings.ejection.enabled then
                    ejectAt, ejectSpeed = now + settings.ejection.gameWait, before / 3.6
                end
            end

            if ejectAt and now >= ejectAt then
                ejectAt = nil
                if not belted and not thrown(vehicle) and not ZEX.IsDead() then
                    print('os_tinyscripts: the game did not throw you, throwing you out')
                    eject(PlayerPedId(), vehicle, ejectSpeed)
                end
            end

            if belted and settings.preventExit then DisableControlAction(0, 75, true) end
            Wait(0)
        end
    end

    belted = false
    holdInSeat(false)
    hideKey(false)
end

CreateThread(function()
    while true do
        local vehicle = currentVehicle()
        if vehicle ~= 0 and vehicle ~= current then
            current = vehicle
            ride(vehicle)
            current = nil
        end
        Wait(500)
    end
end)

RegisterCommand(settings.command, function()
    if IsNuiFocused() or IsPauseMenuActive() or not usable(currentVehicle()) then return end
    belted = not belted
    SixM.PlaySound(GetCurrentResourceName(), belted and settings.sounds.on or settings.sounds.off)
    ZEX.Notify(ZEX.Text(belted and 'seatbelt_on' or 'seatbelt_off'), belted and 'success' or 'info')
end, false)

local icon = settings.icon
local shown

local function lift(visible)
    local height = visible and icon.bottom + icon.size - 1.8 or 0
    TriggerEvent('zex_interact:lift', height, GetCurrentResourceName())
end

RegisterNUICallback('seatbeltReady', function(_, answer)
    answer(icon)
    shown = nil
end)

CreateThread(function()
    while icon.enabled do
        local state = 'hide'
        if usable(currentVehicle()) and not IsPauseMenuActive() and not IsHudHidden() then
            state = belted and 'on' or 'off'
        end
        if state ~= shown then
            shown = state
            SendNUIMessage({ action = 'belt', state = state })
            lift(state ~= 'hide')
        end
        Wait(200)
    end
end)

AddEventHandler('zex_interact:ready', function() shown = nil end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    hideKey(false)
    holdInSeat(false)
    lift(false)
end)

CreateThread(function()
    while not ZEX.HasTexts() do Wait(500) end
    RegisterKeyMapping(settings.command, ZEX.Text('seatbelt_key'), 'keyboard', settings.key)
end)
