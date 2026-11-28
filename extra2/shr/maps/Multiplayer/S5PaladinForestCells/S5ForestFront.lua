-- Map-local army policy for the four Forest Cells opponents.
S5ForestFront = {}
local front = S5ForestFront

local CENTER, GATE_RADIUS = 38400, 15200
local GUARD, NATIVE_CAPACITY = 4, 8
local TRAINING_ARMY, HOME_ARMIES, FIELD_ARMIES = {0}, {2,4,5,6,9}, {1,3,7,8}
local DIRECTIONS = {[3]={0.5,-0.8660254038}, [4]={-0.5,-0.8660254038},
    [5]={-1,0}, [6]={-0.5,0.8660254038}}
front.Direction = DIRECTIONS

local function round(value)
    return math.floor(value+0.5)
end

function front.Entrance(player)
    local dir = DIRECTIONS[player]
    if not dir then return end
    return {X=round(CENTER+GATE_RADIUS*dir[1]), Y=round(CENTER+GATE_RADIUS*dir[2])}
end

function front.InApproach(player,x,y)
    local dir = DIRECTIONS[player]
    if not dir then return false end
    local dx,dy = x-CENTER,y-CENTER
    local u,v = dx*dir[1]+dy*dir[2], -dx*dir[2]+dy*dir[1]
    return u>=10800 and u<=19500 and math.abs(v)<=2750
end

function front.RotateSites(sites,source,target)
    local result,from,to = {},DIRECTIONS[source],DIRECTIONS[target]
    for i,site in ipairs(sites) do
        local dx,dy = site[1]-CENTER,site[2]-CENTER
        local u,v = dx*from[1]+dy*from[2], -dx*from[2]+dy*from[1]
        result[i] = {round(CENTER+u*to[1]-v*to[2]), round(CENTER+u*to[2]+v*to[1])}
    end
    return result
end

function front.StageWave(player,id,serial)
    local dir = DIRECTIONS[player]
    local gate = front.Entrance(player)
    local across = (math.mod(serial,5)-2)*350
    local depth = 900+math.mod(math.floor(serial/5),3)*350
    local x,y = round(gate.X+depth*dir[1]-across*dir[2]),round(gate.Y+depth*dir[2]+across*dir[1])
    if S5NativeFrontageWalkable and not S5NativeFrontageWalkable(x,y) then x,y=gate.X,gate.Y end
    S5FormationOrders.AttackMove(id,{},x,y)
end

function front.AttackLimit(now)
    local steps = math.floor(math.max(0,now-S5ForestAI.FirstAttackAt)/240)
    return math.min(30,10+5*steps)
end

function front.HomeQuota(state,now)
    return GUARD+math.max(0,front.AttackLimit(now)-(state.FieldCount or 0))
end

function front.LastBot(bot)
    if not S5MartialWorld.IsBot(bot) then return false end
    for _,other in ipairs(S5ForestAI.Seats) do
        if other~=bot and (Logic.PlayerGetGameState(other)~=3
            or S5ForestReinforcements.Human(other)
            or (XNetwork and XNetwork.Manager_IsGameRunning()==1
                and XNetwork.GameInformation_IsHumanPlayerThatLeftAttachedToPlayerID(other)==1)) then
            return false
        end
    end
    return true
end

local function contains(armies,army)
    for _,id in ipairs(armies) do if id==army then return true end end
    return false
end

local function freeArmy(player,armies)
    for _,id in ipairs(armies) do
        if AI.Army_GetNumberOfTroops(player,id)<NATIVE_CAPACITY then return id end
    end
end

function front.PurchaseArmy(player)
    return freeArmy(player,TRAINING_ARMY)
end

local function connect(player,leader,armies)
    local assigned = AI.Entity_GetConnectedArmy(leader)
    if contains(armies,assigned) then return true end
    local destination = freeArmy(player,armies)
    if not destination then return false end
    AI.Entity_ConnectLeader(leader,destination)
    return AI.Entity_GetConnectedArmy(leader)==destination
end

function front.InitArmies(player,state)
    local army = state.army
    army.fieldID,army.reserveID,army.fieldReserveID = 1,2,3
    army.HomeArmies,army.FieldArmies = HOME_ARMIES,FIELD_ARMIES
    if state.FrontArmiesInitialized then return end
    local training = army.position
    AI.Army_SetAnchor(player,army.id,training.X,training.Y,army.baseDefenseRange)
    army.position = front.Entrance(player)
    state.ArmyOrder,state.GateOrder,state.FieldOrder = nil,nil,nil
    for _,group in ipairs({HOME_ARMIES,FIELD_ARMIES}) do
        for _,id in ipairs(group) do
            AI.Army_SetAnchor(player,id,army.position.X,army.position.Y,army.baseDefenseRange)
            AI.Army_SetScatterTolerance(player,id,4)
        end
    end
    state.FrontArmiesInitialized,state.FieldArmyInitialized = true,true
end

local function complete(id)
    local maximum = Logic.LeaderGetMaxNumberOfSoldiers(id)
    return maximum>0 and Logic.LeaderGetNumberOfSoldiers(id)>=maximum
end

local function reanchor(player,armies,order)
    for _,army in ipairs(armies) do
        if order.Mode~="hold" then AI.Army_BeAlwaysAggressive(player,army) end
        AI.Army_SetAnchor(player,army,order.X,order.Y,order.Range)
    end
end

local function route(player,armies,units,order,previous,known,force)
    local changed = not previous or previous.Mode~=order.Mode or previous.ID~=order.ID
        or (previous.X-order.X)^2+(previous.Y-order.Y)^2>=900^2
    if changed then reanchor(player,armies,order) end
    local slots
    local seen = {}
    for _,id in ipairs(units) do
        local moving = Logic.IsEntityMoving(id)
        local x,y = Logic.GetEntityPosition(id)
        local distant = (x-order.X)^2+(y-order.Y)^2>order.Range^2
        if changed or not known or not known[id] or (force and (moving==0 or moving==false)
            and (distant or order.Mode=="defend")) then
            if order.Mode=="defend" then
                Logic.GroupAttack(id,order.ID)
            else
                slots = slots or S5FormationOrders.Plan(units,order.X,order.Y)
                S5FormationOrders.AttackMove(id,slots,order.X,order.Y)
            end
        end
        seen[id]=true
    end
    return seen
end

function front.CommandArmy(player,state,now,home)
    local army = state.army
    if not army then return end
    front.InitArmies(player,state)
    local leaders = S5ForestPolicy.PaidLeaders(player,army)
    table.sort(leaders)
    local gate = {Mode="hold",X=army.position.X,Y=army.position.Y,Range=1200}
    local target = now>=S5ForestAI.FirstAttackAt and S5ForestReinforcements.Target(player,home)
    local threat = state.DefendTargetID
    if threat and state.DefendUntil and now<state.DefendUntil
        and S5ForestReinforcements.Hostile(player,Logic.EntityGetPlayer(threat)) then
        gate = {Mode="defend",ID=threat,Town=state.DefendTown,X=state.DefendX,Y=state.DefendY,Range=3200}
    end

    local roster,field,reserve,ready = {},{},{},{}
    local full = {}
    for _,id in ipairs(leaders) do
        full[id]=complete(id)
        if target and state.FieldRoster and state.FieldRoster[id] then
            connect(player,id,FIELD_ARMIES)
            roster[id]=true
            table.insert(field,id)
        else
            if full[id] and not (state.RearmDefense and state.RearmDefense[id]) then
                table.insert(ready,id)
            end
        end
    end
    local limit = front.AttackLimit(now)
    local available = table.getn(ready)-GUARD
    local fieldCount = table.getn(field)
    if target and (fieldCount>0 or (gate.Mode=="hold" and available>=limit)) then
        for i=GUARD+1,GUARD+math.min(available,limit-fieldCount) do
            local id = ready[i]
            if connect(player,id,FIELD_ARMIES) then
                roster[id]=true
                table.insert(field,id)
            end
        end
    end
    for _,id in ipairs(leaders) do
        if not roster[id] then
            if full[id] or (state.OrderedHome and state.OrderedHome[id])
                or (state.FieldRoster and state.FieldRoster[id]) or (state.RearmDefense and state.RearmDefense[id]) then
                connect(player,id,HOME_ARMIES)
                table.insert(reserve,id)
            else
                connect(player,id,TRAINING_ARMY)
            end
        end
    end

    local fieldOrder = gate
    local attacking = target and table.getn(field)>0
    if attacking then
        fieldOrder = {Mode="attack",ID=target.ID,Town=target.Player,X=target.X,Y=target.Y,Range=3000}
        local ally = state.AlliedDefense
        if ally and S5ForestReinforcements.Hostile(player,Logic.EntityGetPlayer(ally.DefendTargetID)) then
            fieldOrder = {Mode="defend",ID=ally.DefendTargetID,Town=ally.DefendTown,
                X=ally.DefendX,Y=ally.DefendY,Range=3200}
        end
        if fieldCount==0 then
            state.LastRegularAttack=now
            state.RearmReserve,state.RearmDefense=nil,nil
            state.RearmSpawnUntil,state.RearmSpawnLeft=nil,nil
        end
    end
    local refresh = now>=(state.NextArmyOrder or 0)
    if refresh then state.NextArmyOrder=now+8 end
    state.OrderedField = route(player,FIELD_ARMIES,field,fieldOrder,state.FieldOrder,state.OrderedField,refresh)
    state.OrderedHome = route(player,HOME_ARMIES,reserve,gate,state.GateOrder,state.OrderedHome,refresh)
    state.FieldRoster,state.FieldCount = roster,table.getn(field)
    state.FieldOrder,state.GateOrder = fieldOrder,gate
    state.ArmyOrder = attacking and fieldOrder or gate
    army.Attack = fieldOrder.Mode=="attack"
    army.AttackAllowed = army.Attack
    army.AttackPos = army.Attack and {X=fieldOrder.X,Y=fieldOrder.Y} or nil
    army.offensiveAIControllerState = army.Attack and 2 or (gate.Mode=="defend" and 1 or 0)
end
