-- Per-building mine productivity uses native entity upgrade types and AmountToMine.
-- No resource-grant loop, raw memory access, per-entity Lua ledger or HP/gate writes.
S5MineProductivity = S5MineProductivity or {}
S5MineProductivity.Resources = {"Clay", "Stone", "Iron", "Sulfur"}

function S5MineProductivity.Info(_Type)
    if _Type == nil or _Type == 0 then return nil end
    for _, Resource in ipairs(S5MineProductivity.Resources) do
        for Tier = 1, 3 do
            if _Type == Entities["PB_" .. Resource .. "Mine" .. Tier] then
                return {Resource=Resource,Tier=Tier,Level=0,Amount=(Tier+3)*2,BaseName="PB_"..Resource.."Mine3"}
            end
        end
        for Level = 1, 5 do
            if _Type == Entities["PB_S5MineProd_" .. Resource .. "_" .. Level] then
                return {Resource=Resource,Tier=3,Level=Level,Amount=(6+2*Level)*2,BaseName="PB_"..Resource.."Mine3"}
            end
        end
    end
    return nil
end

function S5MineProductivity.PresentationName(_Type)
    local Info = S5MineProductivity.Info(_Type)
    if Info ~= nil and Info.Level > 0 then return Info.BaseName end
    return nil
end

function S5MineProductivity.UpdateStockUpgradeButtons(_Type, _Category, _Stem)
    local Info = S5MineProductivity.Info(_Type)
    if Info == nil or _Stem ~= "Upgrade_"..Info.Resource.."mine" then return false end
    if _Category ~= UpgradeCategories[Info.Resource.."Mine"] then return false end
    local First = 0
    local Second = 0
    if Info.Tier == 1 then First = 1 end
    if Info.Tier == 2 then Second = 1 end
    XGUIEng.ShowWidget(_Stem..1,First)
    XGUIEng.ShowWidget(_Stem..2,Second)
    return true
end

function S5MineProductivity.Selected()
    local ID = GUI.GetSelectedEntity()
    if ID == nil or ID <= 0 then return nil end
    if Logic.EntityGetPlayer(ID) ~= GUI.GetPlayerID() then return nil end
    local Info = S5MineProductivity.Info(Logic.GetEntityType(ID))
    if Info == nil then return nil end
    return ID, Info
end

function S5MineProductivity.Ready(_ID, _Info)
    if _Info == nil or _Info.Tier ~= 3 or _Info.Level >= 5 then return false end
    if S5Bastion == nil or not S5Bastion.HasMartialLaw(GUI.GetPlayerID()) then return false end
    if Logic.IsConstructionComplete(_ID) ~= 1 then return false end
    if InterfaceTool_IsBuildingDoingSomething(_ID) == true then return false end
    local Alarm = Logic.IsAlarmModeActive(_ID)
    if Alarm == true or Alarm == 1 then return false end
    return true
end

function S5MineProductivity.UpgradeCosts(_Type)
    local Info = S5MineProductivity.Info(_Type)
    if Info == nil or Info.Tier ~= 3 or Info.Level >= 5 then return nil end
    local Costs = {}
    local Reference = {}
    for _, Resource in pairs(ResourceType) do
        if type(Resource) == "number" then Costs[Resource]=0; Reference[Resource]=0 end
    end
    Logic.FillBuildingUpgradeCostsTable(_Type,Costs)
    Logic.FillBuildingUpgradeCostsTable(Entities["PB_"..Info.Resource.."Mine2"],Reference)
    local Positive = false
    for Resource, Amount in pairs(Costs) do
        if type(Amount) ~= "number" or Amount < 0 or Amount ~= (Reference[Resource] or 0) then return nil end
        if Amount > 0 then Positive = true end
    end
    for Resource, Amount in pairs(Reference) do
        if Amount ~= (Costs[Resource] or 0) then return nil end
    end
    if not Positive then return nil end
    return Costs
end

function S5MineProductivity.HasResources(_Costs)
    if _Costs == nil then return false end
    local Player = GUI.GetPlayerID()
    for _, Name in ipairs({"Gold","Clay","Wood","Stone","Iron","Sulfur"}) do
        local Resource = ResourceType[Name]
        local Need = _Costs[Resource] or 0
        if Need > 0 then
            local Total = Logic.GetPlayersGlobalResource(Player,Resource)
                        + Logic.GetPlayersGlobalResource(Player,ResourceType[Name.."Raw"])
            if Total < Need then return false end
        end
    end
    return true
end

function GUIUpdate_S5MineProductivity(_Resource)
    if S5GlobalProduction and S5GlobalProduction.Ready() then XGUIEng.ShowWidget("S5MineProductivity_".._Resource,0);return end
    local Widget = "S5MineProductivity_".._Resource
    local ID, Info = S5MineProductivity.Selected()
    if ID == nil or Info.Resource ~= _Resource or Info.Level >= 5 then
        XGUIEng.ShowWidget(Widget,0)
        return
    end
    XGUIEng.ShowWidget(Widget,1)
    local Disabled = 1
    if S5MineProductivity.Ready(ID,Info) and S5MineProductivity.HasResources(S5MineProductivity.UpgradeCosts(Logic.GetEntityType(ID))) then Disabled=0 end
    XGUIEng.DisableButton(Widget,Disabled)
    XGUIEng.HighLightButton(Widget,0)
end

function GUIAction_S5MineProductivity()
    if S5GlobalProduction and S5GlobalProduction.Ready() then return end
    local ID, Info = S5MineProductivity.Selected()
    if ID == nil or not S5MineProductivity.Ready(ID,Info) then return end
    -- Match this mine's native II-to-III price before invoking the stock transaction.
    local Costs = S5MineProductivity.UpgradeCosts(Logic.GetEntityType(ID))
    if Costs == nil then return end
    if not S5MineProductivity.HasResources(Costs) then
        InterfaceTool_HasPlayerEnoughResources_Feedback(Costs)
        return
    end
    -- The stock transaction validates/charges the selected building's own native upgrade.
    GUIAction_UpgradeSelectedBuilding()
end

function GUITooltip_S5MineProductivity()
    local ID, Info = S5MineProductivity.Selected()
    if ID == nil then return end
    local Title = XGUIEng.GetStringTableText("MenuBuildingGeneric/S5MP_Title")
    local Level = XGUIEng.GetStringTableText("MenuBuildingGeneric/S5MP_Level")
    local Text = "@color:180,180,180,255 "..Title.." @cr @color:255,255,255,255 "
    Text = Text .. Level .. " " .. Info.Level .. "/5 @cr "
    if Info.Tier < 3 then
        Text = Text .. XGUIEng.GetStringTableText("MenuBuildingGeneric/S5MP_RequiresIII")
    elseif not S5Bastion.HasMartialLaw(GUI.GetPlayerID()) then
        Text = Text .. XGUIEng.GetStringTableText("MenuBuildingGeneric/S5MP_RequiresMartialLaw")
    elseif Info.Level >= 5 then
        Text = Text .. XGUIEng.GetStringTableText("MenuBuildingGeneric/S5MP_Max")
    else
        Text = Text .. XGUIEng.GetStringTableText("MenuBuildingGeneric/S5MP_Description")
    end
    local Costs = {}
    for _, Resource in pairs(ResourceType) do
        if type(Resource) == "number" then Costs[Resource]=0 end
    end
    if Info.Tier == 3 and Info.Level < 5 then
        local UpgradeCosts = S5MineProductivity.UpgradeCosts(Logic.GetEntityType(ID))
        if UpgradeCosts ~= nil then Costs = UpgradeCosts end
    else
        Costs[ResourceType.Gold]=0
    end
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,Text)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(Costs))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut," ")
end
