-- The ordered car: where to look for it, its lock, and handing it in.
Theft.close, Theft.inside, Theft.condition = false, false, 100
local area, icon, route        -- map icons: the circle, the car, the way to the garage
local setUp, target = nil, nil -- the car this game has set up, and the one rsg-target knows
local wrecked                  -- id of the order whose car was reported as a wreck

local function car()
    local o = Theft.order
    if o and o.net and NetworkDoesNetworkIdExist(o.net) then
        local veh = NetworkGetEntityFromNetworkId(o.net)
        if veh ~= 0 and DoesEntityExist(veh) then return veh end
    end
end

local function control(veh)
    local limit = GetGameTimer() + 1500
    while DoesEntityExist(veh) and not NetworkHasControlOfEntity(veh) and GetGameTimer() < limit do
        NetworkRequestControlOfEntity(veh)
        Wait(50)
    end
    return DoesEntityExist(veh) and NetworkHasControlOfEntity(veh)
end

function Theft.alarm(veh)
    CreateThread(function()
        if not control(veh) then return end
        SetVehicleAlarm(veh, true)
        SetVehicleAlarmTimeLeft(veh, Config.AlarmSeconds * 1000)
        StartVehicleAlarm(veh)
    end)
end

local function forget()
    if target and GetResourceState('rsg-target') == 'started' and DoesEntityExist(target) then
        exports['rsg-target']:removeLocalEntity(target, { 'cartheft_pick' })
    end
    target = nil
end
AddEventHandler('onClientResourceStop', function(res) if res == 'rsg-target' then target = nil end end)

-- After every message about the order: the map fits what has to be done now.
function Theft.refresh()
    local o = Theft.order
    if not o or o.stage ~= 'find' then
        Theft.unblip(area)
        area = nil
        forget()
    else
        Theft.unblip(area)
        area = AddBlipForRadius(o.area.x, o.area.y, o.area.z, Config.AreaRadius)
        SetBlipColour(area, 47)
        SetBlipAlpha(area, 110)
    end
    if not o then
        Theft.unblip(icon)
        Theft.unblip(route)
        icon, route, setUp = nil, nil, nil
        Theft.close, Theft.inside = false, false
    end
end

-- Things only a game can do. The colours are one of the car's own sets.
local function prepare(veh)
    if setUp == veh or not NetworkHasControlOfEntity(veh) then return end
    setUp = veh
    if Theft.order.stage ~= 'find' then return end
    SetVehicleOnGroundProperly(veh)
    local n = GetNumberOfVehicleColours(veh)
    if n > 0 then SetVehicleColourCombination(veh, math.random(0, n - 1)) end
    SetVehicleNeedsToBeHotwired(veh, true)
end

local function look(o, veh, ped)
    local at = GetEntityCoords(veh)
    local gap = #(GetEntityCoords(ped) - at)
    prepare(veh)
    if IsEntityDead(veh) and wrecked ~= o.id then
        wrecked = o.id
        return TriggerServerEvent('rsg-cartheft:server:wrecked', o.id)
    end
    Theft.inside = GetVehiclePedIsIn(ped, false) == veh
    Theft.condition = math.floor((math.max(0, math.min(1000, GetVehicleEngineHealth(veh))) + math.max(0, math.min(1000, GetVehicleBodyHealth(veh)))) / 20 + 0.5)
    if o.stage == 'find' and not Theft.close and gap < Config.SpotDistance then
        Theft.close = true
        Theft.notify('car_found', 'success')
    end
    -- The car is on the map once it was found, except while the player sits in it.
    if (Theft.close or o.stage == 'drive') and not Theft.inside then
        if not icon then icon = Theft.blip(at, { sprite = 225, colour = 47, scale = 0.9 }, 'blip_car') end
        SetBlipCoords(icon, at.x, at.y, at.z)
    elseif icon then
        Theft.unblip(icon)
        icon = nil
    end
    if Theft.inside and o.stage == 'drive' then
        if not route then
            route = Theft.blip(Config.Garage.drop, { sprite = 1, colour = 47, scale = 0.9 }, 'blip_garage')
            SetBlipRoute(route, true)
            SetBlipRouteColour(route, 47)
        end
    elseif route then
        Theft.unblip(route)
        route = nil
    end
    if o.stage == 'find' and Theft.useTarget() and target ~= veh then
        forget()
        target = veh
        exports['rsg-target']:addLocalEntity(veh, { { name = 'cartheft_pick', label = L('target_pick'), icon = 'fa-solid fa-key', distance = Config.Pick.distance,
            canInteract = function() return Theft.canPick() end, onSelect = function() CreateThread(function() Theft.pick(veh) end) end } })
    end
    return gap
end

CreateThread(function()
    while true do
        local o, veh, ped = Theft.order, car(), PlayerPedId()
        if o and veh then
            local ok, err = pcall(look, o, veh, ped)
            if not ok then print(('^1[rsg-cartheft] %s^0'):format(err)) end
        elseif o then Theft.inside = false end
        Wait(o and 400 or 1000)
    end
end)

-- The E key: the lock without rsg-target, and the garage.
CreateThread(function()
    while true do
        local wait, o, ped = 400, Theft.order, PlayerPedId()
        local veh = o and not Theft.busy and car()
        if veh and o.stage == 'find' and not Theft.useTarget() and Theft.canPick() and #(GetEntityCoords(ped) - GetEntityCoords(veh)) < Config.Pick.distance then
            wait = 0
            Theft.prompt('prompt_pick')
            if IsControlJustPressed(0, 38) then CreateThread(function() Theft.pick(veh) end) Wait(200) end
        elseif veh and o.stage == 'drive' and Theft.inside then
            local drop = Config.Garage.drop
            local gap = #(GetEntityCoords(veh) - drop)
            if gap < 60.0 then
                wait = 0
                DrawMarker(1, drop.x, drop.y, drop.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, Config.Garage.radius, Config.Garage.radius, 1.0, 45, 212, 191, 110, false, false, 2, false, nil, nil, false)
                if gap < Config.Garage.radius then
                    Theft.prompt('prompt_deliver')
                    if GetEntitySpeed(veh) < 3.0 and IsControlJustPressed(0, 38) then
                        Theft.busy = true
                        local res = Callback.await('deliver', o.id)
                        Theft.busy = false
                        if res and res.ok then PlaySoundFrontend(-1, 'ROBBERY_MONEY_TOTAL', 'HUD_FRONTEND_CUSTOM_SOUNDSET', true)
                        else Theft.notify(res and res.err or 'err_generic', 'error') end
                    end
                end
            end
        end
        Wait(wait)
    end
end)

-- The car was handed in: everybody gets out and nobody drives it away again.
RegisterNetEvent('rsg-cartheft:client:leave', function(net)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or NetworkGetNetworkIdFromEntity(veh) ~= net then return end
    if GetPedInVehicleSeat(veh, -1) == ped then
        SetVehicleEngineOn(veh, false, true, true)
        SetVehicleUndriveable(veh, true)
    end
    TaskLeaveVehicle(ped, veh, 0)
end)
