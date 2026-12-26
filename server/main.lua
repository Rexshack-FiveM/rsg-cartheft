-- Car theft to order. The server owns all of it: the lists, the car, its lock, where it is and what it pays. Only the car that the server
-- made for an order counts, so cars that belong to players can never be handed in.
local core = exports['rsg-core']
local orders = {}      -- [src] = { id, kind, model, spot, pay, stage, ... }. stage: 'find' or 'drive'
local lists = {}       -- [citizenid] = { at, cars }: what the buyer offers this character
local cooldown = {}    -- [citizenid] = time the last order was taken
local tracked = {}     -- [order id] = { veh, till }: cars the police can follow
local litter = {}      -- { at, veh }: cars of orders that are over
local nextId = 0
local GARAGE = Config.Garage.drop
local CONTACT = vector3(Config.Garage.contact.x, Config.Garage.contact.y, Config.Garage.contact.z)
local PICK_MS = 300    -- nobody opens a pin faster than this

local blocked = {}
for _, job in ipairs(Config.BlockedJobs) do blocked[job] = true end

local function fail(err, arg) return { ok = false, err = err, arg = arg } end
local function notify(src, key, kind, icon, ...) core:Notify(src, { description = L(key, ...), type = kind, icon = icon or 'car' }) end
local function flat(a, b) return #(vector2(a.x, a.y) - vector2(b.x, b.y)) end
local function xyz(v) return vector3(v.x, v.y, v.z) end
local function posOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then return GetEntityCoords(ped), ped end
end
local function int(v, min, max)
    v = math.tointeger(v)
    return v and v >= min and v <= max and v or nil
end
local function jobOf(src)
    local j = core:GetJob(src)
    return j and j.name or ''
end
local function log(on, event, src, title, level, o, more)
    if not on then return end
    local fields = { { name = 'Car', value = o.model }, { name = 'Place', value = ('%s %d'):format(o.kind, o.spot) } }
    for _, f in ipairs(more or {}) do fields[#fields + 1] = f end
    core:Log('cartheft', event, { src = src, title = title, level = level, fields = fields })
end

local function police()
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if jobOf(id) == Config.Police.job then list[#list + 1] = id end
    end
    return list
end

---------------------------------------------------------------- the list
local function levelOk(src, need)
    if need <= 0 or GetResourceState('rsg-reputation') ~= 'started' then return true end
    local ok, has = pcall(function() return exports['rsg-reputation']:HasLevel(src, 'street', need) end)
    return ok and has == true
end

local function taken(kind, spot)
    for _, o in pairs(orders) do if o.kind == kind and o.spot == spot then return true end end
    return false
end

-- A place of this kind that no other order uses. used: places that are on the same list already.
local function pickSpot(kind, used)
    local free = {}
    for i in ipairs(Config.Spots[kind]) do if not (used and used[kind .. i]) and not taken(kind, i) then free[#free + 1] = i end end
    return #free > 0 and free[math.random(#free)] or nil
end

-- The middle of the circle on the map. The car is somewhere in it, not in the middle.
local function areaOf(kind, spot)
    local at, angle, off = Config.Spots[kind][spot], math.random() * 2 * math.pi, math.random() * Config.AreaRadius * 0.7
    return vector3(at.x + math.cos(angle) * off, at.y + math.sin(angle) * off, at.z)
end

local function makeOffer(kind, model, spot)
    local cfg = Config.Kinds[kind]
    local km = flat(Config.Spots[kind][spot], GARAGE) / 1000
    return { kind = kind, model = model, spot = spot, area = areaOf(kind, spot),
        pay = math.floor(Economy.Price('fare', math.floor(math.random(cfg.min, cfg.max) + km * Config.PerKm))) }
end

local function listOf(cid)
    local list = lists[cid]
    if list and os.time() - list.at < Config.ListMinutes * 60 then return list end
    nextId = nextId + 1
    list = { id = nextId, at = os.time(), cars = {} }
    local used = {}
    for _, kind in ipairs(Config.List) do
        local models, spot = {}, pickSpot(kind, used)
        for _, m in ipairs(Config.Cars[kind]) do if not used[m] then models[#models + 1] = m end end
        if spot and #models > 0 then
            local model = models[math.random(#models)]
            used[model], used[kind .. spot] = true, true
            list.cars[#list.cars + 1] = makeOffer(kind, model, spot)
        end
    end
    lists[cid] = list
    return list
end

local function waitFor(cid)
    return math.max(0, math.ceil(((cooldown[cid] or 0) + Config.PlayerCooldown * 60 - os.time()) / 60))
end

-- On their feet at the buyer, alive and in the normal world. Returns what is wrong, or nil.
local function check(src)
    local pos, ped = posOf(src)
    if not pos or not core:GetCitizenId(src) or core:IsDead(src) ~= false or GetPlayerRoutingBucket(src) ~= 0 then return fail('err_generic') end
    if GetVehiclePedIsIn(ped, false) ~= 0 or flat(pos, CONTACT) > Config.Distance + 2.0 or math.abs(pos.z - CONTACT.z) > 5.0 then return fail('err_far') end
    if blocked[jobOf(src)] then return fail('err_job') end
end

-- What the player's game may know about an order. Not where the car is, only the circle and, when it exists, the car itself.
local function view(o)
    return { id = o.id, kind = o.kind, model = o.model, plate = o.plate, area = o.area, pay = o.pay, stage = o.stage, net = o.net,
        pins = Config.Kinds[o.kind].pins, left = math.max(0, o.at + Config.OrderMinutes * 60 - os.time()) }
end
local function send(src, o) TriggerClientEvent('rsg-cartheft:client:order', src, o and view(o) or nil) end

Callback.register('open', function(src)
    local bad = check(src)
    if bad then return bad end
    if orders[src] then return { ok = true, order = view(orders[src]) } end
    local cid = core:GetCitizenId(src)
    local list, cars = listOf(cid), {}
    for i, c in ipairs(list.cars) do
        local need = Config.Kinds[c.kind].level
        cars[i] = { model = c.model, kind = c.kind, area = c.area, pay = c.pay, need = not levelOk(src, need) and need or nil }
    end
    return { ok = true, list = list.id, cars = cars, wait = waitFor(cid), left = math.max(0, list.at + Config.ListMinutes * 60 - os.time()) }
end)

---------------------------------------------------------------- the car
local function plate()
    local s = ''
    for i = 1, 8 do s = s .. (i > 2 and i < 6 and string.char(math.random(65, 90)) or math.random(0, 9)) end
    return s
end

local function begin(src, c)
    nextId = nextId + 1
    local o = { id = nextId, kind = c.kind, model = c.model, spot = c.spot, area = c.area, pay = c.pay, stage = 'find', at = os.time(), plate = plate(), tries = 0 }
    orders[src] = o
    send(src, o)
    return o
end

Callback.register('take', function(src, listId, i)
    local bad = check(src)
    if bad then return bad end
    if orders[src] then return fail('err_order') end
    local cid = core:GetCitizenId(src)
    local list = lists[cid]
    local c = list and list.id == listId and os.time() - list.at < Config.ListMinutes * 60 and list.cars[int(i, 1, #list.cars) or 0]
    if not c then return fail('err_list') end
    if waitFor(cid) > 0 then return fail('err_cooldown', waitFor(cid)) end
    if not levelOk(src, Config.Kinds[c.kind].level) then return fail('err_level', Config.Kinds[c.kind].level) end
    if Config.MinPolice > 0 and #police() < Config.MinPolice then return fail('err_police') end
    cooldown[cid], lists[cid] = os.time(), nil
    local o = begin(src, c)
    notify(src, 'order_taken', 'success')
    if exports['rsg-inventory']:GetItemCount(src, Config.Pick.item) < 1 then notify(src, 'need_lockpick', 'warn', 'key') end
    log(Config.LogTaken, 'taken', src, 'Car ordered', 'info', o)
    return { ok = true }
end)

local function drop(veh) if veh and DoesEntityExist(veh) then litter[#litter + 1] = { at = os.time(), veh = veh } end end

-- Ends the order. The car stays where it is until nobody sees it any more.
local function endOrder(src, silent)
    local o = orders[src]
    if not o then return end
    orders[src], tracked[o.id] = nil, nil
    if not silent then send(src, nil) end
    drop(o.veh)
    return o
end

local function lose(src, key, kind)
    local o = endOrder(src)
    if not o then return end
    notify(src, key, kind or 'error')
    log(Config.LogLost, 'lost', src, 'Car order failed', 'info', o, { { name = 'Why', value = key } })
end

Callback.register('cancel', function(src)
    local bad = check(src)
    if bad then return bad end
    if not orders[src] then return fail('err_generic') end
    lose(src, 'order_dropped', 'info')
    return { ok = true }
end)

-- Parked traffic is moved off the place. False when somebody's or a script's vehicle stands there.
local function clearSpot(at)
    local parked = {}
    for _, v in ipairs(GetAllVehicles()) do
        if #(GetEntityCoords(v) - xyz(at)) < 3.5 then
            local kind = GetEntityPopulationType(v) -- 2 to 5: made by the game itself
            if kind < 2 or kind > 5 or GetPedInVehicleSeat(v, -1) ~= 0 then return false end
            parked[#parked + 1] = v
        end
    end
    for _, v in ipairs(parked) do DeleteEntity(v) end
    return true
end

local function remove(veh) if veh and DoesEntityExist(veh) then DeleteEntity(veh) end end

local function spawnCar(src, o)
    local at = Config.Spots[o.kind][o.spot]
    if not clearSpot(at) then
        o.tries = o.tries + 1
        if o.tries < 5 then return end
        -- Somebody is parked there: the car is somewhere else.
        local spot = pickSpot(o.kind)
        if not spot then return end
        o.spot, o.area, o.tries = spot, areaOf(o.kind, spot), 0
        send(src, o)
        return notify(src, 'order_moved', 'info')
    end
    local veh, tries = CreateVehicleServerSetter(joaat(o.model), 'automobile', at.x, at.y, at.z + 0.5, at.w), 0
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and tries < 40 do Wait(50) tries = tries + 1 end
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        o.tries = o.tries + 1
        if o.tries >= 5 and orders[src] == o then lose(src, 'lost_model') end
        return
    end
    if orders[src] ~= o then return remove(veh) end -- the order ended meanwhile
    SetVehicleNumberPlateText(veh, o.plate)
    SetVehicleDoorsLocked(veh, 2)
    if GetResourceState('rsg-fuel') == 'started' then exports['rsg-fuel']:SetFuel(veh, 60) else Entity(veh).state:set('fuel', 60, true) end
    o.veh, o.net, o.tries = veh, NetworkGetNetworkIdFromEntity(veh), 0
    send(src, o)
end

---------------------------------------------------------------- the lock
-- The plate goes on the watch list of rsg-anpr when that runs, and off again when the car is gone.
local function anpr(fn, ...)
    if GetResourceState('rsg-anpr') ~= 'started' then return end
    local args = table.pack(...)
    pcall(function() exports['rsg-anpr'][fn](exports['rsg-anpr'], table.unpack(args, 1, args.n)) end)
end

local function report(o)
    if o.reported or not o.veh or not DoesEntityExist(o.veh) then return end
    o.reported = true
    anpr('Flag', o.plate, 'stolen', '', Config.Police.anpr or 20)
    tracked[o.id] = { veh = o.veh, till = os.time() + Config.Police.track, nextAt = os.time() + Config.Police.every }
    local pos = GetEntityCoords(o.veh)
    for _, id in ipairs(police()) do TriggerClientEvent('rsg-cartheft:client:police', id, o.id, pos, o.model, o.plate) end
end

-- The order, when the player stands at its locked car.
local function atLock(src, id)
    local o = orders[src]
    if not o or o.id ~= id or o.stage ~= 'find' or not o.veh or not DoesEntityExist(o.veh) or core:IsDead(src) ~= false then return end
    local pos, ped = posOf(src)
    if not pos or GetPlayerRoutingBucket(src) ~= 0 or GetVehiclePedIsIn(ped, false) ~= 0 then return end
    if #(pos - GetEntityCoords(o.veh)) > Config.Pick.distance + 2.5 then return end
    return o
end

Callback.register('pick', function(src, id)
    local o = atLock(src, id)
    if not o then return fail('err_generic') end
    if blocked[jobOf(src)] then return fail('err_job') end
    if exports['rsg-inventory']:GetItemCount(src, Config.Pick.item) < 1 then return fail('err_lockpick') end
    o.pickAt = GetGameTimer()
    return { ok = true }
end)

-- A miss: the lockpick is broken, and the alarm may go off.
Callback.register('slip', function(src, id)
    local o = atLock(src, id)
    if not o or not o.pickAt then return fail('err_generic') end
    o.pickAt = nil
    if not exports['rsg-inventory']:RemoveItem(src, Config.Pick.item, 1) then return fail('err_lockpick') end
    local alarm = not o.reported and math.random(100) <= Config.Pick.alarm
    if alarm then report(o) end
    return { ok = true, alarm = alarm, left = exports['rsg-inventory']:GetItemCount(src, Config.Pick.item) }
end)

Callback.register('picked', function(src, id)
    local o = atLock(src, id)
    if not o or not o.pickAt then return fail('err_generic') end
    local kind = Config.Kinds[o.kind]
    local took = GetGameTimer() - o.pickAt
    o.pickAt = nil
    if took < kind.pins * PICK_MS or exports['rsg-inventory']:GetItemCount(src, Config.Pick.item) < 1 then return fail('err_generic') end
    SetVehicleDoorsLocked(o.veh, 1)
    o.stage, o.openAt, o.from = 'drive', os.time(), GetEntityCoords(o.veh)
    send(src, o)
    if math.random(100) <= kind.alert then report(o) end
    return { ok = true, reported = o.reported == true }
end)

---------------------------------------------------------------- handing it in
local function health(v) return math.max(0.0, math.min(1.0, (tonumber(v) or 0) / 1000)) end
-- 0 (wreck) to 1 (not a scratch).
local function condition(veh) return (health(GetVehicleEngineHealth(veh)) + health(GetVehicleBodyHealth(veh))) / 2 end

local function reputation(src)
    if type(Config.Reputation) ~= 'table' or GetResourceState('rsg-reputation') ~= 'started' then return end
    CreateThread(function()
        for track, points in pairs(Config.Reputation) do
            local ok, err = pcall(function()
                if points > 0 then exports['rsg-reputation']:Add(src, track, points, 'crime_cartheft')
                elseif points < 0 then exports['rsg-reputation']:Remove(src, track, -points, 'crime_cartheft') end
            end)
            if not ok then print(('^1[rsg-cartheft] reputation failed: %s^0'):format(err)) end
        end
    end)
end

Callback.register('deliver', function(src, id)
    local o = orders[src]
    if not o or o.id ~= id or o.stage ~= 'drive' or not DoesEntityExist(o.veh) or core:IsDead(src) ~= false then return fail('err_generic') end
    if blocked[jobOf(src)] then return fail('err_job') end
    local _, ped = posOf(src)
    if not ped or GetVehiclePedIsIn(ped, false) ~= o.veh then return fail('err_car') end
    if #(GetEntityCoords(o.veh) - GARAGE) > Config.Garage.radius + 6.0 or GetPlayerRoutingBucket(src) ~= 0 then return fail('err_generic') end
    local dist, took = flat(o.from, GARAGE), os.time() - o.openAt
    if took + 1 < dist / 70 then -- metres per second in a straight line
        if GetResourceState('rsg-anticheat') == 'started' then
            exports['rsg-anticheat']:Flag(src, 'cartheft_delivery', ('%dm in %ds'):format(math.floor(dist), took), 4)
        end
        return fail('err_generic')
    end
    local good = condition(o.veh)
    local sum = math.floor(o.pay * (1 - Config.DamageLoss / 100 * (1 - good)) + 0.5)
    orders[src], tracked[o.id] = nil, nil -- before paying, so one car is never paid twice
    anpr('Unflag', o.plate)
    send(src, nil)
    -- Everybody gets out before the car goes into the garage.
    for _, p in ipairs(GetPlayers()) do
        p = tonumber(p)
        local other = GetPlayerPed(p)
        if other and other ~= 0 and GetVehiclePedIsIn(other, false) == o.veh then TriggerClientEvent('rsg-cartheft:client:leave', p, o.net) end
    end
    SetTimeout(5000, function() remove(o.veh) end)
    litter[#litter + 1] = { at = os.time(), veh = o.veh } -- in case the resource stops before that
    if sum <= 0 or not core:AddMoney(src, Config.PayTo, sum, 'crime:cartheft') then return fail('err_generic') end
    local percent = math.floor(good * 100 + 0.5)
    notify(src, percent >= 95 and 'paid_clean' or 'paid', 'success', 'money', sum, percent)
    reputation(src)
    log(Config.LogPaid, 'paid', src, 'Stolen car handed in', 'success', o, { { name = 'Condition', value = percent .. '%' }, { name = 'Paid', value = '$' .. sum } })
    return { ok = true }
end)

-- The player's game sees that the car is a wreck. Only ends their own order.
RegisterNetEvent('rsg-cartheft:server:wrecked', function(id)
    local src = source
    local o = orders[src]
    if o and o.id == id and o.veh then lose(src, 'lost_wreck') end
end)

---------------------------------------------------------------- once a second
local function tick(src, o, now)
    if core:IsDead(src) ~= false then return lose(src, 'lost_dead') end
    if now - o.at > Config.OrderMinutes * 60 then return lose(src, 'lost_time') end
    if o.veh and not DoesEntityExist(o.veh) then
        if o.stage == 'drive' then return lose(src, 'lost_car') end
        o.veh, o.net, o.pickAt = nil, nil, nil -- never touched: it comes back when the player does
        return send(src, o)
    end
    if o.veh then
        -- Engine health is only trusted once somebody's game has reported it.
        if o.stage == 'drive' and now - o.openAt > 5 and GetVehicleEngineHealth(o.veh) <= 0 then lose(src, 'lost_wreck') end
        return
    end
    local pos = posOf(src)
    if o.making or not pos or GetPlayerRoutingBucket(src) ~= 0 or flat(pos, Config.Spots[o.kind][o.spot]) > Config.SpawnDistance then return end
    o.making = true
    CreateThread(function()
        local ok, err = pcall(spawnCar, src, o)
        o.making = false
        if not ok then print(('^1[rsg-cartheft] %s^0'):format(tostring(err))) end
    end)
end

local function tickTracked(now)
    for id, t in pairs(tracked) do
        if now > t.till or not DoesEntityExist(t.veh) then tracked[id] = nil
        elseif now >= t.nextAt then
            t.nextAt = now + Config.Police.every
            local pos = GetEntityCoords(t.veh)
            for _, p in ipairs(police()) do TriggerClientEvent('rsg-cartheft:client:track', p, id, pos) end
        end
    end
end

local function anybodyNear(pos, range)
    for _, id in ipairs(GetPlayers()) do
        local p = posOf(tonumber(id))
        if p and #(p - pos) < range then return true end
    end
    return false
end

local function tickLitter(now)
    for i = #litter, 1, -1 do
        local l = litter[i]
        if not DoesEntityExist(l.veh) then table.remove(litter, i)
        elseif now - l.at > 600 and GetPedInVehicleSeat(l.veh, -1) == 0 or now - l.at > 5 and not anybodyNear(GetEntityCoords(l.veh), 120.0) then
            remove(l.veh)
            table.remove(litter, i)
        end
    end
end

local function guarded(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then print(('^1[rsg-cartheft] %s^0'):format(tostring(err))) end
end

CreateThread(function()
    while true do
        Wait(1000)
        local now, list = os.time(), {}
        for src in pairs(orders) do list[#list + 1] = src end
        for _, src in ipairs(list) do if orders[src] then guarded(tick, src, orders[src], now) end end
        guarded(tickTracked, now)
        guarded(tickLitter, now)
        if now % 600 == 0 then
            for cid, l in pairs(lists) do if now - l.at >= Config.ListMinutes * 60 then lists[cid] = nil end end
            for cid, at in pairs(cooldown) do if now - at >= Config.PlayerCooldown * 60 then cooldown[cid] = nil end end
        end
    end
end)

-- Staff: /cartheft <car> [place]
if Config.TestCommand then
    local cars = {}
    for _, kind in ipairs({ 'standard', 'premium' }) do for _, m in ipairs(Config.Cars[kind]) do cars[#cars + 1] = { kind = kind, model = m } end end
    RegisterCommand(Config.TestCommand, function(src, args)
        if src == 0 then return print('Use this command in game.') end
        if not IsPlayerAceAllowed(src, Config.Ace) then return notify(src, 'err_access', 'error') end
        local cid, c = core:GetCitizenId(src), cars[int(tonumber(args[1]), 1, #cars) or 0]
        local spot = c and (args[2] and int(tonumber(args[2]), 1, #Config.Spots[c.kind]) or not args[2] and pickSpot(c.kind))
        if not cid or not spot then return notify(src, 'usage', 'info', 'info', Config.TestCommand, #cars, #Config.Spots.standard) end
        local old = endOrder(src)
        if old then remove(old.veh) end
        cooldown[cid] = nil
        local o = begin(src, makeOffer(c.kind, c.model, spot))
        local at = Config.Spots[c.kind][spot]
        TriggerClientEvent('rsg-cartheft:client:waypoint', src, at.x, at.y)
        notify(src, 'order_staff', 'success', 'info', c.model, spot)
        log(Config.LogAdmin, 'admin', src, 'Car order given by staff', 'admin', o)
    end, false)
end

---------------------------------------------------------------- coming and going
AddEventHandler('rsg-core:server:playerUnloaded', function(src) endOrder(src) end)
AddEventHandler('playerDropped', function() endOrder(source, true) end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, o in pairs(orders) do remove(o.veh) end
    for _, l in ipairs(litter) do remove(l.veh) end
end)

exports('HasOrder', function(src) return orders[tonumber(src)] ~= nil end)
exports('IsOrderedCar', function(veh) -- a car made for somebody's order
    for _, o in pairs(orders) do if o.veh == veh and veh ~= nil then return true end end
    return false
end)
