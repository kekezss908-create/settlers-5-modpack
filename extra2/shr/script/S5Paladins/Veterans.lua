-- All purchases use the stock synchronized tribute command. Only native paid
-- recruitment can read a purchased branch into a new formation's engine XP.
local oldVeteranFulfill=S5VeteransFulfill
S5Veterans=S5Veterans or {Levels={},Commands={},Pending={},Reserved={},Foundries={},PaladinFills={}}
S5Veterans.Grants=S5Veterans.Grants or {}

S5Veterans.Prices={200,350,400,600,1000}
S5Veterans.Roman={"I","II","III","IV","V"}
S5Veterans.Families={
    {"sword","PU_LeaderSword",1,4,{"PB_Barracks1","PB_Barracks2"}},
    {"spear","PU_LeaderPoleArm",1,4,{"PB_Barracks1","PB_Barracks2"}},
    {"bow","PU_LeaderBow",1,2,{"PB_Archery1","PB_Archery2"}},
    {"crossbow","PU_LeaderBow",3,4,{"PB_Archery1","PB_Archery2"}},
    {"rifle","PU_LeaderRifle",1,2,{"PB_Archery1","PB_Archery2"}},
    {"cavalry_light","PU_LeaderCavalry",1,2,{"PB_Stable1","PB_Stable2"}},
    {"cavalry_heavy","PU_LeaderHeavyCavalry",1,2,{"PB_Stable1","PB_Stable2"}},
    {"paladin","PU_S5PaladinLeader",1,4,{"PB_S5Bastion4"}},
    {"cannon","PV_Cannon",1,4,{"PB_Foundry1","PB_Foundry2"}},
}

function S5Veterans.CreateCatalog()
    local v=S5Veterans
    v.ByKey={}
    v.ByType={}
    for index,row in ipairs(v.Families) do
        local definition={Key=row[1],Index=index,Buildings={}}
        for rank=row[3],row[4] do
            local entityType=Entities[row[2]..rank]
            if entityType then v.ByType[entityType]=definition end
        end
        for _,name in ipairs(row[5]) do
            if Entities[name] then definition.Buildings[Entities[name]]=true end
        end
        v.ByKey[row[1]]=definition
    end
end

function S5Veterans.Definition(player,key)
    local v=S5Veterans
    if not v.ByKey or not player or player<1 or player>8 then return nil end
    if key=="archery" then
        local unitType=Logic.GetSettlerTypeByUpgradeCategory(UpgradeCategories.LeaderBow,player)
        return v.ByType[unitType]
    end
    return v.ByKey[key]
end

function S5Veterans.Level(player,key)
    local levels=S5Veterans.Levels[player]
    return levels and levels[key] or 0
end

function S5Veterans.Owned(id,owner,entityType)
    if type(id)~="number" or id<=0 then return false end
    local dead=Logic.IsEntityDestroyed(id)
    return dead~=1 and dead~=true and Logic.GetEntityType(id)==entityType and
        Logic.EntityGetPlayer(id)==owner and Logic.GetEntityHealth(id)>0
end

function S5Veterans.Building(player,id,definition)
    if not definition or not id or id<=0 then return false end
    local entityType=Logic.GetEntityType(id)
    return definition.Buildings[entityType] and S5Veterans.Owned(id,player,entityType) and
        Logic.IsConstructionComplete(id)==1
end

function S5Veterans.HasBuilding(player,definition)
    for entityType in pairs(definition.Buildings) do
        local count=Logic.GetNumberOfEntitiesOfTypeOfPlayer(player,entityType)
        if count>0 then
            local buildings={Logic.GetPlayerEntities(player,entityType,count)}
            for i=2,buildings[1]+1 do
                if S5Veterans.Building(player,buildings[i],definition) then return true end
            end
        end
    end
    return false
end

function S5Veterans.Available(player,definition,tier,building)
    local v=S5Veterans
    local cost=v.Prices[tier]
    if not cost or not v.Ready or not definition or v.Level(player,definition.Key)+1~=tier then return false end
    if building then
        if not v.Building(player,building,definition) then return false end
    elseif not v.HasBuilding(player,definition) then return false end
    if definition.Key=="bow" or definition.Key=="crossbow" then
        if v.Definition(player,"archery")~=definition then return false end
    end
    return S5PaladinSouls.Get(player)-(v.Reserved[player] or 0)>=cost
end

function S5Veterans.CommandID(player,index,tier)
    return 28600+((player-1)*table.getn(S5Veterans.Families)+index-1)*5+tier
end

function S5Veterans.Register(player,definition)
    local v=S5Veterans
    local tier=v.Level(player,definition.Key)+1
    if not v.Prices[tier] then return end
    local id=v.CommandID(player,definition.Index,tier)
    if not v.Commands[id] then
        v.Commands[id]={Player=player,Key=definition.Key,Tier=tier}
        Logic.AddTribute(player,id,0,0,"",ResourceType.Gold,0)
    end
    return id
end

function S5VeteransFulfill(player,id)
    local v=S5Veterans
    local command=v.Commands[id]
    if not command then
        if S5VeteransPreviousFulfill then return S5VeteransPreviousFulfill(player,id) end
        return 0
    end
    if command.Player~=player or v.Pending[id] or
        not v.Available(player,v.ByKey[command.Key],command.Tier) then return 0 end
    local cost=v.Prices[command.Tier]
    v.Pending[id]=player
    v.Reserved[player]=(v.Reserved[player] or 0)+cost
    return 1
end

function S5VeteransPaid()
    local v=S5Veterans
    local id=Event.GetTributeUniqueID()
    local command=v.Commands[id]
    if not command or v.Pending[id]~=command.Player then return false end
    local player,cost=command.Player,v.Prices[command.Tier]
    v.Pending[id]=nil
    v.Reserved[player]=(v.Reserved[player] or 0)-cost
    v.Commands[id]=nil
    local balance=S5PaladinSouls.Get(player)
    local definition=v.ByKey[command.Key]
    if v.Level(player,command.Key)+1==command.Tier and balance>=cost then
        v.Levels[player]=v.Levels[player] or {}
        S5PaladinSouls.Balance[player]=balance-cost
        v.Levels[player][command.Key]=command.Tier
    end
    v.Register(player,definition)
    return false
end

function S5Veterans.Click(key)
    local v=S5Veterans
    local player=GUI.GetPlayerID()
    local definition=v.Definition(player,key)
    local building=GUI.GetSelectedEntity()
    if not v.Building(player,building,definition) then return false end
    local tier=v.Level(player,definition.Key)+1
    local id=v.CommandID(player,definition.Index,tier)
    if not v.Commands[id] or not v.Available(player,definition,tier,building) then return false end
    GUI.PayTribute(player,id)
    return true
end

function S5Veterans.Update(widget,key)
    local v=S5Veterans
    local player=GUI.GetPlayerID()
    local definition=v.Definition(player,key)
    local building=GUI.GetSelectedEntity()
    local shown=v.Ready and v.Building(player,building,definition)
    XGUIEng.ShowWidget(widget.."_Container",shown and 1 or 0)
    if not shown then return end
    local bought=v.Level(player,definition.Key)
    local tier=math.min(bought+1,5)
    XGUIEng.DisableButton(widget,v.Available(player,definition,bought+1,building) and 0 or 1)
    local id=XGUIEng.GetWidgetID(widget)
    if XGUIEng.GetBaseWidgetUserVariable(id,0)~=tier then
        local texture="data\\graphics\\textures\\gui\\s5_veteran_"..tier..".png"
        for material=0,4 do XGUIEng.SetMaterialTexture(id,material,texture) end
        XGUIEng.SetBaseWidgetUserVariable(id,0,tier)
    end
end

function S5Veterans.Tooltip(key)
    local v=S5Veterans
    local player=GUI.GetPlayerID()
    local definition=v.Definition(player,key)
    if not definition then return end
    local label=S5PaladinLocale.Text
    local bought=v.Level(player,definition.Key)
    local tier=math.min(bought+1,5)
    local header=label("VETERAN").." "..v.Roman[tier].." @cr "..label("VETERAN_FAMILY_"..definition.Key)
    local detail=bought<5 and label("VETERAN_STARTS").." "..tier or label("VETERAN_MAX")
    local cost=bought<5 and tostring(v.Prices[tier]).." "..label("VETERAN_SOULS") or ""
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,header.." @cr "..detail)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,cost)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

function S5Veterans.PaidIdentity(building,unitType)
    local v=S5Veterans
    if not v.Ready then return nil end
    local definition=v.ByType[unitType]
    if not definition or not building or building<=0 then return nil end
    local player=Logic.EntityGetPlayer(building)
    if not player or player<1 or player>8 or not v.Building(player,building,definition) then return nil end
    return definition,player
end

-- Snapshot the branch in the authoritative paid event. The next simulation
-- turn applies the XP after stock recruitment has finished setting up its task.
function S5VeteransQueueGrant(id,unitType,player,tier)
    if tier>0 then
        S5Veterans.Grants[id]={Type=unitType,Player=player,Tier=tier,At=Logic.GetTimeMs()}
    end
end

function S5VeteransGrantTurn()
    local v=S5Veterans
    if not next(v.Grants) then return false end
    local now=Logic.GetTimeMs()
    for id,row in pairs(v.Grants) do
        if now>row.At then
            v.Grants[id]=nil
            if v.Owned(id,row.Player,row.Type) then
                S5NativeVeteranApplyFloor(id,row.Type,row.Player,row.Tier)
            end
        end
    end
    return false
end

function S5VeteranNativeLeaderHired(building,id,unitType)
    local v=S5Veterans
    local definition,player=v.PaidIdentity(building,unitType)
    if not definition or definition.Key=="cannon" or not v.Owned(id,player,unitType) then return end
    local tier=v.Level(player,definition.Key)
    S5VeteransQueueGrant(id,unitType,player,tier)
    if definition.Key=="paladin" then
        local now=Logic.GetTime()
        v.PaladinFills[id]={Player=player,Type=unitType,When=now+30,Deadline=now+155}
    end
end

function S5VeteranNativeCannonOrdered(building,unitType)
    local v=S5Veterans
    local definition,player=v.PaidIdentity(building,unitType)
    if not definition or definition.Key~="cannon" then return end
    v.Foundries[building]={Player=player,Type=unitType,Tier=v.Level(player,"cannon")}
end

function S5VeteranNativeCannonHired(building,id,unitType)
    local v=S5Veterans
    local order=v.Foundries[building]
    if not order then return end
    v.Foundries[building]=nil
    local definition,player=v.PaidIdentity(building,unitType)
    if not definition or definition.Key~="cannon" or order.Player~=player or order.Type~=unitType or
        not v.Owned(id,player,unitType) then return end
    S5VeteransQueueGrant(id,unitType,player,order.Tier)
end

function S5Veterans.CanRefill(player,id)
    if Logic.GetPlayerAttractionUsage(player)>=Logic.GetPlayerAttractionLimit(player) or
        Logic.GetAverageMotivation(player)<Logic.GetLogicPropertiesMotivationThresholdVCLock() then return false end
    local costs={}
    Logic.FillSoldierCostsTable(player,Logic.LeaderGetSoldierUpgradeCategory(id),costs)
    for _,name in ipairs({"Gold","Clay","Wood","Stone","Iron","Sulfur"}) do
        local refined=ResourceType[name]
        local required=costs[refined] or 0
        if required>0 then
            local amount=Logic.GetPlayersGlobalResource(player,refined)+
                Logic.GetPlayersGlobalResource(player,ResourceType[name.."Raw"])
            if amount<required then return false end
        end
    end
    return true
end

function S5VeteransRefill()
    local v=S5Veterans
    local now,localPlayer=Logic.GetTime(),GUI.GetPlayerID()
    for id,group in pairs(v.PaladinFills) do
        if not group.Deadline then
            group.When=now+30
            group.Deadline=now+155
        end
        if not v.Owned(id,group.Player,group.Type) or now>group.Deadline then
            v.PaladinFills[id]=nil
        elseif now>=group.When then
            local task=Logic.GetCurrentTaskList(id)
            local nearby=Logic.LeaderGetNearbyBarracks(id)
            if type(task)=="string" and not string.find(task,"^TL_TRAIN") and task~="TL_LEAVE_BARRACKS"
                and v.Building(group.Player,nearby,v.ByKey.paladin) then
                local capacity=Logic.LeaderGetMaxNumberOfSoldiers(id)
                local present=Logic.LeaderGetNumberOfSoldiers(id)
                if capacity<4 or capacity>16 or present<0 or present>=capacity then
                    v.PaladinFills[id]=nil
                elseif (group.Before==nil or present>group.Before) and v.CanRefill(group.Player,id) then
                    -- An issued purchase must attach a soldier before another
                    -- order is sent. The normal engine charges each request.
                    group.Before=present
                    group.When=now+1
                    if group.Player==localPlayer then GUI.BuySoldier(id) end
                end
            end
        end
    end
    return false
end

function S5VeteransPaladinCosts(player,rank)
    local leaders,soldiers={},{}
    Logic.FillLeaderCostsTable(player,UpgradeCategories.LeaderS5Paladin,leaders)
    Logic.FillSoldierCostsTable(player,UpgradeCategories.SoldierS5Paladin,soldiers)
    local cap=S5PaladinRecruit.capacity[rank]
    for resource,cost in pairs(soldiers) do
        if type(cost)=="number" then leaders[resource]=(leaders[resource] or 0)+cost*cap end
    end
    return leaders,cap
end

function S5VeteransBuyPaladins()
    local r=S5PaladinRecruit
    if not r.CanBuy() then r.Note("HIRE_UNAVAILABLE");return end
    local p=GUI.GetPlayerID()
    if Logic.GetAverageMotivation(p)<Logic.GetLogicPropertiesMotivationThresholdVCLock() then
        r.Note("MOTIVATION_LOW");return
    end
    local rank=r.Rank()
    local costs,cap=S5VeteransPaladinCosts(p,rank)
    local t=Entities["PU_S5PaladinLeader"..rank]
    local s=Entities["PU_S5PaladinSoldier"..rank]
    local places=Logic.GetAttractionLimitValueByEntityType(t)+cap*Logic.GetAttractionLimitValueByEntityType(s)
    if Logic.GetPlayerAttractionUsage(p)+places>Logic.GetPlayerAttractionLimit(p) then
        GUI.SendPopulationLimitReachedFeedbackEvent(p);return
    end
    if InterfaceTool_HasPlayerEnoughResources_Feedback(costs)==1 then
        GUI.BuyLeader(GUI.GetSelectedEntity(),UpgradeCategories.LeaderS5Paladin)
    end
end

function S5VeteransPaladinTooltip()
    local r=S5PaladinRecruit
    local rank=r.Rank()
    if not rank then return end
    local cost,cap=S5VeteransPaladinCosts(GUI.GetPlayerID(),rank)
    local label=S5PaladinLocale.Text
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(cost))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,label("HIRE_TOOLTIP")..r.roman[rank]..
        label("CAPACITY_TOOLTIP")..cap)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

function S5Veterans.Install()
    local v=S5Veterans
    v.Ready=false
    if not S5PaladinSouls or type(S5NativeVeteranApplyFloor)~="function" or
        type(S5VeteranNativeHireStatus)~="function" or S5VeteranNativeHireStatus()~="installed" then return false end
    v.CreateCatalog()
    v.Ready=true
    if (not S5ForestDiplomacyFulfill or GameCallback_FulfillTribute~=S5ForestDiplomacyFulfill) and
       GameCallback_FulfillTribute~=S5VeteransFulfill then
        S5VeteransPreviousFulfill=GameCallback_FulfillTribute
        GameCallback_FulfillTribute=S5VeteransFulfill
    end
    local enabled=v.PaidTrigger and Trigger.IsTriggerEnabled(v.PaidTrigger)
    if enabled~=1 and enabled~=true then
        v.PaidTrigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_TRIBUTE_PAID,"","S5VeteransPaid",1)
    end
    enabled=v.GrantTrigger and Trigger.IsTriggerEnabled(v.GrantTrigger)
    if enabled~=1 and enabled~=true then
        v.GrantTrigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_TURN,"","S5VeteransGrantTurn",1)
    end
    enabled=v.RefillTrigger and Trigger.IsTriggerEnabled(v.RefillTrigger)
    if enabled~=1 and enabled~=true then
        v.RefillTrigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_SECOND,"","S5VeteransRefill",1)
    end
    for player=1,8 do
        if Logic.PlayerGetGameState(player)==1 then
            for _,row in ipairs(v.Families) do v.Register(player,v.ByKey[row[1]]) end
        end
    end
    S5PaladinRecruit.Buy=S5VeteransBuyPaladins
    S5PaladinRecruit.BuyTooltip=S5VeteransPaladinTooltip
    return true
end

if oldVeteranFulfill and GameCallback_FulfillTribute==oldVeteranFulfill then
    GameCallback_FulfillTribute=S5VeteransFulfill
end

S5PaladinLocale.strings["VETERAN"]={utf8="\208\146\208\181\209\130\208\181\209\128\208\176\208\189",cp1251="\194\229\242\229\240\224\237"}
S5PaladinLocale.strings["VETERAN_STARTS"]={utf8="\208\151\208\178\209\145\208\183\208\180\032\208\190\208\191\209\139\209\130\208\176\032\208\191\209\128\208\184\032\208\189\208\176\208\185\208\188\208\181",cp1251="\199\226\184\231\228\032\238\239\251\242\224\032\239\240\232\032\237\224\233\236\229"}
S5PaladinLocale.strings["VETERAN_MAX"]={utf8="\208\152\208\183\209\131\209\135\208\181\208\189\208\176\032\208\178\209\139\209\129\209\136\208\176\209\143\032\209\129\209\130\209\131\208\191\208\181\208\189\209\140",cp1251="\200\231\243\247\229\237\224\032\226\251\241\248\224\255\032\241\242\243\239\229\237\252"}
S5PaladinLocale.strings["VETERAN_SOULS"]={utf8="\208\180\209\131\209\136",cp1251="\228\243\248"}
S5PaladinLocale.strings["VETERAN_FAMILY_sword"]={utf8="\208\156\208\181\209\135\208\189\208\184\208\186\208\184",cp1251="\204\229\247\237\232\234\232"}
S5PaladinLocale.strings["VETERAN_FAMILY_spear"]={utf8="\208\154\208\190\208\191\208\181\208\185\209\137\208\184\208\186\208\184",cp1251="\202\238\239\229\233\249\232\234\232"}
S5PaladinLocale.strings["VETERAN_FAMILY_bow"]={utf8="\208\155\209\131\209\135\208\189\208\184\208\186\208\184",cp1251="\203\243\247\237\232\234\232"}
S5PaladinLocale.strings["VETERAN_FAMILY_crossbow"]={utf8="\208\144\209\128\208\177\208\176\208\187\208\181\209\130\209\135\208\184\208\186\208\184",cp1251="\192\240\225\224\235\229\242\247\232\234\232"}
S5PaladinLocale.strings["VETERAN_FAMILY_rifle"]={utf8="\208\161\209\130\209\128\208\181\208\187\208\186\208\184",cp1251="\209\242\240\229\235\234\232"}
S5PaladinLocale.strings["VETERAN_FAMILY_cavalry_light"]={utf8="\208\155\209\145\208\179\208\186\208\176\209\143\032\208\186\208\190\208\189\208\189\208\184\209\134\208\176",cp1251="\203\184\227\234\224\255\032\234\238\237\237\232\246\224"}
S5PaladinLocale.strings["VETERAN_FAMILY_cavalry_heavy"]={utf8="\208\162\209\143\208\182\209\145\208\187\208\176\209\143\032\208\186\208\190\208\189\208\189\208\184\209\134\208\176",cp1251="\210\255\230\184\235\224\255\032\234\238\237\237\232\246\224"}
S5PaladinLocale.strings["VETERAN_FAMILY_paladin"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\209\139",cp1251="\207\224\235\224\228\232\237\251"}
S5PaladinLocale.strings["VETERAN_FAMILY_cannon"]={utf8="\208\159\209\131\209\136\208\186\208\184",cp1251="\207\243\248\234\232"}
