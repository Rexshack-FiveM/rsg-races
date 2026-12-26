Config = {}
Config.AutoDatabase = true   -- false: import sql/rsg-races.sql yourself
Config.UseTarget = true      -- rsg-target at a start when on foot; in a vehicle, or without it, a prompt and the E key are used

-- The kinds of race.
-- vehicles: what GetVehicleType must say, or 'cycle' for a bicycle. false: on foot (skydiving).
-- lend: this vehicle is lent for free to whoever comes without a fitting one, and taken away after the race. false: bring your own.
-- radius: metres around a checkpoint that count. top: metres per second no honest player beats on average. slow: used for the time limit of a race.
-- illegal: officers on duty cannot take part, and the police may be told. blip: icon of the starts, false for none.
Config.Kinds = {
    street  = { vehicles = { 'automobile', 'bike' }, lend = false, radius = 14.0, top = 100.0, slow = 9.0, illegal = true, blip = { sprite = 315, colour = 47, scale = 0.7 } },
    sea     = { vehicles = { 'boat' }, lend = 'seashark', radius = 16.0, top = 65.0, slow = 7.0, illegal = false, blip = { sprite = 471, colour = 3, scale = 0.7 } },
    offroad = { vehicles = { 'automobile', 'bike' }, lend = false, radius = 13.0, top = 75.0, slow = 6.0, illegal = false, blip = { sprite = 512, colour = 5, scale = 0.7 } },
    bike    = { vehicles = { 'cycle' }, lend = 'tribike', radius = 10.0, top = 32.0, slow = 4.0, illegal = false, blip = { sprite = 376, colour = 0, scale = 0.7 } },
    sky     = { vehicles = false, lend = false, radius = 16.0, top = 90.0, slow = 5.0, illegal = false, blip = { sprite = 94, colour = 3, scale = 0.7 } },
}
Config.Cycles = { 'bmx', 'cruiser', 'fixter', 'scorcher', 'tribike', 'tribike2', 'tribike3' }

-- Setting up a race.
Config.MaxFee = 5000         -- dollars; 0 turns entry fees off
Config.DefaultFee = 250
Config.PayWith = 'cash'      -- 'cash' or 'bank': fees and prizes
Config.MaxLaps = 5
Config.StartMinutes = { 2, 5, 10 } -- what the host can choose from; the host can also start earlier
Config.HostCooldown = 60     -- seconds before the same player can set up another race
Config.StartRange = 60.0     -- metres from the start at which a racer has to be when the race begins
Config.Announce = true       -- tell everybody about a new race. Officers on duty are not told about an illegal one
Config.RemindSeconds = 60    -- racers get a reminder this long before the start (0: none)

-- The prize is all entry fees together, shared by the number of racers who paid: percent for the first, second and third place.
-- A place that nobody reached goes to the winner. When nobody finishes, the fees are paid back.
Config.Prizes = {
    [2] = { 100 },
    [3] = { 70, 30 },
    [4] = { 60, 30, 10 },    -- four or more
}

-- During a race.
Config.Countdown = 10        -- seconds between the grid and the start
Config.EndAfter = { seconds = 120, percent = 25 } -- after the winner the others get this long, or this share of the winner's time when that is more
Config.ExtraSeconds = 180    -- added to the time limit of a race (length of the route / slow)
Config.MissSeconds = 10      -- skydiving: added to the time for every ring that was missed
Config.Slack = 40.0          -- metres the server allows for lag when it checks a checkpoint
Config.KeepMinutes = 5       -- a lent vehicle stays this long after the race, so nobody is left in the sea
Config.Plate = 'RACE'        -- plate of lent vehicles, followed by a number

-- Police: a race of two or more players on a street route.
Config.Police = {
    job = 'police',
    chance = 70,             -- percent chance that somebody calls the police when the race begins
    calls = 3,               -- how many alerts at most; the later ones show where the leader is
    every = 45,              -- seconds between two alerts
    blip = { sprite = 161, colour = 1, scale = 1.0, seconds = 40 }, -- on the map of officers on duty; false for none
}

-- Reputation (rsg-reputation) for finishing an illegal race of two or more players: points per track. false for none.
Config.Reputation = { street = 1, citizen = -1 }

Config.BoardSize = 10        -- names on a leaderboard
Config.PanelPosition = 'right' -- the on-screen panel: 'right', 'left' or 'top-left'

Config.Commands = { page = 'races', leave = 'leaverace' } -- false for none
Config.Ace = 'rsg.admin'     -- permission for the staff command
Config.AdminCommand = 'raceadmin' -- /raceadmin start <route> | stop | clear <route> (false for none)
Config.TestVehicles = { street = 'sultan', offroad = 'sanchez' } -- lent by /raceadmin start when you have no vehicle

-- Discord log (rsg-core webhook channel "races").
Config.LogHosted = false     -- a race that was set up
Config.LogResults = true     -- results of races with an entry fee
Config.LogRecords = true     -- a new best time on a route
Config.LogAdmin = true
