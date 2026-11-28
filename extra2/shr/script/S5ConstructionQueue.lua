S5ConstructionQueue = {}
local queue = S5ConstructionQueue

function queue.IsEntityID(id)
    return type(id) == 'number' and id > 0 and id <= 2147483647 and id == math.floor(id)
end

local function finite(value)
    return type(value) == 'number' and math.abs(value) <= 3.4028234663852886e38
end

function queue.New(owner, engine)
    return {Owner=owner, Engine=engine, Lanes={}, Placements={}, Serial=0}
end

local function laneFor(state, serf)
    local lane = state.Lanes[serf]
    if not lane then
        lane = {}
        state.Lanes[serf] = lane
    end
    return lane
end

function queue.AppendBuild(state, owner, serf, site)
    if owner ~= state.Owner or not queue.IsEntityID(site) or
        state.Engine.SerfOwner(serf) ~= owner or state.Engine.SiteOwner(site) ~= owner then
        return false
    end
    if state.Engine.ActiveSite(serf) == site then
        return true
    end

    local lane = laneFor(state, serf)
    for _, job in ipairs(lane) do
        if job.Site == site then
            return true
        end
    end
    table.insert(lane, {Site=site})
    return true
end

function queue.AppendPlacement(state, owner, serfs, plan)
    if owner ~= state.Owner or type(serfs) ~= 'table' or type(plan) ~= 'table' or
        not queue.IsEntityID(plan.Category) or not finite(plan.X) or
        not finite(plan.Y) or not finite(plan.Rotation) then
        return false
    end
    local job = {Plan={Category=plan.Category, X=plan.X, Y=plan.Y, Rotation=plan.Rotation}, Actors={}}
    for _, serf in ipairs(serfs) do
        if state.Engine.SerfOwner(serf) == owner and not job.Actors[serf] then
            job.Actors[serf] = true
            table.insert(laneFor(state, serf), job)
        end
    end
    if not next(job.Actors) then return false end
    table.insert(state.Placements, job)
    return true
end

function queue.Forget(state, serf)
    local lane = state.Lanes[serf]
    if not lane then return end
    for _, job in ipairs(lane) do
        if job.Actors then job.Actors[serf] = nil end
    end
    state.Lanes[serf] = nil
end

function queue.ClearPlayer(state, owner)
    if owner == state.Owner then
        state.Lanes = {}
        state.Placements = {}
    end
end

function queue.Clear(state, owner, serf)
    if owner == state.Owner and state.Engine.SerfOwner(serf) == owner then
        queue.Forget(state, serf)
    end
end

function queue.Ack(state, token, result)
    local pending = state.Pending
    if not pending or pending.Token ~= token then
        return false
    end
    state.Pending = nil

    local job = pending.Job
    if job.Plan then
        job.Plan = nil
        job.Actors = nil
        if queue.IsEntityID(result) and state.Engine.SiteOwner(result) == state.Owner then
            job.Site = result
        end
        return true
    elseif result == 'retry' then
        return true
    end

    local lane = state.Lanes[pending.Serf]
    if lane and lane[1] == job then
        table.remove(lane, 1)
        if not lane[1] then
            state.Lanes[pending.Serf] = nil
        end
    end
    return true
end

local function start(state, serf, job)
    state.Serial = state.Serial + 1
    local pending = {Token=state.Serial, Serf=serf, Job=job}
    state.Pending = pending

    local sent
    if job.Plan then
        sent = state.Engine.PlaceFoundation(pending.Token, state.Owner, serf, job.Plan)
    else
        sent = state.Engine.SubmitBuild(pending.Token, state.Owner, serf, job.Site)
    end
    if sent ~= true and state.Pending == pending then
        state.Pending = nil
    end
    return sent == true
end

local function placeNext(state)
    local engine = state.Engine
    while state.Placements[1] do
        local job = state.Placements[1]
        local hasOwner, ready = false, nil
        for actor in pairs(job.Actors) do
            if engine.SerfOwner(actor) == state.Owner then
                hasOwner = true
                if engine.HasPendingOrdinaryOrder(actor) == false and (not ready or actor < ready) then
                    ready = actor
                end
            end
        end
        if ready then
            if not start(state, ready, job) then return false end
            table.remove(state.Placements, 1)
            return true
        end
        if hasOwner then return false end
        job.Plan = nil
        job.Actors = nil
        table.remove(state.Placements, 1)
    end
    return false
end

local function advance(state, serf, lane)
    local engine = state.Engine
    if engine.SerfOwner(serf) ~= state.Owner then
        queue.Forget(state, serf)
        return false
    end

    if engine.HasPendingOrdinaryOrder(serf) ~= false then
        return false
    end
    local active = engine.ActiveSite(serf)
    if active == nil or (active and engine.SiteOwner(active) == state.Owner) then
        return false
    end

    while lane[1] do
        local job = lane[1]
        if job.Plan then
            return false
        end
        if job.Site and engine.SiteOwner(job.Site) == state.Owner and active ~= job.Site then
            local outcome = engine.CanBuild(serf, job.Site)
            if outcome == 'ready' then
                return start(state, serf, job)
            elseif outcome ~= 'skip' then
                return false
            end
        end
        table.remove(lane, 1)
    end
    state.Lanes[serf] = nil
    return false
end

function queue.Tick(state)
    if state.Pending or placeNext(state) then
        return
    end
    local serfs = {}
    for serf in pairs(state.Lanes) do
        table.insert(serfs, serf)
    end
    table.sort(serfs)
    for _, serf in ipairs(serfs) do
        local lane = state.Lanes[serf]
        if lane and advance(state, serf, lane) then
            return
        end
    end
end

S5ConstructionQueueGame = {}
local game = S5ConstructionQueueGame

-- The bridge owns native packet correlation and binds a fresh instance on each map.
function game.Bind(owner, logic, native)
    local queue = S5ConstructionQueue
    if not queue.IsEntityID(owner) or type(logic) ~= 'table' or type(native) ~= 'table' then
        return nil
    end
    for _, name in ipairs({'IsEntityDestroyed', 'GetEntityHealth', 'IsSerf', 'EntityGetPlayer'}) do
        if type(logic[name]) ~= 'function' then
            return nil
        end
    end
    for _, name in ipairs({'SiteOwner', 'ActiveSite', 'HasPendingOrdinaryOrder',
        'CanBuild', 'SubmitBuild', 'PlaceFoundation'}) do
        if type(native[name]) ~= 'function' then
            return nil
        end
    end

    local engine = {
        SerfOwner = function(serf)
            if not queue.IsEntityID(serf) then
                return nil
            end
            local destroyed = logic.IsEntityDestroyed(serf)
            if destroyed ~= 0 and destroyed ~= false then
                return nil
            end
            local kind = logic.IsSerf(serf)
            local health = logic.GetEntityHealth(serf)
            if (kind == 1 or kind == true) and type(health) == 'number' and health > 0 then
                return logic.EntityGetPlayer(serf)
            end
        end,
        SiteOwner = function(site)
            return native.SiteOwner(site)
        end,
        ActiveSite = function(serf)
            local site = native.ActiveSite(serf)
            if queue.IsEntityID(site) then
                return site
            end
            if site == false or site == 0 then
                return false
            end
        end,
        HasPendingOrdinaryOrder = function(serf)
            return native.HasPendingOrdinaryOrder(serf)
        end,
        CanBuild = function(serf, site)
            return native.CanBuild(serf, site)
        end,
        SubmitBuild = function(token, player, serf, site)
            return native.SubmitBuild(token, player, serf, site)
        end,
        PlaceFoundation = function(token, player, serf, plan)
            return native.PlaceFoundation(token, player, serf, plan)
        end,
    }
    local state = queue.New(owner, engine)

    return {
        Build = function(player, serf, site, append)
            if append == true then
                return queue.AppendBuild(state, player, serf, site)
            elseif append == false then
                queue.Clear(state, player, serf)
            end
            return false
        end,
        Placement = function(player, serfs, plan, append)
            if append == true then
                return queue.AppendPlacement(state, player, serfs, plan)
            elseif append == false then
                for _, serf in ipairs(serfs) do
                    queue.Clear(state, player, serf)
                end
            end
            return false
        end,
        Clear = function(player, serf)
            queue.Clear(state, player, serf)
        end,
        ClearPlayer = function(player)
            queue.ClearPlayer(state, player)
        end,
        ChangedSerf = function(serf)
            queue.Forget(state, serf)
        end,
        Tick = function()
            queue.Tick(state)
        end,
        Ack = function(token, result)
            return queue.Ack(state, token, result)
        end,
    }
end

S5ConstructionQueueRuntime = {}
local runtime = S5ConstructionQueueRuntime

local function attach(player)
    if not S5NativeConstructionReset or not S5NativeConstructionPop then
        return nil
    end
    local native = {
        SiteOwner = S5NativeConstructionSiteOwner,
        ActiveSite = S5NativeConstructionActiveSite,
        HasPendingOrdinaryOrder = S5NativeConstructionFenced,
        CanBuild = function(serf, site)
            return S5NativeConstructionCanBuild(player, serf, site)
        end,
        SubmitBuild = S5NativeConstructionSubmitBuild,
        PlaceFoundation = S5NativeConstructionPlaceFoundation and function(token, owner, serf, plan)
            return S5NativeConstructionPlaceFoundation(token, owner, serf,
                plan.Category, plan.X, plan.Y, plan.Rotation)
        end,
    }
    local handlers = S5ConstructionQueueGame.Bind(player, Logic, native)
    if handlers and S5NativeConstructionReset(player) then
        return handlers
    end
end

function runtime.Reset()
    runtime.Handlers = nil
    runtime.Player = nil
    if S5NativeConstructionReset then
        S5NativeConstructionReset(0)
    end
end

function runtime.Update()
    local player = GUI.GetPlayerID()
    if runtime.Player ~= player then
        runtime.Reset()
        if S5ConstructionQueue.IsEntityID(player) then
            runtime.Handlers = attach(player)
            runtime.Player = player
        end
    end
    local handlers = runtime.Handlers
    if not handlers then return end

    local kind, owner, actors, a, b, c, d = S5NativeConstructionPop()
    while kind do
        if kind == 1 then
            handlers.Build(owner, actors, a, true)
        elseif kind == 2 then
            handlers.Placement(owner, actors, {Category=a, X=b, Y=c, Rotation=d}, true)
        elseif kind == 3 then
            for _, serf in ipairs(actors) do
                handlers.Clear(owner, serf)
            end
        elseif kind == 4 then
            handlers.ClearPlayer(owner)
        elseif kind == 5 then
            local result = a or false
            if actors == 1 then result = 'started' end
            if actors == 2 then result = 'retry' end
            if actors == 3 then result = 'drop' end
            handlers.Ack(owner, result)
        end
        kind, owner, actors, a, b, c, d = S5NativeConstructionPop()
    end
    handlers.Tick()
end
