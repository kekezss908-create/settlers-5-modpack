S5RepeatRecruitment = S5RepeatRecruitment or {Requests={}}
local recruit = S5RepeatRecruitment

function recruit.Active(id,command)
    local row=recruit.Requests[id]
    if row then
        for _,enabled in ipairs(row.Commands) do
            if enabled==command then return true end
        end
    end
    return false
end

function recruit.Toggle(world,player,id,command)
    local requests=recruit.Requests
    local owner,kind=world.Identity(id)
    if owner~=player or not kind then return false end
    local row=requests[id]
    if not row or row.Owner~=owner or row.Type~=kind then
        row={Owner=owner,Type=kind,Commands={}}
        requests[id]=row
    end
    for i,enabled in ipairs(row.Commands) do
        if enabled==command then
            table.remove(row.Commands,i)
            if table.getn(row.Commands)==0 then requests[id]=nil end
            return false
        end
    end
    table.insert(row.Commands,command)
    return true
end

function recruit.Tick(world,player)
    local requests=recruit.Requests
    local ids={}
    for id in pairs(requests) do table.insert(ids,id) end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local row=requests[id]
        local owner,kind=world.Identity(id)
        if owner~=row.Owner or kind~=row.Type then
            requests[id]=nil
        elseif player==owner then
            for i,command in ipairs(row.Commands) do
                local quantity=world.CanOrder(id,command)
                if quantity then
                    world.Order(id,command,quantity)
                    table.remove(row.Commands,i)
                    table.insert(row.Commands,command)
                    break
                end
            end
        end
    end
end

S5RepeatRecruitmentGame = {}
local game = S5RepeatRecruitmentGame
game.Commands = {
    soldier = {Widget="Buy_Soldier_Button"},
    sword = {Widget="Buy_LeaderSword", Category="LeaderSword", Building="Barracks", Tech="MU_LeaderSword"},
    spear = {Widget="Buy_LeaderSpear", Category="LeaderPoleArm", Building="Barracks", Tech="MU_LeaderSpear"},
    bow = {Widget="Buy_LeaderBow", Category="LeaderBow", Building="Archery", Tech="MU_LeaderBow"},
    rifle = {Widget="Buy_LeaderRifle", Category="LeaderRifle", Building="Archery", Tech="MU_LeaderRifle"},
    cavalry = {Widget="Buy_LeaderCavalryLight", Category="LeaderCavalry", Building="Stable", Tech="MU_LeaderLightCavalry"},
    heavyCavalry = {Widget="Buy_LeaderCavalryHeavy", Category="LeaderHeavyCavalry", Building="Stable", Tech="MU_LeaderHeavyCavalry"},
    paladin = {Widget="Buy_S5Paladin", Category="LeaderS5Paladin"},
    cannon1 = {Widget="Buy_Cannon1", Category="Cannon1", Building="Foundry", Cannon="PV_Cannon1", Tech="MU_Cannon1"},
    cannon2 = {Widget="Buy_Cannon2", Category="Cannon2", Building="Foundry", Cannon="PV_Cannon2", Tech="MU_Cannon2"},
    cannon3 = {Widget="Buy_Cannon3", Category="Cannon3", Building="Foundry", Cannon="PV_Cannon3", Tech="MU_Cannon3", Advanced=true},
    cannon4 = {Widget="Buy_Cannon4", Category="Cannon4", Building="Foundry", Cannon="PV_Cannon4", Tech="MU_Cannon4", Advanced=true},
}
local resources = {"Gold", "Clay", "Wood", "Stone", "Iron", "Sulfur", "Silver"}
local rankTech = {
    PU_LeaderSword2="MU_LeaderSword2", PU_LeaderSword3="MU_LeaderSword3", PU_LeaderSword4="MU_LeaderSword4",
    PU_LeaderPoleArm2="MU_LeaderSpear2", PU_LeaderPoleArm3="MU_LeaderSpear3", PU_LeaderPoleArm4="MU_LeaderSpear4",
    PU_LeaderBow3="MU_LeaderBow3", PU_LeaderBow4="MU_LeaderBow3",
}

function game.Identity(id)
    if type(id)~="number" or id<=0 then return end
    local dead=Logic.IsEntityDestroyed(id)
    if dead~=0 and dead~=false then return end
    local kind=Logic.GetEntityType(id)
    if kind and kind~=0 then return Logic.EntityGetPlayer(id),kind end
end

local function affordableQuantity(player,cost,limit)
    for _,name in ipairs(resources) do
        local id,raw=ResourceType[name],ResourceType[name.."Raw"]
        local needed=id and cost[id] or 0
        if needed>0 then
            local total=Logic.GetPlayersGlobalResource(player,id)
            if raw then total=total+Logic.GetPlayersGlobalResource(player,raw) end
            limit=math.min(limit,math.floor(total/needed))
        end
    end
    if limit>0 then return limit end
    return false
end

function game.CanOrder(id,key)
    local cmd=game.Commands[key]
    if not cmd then return false end
    local owner,typ=game.Identity(id)
    if not owner or owner~=GUI.GetPlayerID() then return false end
    local free=Logic.GetPlayerAttractionLimit(owner)-Logic.GetPlayerAttractionUsage(owner)
    if free<=0 or Logic.GetAverageMotivation(owner)<Logic.GetLogicPropertiesMotivationThresholdVCLock() then return false end

    local quantity,costs=1,{}
    if key=="soldier" then
        if Logic.IsLeader(id)~=1 or Logic.IsEntityInCategory(id,EntityCategories.Cannon)==1 or
            Logic.LeaderGetNumberOfSoldiers(id)>=Logic.LeaderGetMaxNumberOfSoldiers(id) then return false end
        local barracks=Logic.LeaderGetNearbyBarracks(id)
        if barracks==0 or Logic.IsConstructionComplete(barracks)~=1 then return false end
        local category=Logic.LeaderGetSoldierUpgradeCategory(id)
        if not category or category==0 then return false end
        Logic.FillSoldierCostsTable(owner,category,costs)
    else
        if Logic.IsConstructionComplete(id)~=1 or InterfaceTool_IsBuildingDoingSomething(id)==true then return false end
        local category=UpgradeCategories[cmd.Category]
        if not category then return false end
        local tech,unit
        if key=="paladin" then
            local recruit=S5PaladinRecruit
            if not recruit or not recruit.enabled or not recruit.IsBarracks(id) then return false end
            tech=recruit.militaryTech[recruit.Rank()]
        else
            if Logic.GetUpgradeCategoryByBuildingType(typ)~=UpgradeCategories[cmd.Building] or
                (cmd.Advanced and typ~=Entities.PB_Foundry2) then return false end
            local techName=cmd.Tech
            if cmd.Cannon then
                unit=Entities[cmd.Cannon]
            else
                unit=Logic.GetSettlerTypeByUpgradeCategory(category,owner)
                for name,override in pairs(rankTech) do
                    if Entities[name]==unit then techName=override; break end
                end
            end
            tech=Technologies[techName]
        end
        if not tech then return false end
        local techState=Logic.GetTechnologyState(owner,tech)
        if techState~=2 and techState~=4 then return false end
        if not cmd.Cannon and Logic.GetLeaderTrainingAtBuilding(id)~=0 then return false end
        if cmd.Cannon then
            Logic.FillSoldierCostsTable(owner,category,costs)
        else
            unit=unit or Logic.GetSettlerTypeByUpgradeCategory(category,owner)
            if not unit or unit==0 then return false end
            local population=Logic.GetAttractionLimitValueByEntityType(unit)
            if type(population)~="number" then return false end
            quantity=3
            if population>0 then quantity=math.min(quantity,math.floor(free/population)) end
            Logic.FillLeaderCostsTable(owner,category,costs)
        end
    end
    return affordableQuantity(owner,costs,quantity)
end

function game.Order(id,key,quantity)
    local cmd=game.Commands[key]
    if key=="soldier" then
        GUI.BuySoldier(id)
    elseif cmd.Cannon then
        GUI.BuyCannon(id,Entities[cmd.Cannon])
    else
        for n=1,quantity do
            GUI.BuyLeader(id,UpgradeCategories[cmd.Category])
        end
    end
end

S5RepeatRecruitmentUI = {Buttons={}, ByID={}}
local ui = S5RepeatRecruitmentUI
local repeatHire = S5RepeatRecruitment
local game = S5RepeatRecruitmentGame
local arrowPath = "data\\graphics\\textures\\GUI\\S5RepeatHire"

local function rows(key)
    if key~="multi" then
        local id=GUI.GetSelectedEntity()
        if game.Identity(id)==GUI.GetPlayerID() then return {id} end
        return {}
    end
    local result={}
    for _,id in ipairs({GUI.GetSelectedEntities()}) do
        if game.Identity(id)==GUI.GetPlayerID() and Logic.IsLeader(id)==1 and
            Logic.IsEntityInCategory(id,EntityCategories.Cannon)~=1 and
            Logic.LeaderGetMaxNumberOfSoldiers(id)>1 then table.insert(result,id) end
    end
    return result
end

local function isActive(ids,key)
    if table.getn(ids)==0 then return false end
    for _,id in ipairs(ids) do
        if not repeatHire.Active(id,key) then return false end
    end
    return true
end

function ui.Initialize()
    if not S5NativeRepeatSetWidgets or not S5NativeRepeatPop then return false end
    local names={}
    for key in pairs(game.Commands) do table.insert(names,key) end
    table.sort(names)
    table.insert(names,"multi")
    local ids,buttons,byID={},{},{}
    for _,key in ipairs(names) do
        local name=key=="multi" and "MultiSelectionRefillAllButton" or game.Commands[key].Widget
        local id,overlay=XGUIEng.GetWidgetID(name),XGUIEng.GetWidgetID("S5Repeat_"..name)
        if id and id>0 and overlay and overlay>0 then
            local row={Key=key, ID=id, Overlay=overlay}
            if key=="paladin" then ui.Paladin=row end
            table.insert(ids,id)
            table.insert(buttons,row)
            byID[id]=row
        end
    end
    if table.getn(ids)==0 or not S5NativeRepeatSetWidgets(unpack(ids)) then return false end
    ui.Buttons,ui.ByID=buttons,byID
    return true
end

function ui.Handle(id)
    local button=ui.ByID[id]
    if not button or XGUIEng.IsWidgetShown(button.ID)~=1 then return end
    local ids=rows(button.Key)
    local key=button.Key=="multi" and "soldier" or button.Key
    local enable=not isActive(ids,key)
    for _,entity in ipairs(ids) do
        if repeatHire.Active(entity,key)~=enable then
            repeatHire.Toggle(game,GUI.GetPlayerID(),entity,key)
        end
    end
end

function ui.Update()
    if S5CannonCancellationUI then
        S5CannonCancellationUI.Disarm()
        S5CannonCancellationUI.Refresh()
    end
    if not ui.Initialized then
        ui.Initialized=ui.Initialize()
        if not ui.Initialized then return end
    end
    local event=S5NativeRepeatPop()
    while event do
        ui.Handle(event)
        event=S5NativeRepeatPop()
    end
    local now=math.floor(Logic.GetTime())
    if now~=ui.LastTick then
        ui.LastTick=now
        repeatHire.Tick(game,GUI.GetPlayerID())
    end

    local frame=ui.AnimationFrame()
    for _,button in ipairs(ui.Buttons) do ui.Refresh(button,frame) end
end

function ui.AnimationFrame()
    return math.mod(math.floor(XGUIEng.GetSystemTime()*12),12)+1
end

function ui.Refresh(button,frame)
    local active=false
    if XGUIEng.IsWidgetShown(button.ID)==1 then
        local key=button.Key=="multi" and "soldier" or button.Key
        if key~="paladin" or (S5Bastion and S5Bastion.Selected()) then
            active=isActive(rows(button.Key),key)
        end
    end
    if active~=button.Active then
        XGUIEng.HighLightButton(button.ID,active and 1 or 0)
        XGUIEng.ShowWidget(button.Overlay,active and 1 or 0)
        button.Active=active
    end
    if active and frame~=button.Frame then
        XGUIEng.SetMaterialTexture(button.Overlay,1,arrowPath..frame..".png")
        button.Frame=frame
    end
end

function ui.RefreshPaladin()
    if ui.Initialized and ui.Paladin then ui.Refresh(ui.Paladin,ui.AnimationFrame()) end
end

function ui.Reset()
    repeatHire.Requests={}
    ui.Initialized=nil
    ui.LastTick=nil
    if S5NativeRepeatSetWidgets then S5NativeRepeatSetWidgets() end
end
