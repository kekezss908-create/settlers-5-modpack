S5GlobalProductionUI = S5GlobalProductionUI or {}
local ui=S5GlobalProductionUI
local tab="S5GlobalProduction_Tab"
local panel="S5GlobalProduction_Menu"
local names={
    Alchemist="Алхимическая лаборатория", Bank="Банк", Blacksmith="Кузница",
    Brickworks="Кирпичный завод", Sawmill="Лесопилка",
    StoneMason="Каменотёсная мастерская", Mines="Все виды шахт"
}

local function tooltip(title, costs)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,title)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,costs)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

function ui.UpdateTab()
    local ready=S5GlobalProduction.Ready()
    XGUIEng.ShowWidget(tab,ready and 1 or 0)
    if not ready then XGUIEng.ShowWidget(panel,0) end
end

function ui.Open()
    if not S5GlobalProduction.Ready() then return false end
    XGUIEng.ShowAllSubWidgets(gvGUI_WidgetID.SerfMenus,0)
    XGUIEng.UnHighLightGroup(gvGUI_WidgetID.InGame,"BuildingMenuGroup")
    XGUIEng.ShowWidget(panel,1)
    XGUIEng.HighLightButton(tab,1)
    XGUIEng.DoManualButtonUpdate(gvGUI_WidgetID.InGame)
    return true
end

function ui.Update(family)
    local player=GUI.GetPlayerID()
    local nextLevel=S5ProductionPurchases.Level(player,family)+1
    local enabled=S5GlobalProduction.Quote(player,family,nextLevel)
    XGUIEng.DisableButton("S5GlobalProduction_"..family,enabled and 0 or 1)
end

function ui.Click(family)
    return S5GlobalProduction.Request(family)
end

function ui.TabTooltip()
    tooltip("Улучшения производства @cr После «Военного положения»","")
end

function ui.Tooltip(family)
    local level=S5ProductionPurchases.Level(GUI.GetPlayerID(),family)
    local step=S5ProductionCatalog[family][level+1]
    local name=names[family].." @cr Эффективность "..level.."/5"
    if not step then
        tooltip(name.." @cr Достигнут максимальный уровень","")
        return
    end
    local cost={}
    for _, resource in ipairs({"Gold","Wood","Silver","Clay","Stone","Iron","Sulfur"}) do
        cost[ResourceType[resource]]=0
    end
    for _, row in ipairs(step.Cost) do cost[ResourceType[row[1]]]=row[2] end
    local detail="Уровень "..(level+1).." применяется ко всем подходящим зданиям"
    if not S5Bastion.HasMartialLaw(GUI.GetPlayerID()) then
        detail=detail.." @cr Требуется «Военное положение»"
    end
    tooltip(name.." @cr "..detail,InterfaceTool_CreateCostString(cost))
end

function ui.SelectedName(entity, typeName)
    if not S5GlobalProduction.Ready() or not entity or entity<=0 then return nil end
    if Logic.IsConstructionComplete(entity)~=1 then return nil end
    local row=S5ProductionTypes[typeName]
    if not row then return nil end
    local level=S5ProductionPurchases.EffectiveLevel(Logic.EntityGetPlayer(entity),typeName)
    if not level or level<=row[2] then return nil end
    local alias=typeName
    local info=Logic.GetEntityType(entity)
    if row[1]=="Mines" then
        alias=S5MineProductivity.PresentationName(info) or typeName
    else
        alias=S5ProductionEfficiency.PresentationName(info) or typeName
    end
    return XGUIEng.GetStringTableText("names/"..alias).." — Эффективность "..level.."/5"
end
