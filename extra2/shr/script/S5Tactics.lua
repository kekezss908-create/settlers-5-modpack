-- Shared simulation controller for Steam History Edition Legends.
S5Tactics = S5Tactics or {}

local ATTACK, AGGRESSIVE, DEFEND, STAND, MOVE = 0, 2, 3, 7, 8
local PERIOD, MANUAL_PAUSE = 250, 2000
local ASSIST_RADIUS, ASSIST_LEASH = 1600, 2000
local ASSIST_QUIET, ASSIST_LIMIT, RETURN_LIMIT = 6000, 14000, 20000
local ARRIVAL = 140
local SLICE, TYPED_SLICE = 16, 4
local MAX_CONTACTS, CONTACTS_PER_PULSE, HELPERS_PER_CONTACT, MAX_ORDERS = 32, 4, 3, 96
local function positiveInteger(value)
    return type(value) == "number" and value > 0 and value < 4294967296 and math.floor(value) == value
end

local function playerID(player)
    return positiveInteger(player) and player <= 8
end

local function yes(value)
    return value == 1 or value == true
end

local function eligible(player)
    if not playerID(player) or Logic.PlayerGetGameState(player) ~= 1 then return false end
    if XNetwork and XNetwork.Manager_IsGameRunning and yes(XNetwork.Manager_IsGameRunning()) then
        return yes(XNetwork.GameInformation_IsHumanPlayerAttachedToPlayerID(player))
    end
    return player == GUI.GetPlayerID()
end

local function state()
    if not S5Tactics.State then
        S5Tactics.State = {Managed={}, ManagedCount=0, Contacts={}, ContactCount=0,
            Manual={}, NextPulse=0, PauseUntil=0}
    end
    return S5Tactics.State
end

local function entity(id)
    if not positiveInteger(id) or yes(Logic.IsEntityDestroyed(id)) then return end
    local hp = Logic.GetEntityHealth(id)
    if type(hp) ~= "number" or hp <= 0 then return end
    local owner, kind = Logic.EntityGetPlayer(id), Logic.GetEntityType(id)
    if playerID(owner) and positiveInteger(kind) then
        return {ID=id, Owner=owner, Type=kind}
    end
end

local function stillAlive(row)
    local current = entity(row.ID)
    return current and current.Owner == row.Owner and current.Type == row.Type
end

local function squad(id, owner)
    local row = entity(id)
    if row and (not owner or row.Owner == owner) and S5TroopFamilies.IsSquad(id) then
        row.Family = S5TroopFamilies.Get(id)
        if S5TroopFamilies.Definitions[row.Family] then return row end
    end
end

local function attackedSquad(id, original)
    local direct = squad(id, original.Owner)
    if direct then return direct end
    local family = S5TroopFamilies.Get(id)
    if not family or not S5TroopFamilies.Definitions[family] then return end
    local leader = squad(Logic.SoldierGetLeaderEntityID(id), original.Owner)
    if not leader or family ~= leader.Family then return end
    local attached = {Logic.GetSoldiersAttachedToLeader(leader.ID)}
    for i = 2, math.min(attached[1] or 0, 32) + 1 do
        if attached[i] == id then return leader end
    end
end

local function hostile(a, b)
    return a ~= b and Logic.GetDiplomacyState(a,b) == Diplomacy.Hostile
        and Logic.GetDiplomacyState(b,a) == Diplomacy.Hostile
end

local function friendly(a, b)
    return a == b or (Logic.GetDiplomacyState(a,b) == Diplomacy.Friendly
        and Logic.GetDiplomacyState(b,a) == Diplomacy.Friendly)
end

local function position(id)
    local x, y = Logic.GetEntityPosition(id)
    if type(x) == "number" and type(y) == "number" and x > 0 and y > 0 and x < 1e7 and y < 1e7 then
        return x, y
    end
end

local function distance(x1,y1,x2,y2)
    return (x1-x2)^2 + (y1-y2)^2
end

local function sector(id)
    local value = Logic.GetSector(id)
    if positiveInteger(value) then return value end
end

local function camouflaged(id)
    local left = Logic.GetCamouflageTimeLeft(id)
    return type(left) == "number" and left > 0
end

local function nearby(owner, kind, x, y, radius, limit)
    -- The optional access mask selects settlers, including free cannons.
    return {Logic.GetPlayerEntitiesInArea(owner, kind, x, y, radius, limit, 2)}
end

local function sortedKeys(map)
    local keys = {}
    for key in pairs(map) do table.insert(keys, key) end
    table.sort(keys)
    return keys
end

local function nearer(a,b)
    return a.Distance < b.Distance or (a.Distance == b.Distance and a.ID < b.ID)
end

local function idle(id)
    local task = Logic.GetCurrentTaskList(id)
    return task == "TL_MILITARY_IDLE" or task == "TL_VEHICLE_IDLE"
end

local function holding(mode)
    return mode == AGGRESSIVE or mode == DEFEND or mode == STAND
end

local function forget(s, id)
    if s.Managed[id] then
        s.Managed[id] = nil
        s.ManagedCount = s.ManagedCount - 1
    end
end

function S5Tactics.ManualOrder(id)
    local s = state()
    forget(s,id)
    local actor = squad(id)
    if actor and eligible(actor.Owner) then
        s.Manual[id] = Logic.GetTimeMs() + MANUAL_PAUSE
    end
end

local function canManage(s, actor, now)
    return s.ManagedCount < MAX_ORDERS and not s.Managed[actor.ID]
        and (s.Manual[actor.ID] or 0) <= now
end

local function track(s, order)
    s.Managed[order.Actor.ID] = order
    s.ManagedCount = s.ManagedCount + 1
    Logic.GroupAttack(order.Actor.ID,order.Target.ID)
end

local function restoreMode(id,mode)
    if mode == DEFEND then
        Logic.GroupDefend(id)
    elseif mode == STAND then
        Logic.GroupStand(id)
    else
        S5NativeTacticsRestoreAggressive(id)
    end
end

local function returnHome(s, order, now, x, y)
    local actor = order.Actor
    if x and sector(actor.ID) == actor.Sector and distance(x,y,actor.X,actor.Y) > ARRIVAL^2 then
        order.ReturnUntil = now + RETURN_LIMIT
        Logic.MoveSettler(actor.ID,actor.X,actor.Y)
    else
        restoreMode(actor.ID,order.Mode)
        forget(s,actor.ID)
    end
end

local function targetInLeash(order,x,y)
    local actor,target = order.Actor,order.Target
    if not stillAlive(target) or not hostile(actor.Owner,target.Owner)
        or sector(target.ID) ~= actor.Sector or camouflaged(target.ID) then return false end
    local tx,ty = position(target.ID)
    return x and tx and distance(actor.X,actor.Y,tx,ty) <= order.Radius^2
        and distance(x,y,tx,ty) <= order.Radius^2
        and distance(actor.X,actor.Y,x,y) <= order.Radius^2
end

local function updateOrder(s, order, now)
    local actor = order.Actor
    if not stillAlive(actor) or not eligible(actor.Owner) then
        forget(s,actor.ID)
        return
    end
    local mode = Logic.LeaderGetCurrentCommand(actor.ID)
    local x,y = position(actor.ID)
    if order.ReturnUntil then
        if mode ~= MOVE and not holding(mode) then
            forget(s,actor.ID)
        elseif not x or sector(actor.ID) ~= actor.Sector or now >= order.ReturnUntil
            or distance(x,y,actor.X,actor.Y) <= ARRIVAL^2 then
            restoreMode(actor.ID,order.Mode)
            forget(s,actor.ID)
        end
        return
    end
    if mode ~= ATTACK and not holding(mode) then
        forget(s,actor.ID)
        return
    end
    local contact = s.Contacts[order.Defended.ID]
    local liveContact = contact and contact.Defended.Type == order.Defended.Type
        and contact.Defended.Owner == order.Defended.Owner and contact.Target.ID == order.Target.ID
        and contact.Target.Owner == order.Target.Owner and contact.Target.Type == order.Target.Type
        and now - contact.At <= ASSIST_QUIET
    if mode ~= ATTACK or not liveContact or now >= order.AssistUntil or not stillAlive(order.Defended)
        or not friendly(actor.Owner,order.Defended.Owner)
        or not targetInLeash(order,x,y) or sector(actor.ID) ~= actor.Sector then
        returnHome(s,order,now,x,y)
    end
end

function S5Tactics.OnHurt()
    local s = state()
    local now = Logic.GetTimeMs()
    if now < s.PauseUntil then return false end
    local source, target = entity(Event.GetEntityID1()), entity(Event.GetEntityID2())
    if source and target and hostile(source.Owner,target.Owner) then
        -- Skip PvE combat between unowned seats, even in very large fights.
        local hasHuman = false
        for player = 1, 8 do
            if eligible(player) and friendly(player,target.Owner) and hostile(player,source.Owner) then
                hasHuman = true
                break
            end
        end
        local victim = hasHuman and attackedSquad(target.ID,target)
        if victim then
            source = attackedSquad(source.ID,source) or source
            local previous = s.Contacts[victim.ID]
            if previous and previous.Target.ID == source.ID and previous.Target.Type == source.Type
                and previous.Target.Owner == source.Owner and previous.Defended.Type == victim.Type
                and previous.Defended.Owner == victim.Owner then
                previous.At = now
            elseif previous or s.ContactCount < MAX_CONTACTS then
                -- Preserve a still-fresh previous attacker while its helpers are committed.
                if not previous or now - previous.At > ASSIST_QUIET or not stillAlive(previous.Target)
                    or not hostile(victim.Owner,previous.Target.Owner) then
                    s.Contacts[victim.ID] = {Defended=victim, Target=source, At=now}
                    if not previous then s.ContactCount = s.ContactCount + 1 end
                end
            end
        end
    end
    return false
end

local function findHelpers(s, contact, now)
    local actor,target = contact.Defended,contact.Target
    local x,y = position(actor.ID)
    local tx,ty = position(target.ID)
    local areaSector = sector(actor.ID)
    if not x or not tx or not areaSector or sector(target.ID) ~= areaSector
        or distance(x,y,tx,ty) > ASSIST_LEASH^2 or camouflaged(target.ID) then return end
    local candidates, seen = {},{}
    local function consider(ids, owner, limit)
        for i = 2, math.min(ids[1] or 0, limit) + 1 do
            local original = entity(ids[i])
            local helper = original and original.Owner == owner and attackedSquad(original.ID,original)
            if helper and helper.ID ~= actor.ID and not seen[helper.ID] then
                seen[helper.ID] = true
                local mode = Logic.LeaderGetCurrentCommand(helper.ID)
                if holding(mode) and idle(helper.ID)
                    and canManage(s,helper,now) and sector(helper.ID) == areaSector then
                    local hx,hy = position(helper.ID)
                    if hx and distance(x,y,hx,hy) <= ASSIST_RADIUS^2
                        and distance(tx,ty,hx,hy) <= ASSIST_LEASH^2 then
                        helper.X,helper.Y,helper.Sector = hx,hy,areaSector
                        helper.Distance,helper.Mode = distance(x,y,hx,hy),mode
                        table.insert(candidates,helper)
                    end
                end
            end
        end
    end
    for owner = 1, 8 do
        if eligible(owner) and friendly(owner,actor.Owner) and hostile(owner,target.Owner) then
            local before = table.getn(candidates)
            local ids = nearby(owner,0,x,y,ASSIST_RADIUS,SLICE)
            consider(ids,owner,SLICE)
            if (ids[1] or 0) >= SLICE and table.getn(candidates)-before < HELPERS_PER_CONTACT then
                for _,kind in ipairs(s.SquadKinds) do
                    consider(nearby(owner,kind,x,y,ASSIST_RADIUS,TYPED_SLICE),owner,TYPED_SLICE)
                end
            end
        end
    end
    table.sort(candidates,nearer)
    for i = 1, math.min(table.getn(candidates), HELPERS_PER_CONTACT) do
        local helper = candidates[i]
        if canManage(s,helper,now) then
            track(s,{Actor=helper, Target=target, Defended=actor, Mode=helper.Mode,
                Radius=ASSIST_LEASH, AssistUntil=now+ASSIST_LIMIT})
        end
    end
end

local function assist(s, now)
    local processed = 0
    for i,id in ipairs(sortedKeys(s.Contacts)) do
        local contact = s.Contacts[id]
        if now - contact.At > ASSIST_QUIET or not stillAlive(contact.Defended) or not stillAlive(contact.Target)
            or not hostile(contact.Defended.Owner,contact.Target.Owner) then
            s.Contacts[id] = nil
            s.ContactCount = s.ContactCount - 1
        elseif not contact.Dispatched and processed < CONTACTS_PER_PULSE then
            contact.Dispatched = true
            findHelpers(s,contact,now)
            processed = processed + 1
        end
    end
end

local function flushManual(s,now)
    local ids, overflow = S5NativeTacticsTakeManual()
    if yes(overflow) then
        s.Managed,s.ManagedCount,s.Contacts,s.ContactCount,s.Manual = {},0,{},0,{}
        s.PauseUntil = now + MANUAL_PAUSE
    end
    if type(ids) == "table" then
        for i,id in ipairs(ids) do
            if positiveInteger(id) then S5Tactics.ManualOrder(id) end
        end
    end
end

function S5Tactics.Tick()
    local s = state()
    local now = Logic.GetTimeMs()
    if now < s.NextPulse then return false end
    s.NextPulse = now + PERIOD
    flushManual(s,now)
    if now < s.PauseUntil then return false end
    for id,untilTime in pairs(s.Manual) do
        if untilTime <= now then s.Manual[id] = nil end
    end
    for i,id in ipairs(sortedKeys(s.Managed)) do updateOrder(s,s.Managed[id],now) end
    assist(s,now)
    return false
end

function S5TacticsTick()
    return S5Tactics.Tick()
end

function S5TacticsOnHurt()
    return S5Tactics.OnHurt()
end

local function indexTypes(s)
    s.SquadKinds = sortedKeys(S5TroopFamilies.SquadTypes)
end

local function capabilities()
    if type(S5NativeTacticsTakeManual) ~= "function"
        or type(S5NativeTacticsRestoreAggressive) ~= "function" or not S5TroopFamilies
        or type(S5TroopFamilies.SquadTypes) ~= "table" or not Logic or not Trigger or not Events or not Event
        or not Diplomacy or not Events.LOGIC_EVENT_EVERY_TURN or not Events.LOGIC_EVENT_ENTITY_HURT_ENTITY then
        return false
    end
    local required = {"IsEntityDestroyed","GetEntityHealth","EntityGetPlayer","GetEntityType",
        "PlayerGetGameState","GetDiplomacyState","GetEntityPosition","GetSector","GetCamouflageTimeLeft",
        "GetCurrentTaskList","GetTimeMs",
        "GetPlayerEntitiesInArea","SoldierGetLeaderEntityID","GetSoldiersAttachedToLeader",
        "LeaderGetCurrentCommand","GroupAttack","MoveSettler","GroupDefend","GroupStand"}
    for i,name in ipairs(required) do
        if type(Logic[name]) ~= "function" then return false end
    end
    return type(Event.GetEntityID1) == "function" and type(Event.GetEntityID2) == "function"
        and type(Trigger.RequestTrigger) == "function" and type(Trigger.IsTriggerEnabled) == "function"
end

function S5Tactics.Install()
    if not capabilities() then return false end
    local s = state()
    indexTypes(s)
    if not s.Hurt and not s.Pulse then S5NativeTacticsTakeManual() end
    if not s.Hurt or not yes(Trigger.IsTriggerEnabled(s.Hurt)) then
        s.Hurt = Trigger.RequestTrigger(Events.LOGIC_EVENT_ENTITY_HURT_ENTITY,"","S5TacticsOnHurt",1)
    end
    if not s.Pulse or not yes(Trigger.IsTriggerEnabled(s.Pulse)) then
        s.Pulse = Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_TURN,"","S5TacticsTick",1)
    end
    return positiveInteger(s.Hurt) and positiveInteger(s.Pulse)
end

function S5Tactics.Ready()
    local s = S5Tactics.State
    return s and positiveInteger(s.Hurt) and yes(Trigger.IsTriggerEnabled(s.Hurt))
        and positiveInteger(s.Pulse) and yes(Trigger.IsTriggerEnabled(s.Pulse))
end

function S5TacticsBootstrapOnSecond()
    if type(Entities) ~= "table" then return false end
    S5TroopFamilies.Build()
    return S5Tactics.Install()
end

function S5Tactics.Ensure()
    if S5Tactics.Ready() then return true end
    local s = state()
    if not s.StartTrigger or not yes(Trigger.IsTriggerEnabled(s.StartTrigger)) then
        s.StartTrigger = Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_SECOND,"","S5TacticsBootstrapOnSecond",1)
    end
    return positiveInteger(s.StartTrigger)
end
