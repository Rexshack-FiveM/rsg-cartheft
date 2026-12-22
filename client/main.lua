-- The buyer, the list, the map and the panel, and what the other files share. The server decides everything that matters.
Theft = { order = nil, busy = false } -- order: as the server sees it, with till = game time at which it ends
local npc, zone                       -- the buyer, and true when rsg-target knows them
local page, opening, panelOn = false, false, false
local garage, police = nil, {}        -- map icons
local loggedIn = exports['rsg-core']:GetPlayerData() ~= nil
local AT = Config.Garage.contact

function Theft.notify(key, kind, ...) exports['rsg-core']:Notify({ description = L(key, ...), type = kind, icon = 'car' }) end

function Theft.load(request, loaded, name, ms)
    local limit = GetGameTimer() + (ms or 5000)
    request(name)
    while not loaded(name) and GetGameTimer() < limit do Wait(10) end
    return loaded(name)
end

function Theft.useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

function Theft.prompt(key)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandDisplayHelp(0, false, true, -1)
end

-- Make and model in the language of the game.
function Theft.name(model)
    local hash = joaat(model)
    local make, car = GetLabelText(GetMakeNameFromVehicleModel(hash)), GetLabelText(GetDisplayNameFromVehicleModel(hash))
    if car == 'NULL' or car == '' then car = model end
    return (make ~= 'NULL' and make ~= '' and make ~= 'CARNOTFOUND') and make .. ' ' .. car or car
end
function Theft.zone(pos) return GetLabelText(GetNameOfZone(pos.x, pos.y, pos.z)) end

function Theft.blip(pos, cfg, key)
    local b = AddBlipForCoord(pos.x, pos.y, pos.z)
    SetBlipSprite(b, cfg.sprite)
    SetBlipColour(b, cfg.colour)
    SetBlipScale(b, cfg.scale)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandSetBlipName(b)
    return b
end
function Theft.unblip(b) if b and DoesBlipExist(b) then RemoveBlip(b) end end

---------------------------------------------------------------- the list and the mouse
local function closePage()
    if not page then return end
    page = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function atBuyer(range)
    local pos = GetEntityCoords(PlayerPedId())
    return #(vector2(pos.x, pos.y) - vector2(AT.x, AT.y)) < range and math.abs(pos.z - AT.z) < 4.0
end

-- Keeps push-to-talk working while the page has the mouse: the game ignores every other control meanwhile.
local function hold()
    page = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    CreateThread(function()
        while page do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)
            if IsEntityDead(PlayerPedId()) or not atBuyer(Config.Distance + 1.5) then closePage() end
            Wait(0)
        end
    end)
end

-- Adds what only the game knows: the names and the area.
local function dress(c)
    c.name, c.place = Theft.name(c.model), Theft.zone(c.area)
    c.image = Config.ImageUrl and Config.ImageUrl:gsub('{model}', c.model) or nil
    c.area = nil
    return c
end

local function fetch()
    local res = Callback.await('open')
    if not res or not res.ok then return nil, res and res.err or 'err_generic' end
    if res.order then dress(res.order) end
    for _, c in ipairs(res.cars or {}) do dress(c) end
    return res
end

local function talk()
    local ped = PlayerPedId()
    if opening or page or Theft.busy or IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) or IsPauseMenuActive() then return end
    opening = true
    local res, err = fetch()
    opening = false
    if not res then return Theft.notify(err, 'error') end
    if npc then PlayPedAmbientSpeechNative(npc, 'GENERIC_HI', 'SPEECH_PARAMS_FORCE') end
    hold()
    SendNUIMessage({ action = 'open', labels = LocaleTable(), data = res })
end

RegisterNUICallback('take', function(d, cb)
    if not page or type(d) ~= 'table' then return cb({ ok = false, err = 'err_generic' }) end
    local res = Callback.await('take', d.list, d.index) or { ok = false, err = 'err_generic' }
    if res.ok then closePage()
    elseif res.err == 'err_list' then res.data = fetch() end -- the list was too old
    cb(res)
end)
RegisterNUICallback('cancel', function(_, cb)
    local res = page and Callback.await('cancel') or { ok = false, err = 'err_generic' }
    if res.ok then closePage() end
    cb(res)
end)
RegisterNUICallback('close', function(_, cb) cb({}) closePage() end)

---------------------------------------------------------------- the buyer. Every game has its own copy
local function removeNpc()
    if not npc then return end
    if zone and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeLocalEntity(npc, { 'cartheft_talk' }) end
    if DoesEntityExist(npc) then DeleteEntity(npc) end
    npc, zone = nil, nil
end

local function makeNpc()
    local model = joaat(Config.Garage.model)
    if not IsModelInCdimage(model) or not Theft.load(RequestModel, HasModelLoaded, model) then return end
    local ok, z = GetGroundZFor_3dCoord(AT.x, AT.y, AT.z + 1.0, false)
    local ped = CreatePed(26, model, AT.x, AT.y, ok and z or AT.z, AT.w, false, false)
    SetModelAsNoLongerNeeded(model)
    if ped == 0 then return end
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    npc = ped
end

CreateThread(function()
    local cfg = Config.Garage.blip
    if cfg then
        garage = Theft.blip(Config.Garage.drop, cfg, 'blip_garage')
        SetBlipAsShortRange(garage, true)
    end
    while true do
        local wait = 1000
        if npc and (not loggedIn or not atBuyer(80.0) or not DoesEntityExist(npc)) then removeNpc() end
        if loggedIn and not npc and atBuyer(60.0) then makeNpc() end
        if npc and Theft.useTarget() then
            if not zone then
                zone = true
                exports['rsg-target']:addLocalEntity(npc, { { name = 'cartheft_talk', label = L('target_talk'), icon = 'fa-solid fa-car', distance = Config.Distance,
                    canInteract = function() return not page end, onSelect = function() CreateThread(talk) end } })
            end
        elseif npc and not page and atBuyer(Config.Distance) and not IsPedInAnyVehicle(PlayerPedId(), false) then
            wait = 0
            Theft.prompt('prompt_talk')
            if IsControlJustPressed(0, 38) then CreateThread(talk) end
        end
        Wait(wait)
    end
end)
-- A restarted rsg-target has forgotten the buyer; the loop above adds them again.
AddEventHandler('onClientResourceStop', function(res) if res == 'rsg-target' then zone = nil end end)

---------------------------------------------------------------- panel
local function panel()
    local o = Theft.order
    if not o or page or IsPauseMenuActive() then
        if panelOn then SendNUIMessage({ action = 'hide' }) panelOn = false end
        return
    end
    panelOn = true
    local s = math.max(0, (o.till - GetGameTimer()) // 1000)
    local driving = o.stage == 'drive' and Theft.inside
    local d = { action = 'panel', position = Config.PanelPosition, title = L('panel_title'),
        status = L(o.stage == 'find' and (Theft.close and 'stage_lock' or 'stage_find') or driving and 'stage_drive' or 'stage_enter'),
        rows = { { L('panel_car'), o.name }, { L('panel_plate'), o.plate } } }
    if o.stage == 'find' then d.rows[#d.rows + 1] = { L('panel_area'), o.place } end
    if driving then d.rows[#d.rows + 1] = { L('panel_condition'), Theft.condition .. '%' } end
    d.rows[#d.rows + 1] = { L('panel_time'), ('%d:%02d'):format(s // 60, s % 60) }
    SendNUIMessage(d)
end
CreateThread(function()
    while true do
        Wait(500)
        if Theft.order or panelOn then panel() end
    end
end)

---------------------------------------------------------------- from the server
RegisterNetEvent('rsg-cartheft:client:order', function(o)
    if o then
        o.name, o.place, o.till = Theft.name(o.model), Theft.zone(o.area), GetGameTimer() + o.left * 1000
    end
    Theft.order = o
    Theft.refresh()
end)
RegisterNetEvent('rsg-cartheft:client:waypoint', function(x, y) SetNewWaypoint(x, y) end)

-- For the police: a car was reported stolen, and where it is now.
local function dropCall(id)
    Theft.unblip(police[id])
    police[id] = nil
end
RegisterNetEvent('rsg-cartheft:client:police', function(id, pos, model, plate)
    exports['rsg-core']:Notify({ description = L('police_alert', Theft.name(model), plate, Theft.zone(pos)), type = 'warn', icon = 'shield' })
    if not Config.Police.blip then return end
    dropCall(id)
    local b = Theft.blip(pos, Config.Police.blip, 'blip_stolen')
    police[id] = b
    SetTimeout(math.max(30, Config.Police.track) * 1000, function() if police[id] == b then dropCall(id) end end)
end)
RegisterNetEvent('rsg-cartheft:client:track', function(id, pos)
    if police[id] and DoesBlipExist(police[id]) then SetBlipCoords(police[id], pos.x, pos.y, pos.z) end
end)

AddEventHandler('rsg-core:client:dataChanged', function(data)
    loggedIn = data ~= nil and data ~= false
    if loggedIn then return end
    closePage()
    Theft.order = nil
    Theft.refresh()
    for id in pairs(police) do dropCall(id) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    closePage()
    removeNpc()
    Theft.order = nil
    Theft.refresh()
    Theft.unblip(garage)
    for id in pairs(police) do dropCall(id) end
end)
