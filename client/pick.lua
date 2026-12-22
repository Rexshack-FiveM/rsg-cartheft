-- Picking the lock: a marker runs along a bar, press E while it is in the light part. Drawn by the game itself, so the picture and the
-- key press belong to the same moment, and push-to-talk keeps working.
local P = Config.Pick
local DICT, CLIP = 'veh@break_in@0h@p_m_one@', 'low_force_entry_ds'
local W, H, X, Y = 0.22, 0.022, 0.5, 0.82 -- the bar, as parts of the screen

-- Where the marker is (0 to 1), ms after the start, when it needs `once` ms from one end to the other.
function Theft.marker(ms, once)
    local p = (ms / once) % 2
    return p > 1 and 2 - p or p
end

local function rect(from, to, h, r, g, b, a) DrawRect(X - W / 2 + (from + to) / 2 * W, Y, (to - from) * W, h, r, g, b, a) end
local function text(x, y, s, scale)
    SetTextFont(4)
    SetTextScale(0.0, scale)
    SetTextColour(255, 255, 255, 230)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(s)
    EndTextCommandDisplayText(x, y)
end

-- One pin: true (hit), false (miss) or nil (stopped, or no longer at the car).
local function pin(n, of, veh)
    local ped, once = PlayerPedId(), P.seconds * 1000 * P.faster ^ (n - 1)
    local from = math.random() * (0.85 - P.zone) + 0.1
    local start = GetGameTimer()
    while true do
        Wait(0)
        for _, c in ipairs({ 24, 25, 140, 141, 142, 22, 23, 30, 31, 38, 73, 75 }) do DisableControlAction(0, c, true) end
        if not Theft.order or not DoesEntityExist(veh) or IsEntityDead(ped) or IsPedRagdoll(ped) or IsPauseMenuActive()
            or #(GetEntityCoords(ped) - GetEntityCoords(veh)) > P.distance + 2.0 then return end
        local at = Theft.marker(GetGameTimer() - start, once)
        rect(-0.02, 1.02, H * 1.6, 12, 16, 24, 220)
        rect(0, 1, H, 51, 57, 69, 255)
        rect(from, from + P.zone, H, 45, 212, 191, 255)
        rect(at - 0.006, at + 0.006, H * 1.8, 255, 255, 255, 255)
        text(X, Y - 0.062, L('pick_pin', n, of), 0.42)
        text(X, Y + 0.022, L('pick_keys'), 0.36)
        if IsDisabledControlJustPressed(0, 73) then return end
        if IsDisabledControlJustPressed(0, 38) and GetGameTimer() - start > 300 then return at >= from and at <= from + P.zone end
    end
end

local function anim(ped)
    if Theft.load(RequestAnimDict, HasAnimDictLoaded, DICT, 3000) then
        TaskPlayAnim(ped, DICT, CLIP, 4.0, -4.0, -1, 17, 0.0, false, false, false)
        RemoveAnimDict(DICT)
    end
end

local function work(o, veh)
    local ped = PlayerPedId()
    TaskTurnPedToFaceEntity(ped, veh, 500)
    Wait(500)
    anim(ped)
    while true do
        local res = Callback.await('pick', o.id)
        if not res or not res.ok then return Theft.notify(res and res.err or 'err_generic', 'error') end
        local hit
        for n = 1, o.pins do
            hit = pin(n, o.pins, veh)
            if not hit then break end
            PlaySoundFrontend(-1, 'TUMBLER_PIN_FALL', 'SAFE_CRACK_SOUNDSET', true)
        end
        if hit == nil then return end
        if hit then
            res = Callback.await('picked', o.id)
            if not res or not res.ok then return Theft.notify(res and res.err or 'err_generic', 'error') end
            PlaySoundFrontend(-1, 'TUMBLER_RESET', 'SAFE_CRACK_SOUNDSET', true)
            return Theft.notify(res.reported and 'lock_open_reported' or 'lock_open', res.reported and 'warn' or 'success')
        end
        res = Callback.await('slip', o.id)
        if not res or not res.ok then return Theft.notify(res and res.err or 'err_generic', 'error') end
        if res.alarm then
            Theft.alarm(veh)
            Theft.notify('alarm', 'warn')
        end
        if res.left < 1 then return Theft.notify('pick_last', 'error') end
        Theft.notify('pick_broken', 'warn', res.left)
        Wait(400)
    end
end

function Theft.canPick()
    local ped, o = PlayerPedId(), Theft.order
    return o and o.stage == 'find' and not Theft.busy and not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false) or false
end

function Theft.pick(veh)
    if not Theft.canPick() or not DoesEntityExist(veh) then return end
    Theft.busy = true
    local ok, err = pcall(work, Theft.order, veh)
    StopAnimTask(PlayerPedId(), DICT, CLIP, 2.0)
    Theft.busy = false
    if not ok then print(('^1[rsg-cartheft] %s^0'):format(err)) end
end
