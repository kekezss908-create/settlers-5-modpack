-- Individual factory efficiency is encoded in native upgrade type, saved by the engine.
S5ProductionEfficiency = S5ProductionEfficiency or {}
S5ProductionEfficiency.Families={
 {Key="Blacksmith",Tier=3,Resource="Iron",Stem="Blacksmith"},
 {Key="Sawmill",Tier=2,Resource="Wood",Stem="Sawmill"},
 {Key="Alchemist",Tier=2,Resource="Sulfur",Stem="Alchemist"},
 {Key="Brickworks",Tier=2,Resource="Clay",Stem="Brickworks"},
 {Key="StoneMason",Tier=2,Resource="Stone",Stem="Stonemason"},
 {Key="Bank",Tier=2,Resource="Gold",Stem="Bank"}
}
function S5ProductionEfficiency.Info(t)
 if t==nil or t==0 then return nil end
 for _,family in ipairs(S5ProductionEfficiency.Families)do
  for tier=1,family.Tier do
   if t==Entities["PB_"..family.Key..tier]then return {Family=family,Tier=tier,Level=0,BaseName="PB_"..family.Key..family.Tier}end
  end
  for level=1,5 do
   if t==Entities["PB_S5Prod_"..family.Key.."_"..level]then return {Family=family,Tier=family.Tier,Level=level,BaseName="PB_"..family.Key..family.Tier}end
  end
 end
 return nil
end
function S5ProductionEfficiency.PresentationName(t)
 local info=S5ProductionEfficiency.Info(t)
 if info~=nil and info.Level>0 then return info.BaseName end
 return nil
end
function S5ProductionEfficiency.UpdateStockUpgradeButtons(t,category,stem)
 local info=S5ProductionEfficiency.Info(t)
 if info==nil or category~=UpgradeCategories[info.Family.Key] or stem~="Upgrade_"..info.Family.Stem then return false end
 for i=1,info.Family.Tier-1 do local show=0;if info.Level==0 and info.Tier==i then show=1 end;XGUIEng.ShowWidget(stem..i,show)end
 return true
end
function S5ProductionEfficiency.Selected()
 local id=GUI.GetSelectedEntity()
 if id==nil or id<=0 or Logic.EntityGetPlayer(id)~=GUI.GetPlayerID()then return nil end
 local info=S5ProductionEfficiency.Info(Logic.GetEntityType(id))
 if info==nil then return nil end
 return id,info
end
function S5ProductionEfficiency.Ready(id,info)
 if info==nil or info.Tier~=info.Family.Tier or info.Level>=5 then return false end
 if not S5Bastion.HasMartialLaw(GUI.GetPlayerID()) or Logic.IsConstructionComplete(id)~=1 then return false end
 if InterfaceTool_IsBuildingDoingSomething(id)==true then return false end
 local alarm=Logic.IsAlarmModeActive(id);if alarm==true or alarm==1 then return false end
 return true
end
function S5ProductionEfficiency.Costs(t)
 local info=S5ProductionEfficiency.Info(t)
 if info==nil or info.Tier~=info.Family.Tier or info.Level>=5 then return nil end
 local costs={};local ref={}
 for _,r in pairs(ResourceType)do if type(r)=="number" then costs[r]=0;ref[r]=0 end end
 Logic.FillBuildingUpgradeCostsTable(t,costs)
 Logic.FillBuildingUpgradeCostsTable(Entities["PB_"..info.Family.Key..(info.Family.Tier-1)],ref)
 local positive=false
 for r,n in pairs(costs)do if type(n)~="number" or n<0 or n~=(ref[r] or 0)then return nil end;if n>0 then positive=true end end
 for r,n in pairs(ref)do if n~=(costs[r] or 0)then return nil end end
 if not positive then return nil end
 return costs
end
function GUIUpdate_S5ProductionEfficiency(key)
 if S5GlobalProduction and S5GlobalProduction.Ready() then XGUIEng.ShowWidget("S5ProductionEfficiency_"..key,0);return end
 local widget="S5ProductionEfficiency_"..key
 local id,info=S5ProductionEfficiency.Selected()
 if id==nil or info.Family.Key~=key or info.Level>=5 then XGUIEng.ShowWidget(widget,0);return end
 XGUIEng.ShowWidget(widget,1)
 local disabled=1
 if S5ProductionEfficiency.Ready(id,info) and S5MineProductivity.HasResources(S5ProductionEfficiency.Costs(Logic.GetEntityType(id)))then disabled=0 end
 XGUIEng.DisableButton(widget,disabled);XGUIEng.HighLightButton(widget,0)
end
function GUIAction_S5ProductionEfficiency()
    if S5GlobalProduction and S5GlobalProduction.Ready() then return end
 local id,info=S5ProductionEfficiency.Selected()
 if id==nil or not S5ProductionEfficiency.Ready(id,info)then return end
 local costs=S5ProductionEfficiency.Costs(Logic.GetEntityType(id));if costs==nil then return end
 if not S5MineProductivity.HasResources(costs)then InterfaceTool_HasPlayerEnoughResources_Feedback(costs);return end
 GUIAction_UpgradeSelectedBuilding()
end
function GUITooltip_S5ProductionEfficiency()
 local id,info=S5ProductionEfficiency.Selected();if id==nil then return end
 local text=XGUIEng.GetStringTableText("MenuBuildingGeneric/S5PE_Title").." @cr "..info.Level.."/5 @cr "
 if info.Tier<info.Family.Tier then text=text..XGUIEng.GetStringTableText("MenuBuildingGeneric/S5PE_RequiresMax")
 elseif not S5Bastion.HasMartialLaw(GUI.GetPlayerID())then text=text..XGUIEng.GetStringTableText("MenuBuildingGeneric/S5MP_RequiresMartialLaw")
 elseif info.Level>=5 then text=text..XGUIEng.GetStringTableText("MenuBuildingGeneric/S5MP_Max")
 else text=text..XGUIEng.GetStringTableText("MenuBuildingGeneric/S5PE_Description")end
 local costs=S5ProductionEfficiency.Costs(Logic.GetEntityType(id)) or {}
 for _,r in pairs(ResourceType)do if type(r)=="number" and costs[r]==nil then costs[r]=0 end end
 XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,text)
 XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(costs))
 XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut," ")
end
