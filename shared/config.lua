Config = {}

-- Where orders are given out and cars are handed in: the import and export garage at the docks.
Config.Garage = {
    drop = vector3(1204.24, -3101.5, 4.9),            -- hand the car in here
    radius = 7.0,
    contact = vector4(1199.4, -3103.5, 4.9, 0.0),     -- where the buyer stands; put on the ground by itself
    model = 'ig_siemonyetarian',
    blip = { sprite = 293, colour = 47, scale = 0.8 }, -- false for none
}
Config.UseTarget = true      -- rsg-target for the buyer and the lock; without it a prompt and the E key are used
Config.Distance = 2.5        -- metres from the buyer

-- Every character gets their own list of cars. It stays the same until one is taken or the list is this old.
Config.ListMinutes = 30
Config.List = { 'standard', 'standard', 'premium' } -- one entry for each car on the list

-- The kinds of car. The models and the places they are parked are in shared/locations.lua.
-- min, max: dollars for a car without a scratch. level: Street level needed (rsg-reputation; 0: none, also when it does not run).
-- pins: how many pins the lock has. alert: percent chance that the theft is reported when the lock opens.
Config.Kinds = {
    standard = { min = 250, max = 400, level = 0, pins = 3, alert = 50 },
    premium  = { min = 450, max = 700, level = 1, pins = 4, alert = 100 },
}
Config.PerKm = 30            -- dollars extra for every kilometre (straight line) between the car and the garage
Config.DamageLoss = 50       -- percent of the pay that is lost on a complete wreck; half the damage costs half of it
Config.PayTo = 'cash'        -- 'cash' or 'bank'. rsg-economy's fare multiplier is applied on top

Config.OrderMinutes = 40     -- to bring the car
Config.PlayerCooldown = 20   -- minutes after taking an order before the same character can take another one
Config.MinPolice = 0         -- players working as police needed before orders are given out (0: none)
Config.BlockedJobs = { 'police', 'ambulance' } -- whoever is working one of these gets no orders

-- Finding the car.
Config.AreaRadius = 150.0    -- the car is somewhere in a circle of this size on the map
Config.SpotDistance = 25.0   -- the car itself is marked when you are this close
Config.SpawnDistance = 250.0 -- it is there from this distance

-- The lock. Press E while the marker is in the light part of the bar, once for each pin. A miss breaks the lockpick.
Config.Pick = {
    item = 'lockpick',
    distance = 3.0,          -- metres from the car
    zone = 0.18,             -- width of the light part (0 to 1)
    seconds = 1.5,           -- the marker goes from one end to the other in this time
    faster = 0.85,           -- times this for every next pin
    alarm = 30,              -- percent chance that a miss sets off the car alarm and the theft is reported
}
Config.AlarmSeconds = 30

-- The police hear of a reported theft and can follow the car for a while.
Config.Police = {
    job = 'police',
    blip = { sprite = 225, colour = 47, scale = 1.0 }, -- on their map; false for none
    track = 120,             -- seconds they see where the car is
    every = 5,               -- seconds between two updates
}

-- Reputation for a car handed in (needs rsg-reputation): points per track. Negative numbers take reputation away. false for none.
Config.Reputation = { street = 3, citizen = -3 }

-- Car pictures on the list. {model} is replaced by the model name. false for none.
Config.ImageUrl = 'https://docs-backend.fivem.net/vehicles/{model}.webp'
Config.PanelPosition = 'right' -- the on-screen panel: 'right', 'left', 'top-left' or 'top'

Config.Ace = 'rsg.admin'     -- permission for the staff command
Config.TestCommand = 'cartheft' -- /cartheft <car 1-100> [place 1-50]: gives you that order and marks the car (false for none)

-- Discord log (rsg-core webhook channel "cartheft").
Config.LogTaken = false      -- an order that was taken
Config.LogPaid = true
Config.LogLost = false       -- an order that failed or was given up
Config.LogAdmin = true       -- the staff command
