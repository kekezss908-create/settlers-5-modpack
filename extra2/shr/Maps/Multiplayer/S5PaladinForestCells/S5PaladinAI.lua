if S5ForestDevelopment then Script.Load("Data\\Script\\MapTools\\S5ForestDevelopment.lua") end
if S5FormationOrders==nil then Script.Load("Data\\Script\\MapTools\\S5FormationOrders.lua") end
-- Two synchronized Forest Dwellers opponents, fixed to seats 3 and 4.
S5ForestAI = S5ForestAI or { players = {
    [3] = { army = nil, nextArmyThink = 0, firstRaidStarted = false, strengthStep = 0, upgradeStep = 0 },
    [4] = { army = nil, nextArmyThink = 0, firstRaidStarted = false, strengthStep = 0, upgradeStep = 0 }
} }

S5ForestAI.FirstAttackAt = 15 * 60

function S5ForestAI_InitializePlayer(player)
    local count, headquarters = Logic.GetPlayerEntities(player, Entities.PB_Headquarters1, 1)
    if count == 0 or headquarters == nil or headquarters == 0 then
        return
    end

    local basePosition = GetPosition(headquarters)
    Logic.SetPlayerRawName(player, "Forest AI " .. player)
    Logic.PlayerSetIsHumanFlag(player, 0)
    Logic.PlayerSetGameStateToPlaying(player)

    local aiDescription = {
        serfLimit = 18,
        resourceFocus = ResourceType.WoodRaw,
        extracting = true,
        constructing = true,
        repairing = true,
        refresh = { gold = 10, clay = 10, iron = 10, sulfur = 10, stone = 10, wood = 15, updateTime = 10 }
    }
    SetupPlayerAi(player, aiDescription)
    AI.Player_SetResourceLimits(player, 300, 300, 250, 150, 300, 300)

    S5ForestDevelopment.Planned=S5ForestDevelopment.Planned or {}
    S5ForestDevelopment.Planned[player]=true

    local army = {
        player = player,
        id = 0,
        position = basePosition,
        rodeLength = 48000,
        strength = 8,
        retreatStrength = 3,
        baseDefenseRange = 3500,
        outerDefenseRange = 18000,
        AttackAllowed = false,
        Attack = false,
        AllowedTypes = {
            UpgradeCategories.LeaderPoleArm,
            UpgradeCategories.LeaderSword,
            UpgradeCategories.LeaderBow
        }
    }
    S5ForestAI.players[player].army = army
    SetupArmy(army)
    -- Named development tick buys regular troops without stealing pending reinforcements.
end

function S5ForestAI_HumanAttached(player)
    return XNetwork.Manager_IsGameRunning()==1 and XNetwork.GameInformation_IsHumanPlayerAttachedToPlayerID(player)==1
end
function S5ForestAI_RemoveUnusedSlot(player)
    if (player==3 or player==4) and not S5ForestReinforcements.Human(player) then return end
    return S5ForestAI.SavedRemoveUnusedSlot(player)
end
function S5ForestAI_SetUpGameLogic()
    S5ForestAI.HumanSeats = S5ForestAI.HumanSeats or {}
    if XNetwork.Manager_IsGameRunning() ~= 1 then
        S5ForestAI.HumanSeats[GUI.GetPlayerID()] = true
    end
    S5ForestAI.SavedRemoveUnusedSlot=MultiplayerTools.RemoveAllPlayerEntities
    MultiplayerTools.RemoveAllPlayerEntities=S5ForestAI_RemoveUnusedSlot
    MultiplayerTools.SetUpGameLogicOnMPGameConfig()
    VC_Deathmatch=S5ForestPolicyDeathmatch
    MultiplayerTools.RemoveAllPlayerEntities=S5ForestAI.SavedRemoveUnusedSlot
    S5ForestAI.SavedRemoveUnusedSlot=nil
end
function S5ForestAI_Initialize()
    for _,player in ipairs({3,4}) do
        S5ForestAI.players[player]=nil
        if not S5ForestReinforcements.Human(player) then
            S5ForestAI.players[player]={nextArmyThink=0}
            S5ForestAI_InitializePlayer(player)
            if S5ForestAI.players[player].army==nil then S5ForestAI.players[player]=nil end
        end
    end
    if S5ForestAI.players[3]~=nil and S5ForestAI.players[4]~=nil then
        Logic.SetDiplomacyState(3,4,Diplomacy.Friendly)
        Logic.SetShareExplorationWithPlayerFlag(3,4,1)
        Logic.SetShareExplorationWithPlayerFlag(4,3,1)
    end
    for bot=1,6 do
        if S5ForestAI.players[bot]~=nil then
            for other=1,6 do
                if S5ForestAI.players[other]==nil then
                    Logic.SetDiplomacyState(bot,other,Diplomacy.Hostile)
                    if S5ForestReinforcements.Human(other) then
                        Logic.SetDiplomacyState(other,bot,Diplomacy.Hostile)
                    end
                    Logic.SetShareExplorationWithPlayerFlag(bot,other,0)
                    Logic.SetShareExplorationWithPlayerFlag(other,bot,0)
                end
            end
        end
    end
    Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_SECOND,nil,"S5ForestAI_Tick",1)
    S5ForestPolicy.PresentFirstAttack(Logic.GetTime())
end

function S5ForestAI_UpgradeTroops(player)
    S5ForestDevelopment.ResearchedRanks(player)
end
function S5ForestAI_Tick()
    local now=Logic.GetTime()
    S5ForestPolicy.Outcome(now)
    local towns={}
    for player=3,4 do
        if S5MartialWorld.IsBot(player) then
            local hq=S5MartialWorld.HQ(player)
            towns[player]={HQ=hq,Threat=hq and S5ForestPolicy.Threat(player,hq)}
        end
    end
    for player=3,4 do
        local state=S5ForestAI.players[player]
        local town=towns[player]
        if town then
            state.MapArmyOrders=true
            S5ForestPolicy.Defense(player,state,now,towns)
            S5ForestPolicy.ReserveConstructionWood(player,state,now)
            S5ForestPolicy.InitArmies(player,state)
            S5ForestPolicy.RearmTick(player,state,now,town.HQ)
            S5ForestDevelopment.Tick(player,state,now)
            S5ForestPolicy.FillHomeSquads(player,state,now)
            S5ForestPolicy.MilitaryResearch(player,state,now)
            S5ForestPolicy.UpgradeTowers(player,state,now)
            S5ForestPolicy.CommandArmy(player,state,now,town.HQ)
            S5ForestPolicy.Research(player,state,now)
            S5ForestPolicy.UpgradeHQ(player,state,now)
            S5ForestPolicy.Build(player,state,now)
        end
    end
    return false
end
S5ForestAI.Revision="gold-paid-army-2"

-- Loaded only by the Forest Cells map. Simulation state is plain saveable Lua data.
S5ForestReinforcements = S5ForestReinforcements or {
    State = {Cycle=1, Bots={}}
}

S5ForestReinforcements.Period = 240
S5ForestReinforcements.Limit = 40
S5ForestReinforcements.Formations = {
    {"PU_LeaderSword4",8}, {"PU_LeaderPoleArm4",8}, {"PU_LeaderBow4",8},
    {"PU_LeaderCavalry2",3}, {"PU_LeaderHeavyCavalry2",3},
    {"PU_LeaderRifle2",8}, {"PV_Cannon4",0}
}

function S5ForestReinforcements.Human(player)
    if XNetwork and XNetwork.Manager_IsGameRunning()==1 then
        return XNetwork.GameInformation_IsHumanPlayerAttachedToPlayerID(player)==1
    end
    if GUI and GUI.GetPlayerID and GUI.GetPlayerID()==player then return true end
    return S5ForestAI.HumanSeats and S5ForestAI.HumanSeats[player]==true
end

function S5ForestReinforcements.Hostile(bot,player)
    return S5ForestReinforcements.Human(player) and Logic.PlayerGetGameState(player)==1
        and Logic.GetDiplomacyState(bot,player)==Diplomacy.Hostile
        and Logic.GetDiplomacyState(player,bot)==Diplomacy.Hostile
end

function S5ForestReinforcements.CanStart()
    local law = Technologies.T_S5MartialLaw
    if not law then return false end
    for player=1,8 do
        if S5ForestReinforcements.Human(player) and Logic.GetTechnologyState(player,law)==4 then
            return player
        end
    end
    return false
end

function S5ForestReinforcements.TargetBuilding(player)
    local hq = S5MartialWorld.HQ(player)
    if hq then return hq end
    for _,key in ipairs({"PB_VillageCenter3","PB_VillageCenter2","PB_VillageCenter1",
        "PB_Barracks2","PB_Barracks1","PB_Archery2","PB_Archery1",
        "PB_Sawmill2","PB_Sawmill1","PB_Farm2","PB_Farm1","PB_Residence2","PB_Residence1","PU_Serf"}) do
        local kind = Entities[key]
        if kind then
            local ids = {Logic.GetPlayerEntities(player,kind,16)}
            for i=2,(ids[1] or 0)+1 do
                if S5MartialWorld.Alive(ids[i],player,kind) then return ids[i] end
            end
        end
    end
end

function S5ForestReinforcements.Target(bot,origin)
    if not origin then return nil end
    local bx,by = Logic.GetEntityPosition(origin)
    local result,distance
    for player=1,8 do
        if S5ForestReinforcements.Hostile(bot,player) then
            local id = S5ForestReinforcements.TargetBuilding(player)
            if id then
                local x,y = Logic.GetEntityPosition(id)
                local d = (x-bx)*(x-bx)+(y-by)*(y-by)
                if not distance or d<distance then
                    result,distance = {ID=id,Player=player,X=x,Y=y},d
                end
            end
        end
    end
    return result
end

function S5ForestReinforcements.Owned(row,bot)
    return S5MartialWorld.Alive(row.ID,bot,row.Type)
        and Logic.GetEntityName(row.ID)==row.Name
end

function S5ForestReinforcements.ValidFormation(id,bot,sector,count)
    if Logic.GetSector(id)~=sector or Logic.IsLeader(id)~=1 then return false end
    local soldiers={Logic.GetSoldiersAttachedToLeader(id)}
    if soldiers[1]~=count or Logic.LeaderGetMaxNumberOfSoldiers(id)~=count then return false end
    local soldierType=Logic.LeaderGetSoldiersType(id)
    for i=2,count+1 do
        if not S5MartialWorld.Alive(soldiers[i],bot,soldierType)
            or Logic.GetSector(soldiers[i])~=sector then return false end
    end
    return true
end

function S5ForestReinforcements.Spawn(bot,state,hq)
    local x,y,sector = S5MartialWorld.Site(bot,hq)
    if not x then state.WaitReason="site"; return false end
    local entry = S5ForestReinforcements.Formations[Logic.GetRandom(table.getn(S5ForestReinforcements.Formations))+1]
    local kind,count = Entities[entry[1]],entry[2]
    if not kind then state.WaitReason="type"; return false end
    local id
    if count==0 then
        id=Logic.CreateEntity(kind,x,y,0,bot)
    else
        id=AI.Entity_CreateFormation(bot,kind,0,count,x,y,0,0,0,count)
    end
    if not S5MartialWorld.Alive(id,bot,kind) then state.WaitReason="spawn"; return false end
    state.Serial=state.Serial+1
    local name="S5ForestWave_"..bot.."_"..state.Serial
    Logic.SetEntityName(id,name)
    local row={ID=id,Type=kind,Name=name,Pending=true}
    local valid
    if count==0 then
        valid=Logic.GetSector(id)==sector
    else
        valid=S5ForestReinforcements.ValidFormation(id,bot,sector,count)
    end
    if not valid then
        if S5ForestReinforcements.Owned(row,bot) then
            if count==0 then Logic.DestroyEntity(id) else Logic.DestroyGroupByLeader(id) end
        end
        state.WaitReason="formation"
        return false
    end
    table.insert(state.Roster,row)
    state.WaitReason=nil
    Logic.GroupStand(id)
    return true
end

function S5ForestReinforcements.BotState(bot)
    local state = S5ForestReinforcements.State.Bots[bot]
    if state then return state end
    state={Serial=0,Roster={}}
    S5ForestReinforcements.State.Bots[bot]=state
    -- Account for surviving pre-upgrade reinforcements in old saves.
    local legacy=S5MartialWorld.Bots and S5MartialWorld.Bots[bot]
    if legacy then
        local pending={}
        for _,row in ipairs(legacy.Pending or {}) do pending[row.ID]=true end
        for serial=1,(legacy.Serial or 0) do
            local name="S5MartialV2_"..bot.."_"..serial
            local id=Logic.GetEntityIDByName(name)
            if id and id>0 then
                local row={ID=id,Type=Logic.GetEntityType(id),Name=name,Pending=pending[id]}
                if S5ForestReinforcements.Owned(row,bot) then table.insert(state.Roster,row) end
            end
        end
        S5MartialWorld.Bots[bot]=nil
    end
    return state
end

function S5ForestReinforcements.Command(bot,state,target,allowRelease)
    local targetID=target and target.ID
    local botState=S5ForestAI.players[bot]
    local now=Logic.GetTime()
    local function readyToRelease(row)
        return allowRelease and row.Pending and row.ReadyCycle~=nil
    end
    local releases=false
    for _,row in ipairs(state.Roster) do
        if readyToRelease(row) then releases=true; break end
    end
    local function deploy(row)
        row.Pending=false
        state.LastRelease=math.max(state.LastRelease or 0,row.ReadyCycle)
        row.ReadyCycle=nil
    end
    if botState and botState.DefendUntil and now<botState.DefendUntil then
        if releases or state.Defending~=botState.DefendTown or now>=(state.NextDefendOrder or 0) then
            local ready={}
            for _,row in ipairs(state.Roster) do
                if readyToRelease(row) then deploy(row) end
                if not row.Pending then table.insert(ready,row.ID) end
            end
            local x,y=botState.DefendX,botState.DefendY
            local slots=S5FormationOrders.Plan(ready,x,y)
            for _,id in ipairs(ready) do S5FormationOrders.AttackMove(id,slots,x,y) end
            state.Defending=botState.DefendTown
            state.NextDefendOrder=now+8
        end
        return
    end
    local changed=state.Defending~=nil or state.TargetID~=targetID
    state.Defending=nil
    local slots
    if target and (changed or releases) then
        local ready={}
        for _,row in ipairs(state.Roster) do
            if not row.Pending or readyToRelease(row) then table.insert(ready,row.ID) end
        end
        slots=S5FormationOrders.Plan(ready,target.X,target.Y)
    end
    for _,row in ipairs(state.Roster) do
        local deployThis=target and readyToRelease(row)
        if deployThis then deploy(row) end
        if not row.Pending and (changed or deployThis) then
            if target then S5FormationOrders.AttackMove(row.ID,slots,target.X,target.Y)
            else Logic.GroupDefend(row.ID) end
        end
    end
    state.TargetID=targetID
end

function S5ForestReinforcements.TickBot(bot,now,release)
    if not S5MartialWorld.IsBot(bot) then return end
    local army=S5ForestAI.players[bot].army
    if not army then return end
    local state=S5ForestReinforcements.BotState(bot)
    local cycle=S5ForestReinforcements.State.Cycle
    local roster,pending={},0
    for _,row in ipairs(state.Roster) do
        if S5ForestReinforcements.Owned(row,bot) then
            table.insert(roster,row)
            if row.Pending then
                -- Old saves held entire unnamed cohorts until the opening.
                if state.ReleaseHeld and not row.ReadyCycle then row.ReadyCycle=math.max(1,cycle-1) end
                if not row.ReadyCycle then pending=pending+1 end
            end
        end
    end
    state.ReleaseHeld=nil
    state.Roster=roster
    local hq=S5MartialWorld.HQ(bot)
    local origin=hq or (roster[1] and roster[1].ID)
    local target=S5ForestReinforcements.Target(bot,origin)
    if hq and target then
        local otherBot=7-bot
        local multiplier=1
        if S5ForestAI.players[otherBot] and Logic.PlayerGetGameState(otherBot)==3
            and not S5ForestReinforcements.Human(otherBot) then
            local departedHuman=XNetwork and XNetwork.Manager_IsGameRunning()==1
                and XNetwork.GameInformation_IsHumanPlayerThatLeftAttachedToPlayerID(otherBot)==1
            if not departedHuman then multiplier=3 end
        end
        local limit=S5ForestReinforcements.Limit
        local size=multiplier*math.min(limit,12+4*(cycle-1))
        local elapsed=math.min(S5ForestReinforcements.Period,math.max(0,now-S5ForestReinforcements.State.Started))
        local planned=math.floor(size*elapsed/S5ForestReinforcements.Period)
        -- Bound recovery after missing a site or loading late.
        local count=math.min(planned-pending,multiplier*limit-table.getn(roster),2)
        for i=1,count do if not S5ForestReinforcements.Spawn(bot,state,hq) then break end end
    end
    if release then
        for _,row in ipairs(state.Roster) do
            if row.Pending and not row.ReadyCycle then row.ReadyCycle=cycle end
        end
    end
    local attackAllowed=now>=S5ForestAI.FirstAttackAt
    S5ForestReinforcements.Command(bot,state,attackAllowed and target or nil,attackAllowed)
end

function S5ForestReinforcements.Start(player,now)
    local state=S5ForestReinforcements.State
    if state.Deadline then return end
    state.Researcher=player
    state.Started=now
    state.Deadline=now+S5ForestReinforcements.Period
end

function S5ForestReinforcements.OnResearch(player,tech)
    if tech==Technologies.T_S5MartialLaw and S5ForestReinforcements.Human(player) then
        S5ForestReinforcements.Start(player,Logic.GetTime())
    end
end

function S5ForestReinforcements.Step(now)
    local state=S5ForestReinforcements.State
    if not state.Deadline then
        local player=S5ForestReinforcements.CanStart()
        if not player then return end
        S5ForestReinforcements.Start(player,now)
    end
    if state.Started then state.Deadline=state.Started+S5ForestReinforcements.Period end
    local release=now>=state.Deadline
    for bot=3,4 do
        S5ForestReinforcements.TickBot(bot,now,release)
    end
    if release then
        state.Cycle=state.Cycle+1
        state.Started=now
        state.Deadline=now+S5ForestReinforcements.Period
    end
end

function S5ForestReinforcements.Present()
    if not GUI or not XGUIEng then return end
    S5ForestPolicy.PresentFirstAttack(Logic.GetTime())
    if not GUIQuestTools and Script then
        Script.Load("Data\\Script\\Interface\\AO_QuestInformationTools.lua")
    end
    if not GUIQuestTools then return end
    local player=GUI.GetPlayerID()
    local deadline=S5ForestReinforcements.State.Deadline
    local visible=deadline and S5ForestReinforcements.State.Researcher==player
        and Logic.PlayerGetGameState(player)==1
    if deadline and not visible then
        for bot=3,4 do
            if S5MartialWorld.IsBot(bot) and S5ForestReinforcements.Hostile(bot,player) then visible=true; break end
        end
    end
    local timerEnd=(GUIQuestTools.UltimatumStartTime or 0)+(GUIQuestTools.UltimatumTime or 0)
    XGUIEng.ShowWidget("S5MartialWaveTimer",0)
    if visible then
        if timerEnd~=deadline or XGUIEng.IsWidgetShown("StopWatch")==0 then
            -- Keep the 72x30 stopwatch below the top portrait and resource bars.
            XGUIEng.SetWidgetSize(XGUIEng.GetWidgetID("MapProgressStuff"),1024,114)
            XGUIEng.SetWidgetPosition(XGUIEng.GetWidgetID("StopWatch"),940,40)
            GUIQuestTools.ToggleStopWatch(math.max(0,deadline-Logic.GetTime()),1)
        end
        S5ForestReinforcements.HudDeadline=deadline
    elseif S5ForestReinforcements.HudDeadline then
        if timerEnd==S5ForestReinforcements.HudDeadline then GUIQuestTools.ToggleStopWatch(0,0) end
        S5ForestReinforcements.HudDeadline=nil
    end
end


-- Forest Cells policy. Native AI still pays and executes construction and research.
S5ForestPolicy=S5ForestPolicy or {Missing={},Placed={},Final=false}
S5ForestPolicy.Goals={
 {"Sawmill",1}, {"Barracks",2}, {"Tower",2}, {"Archery",2},
 {"University",1}, {"Brickworks",1},
 {"ClayMine",1,"1"}, {"StoneMine",1,"4"}, {"Blacksmith",1}, {"IronMine",1,"5"}, {"SulfurMine",1,"3"},
 {"StoneMason",1}, {"Market",1}, {"Monastery",1},
 {"Bank",1}, {"Alchemist",1}, {"Stable",1}, {"Foundry",1}
}
S5ForestPolicy.Headquarters={"PB_Headquarters1","PB_Headquarters2","PB_Headquarters3","PB_S5Bastion4"}

function S5ForestPolicy.List(player,stem)
    local rows={}
    local category=UpgradeCategories[stem]
    if type(category)=="number" then
        local types={Logic.GetBuildingTypesInUpgradeCategory(category)}
        for i=2,(types[1] or 0)+1 do
            local ids={Logic.GetPlayerEntities(player,types[i],32)}
            for j=2,(ids[1] or 0)+1 do
                if S5MartialWorld.Alive(ids[j],player,types[i]) then table.insert(rows,ids[j]) end
            end
        end
        if (types[1] or 0)>0 then return rows end
    end
    for rank=1,4 do
        local kind=Entities["PB_"..stem..rank]
        if kind then
            local ids={Logic.GetPlayerEntities(player,kind,32)}
            for i=2,(ids[1] or 0)+1 do
                if S5MartialWorld.Alive(ids[i],player,kind) then table.insert(rows,ids[i]) end
            end
        end
    end
    return rows
end

function S5ForestPolicy.HasHeadquarters(player)
    for _,name in ipairs(S5ForestPolicy.Headquarters) do
        local kind=Entities[name]
        if kind and Logic.GetNumberOfEntitiesOfTypeOfPlayer(player,kind)>0 then return true end
    end
    return false
end

function S5ForestPolicy.Outcome(now)
    if S5ForestPolicy.Final then return end
    local opponents=0
    local defeated=0
    for player=1,8 do
        local bot=S5ForestAI.players[player]~=nil and not S5ForestReinforcements.Human(player)
        if bot then opponents=opponents+1 end
        if bot or S5ForestReinforcements.Human(player) then
            if Logic.PlayerGetGameState(player)==1 then
                if S5ForestPolicy.HasHeadquarters(player) then
                    S5ForestPolicy.Missing[player]=nil
                else
                    local since=S5ForestPolicy.Missing[player] or now
                    S5ForestPolicy.Missing[player]=since
                    if now-since>=6 then Logic.PlayerSetGameStateToLost(player) end
                end
            end
            if bot and Logic.PlayerGetGameState(player)~=1 then defeated=defeated+1 end
        end
    end
    if opponents>0 and defeated==opponents then
        S5ForestPolicy.Final=true
        for player=1,8 do
            if S5ForestReinforcements.Human(player) and Logic.PlayerGetGameState(player)==1
                then Logic.PlayerSetGameStateToWon(player) end
        end
    end
end

function S5ForestPolicy.InCell(player,x,y)
    local dir=S5ForestPolicy.Direction[player]
    if not dir or x<1400 or y<1400 or x>75400 or y>75400 then return false end
    local dx,dy=x-38400,y-38400
    local u=dx*dir[1]+dy*dir[2]
    local v=-dx*dir[2]+dy*dir[1]
    return u>=14000 and math.abs(v)+1700<=u*0.577350269
end

S5ForestPolicy.ThreatTypes={}
for name,kind in pairs(Entities) do
    if type(name)=="string" and type(kind)=="number" and (string.find(name,"^PU_Leader") or string.find(name,"^CU_Leader")
        or string.find(name,"^PU_S5PaladinLeader%d+$") or string.find(name,"^PV_Cannon%d+$")) then
        table.insert(S5ForestPolicy.ThreatTypes,kind)
    end
end
table.sort(S5ForestPolicy.ThreatTypes)

function S5ForestPolicy.Threat(player,home)
    local tx,ty=Logic.GetEntityPosition(home)
    local best,distance
    local function score(id,enemy,kind)
        if not S5MartialWorld.Alive(id,enemy,kind) then return end
        local x,y=Logic.GetEntityPosition(id)
        if S5ForestPolicy.InCell(player,x,y) then
            local d=(x-tx)^2+(y-ty)^2
            if not distance or d<distance or (d==distance and id<best) then best,distance=id,d end
        end
    end
    for enemy=1,6 do
        if S5ForestReinforcements.Hostile(player,enemy) then
            for _,kind in ipairs(S5ForestPolicy.ThreatTypes) do
                local count=Logic.GetNumberOfEntitiesOfTypeOfPlayer(enemy,kind)
                if count>0 then
                    local ids={Logic.GetPlayerEntities(enemy,kind,count)}
                    for i=2,(ids[1] or 0)+1 do score(ids[i],enemy,kind) end
                end
            end
            local heroes={}
            Logic.GetHeroes(enemy,heroes)
            for _,id in ipairs(heroes) do
                if Logic.GetEntityHealth(id)>0 then score(id,enemy) end
            end
        end
    end
    return best
end

function S5ForestPolicy.Defense(player,state,now,towns)
    local ally=7-player
    local town=player
    local threat=towns[player].Threat
    if not threat and towns[ally] and Logic.GetDiplomacyState(player,ally)==Diplomacy.Friendly then
        local shared=towns[ally].Threat
        if shared and S5ForestReinforcements.Hostile(player,Logic.EntityGetPlayer(shared)) then
            town,threat=ally,shared
        end
    end
    if threat then
        state.DefendUntil=now+18
        state.DefendTown,state.DefendTargetID=town,threat
        state.DefendX,state.DefendY=Logic.GetEntityPosition(threat)
    elseif not state.DefendTown or not towns[state.DefendTown] or now>=state.DefendUntil then
        state.DefendUntil,state.DefendTown,state.DefendTargetID=nil,nil,nil
        state.DefendX,state.DefendY=nil,nil
    end
end

function S5ForestPolicy.PaidLeaders(player,army)
    local result,seen={},{}
    -- The cyclic leader selector can repeat one commander when its count differs
    -- from the selectable roster. Read the owned military types directly.
    for _,kind in ipairs(S5ForestPolicy.RegularTypes) do
        local count=Logic.GetNumberOfEntitiesOfTypeOfPlayer(player,kind)
        if count>0 then
            local ids={Logic.GetPlayerEntities(player,kind,count)}
            for i=2,ids[1]+1 do
                local id=ids[i]
                if not seen[id] and S5MartialWorld.Alive(id,player,kind) then
                    seen[id]=true
                    local name=Logic.GetEntityName(id) or ""
                    if not string.find(name,"^S5ForestWave_") and not string.find(name,"^S5MartialV2_") then
                        table.insert(result,id)
                    end
                end
            end
        end
    end
    return result
end

S5ForestPolicy.AttackBatch=10

S5ForestPolicy.RearmCapacity={
    [Entities.PU_LeaderSword1]=4,
    [Entities.PU_LeaderSword2]=4,
    [Entities.PU_LeaderSword3]=8,
    [Entities.PU_LeaderSword4]=8,
    [Entities.PU_LeaderPoleArm1]=4,
    [Entities.PU_LeaderPoleArm2]=4,
    [Entities.PU_LeaderPoleArm3]=8,
    [Entities.PU_LeaderPoleArm4]=8,
    [Entities.PU_LeaderBow1]=4,
    [Entities.PU_LeaderBow2]=4,
    [Entities.PU_LeaderBow3]=8,
    [Entities.PU_LeaderBow4]=8,
}

-- Forest Cells only. A rearm check happens every five minutes after the opener.
S5ForestPolicy.RearmInterval=5*60
S5ForestPolicy.RearmResources={"Gold","Clay","Wood","Stone","Iron","Sulfur"}
S5ForestPolicy.RearmClasses={
    {UpgradeCategories.LeaderSword,UpgradeCategories.SoldierSword},
    {UpgradeCategories.LeaderPoleArm,UpgradeCategories.SoldierPoleArm},
    {UpgradeCategories.LeaderBow,UpgradeCategories.SoldierBow}
}

function S5ForestPolicy.RearmStock(player,name)
    return Logic.GetPlayersGlobalResource(player,ResourceType[name])+
        Logic.GetPlayersGlobalResource(player,ResourceType[name.."Raw"])
end

function S5ForestPolicy.RearmGarrison(player,state)
    local full,partial=0,{}
    for _,id in ipairs(S5ForestPolicy.PaidLeaders(player,state.army)) do
        if not (state.FieldRoster and state.FieldRoster[id]) and not (state.RearmDefense and state.RearmDefense[id]) then
            local capacity=Logic.LeaderGetMaxNumberOfSoldiers(id)
            local missing=capacity-Logic.LeaderGetNumberOfSoldiers(id)
            if capacity>0 then
                if missing>0 then table.insert(partial,{ID=id,Missing=missing})
                else full=full+1 end
            end
        end
    end
    return full,partial
end

function S5ForestPolicy.RearmTrainingDistance(player,id)
    local x,y=Logic.GetEntityPosition(id)
    local category=Logic.LeaderGetSoldierUpgradeCategory(id)
    local stem=category==UpgradeCategories.SoldierBow and "Archery" or "Barracks"
    local best
    for _,building in ipairs(S5ForestPolicy.List(player,stem)) do
        if Logic.IsConstructionComplete(building)==1 then
            local bx,by=Logic.GetEntityPosition(building)
            local distance=(x-bx)^2+(y-by)^2
            if not best or distance<best then best=distance end
        end
    end
    return best
end

function S5ForestPolicy.RearmCosts(player,full,partial)
    local needs,whole={},{}
    local fill=math.min(S5ForestPolicy.AttackBatch-full,table.getn(partial))
    for index=1,fill do
        local row=partial[index]
        local costs={}
        Logic.FillSoldierCostsTable(player,Logic.LeaderGetSoldierUpgradeCategory(row.ID),costs)
        for _,name in ipairs(S5ForestPolicy.RearmResources) do
            local key=ResourceType[name]
            needs[key]=(needs[key] or 0)+(costs[key] or 0)*row.Missing
        end
    end
    local missing=S5ForestPolicy.AttackBatch-full-fill
    if missing==0 then return needs end

    -- The stock AI rotates infantry types. Budget a complete squad at the most
    -- expensive current price for each material so a failed class order can rotate.
    for _,class in ipairs(S5ForestPolicy.RearmClasses) do
        local kind=Logic.GetSettlerTypeByUpgradeCategory(class[1],player)
        local capacity=S5ForestPolicy.RearmCapacity[kind]
        if capacity then
            local leader,soldier={},{}
            Logic.FillLeaderCostsTable(player,class[1],leader)
            Logic.FillSoldierCostsTable(player,class[2],soldier)
            for _,name in ipairs(S5ForestPolicy.RearmResources) do
                local key=ResourceType[name]
                local cost=(leader[key] or 0)+(soldier[key] or 0)*capacity
                whole[key]=math.max(whole[key] or 0,cost)
            end
        end
    end
    for key,cost in pairs(whole) do needs[key]=(needs[key] or 0)+missing*cost end
    return needs
end

function S5ForestPolicy.SpawnRearmSquad(player,state,home)
    local x,y,sector=S5MartialWorld.Site(player,home)
    if not x or not sector or sector<=0 then return false end
    local classes=S5ForestPolicy.RearmClasses
    local count=table.getn(classes)
    local serial=state.RearmSpawnSerial or 0
    for offset=0,count-1 do
        local class=classes[math.mod(serial+offset,count)+1][1]
        local kind=Logic.GetSettlerTypeByUpgradeCategory(class,player)
        local capacity=S5ForestPolicy.RearmCapacity[kind]
        if capacity then
            local id=AI.Entity_CreateFormation(player,kind,0,capacity,x,y,0,0,0,capacity)
            if not S5MartialWorld.Alive(id,player,kind) then return false end
            if not S5ForestReinforcements.ValidFormation(id,player,sector,capacity) then
                Logic.DestroyGroupByLeader(id)
                return false
            end
            state.RearmSpawnSerial=serial+offset+1
            Logic.GroupStand(id)
            return true
        end
    end
    return false
end

function S5ForestPolicy.RearmTick(player,state,now,home)
    if (player~=3 and player~=4) or not S5MartialWorld.IsBot(player) then return end
    local interval=S5ForestPolicy.RearmInterval
    local start=S5ForestAI.FirstAttackAt
    local due=now>=(state.NextRearmAt or start+interval)
    if due then
        state.NextRearmAt=start+(math.floor((now-start)/interval)+1)*interval
        state.RearmDefense=nil
        state.RearmReserve=nil
    end
    if not due and not state.RearmReserve and not state.RearmSpawnUntil then return end
    if not home or not S5ForestReinforcements.Target(player,home) then
        state.RearmReserve,state.RearmDefense=nil,nil
        state.RearmSpawnUntil,state.RearmSpawnLeft=nil,nil
        return
    end
    local full,partial=S5ForestPolicy.RearmGarrison(player,state)
    if full>=S5ForestPolicy.AttackBatch then
        state.RearmReserve,state.RearmDefense=nil,nil
        state.RearmSpawnUntil,state.RearmSpawnLeft=nil,nil
        return
    end
    if due then
        state.RearmSpawnUntil=now+30
        state.RearmSpawnAt=now
        state.RearmSpawnLeft=S5ForestPolicy.AttackBatch-full
    end
    if not state.RearmSpawnUntil then return end
    if now<state.RearmSpawnUntil then
        if now>=state.RearmSpawnAt then
            state.RearmSpawnAt=now+1
            if S5ForestPolicy.SpawnRearmSquad(player,state,home) then
                state.RearmSpawnLeft=state.RearmSpawnLeft-1
                if state.RearmSpawnLeft==0 and full+1>=S5ForestPolicy.AttackBatch then
                    state.RearmSpawnUntil,state.RearmSpawnLeft=nil,nil
                elseif state.RearmSpawnLeft==0 then
                    state.RearmSpawnUntil=now
                end
            end
        end
        return
    end
    state.RearmSpawnUntil,state.RearmSpawnLeft=nil,nil
    do
        -- The native refill command rejected distant idle squads even with
        -- sufficient resources and free population. Keep them for defense
        -- and count new paid formations in their places for this rearm.
        local readyForRefill={}
        state.RearmDefense={}
        for _,row in ipairs(partial) do
            local distance=S5ForestPolicy.RearmTrainingDistance(player,row.ID)
            if distance and distance>2000^2 then
                state.RearmDefense[row.ID]=true
            else
                table.insert(readyForRefill,row)
            end
        end
        local needs=S5ForestPolicy.RearmCosts(player,full,readyForRefill)
        state.RearmReserve=needs
        for _,name in ipairs(S5ForestPolicy.RearmResources) do
            local balance=S5ForestPolicy.RearmStock(player,name)
            local shortfall=(needs[ResourceType[name]] or 0)-balance
            if shortfall>0 then
                Logic.AddToPlayersGlobalResource(player,ResourceType[name.."Raw"],shortfall)
            end
        end
    end
end

function S5ForestPolicy.CanSpendDevelopment(player,costs)
    if not S5ForestDevelopment.CanPay(player,costs) then return false end
    local state=S5ForestAI.players[player]
    local reserve=state and state.RearmReserve
    if not reserve then return true end
    for _,name in ipairs(S5ForestPolicy.RearmResources) do
        local key=ResourceType[name]
        local cost=costs[key] or 0
        if cost>0 and S5ForestPolicy.RearmStock(player,name)-cost<(reserve[key] or 0) then
            return false
        end
    end
    return true
end


function S5ForestPolicy.PresentFirstAttack(now)
    if not GUI or not XGUIEng then return end
    local widget=XGUIEng.GetWidgetID("S5ForestFirstAttackClock")
    if widget==0 then return end
    local left=math.ceil(S5ForestAI.FirstAttackAt-now)
    local player=GUI.GetPlayerID()
    local visible=left>0 and not S5ForestReinforcements.State.Deadline
        and Logic.PlayerGetGameState(player)==1
        and (S5MartialWorld.IsBot(3) or S5MartialWorld.IsBot(4))
    XGUIEng.ShowWidget(widget,visible and 1 or 0)
    if visible then
        local color=left<60 and "@color:255,120,120,255 " or ""
        local clock=string.format("%02d:%02d",math.floor(left/60),math.mod(left,60))
        XGUIEng.SetText(widget,color.."@center Первое нападение "..clock)
    end
end

function S5ForestPolicy.InitArmies(player,state)
    local army=state.army
    army.fieldID,army.reserveID,army.fieldReserveID=1,2,3
    if state.MultiArmyInitialized then return end
    state.MultiArmyInitialized=true
    for _,id in ipairs({army.reserveID,army.fieldID,army.fieldReserveID}) do
        AI.Army_SetAnchor(player,id,army.position.X,army.position.Y,army.baseDefenseRange)
        AI.Army_SetScatterTolerance(player,id,4)
    end
    state.FieldArmyInitialized=true
end

function S5ForestPolicy.CommandArmy(player,state,now,home)
    local army=state.army
    if not army then return end
    S5ForestPolicy.InitArmies(player,state)
    local leaders=S5ForestPolicy.PaidLeaders(player,army)
    local order={Mode="hold",X=army.position.X,Y=army.position.Y,Range=army.baseDefenseRange}
    local target
    if state.DefendTown then
        order={Mode="defend",ID=state.DefendTargetID,Town=state.DefendTown,
            X=state.DefendX,Y=state.DefendY,Range=3200}
    elseif now>=S5ForestAI.FirstAttackAt then
        target=S5ForestReinforcements.Target(player,home)
    end
    local field,ready,fieldReady={},{},0
    if not state.FieldRoster then
        state.FieldRoster={}
        for _,id in ipairs(leaders) do
            local assigned=AI.Entity_GetConnectedArmy(id)
            if assigned==army.fieldID or assigned==army.fieldReserveID then state.FieldRoster[id]=true end
        end
    end
    local roster={}
    for _,id in ipairs(leaders) do
        local assigned=AI.Entity_GetConnectedArmy(id)
        local complete=false
        if target then
            local maximum=Logic.LeaderGetMaxNumberOfSoldiers(id)
            complete=maximum>0 and Logic.LeaderGetNumberOfSoldiers(id)>=maximum
        end
        if state.FieldRoster[id] then
            if target or order.Mode=="defend" then
                table.insert(field,id)
                roster[id]=true
                if complete then fieldReady=fieldReady+1 end
            else
                local destination=AI.Army_GetNumberOfTroops(player,army.id)<8 and army.id or army.reserveID
                if assigned~=destination then AI.Entity_ConnectLeader(id,destination) end
            end
        elseif complete then
            table.insert(ready,id)
        end
    end
    if target and table.getn(ready)>=S5ForestPolicy.AttackBatch and fieldReady<5 then
        for _,id in ipairs(field) do
            local destination=AI.Army_GetNumberOfTroops(player,army.id)<8 and army.id or army.reserveID
            if AI.Entity_GetConnectedArmy(id)~=destination then AI.Entity_ConnectLeader(id,destination) end
            roster[id]=nil
        end
        field={}
    end
    local launched=false
    if table.getn(field)==0 and table.getn(ready)>=S5ForestPolicy.AttackBatch then
        for index=1,S5ForestPolicy.AttackBatch do
            local id=ready[index]
            local destination=index<=5 and army.fieldID or army.fieldReserveID
            if AI.Army_GetNumberOfTroops(player,destination)<8 then AI.Entity_ConnectLeader(id,destination) end
            roster[id]=true
            table.insert(field,id)
        end
        launched=true
        state.LastRegularAttack=now
        state.RearmReserve,state.RearmDefense=nil,nil
        state.RearmSpawnUntil,state.RearmSpawnLeft=nil,nil
    end
    state.FieldRoster=roster
    if target and table.getn(field)>0 then
        order={Mode="attack",ID=target.ID,Town=target.Player,X=target.X,Y=target.Y,Range=3000}
    end
    local previous=state.ArmyOrder
    local changed=not previous or previous.Mode~=order.Mode or previous.ID~=order.ID
        or previous.Town~=order.Town or (previous.X-order.X)^2+(previous.Y-order.Y)^2>=900^2
    local wasAttacking=army.Attack
    army.Attack=order.Mode=="attack"
    army.AttackAllowed=army.Attack
    army.AttackPos=army.Attack and {X=order.X,Y=order.Y} or nil
    army.offensiveAIControllerState=army.Attack and 2 or (order.Mode=="defend" and 1 or 0)
    if changed then
        state.ArmyOrder=order
        local garrison=army.Attack and army.position or order
        local range=army.Attack and army.baseDefenseRange or order.Range
        for _,id in ipairs({army.id,army.reserveID}) do
            if order.Mode=="defend" then AI.Army_BeAlwaysAggressive(player,id) end
            AI.Army_SetAnchor(player,id,garrison.X,garrison.Y,range)
        end
        for _,id in ipairs({army.fieldID,army.fieldReserveID}) do
            if order.Mode~="hold" then AI.Army_BeAlwaysAggressive(player,id) end
            AI.Army_SetAnchor(player,id,order.X,order.Y,order.Range)
        end
    end
    if order.Mode=="hold" and not (changed and (wasAttacking or previous and previous.Mode~="hold")) then return end
    if not changed and not launched and now<(state.NextArmyOrder or 0) then return end
    state.NextArmyOrder=now+8
    local ordered={}
    local troops=army.Attack and field or leaders
    local slots=S5FormationOrders.Plan(troops,order.X,order.Y)
    for _,id in ipairs(troops) do
        local x,y=Logic.GetEntityPosition(id)
        local moving=Logic.IsEntityMoving(id)
        if changed or not state.OrderedLeaders or not state.OrderedLeaders[id]
            or ((moving==false or moving==0) and (x-order.X)^2+(y-order.Y)^2>order.Range^2) then
            S5FormationOrders.AttackMove(id,slots,order.X,order.Y)
        end
        ordered[id]=true
    end
    state.OrderedLeaders=ordered
end

function S5ForestPolicy.ClearSite(player,x,y)
    if not S5ForestPolicy.InCell(player,x,y) then return false end
    for owner=1,8 do
        local ids={Logic.GetPlayerEntitiesInArea(owner,0,x,y,1350,24)}
        for i=2,(ids[1] or 0)+1 do
            if Logic.IsBuilding(ids[i])==1 then return false end
        end
    end
    return true
end

function S5ForestPolicy.Site(player,state,goal)
    if goal[3] then
        local choices={goal[3]}
        if goal[1]=="ClayMine" and goal[3]=="1" then choices[2]="2" end
        for _,site in ipairs(choices) do
            local pit=Logic.GetEntityIDByName("S5Cells_Pit_"..player.."_"..site)
            if pit>0 and Logic.GetResourceDoodadGoodAmount(pit)>0 then
                local x,y=Logic.GetEntityPosition(pit)
                if S5ForestPolicy.ClearSite(player,x,y) then return x,y end
            end
        end
        return nil
    end
    local sites=(goal[1]=="Tower" and S5ForestPolicy.TowerSites or S5ForestPolicy.Sites)[player]
    local cursor=state.BuildCursor or 0
    for i=1,table.getn(sites) do
        local index=math.mod(cursor+i-1,table.getn(sites))+1
        local xy=sites[index]
        if S5ForestPolicy.ClearSite(player,xy[1],xy[2]) then
            state.BuildCursor=index
            return xy[1],xy[2]
        end
    end
end

function S5ForestPolicy.Priority(player,goal)
    return table.getn(S5ForestPolicy.List(player,goal[1]))
end

function S5ForestPolicy.Build(player,state,now)
    if now<(state.NextBuildScan or 0) then return end
    state.NextBuildScan=now+6
    local request=state.BuildRequest
    if request then
        for _,id in ipairs(S5ForestPolicy.List(player,request.Stem)) do
            local x,y=Logic.GetEntityPosition(id)
            if (x-request.X)^2+(y-request.Y)^2<1050^2 then
                AI.Village_ClearConstructionQueue(player)
                state.BuildRequest=nil
                state.BuildRetry[request.Stem]=nil
                break
            end
        end
        if state.BuildRequest then
            if now<request.Until then return end
            AI.Village_ClearConstructionQueue(player)
            state.BuildRequest=nil
            state.BuildRetry[request.Stem]=now+(request.Stem=="Barracks" and 35 or 95)
        end
    end
    local candidates={}
    for index,goal in ipairs(S5ForestPolicy.Goals) do
        local count=S5ForestPolicy.Priority(player,goal)
        if count<goal[2] and (not state.BuildRetry or (state.BuildRetry[goal[1]] or 0)<=now) then
            local kind=Entities["PB_"..goal[1].."1"]
            local tech=Technologies["B_"..goal[1]]
            if kind and (not tech or Logic.GetTechnologyState(player,tech)>=2 or goal[1]=="Barracks") then
                local score=index+count*5
                if goal[1]=="Tower" and count==0 then score=score-8 end
                if goal[1]=="Bank" and count==0 then score=score-10 end
                if goal[1]=="Blacksmith" and count==0 then score=score-26 end
                if state.DefendUntil and (goal[1]=="Tower" or goal[1]=="Barracks") then score=score-10 end
                table.insert(candidates,{Goal=goal,Kind=kind,Score=score})
            end
        end
    end
    table.sort(candidates,S5ForestPolicy.OrderGoals)
    for _,entry in ipairs(candidates) do
        local costs={}
        Logic.FillBuildingCostsTable(entry.Kind,costs)
        local stem=entry.Goal[1]
        local left=Logic.GetPlayersGlobalResource(player,ResourceType.Wood)+
            Logic.GetPlayersGlobalResource(player,ResourceType.WoodRaw)-(costs[ResourceType.Wood] or 0)
        local essential=stem=="Blacksmith" or stem=="Sawmill" or
            (stem=="Tower" and state.DefendUntil) or (costs[ResourceType.Wood] or 0)==0
        local reserved=math.max(state.ForgeWoodReserve or 0,state.TowerWoodReserve or 0)
        local canPay=S5ForestPolicy.CanSpendDevelopment
        if (stem=="Barracks" or stem=="Archery") and S5ForestPolicy.Priority(player,entry.Goal)==0 then
            canPay=S5ForestDevelopment.CanPay
        end
        if canPay(player,costs) and (essential or left>=reserved) then
            local x,y=S5ForestPolicy.Site(player,state,entry.Goal)
            if x then
                AI.Village_StartConstruction(player,entry.Kind,x,y,0)
                state.BuildRequest={Stem=entry.Goal[1],X=x,Y=y,Until=now+55}
                state.BuildRetry=state.BuildRetry or {}
                state.BuildRetry[entry.Goal[1]]=now+55
                return
            end
        end
    end
end

function S5ForestPolicy.OrderGoals(a,b)
    if a.Score==b.Score then return a.Kind<b.Kind end
    return a.Score<b.Score
end

S5ForestPolicy.ResearchGoals={
    "GT_Construction","GT_Alchemy","GT_Literacy","GT_Trading","GT_Printing",
    "GT_Mercenaries","GT_StandingArmy","GT_GearWheel","GT_Alloying","GT_Metallurgy",
    "GT_Taxation","GT_Tactics","GT_ChainBlock","GT_Banking","GT_Laws",
    "GT_Architecture","GT_Strategies","GT_Chemistry"
}

function S5ForestPolicy.Research(player,state,now)
    if now<(state.NextPolicyResearch or 0) then return end
    state.NextPolicyResearch=now+8
    local academy=nil
    for _,id in ipairs(S5ForestPolicy.List(player,"University")) do
        if Logic.IsConstructionComplete(id)==1 and Logic.GetTechnologyResearchedAtBuilding(id)==0
            and InterfaceTool_IsBuildingDoingSomething(id)~=true then
            academy=id
            break
        end
    end
    if not academy then return end
    for _,name in ipairs(S5ForestPolicy.ResearchGoals) do
        local tech=Technologies[name]
        if tech and Logic.GetTechnologyState(player,tech)==2 then
            local costs={}
            Logic.FillTechnologyCostsTable(tech,costs)
            if S5ForestPolicy.CanPayOptional(player,costs) then
                if XNetwork and XNetwork.Manager_IsGameRunning()==1 then
                    -- Keep the synchronized native AI queue for network matches.
                    AI.Village_StartResearch(player,tech,100,1,UpgradeCategories.University)
                    state.NextPolicyResearch=now+35
                else
                    -- The normal game command accepts the bot's building and charges its owner.
                    GUI.StartResearch(academy,tech)
                end
                return
            end
        end
    end
end

function S5ForestPolicy.UpgradeHQ(player,state,now)
    if (XNetwork and XNetwork.Manager_IsGameRunning()==1) or state.DefendUntil
        or now<(state.NextPolicyHQ or 0) then return end
    state.NextPolicyHQ=now+12
    local id=S5MartialWorld.HQ(player)
    if not id or InterfaceTool_IsBuildingDoingSomething(id)==true then return end
    local kind=Logic.GetEntityType(id)
    local gate=nil
    if kind==Entities.PB_Headquarters1 then gate=Technologies.UP1_Headquarter end
    if kind==Entities.PB_Headquarters2 then gate=Technologies.UP2_Headquarter end
    if not gate or Logic.GetTechnologyState(player,gate)<2 then return end
    local costs={}
    Logic.FillBuildingUpgradeCostsTable(kind,costs)
    if S5ForestPolicy.CanSpendDevelopment(player,costs) then GUI.UpgradeSingleBuilding(id) end
end

function S5ForestPolicyDeathmatch()
    S5ForestPolicy.Outcome(Logic.GetTime())
end
S5ForestPolicy.Direction={[3]={0.5,-0.8660254038},[4]={-0.5,-0.8660254038}}
S5ForestPolicy.Sites={[3]={{50815,21896},{47097,21136},{51774,23836},{46219,17857},{47237,23295},{50997,14381},{54635,16481},{55433,21098},{45019,19936},{47499,14440},{49535,25314},{45158,22095},{54672,24816},{56392,23038},{45297,24253},{50039,12441},{56794,16341},{43540,17696},{53237,12902},{55315,14102},{57592,20959},{47076,25973},{43080,20895},{46540,12500},{43219,23053},{53172,27414},{52278,10963},{57350,24977},{41601,18655},{57474,13963},{59531,20000},{42962,13898}},[4]={{28735,15459},{27797,22236},{30894,15598},{24819,21877},{29737,23195},{27535,13381},{32854,21395},{23597,14961},{26019,23955},{31895,23334},{33272,14918},{27958,24914},{23860,23816},{34772,17516},{28494,11441},{23737,12802},{25815,11602},{30937,25273},{32592,12540},{21439,14822},{34794,22353},{25880,26114},{20040,18400},{35431,15057},{27819,27073},{23721,25975},{21578,12663},{34750,12679},{21782,25016},{29452,9502},{25954,9443},{19462,22198}}}
S5ForestPolicy.TowerSites={[3]={{47237,23295},{45297,24253},{47076,25973},{45158,22095},{49535,25314},{47097,21136},{43219,23053},{45019,19936},{43080,20895},{50815,21896},{51774,23836},{46219,17857},{43540,17696},{53172,27414},{41601,18655},{54672,24816},{55433,21098},{47499,14440},{56392,23038},{57350,24977},{50997,14381},{42962,13898},{54635,16481},{57592,20959},{46540,12500},{50039,12441},{56794,16341},{53237,12902},{55315,14102},{59531,20000},{52278,10963},{57474,13963}},[4]={{29737,23195},{30937,25273},{31895,23334},{27958,24914},{27797,22236},{27819,27073},{32854,21395},{26019,23955},{25880,26114},{34794,22353},{24819,21877},{23860,23816},{23721,25975},{34772,17516},{21782,25016},{30894,15598},{28735,15459},{33272,14918},{35431,15057},{19462,22198},{27535,13381},{23597,14961},{20040,18400},{32592,12540},{34750,12679},{21439,14822},{28494,11441},{23737,12802},{25815,11602},{21578,12663},{29452,9502},{25954,9443}}}

-- Keep the stock wood refresh and reserve it for affordable native construction.
function S5ForestPolicy.ReserveConstructionWood(player,state,now)
    if now<(state.NextGoldWoodReserve or 0) then return end
    state.NextGoldWoodReserve=now+6
    local reserve=0
    state.ForgeWoodReserve=0
    for _,name in ipairs({"Bank","Foundry","Blacksmith"}) do
        local tech=Technologies["B_"..name]
        local kind=Entities["PB_"..name.."1"]
        if tech and kind and Logic.GetTechnologyState(player,tech)>=2
            and table.getn(S5ForestPolicy.List(player,name))==0 then
            local costs={}
            Logic.FillBuildingCostsTable(kind,costs)
            local wood=costs[ResourceType.Wood] or 0
            if name=="Blacksmith" then state.ForgeWoodReserve=wood end
            reserve=math.max(reserve,wood)
        end
    end
    state.TowerWoodReserve=0
    if Logic.GetTechnologyState(player,Technologies.UP1_Tower)>=2 then
        for _,id in ipairs(S5ForestPolicy.List(player,"Tower")) do
            if Logic.GetEntityType(id)==Entities.PB_Tower1 and Logic.IsConstructionComplete(id)==1 then
                local costs={}
                Logic.FillBuildingUpgradeCostsTable(Entities.PB_Tower1,costs)
                state.TowerWoodReserve=costs[ResourceType.Wood] or 0
                reserve=math.max(reserve,state.TowerWoodReserve)
                break
            end
        end
    end
    local previous=state.GoldWoodReserve or 0
    if reserve~=previous then
        AI.Player_SetResourceLimits(player,300,300,250,150,300,math.max(300,reserve))
        state.GoldWoodReserve=reserve
    end
end

function S5ForestPolicy.HasWoodReserve(player)
    local state=S5ForestAI.players[player]
    return state and not state.RearmReserve and (state.GoldWoodReserve or 0)>0
end

function S5ForestPolicy.CanPayOptional(player,costs)
    if not S5ForestPolicy.CanSpendDevelopment(player,costs) then return false end
    local need=costs[ResourceType.Wood] or 0
    local state=S5ForestAI.players[player]
    local reserve=state and state.GoldWoodReserve or 0
    return need==0 or reserve==0 or S5ForestPolicy.RearmStock(player,"Wood")-need>=reserve
end

S5ForestPolicy.MilitaryResearchGoals={
    {"Barracks",UpgradeCategories.Barracks,{"T_UpgradeSword1","T_UpgradeSpear1","T_UpgradeSword2","T_UpgradeSpear2","T_UpgradeSword3","T_UpgradeSpear3"}},
    {"Archery",UpgradeCategories.Archery,{"T_UpgradeBow1","T_UpgradeBow2","T_UpgradeBow3"}},
    {"Blacksmith",UpgradeCategories.Blacksmith,{"T_LeatherMailArmor","T_SoftArcherArmor","T_MasterOfSmithery","T_IronCasting","T_ChainMailArmor","T_PaddedArcherArmor","T_PlateMailArmor","T_LeatherArcherArmor"}},
    {"Sawmill",UpgradeCategories.Sawmill,{"T_Fletching","T_WoodAging","T_Turnery"}},
}

S5ForestPolicy.RegularTypes={}
for _,stem in ipairs({"Sword","PoleArm","Bow"}) do
    for rank=1,4 do
        local kind=Entities["PU_Leader"..stem..rank]
        if kind then table.insert(S5ForestPolicy.RegularTypes,kind) end
    end
end

function S5ForestPolicy.CanPayMilitaryResearch(player,state,costs)
    if not S5ForestPolicy.CanPayOptional(player,costs) then return false end
    if not state.LastRegularAttack then return true end
    local home,fill=0,0
    for _,id in ipairs(S5ForestPolicy.PaidLeaders(player,state.army)) do
        if not state.FieldRoster[id] then
            home=home+1
            fill=fill+math.max(0,Logic.LeaderGetMaxNumberOfSoldiers(id)-Logic.LeaderGetNumberOfSoldiers(id))
        end
    end
    local missing=math.max(0,S5ForestPolicy.AttackBatch-home)
    local reserve=math.min(1400,missing*120+fill*25)
    local gold=Logic.GetPlayersGlobalResource(player,ResourceType.Gold)+Logic.GetPlayersGlobalResource(player,ResourceType.GoldRaw)
    return (costs[ResourceType.Gold] or 0)==0 or gold-(costs[ResourceType.Gold] or 0)>=reserve
end

function S5ForestPolicy.BuyRegularLeader(player,garrison,category)
    if AI.Army_GetNumberOfTroops(player,garrison)<8 or (XNetwork and XNetwork.Manager_IsGameRunning()==1) then
        AI.Army_BuyLeader(player,garrison,category)
        return
    end
    if Logic.GetPlayerAttractionUsage(player)>=Logic.GetPlayerAttractionLimit(player) then return end
    local costs={}
    Logic.FillLeaderCostsTable(player,category,costs)
    if not S5ForestDevelopment.CanPay(player,costs) then return end
    local stem=category==UpgradeCategories.LeaderBow and "Archery" or "Barracks"
    for _,id in ipairs(S5ForestPolicy.List(player,stem)) do
        if Logic.IsConstructionComplete(id)==1 and Logic.GetTechnologyResearchedAtBuilding(id)==0
            and InterfaceTool_IsBuildingDoingSomething(id)~=true then
            GUI.BuyLeader(id,category)
            return
        end
    end
end

function S5ForestPolicy.MilitaryResearch(player,state,now)
    if now<(state.NextMilitaryResearch or 0) then return end
    state.NextMilitaryResearch=now+8
    local queued={}
    for _,branch in ipairs(S5ForestPolicy.MilitaryResearchGoals) do
        local promotesUnits=branch[1]=="Barracks" or branch[1]=="Archery"
        local buildings=S5ForestPolicy.List(player,branch[1])
        if branch[1]=="Blacksmith" or branch[1]=="Sawmill" then
            for level=1,5 do
                local kind=Entities["PB_S5Prod_"..branch[1].."_"..level]
                if kind then
                    local ids={Logic.GetPlayerEntities(player,kind,16)}
                    for i=2,(ids[1] or 0)+1 do
                        if S5MartialWorld.Alive(ids[i],player,kind) then table.insert(buildings,ids[i]) end
                    end
                end
            end
        end
        for _,id in ipairs(buildings) do
            if Logic.IsConstructionComplete(id)==1 and Logic.GetTechnologyResearchedAtBuilding(id)==0
                and InterfaceTool_IsBuildingDoingSomething(id)~=true then
                for _,name in ipairs(branch[3]) do
                    local tech=Technologies[name]
                    local advanced=promotesUnits and tonumber(string.sub(name,-1))>1
                    -- Higher ranks can expand the cap of a fully staffed squad.
                    -- Keep the opening army ready while the grace period is active.
                    if (not promotesUnits or (now>=S5ForestAI.FirstAttackAt and not state.RearmReserve))
                        and tech and not queued[tech]
                        and (not advanced or Logic.GetEntityType(id)==Entities["PB_"..branch[1].."2"])
                        and Logic.GetTechnologyState(player,tech)==2 then
                        local costs={}
                        Logic.FillTechnologyCostsTable(tech,costs)
                        if S5ForestPolicy.CanPayMilitaryResearch(player,state,costs) then
                            if XNetwork and XNetwork.Manager_IsGameRunning()==1 then
                                AI.Village_StartResearch(player,tech,100,1,branch[2])
                                state.NextMilitaryResearch=now+20
                            else
                                GUI.StartResearch(id,tech)
                            end
                            queued[tech]=true
                            break
                        end
                    end
                end
            end
        end
    end
end

function S5ForestPolicy.UpgradeTowers(player,state,now)
    if now<(state.NextTowerUpgrade or 0) then return end
    state.NextTowerUpgrade=now+9
    for _,id in ipairs(S5ForestPolicy.List(player,"Tower")) do
        local kind=Logic.GetEntityType(id)
        local gate=kind==Entities.PB_Tower1 and Technologies.UP1_Tower or
            (kind==Entities.PB_Tower2 and Technologies.UP2_Tower)
        if gate and Logic.GetTechnologyState(player,gate)>=2 and Logic.IsConstructionComplete(id)==1
            and InterfaceTool_IsBuildingDoingSomething(id)~=true then
            local x,y=Logic.GetEntityPosition(id)
            if S5ForestPolicy.InCell(player,x,y) then
                local costs={}
                Logic.FillBuildingUpgradeCostsTable(kind,costs)
                local wood=costs[ResourceType.Wood] or 0
                local remaining=Logic.GetPlayersGlobalResource(player,ResourceType.Wood)+
                    Logic.GetPlayersGlobalResource(player,ResourceType.WoodRaw)-wood
                if S5ForestPolicy.CanSpendDevelopment(player,costs) and
                    (wood==0 or state.DefendUntil or remaining>=(state.ForgeWoodReserve or 0)) then
                    if XNetwork and XNetwork.Manager_IsGameRunning()==1 then
                        AI.Village_StartResearch(player,kind,100,0)
                    else
                        GUI.UpgradeSingleBuilding(id)
                    end
                    return
                end
            end
        end
    end
end

function S5ForestPolicy.FillHomeSquads(player,state,now)
    if (XNetwork and XNetwork.Manager_IsGameRunning()==1) or now<(state.NextSquadFill or 0) then return end
    state.NextSquadFill=now+8
    if state.RearmReserve then
        local full,partial=S5ForestPolicy.RearmGarrison(player,state)
        for index=1,math.min(3,S5ForestPolicy.AttackBatch-full,table.getn(partial)) do
            GUI.BuySoldier(partial[index].ID)
        end
        return
    end
    local remaining=3
    local army=state.army
    for _,id in ipairs(S5ForestPolicy.PaidLeaders(player,army)) do
        if (not state.FieldRoster or not state.FieldRoster[id]) and
            Logic.LeaderGetMaxNumberOfSoldiers(id)>Logic.LeaderGetNumberOfSoldiers(id) then
            GUI.BuySoldier(id)
            remaining=remaining-1
            if remaining==0 then return end
        end
    end
end

if S5PaladinRecruit and S5PaladinRecruit.enabled then
    Script.Load("Data\\Script\\S5Paladins\\NativeHealth.lua")
    S5PaladinNativeHealth.RestoreSavedGame()
end
