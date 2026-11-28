-- Bastion IV UI/economic rules. Native building/research transactions retain payment.
S5Bastion = S5Bastion or {}
S5Bastion.TaxState = S5Bastion.TaxState or {}
function S5Bastion.IsType(t)
 return Entities.PB_S5Bastion4 ~= nil and t == Entities.PB_S5Bastion4
end
function S5Bastion.Selected()
 local id=GUI.GetSelectedEntity()
 if id==nil or id<=0 or not S5Bastion.IsType(Logic.GetEntityType(id)) then return nil end
 if Logic.EntityGetPlayer(id)~=GUI.GetPlayerID() or Logic.IsConstructionComplete(id)~=1 then return nil end
 return id
end
function S5Bastion.Has(player)
 if Entities.PB_S5Bastion4==nil then return false end
 local ids={Logic.GetPlayerEntities(player,Entities.PB_S5Bastion4,48)}
 for i=2,(ids[1] or 0)+1 do
  local id=ids[i]
  if id~=nil and Logic.EntityGetPlayer(id)==player and Logic.GetEntityType(id)==Entities.PB_S5Bastion4 and Logic.IsConstructionComplete(id)==1 then return true end
 end
 return false
end
function S5Bastion.HasMartialLaw(player)
 return Technologies.T_S5MartialLaw~=nil and Logic.GetTechnologyState(player,Technologies.T_S5MartialLaw)==4
end
function S5Bastion.PresentationName(t)
 if S5Bastion.IsType(t) then return "PB_Headquarters3" end
 return nil
end
function S5Bastion.UpdateStockUpgradeButtons(t,category,stem)
 if category~=UpgradeCategories.Headquarters or stem~="Upgrade_Headquarter" then return false end
 local tier=0
 for i=1,3 do if t==Entities["PB_Headquarters"..i] then tier=i end end
 if S5Bastion.IsType(t) then tier=4 end
 if tier==0 then return false end
 for i=1,3 do local show=0;if tier==i then show=1 end;XGUIEng.ShowWidget(stem..i,show)end
 return true
end
function S5Bastion.RecruitUpdate(rank)
 local widget=rank and "Upgrade_S5Paladin" or "Buy_S5Paladin"
 if S5Bastion.Selected()==nil or S5PaladinRecruit==nil or not S5PaladinRecruit.enabled then
  XGUIEng.ShowWidget(widget,0);XGUIEng.DisableButton(widget,1);return
 end
 if rank then S5PaladinRecruit.UpgradeUpdate() else S5PaladinRecruit.BuyUpdate() end
end
function S5Bastion.MartialUpdate()
 local id=S5Bastion.Selected()
 local valid=id~=nil and type(Technologies.T_S5MartialLaw)=="number"
 local done=valid and Logic.GetTechnologyState(GUI.GetPlayerID(),Technologies.T_S5MartialLaw)==4
 XGUIEng.ShowWidget("Research_S5MartialLaw",valid and not done and 1 or 0)
 XGUIEng.ShowWidget("Research_S5MartialLaw_Done",done and 1 or 0)
 XGUIEng.DisableButton("Research_S5MartialLaw_Done",1)
 XGUIEng.HighLightButton("Research_S5MartialLaw_Done",done and 1 or 0)
 if not valid or done then XGUIEng.DisableButton("Research_S5MartialLaw",1);return end
 GUIUpdate_TechnologyButtons("Research_S5MartialLaw",Technologies.T_S5MartialLaw,Entities.PB_S5Bastion4)
end
function S5Bastion.MartialDoneTooltip()
 GUITooltip_Generic("MenuHeadquarter/S5B_MartialLawDone")
end
function S5Bastion.ResearchMartialLaw()
 if type(Technologies.T_S5MartialLaw)~="number" then return end
 local id=S5Bastion.Selected()
 if id==nil or InterfaceTool_IsBuildingDoingSomething(id)==true then return end
 local alarm=Logic.IsAlarmModeActive(id);if alarm==true or alarm==1 then return end
 if Logic.GetTechnologyState(GUI.GetPlayerID(),Technologies.T_S5MartialLaw)~=2 then return end
 GUIAction_ReserachTechnology(Technologies.T_S5MartialLaw)
end
function S5Bastion.MartialTooltip()
 if type(Technologies.T_S5MartialLaw)~="number" then GUITooltip_Generic("MenuHeadquarter/S5B_MartialLaw");return end
 GUITooltip_ResearchTechnologies(Technologies.T_S5MartialLaw,"MenuHeadquarter/S5B_MartialLaw","")
end
function S5Bastion.UpdateWatch()
 local player=GUI.GetPlayerID()
 if player==nil or player<=0 then return end
 local now=Logic.GetTime()
 if S5Bastion.LastWatch==now and S5Bastion.LastPlayer==player then return end
 S5Bastion.LastWatch=now;S5Bastion.LastPlayer=player
 local has=S5Bastion.HasMartialLaw(player)
 -- Technology state is initialized for every player by the global new-game
 -- callback. Its native XML building condition controls research availability.
 -- GUI updates send only the ordinary synchronized tax command.
 -- Per-player private native tax mode; no tax/motivation modifier for other players.
 if S5Bastion.UpdateTaxMode~=nil then S5Bastion.UpdateTaxMode(player,has) end
end

-- Native sixth mode was measured in the real game: income20; original modes untouched.
function S5Bastion.UpdateTaxMode(player,has)
 local level=Logic.GetTaxLevel(player);local saved=S5Bastion.TaxState[player]
 if has then
  if saved==nil then saved={Previous=level<=4 and level or 2};S5Bastion.TaxState[player]=saved end
  if level~=5 then GUI.SetTaxLevel(5) end
 elseif level==5 then
  GUI.SetTaxLevel(saved~=nil and saved.Previous or 2)
  S5Bastion.TaxState[player]=nil
 elseif saved~=nil then S5Bastion.TaxState[player]=nil end
end
function S5Bastion.ChangeTaxes(level)
 local player=GUI.GetPlayerID()
 if S5Bastion.HasMartialLaw(player) then GUI.SetTaxLevel(5) else GUI.SetTaxLevel(level) end
end
function S5Bastion.UpdateTaxPanel()
 local id=GUI.GetSelectedEntity()
 local show=id~=nil and id>0 and Logic.EntityGetPlayer(id)==GUI.GetPlayerID() and Logic.IsConstructionComplete(id)==1
 if show then
  local kind=Logic.GetEntityType(id)
  show=kind==Entities.PB_Headquarters1 or kind==Entities.PB_Headquarters2 or kind==Entities.PB_Headquarters3 or S5Bastion.IsType(kind)
 end
 XGUIEng.ShowWidget("HQTaxes",show and 1 or 0)
 if show then S5Bastion.UpdateTaxes() end
end
function S5Bastion.UpdateTaxes()
 local player=GUI.GetPlayerID();local level=Logic.GetTaxLevel(player)
 local special=S5Bastion.HasMartialLaw(player) or level==5
 XGUIEng.UnHighLightGroup(gvGUI_WidgetID.InGame,"taxesgroup")
 for i=0,4 do
  XGUIEng.ShowWidget(gvGUI_WidgetID.TaxesButtons[i],(not special or i==4) and 1 or 0)
  XGUIEng.HighLightButton(gvGUI_WidgetID.TaxesButtons[i],(special and i==4 or not special and i==level) and 1 or 0)
 end
end
function S5Bastion.TaxTooltip()
 if S5Bastion.HasMartialLaw(GUI.GetPlayerID()) then GUITooltip_Generic("MenuHeadquarter/S5B_Tax")
 else GUITooltip_Generic("MenuHeadquarter/SetVeryHighTaxes") end
end

function S5Bastion.UpgradeUpdate()
 local id=GUI.GetSelectedEntity();local ready=id~=nil and id>0
 ready=ready and type(Entities.PB_S5Bastion4)=="number" and type(Technologies.T_S5MartialLaw)=="number"
 if ready then ready=Logic.GetEntityType(id)==Entities.PB_Headquarters3 and Logic.EntityGetPlayer(id)==GUI.GetPlayerID() and Logic.IsConstructionComplete(id)==1 end
 if ready then
  local alarm=Logic.IsAlarmModeActive(id)
  ready=InterfaceTool_IsBuildingDoingSomething(id)~=true and alarm~=true and alarm~=1
 end
 XGUIEng.DisableButton("Upgrade_Headquarter3",ready and 0 or 1)
end
function S5Bastion.UpgradeAction()
 if type(Entities.PB_S5Bastion4)~="number" or type(Technologies.T_S5MartialLaw)~="number" then return end
 local id=GUI.GetSelectedEntity()
 if id==nil or id<=0 or Logic.GetEntityType(id)~=Entities.PB_Headquarters3 or Logic.EntityGetPlayer(id)~=GUI.GetPlayerID() or Logic.IsConstructionComplete(id)~=1 then return end
 if InterfaceTool_IsBuildingDoingSomething(id)==true then return end
 local alarm=Logic.IsAlarmModeActive(id);if alarm==true or alarm==1 then return end
 GUIAction_UpgradeSelectedBuilding()
end
