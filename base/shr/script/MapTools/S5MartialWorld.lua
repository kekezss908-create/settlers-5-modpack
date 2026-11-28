-- Shared simulation state. No difficulty setting and no local-player decisions here.
S5MartialWorld=S5MartialWorld or {Bots={},Requested={},Version=2}
S5MartialWorld.View=S5MartialWorld.View or {}
S5MartialWaves=S5MartialWaves or {}

function S5MartialWorld.Alive(id,player,kind)
 if type(id)~="number" or id<=0 then return false end
 local dead=Logic.IsEntityDestroyed(id)
 return (dead==0 or dead==false) and Logic.EntityGetPlayer(id)==player
  and (kind==nil or Logic.GetEntityType(id)==kind)
end
function S5MartialWorld.HQ(player)
 for _,key in ipairs({"PB_S5Bastion4","PB_Headquarters3","PB_Headquarters2","PB_Headquarters1"})do
  local t=Entities[key]
  if type(t)=="number" then
   local ids={Logic.GetPlayerEntities(player,t,48)}
   for i=2,(ids[1]or 0)+1 do
    if S5MartialWorld.Alive(ids[i],player,t) and Logic.IsConstructionComplete(ids[i])==1 then return ids[i],t end
   end
  end
 end
 return nil
end
function S5MartialWorld.IsBot(player)
 if type(S5ForestAI)~="table" or type(S5ForestAI.players)~="table" or S5ForestAI.players[player]==nil then return false end
 if XNetwork~=nil and XNetwork.Manager_IsGameRunning() == 1 then
  if XNetwork.GameInformation_IsHumanPlayerAttachedToPlayerID(player)==1
   or XNetwork.GameInformation_IsHumanPlayerThatLeftAttachedToPlayerID(player)==1 then return false end
 end
 return Logic.PlayerGetGameState(player)==1
end
function S5MartialWorld.Identity(row,player)
 return S5MartialWorld.Alive(row.ID,player,row.Type) and Logic.IsLeader(row.ID)==1
  and Logic.GetEntityName(row.ID)==row.Name
end
function S5MartialWorld.Site(player,hq)
 local x,y=Logic.GetEntityPosition(hq)
 local marker=Logic.GetEntityIDByName("S5ForestSpawn_"..player)
 if S5MartialWorld.Alive(marker,0,Entities.XD_ScriptEntity)
  and Logic.GetEntityName(marker)=="S5ForestSpawn_"..player and Logic.GetSector(marker)>0 then
  local px,py=Logic.GetEntityPosition(marker)
  if (px-x)*(px-x)+(py-y)*(py-y)<=36000000 then
   local clear=true
   for owner=1,8 do
    local nearby={Logic.GetPlayerEntitiesInArea(owner,0,px,py,1200,16)}
    if nearby[1]==16 then clear=false end
    for i=2,(nearby[1]or 0)+1 do if Logic.IsBuilding(nearby[i])==1 then clear=false end end
   end
   if clear then return px,py,Logic.GetSector(marker)end
  end
 end
 local list={Logic.GetPlayerEntitiesInArea(player,0,x,y,2400,16)}
 for i=2,(list[1]or 0)+1 do
  local id=list[i]
  if S5MartialWorld.Alive(id,player) and Logic.GetSector(id)>0
   and (Logic.IsLeader(id)==1 or Logic.GetEntityType(id)==Entities.PU_Serf) then
   local px,py=Logic.GetEntityPosition(id);local xmax,ymax=Logic.WorldGetSize()
   if px>=450 and py>=450 and px<xmax-450 and py<ymax-450 then return px,py,Logic.GetSector(id) end
  end
 end
 return nil
end
function S5MartialWorld.Ensure()
 if type(Events)~="table" or type(Events.LOGIC_EVENT_EVERY_SECOND)~="number" then return end
 if type(S5MartialWorld.TriggerID)=="number" then
  local enabled=Trigger.IsTriggerEnabled(S5MartialWorld.TriggerID)
  if enabled==1 or enabled==true then return end
 end
 S5MartialWorld.TriggerID=Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_SECOND,"","S5MartialWorld_Tick",1)
end
function S5MartialWorld.EnableMilestone()
 local tech=Technologies.T_S5CitadelTierReached
 if type(tech)~="number" then return end
 for player=1,8 do
  if Logic.PlayerGetGameState(player)==1 then
   if Logic.GetTechnologyState(player,tech)~=4 then
    local _,kind=S5MartialWorld.HQ(player)
    if kind==Entities.PB_Headquarters3 or kind==Entities.PB_S5Bastion4 then
     -- Record a completed HQ tier. Paid technologies remain native research.
     Logic.SetTechnologyState(player,tech,3)
    end
   end
  end
 end
end
function S5MartialWorld.Opponent(bot)
 local law=Technologies.T_S5MartialLaw
 if type(law)~="number" then return nil end
 for player=1,8 do
  if player~=bot and not S5MartialWorld.IsBot(player) and Logic.PlayerGetGameState(player)==1
   and Logic.GetTechnologyState(player,law)==4 and Logic.GetDiplomacyState(bot,player)==Diplomacy.Hostile
   and Logic.GetDiplomacyState(player,bot)==Diplomacy.Hostile then return player end
 end
 return nil
end
function S5MartialWorld.Spawn(bot,state,hq)
 local x,y,sector=S5MartialWorld.Site(bot,hq)
 if x==nil then state.WaitReason="site";return false end
 local category=UpgradeCategories.LeaderSword
 local slot=math.mod(state.Serial,4)
 if slot==2 then category=UpgradeCategories.LeaderPoleArm elseif slot==3 then category=UpgradeCategories.LeaderBow end
 local kind=Logic.GetSettlerTypeByUpgradeCategory(category,bot)
 local capacity=nil
 for _,stem in ipairs({"Sword","PoleArm","Bow"})do
  for rank=1,4 do
   if kind==Entities["PU_Leader"..stem..rank]then capacity=rank<=2 and 4 or 8 end
  end
 end
 if capacity==nil then state.WaitReason="type";return false end
 -- Scripted external reinforcements use the native formation route; the bounded
 -- main-army limit prevents unbounded accumulation while ordinary recruitment stays paid.
 local id=AI.Entity_CreateFormation(bot,kind,0,capacity,x,y,0,0,0,capacity)
 if not S5MartialWorld.Alive(id,bot,kind) or Logic.IsLeader(id)~=1 then
  state.Error="native-formation";return false
 end
 state.Serial=state.Serial+1
 local name="S5MartialV2_"..bot.."_"..state.Serial
 Logic.SetEntityName(id,name)
 local row={ID=id,Type=kind,Name=name}
 local soldiers={Logic.GetSoldiersAttachedToLeader(id)}
 local soldierType=Logic.LeaderGetSoldiersType(id)
 local valid=soldiers[1]==capacity and Logic.GetSector(id)==sector
 for i=2,(soldiers[1]or 0)+1 do
  if not S5MartialWorld.Alive(soldiers[i],bot,soldierType) or Logic.GetSector(soldiers[i])~=sector then valid=false end
 end
 if not valid then
  if S5MartialWorld.Identity(row,bot) then Logic.DestroyGroupByLeader(id) end
  state.Error="incomplete-formation";return false
 end
 table.insert(state.Pending,row);state.WaitReason=nil;Logic.GroupStand(id)
 return true
end
function S5MartialWorld.Release(bot,state,army,now)
 for i=1,table.getn(state.Pending)do
  local row=state.Pending[i]
  if S5MartialWorld.Identity(row,bot)then
   AI.Entity_ConnectLeader(row.ID,army.id)
   if AI.Entity_GetConnectedArmy(row.ID)~=army.id then state.Error="army-attachment";return end
  end
 end
 state.Pending={};state.Batches=state.Batches+1;state.LastAttack=now
 army.AttackAllowed=true;army.Attack=true;army.offensiveAIControllerState=2
 AI.Army_BeAlwaysAggressive(bot,army.id)
 local target=S5MartialWorld.HQ(state.Target)
 if target~=nil then
  local x,y=Logic.GetEntityPosition(target)
  AI.Army_SetAnchor(bot,army.id,x,y,3000)
 end
 -- The stock controller selects targets and moves ALL the bot's main troops.
 TickOffensiveAIController(army)
end
function S5MartialWorld.Bot(bot,now)
 if not S5MartialWorld.IsBot(bot)then
  if S5MartialWorld.Bots[bot]~=nil then S5MartialWorld.Bots[bot].Paused=true end
  return
 end
 local target=S5MartialWorld.Opponent(bot);local state=S5MartialWorld.Bots[bot]
 if target==nil then
  if state~=nil then
   state.Paused=true
   for i=1,table.getn(state.Pending)do
    if S5MartialWorld.Identity(state.Pending[i],bot)then Logic.GroupDefend(state.Pending[i].ID)end
   end
  end
  return
 end
 if state==nil then
  state={Started=now,Deadline=now+120,NextSpawn=now+20,Serial=0,Batches=0,Pending={}}
  S5MartialWorld.Bots[bot]=state
 end
 state.Target=target;state.Paused=false
 if state.Error~=nil then return end
 local hq=S5MartialWorld.HQ(bot);local army=S5ForestAI.players[bot].army
 if hq==nil or type(army)~="table" then state.WaitReason="hq";return end
 -- Never keep a failed/recycled/foreign leader as a member of the pending batch.
 local pending={}
 for i=1,table.getn(state.Pending)do
  if S5MartialWorld.Identity(state.Pending[i],bot)then table.insert(pending,state.Pending[i])end
 end
 state.Pending=pending
 if now>=state.NextSpawn and table.getn(state.Pending)<12 then
  if AI.Army_GetNumberOfTroops(bot,army.id)<48 then
   for i=1,2 do if table.getn(state.Pending)<12 and not S5MartialWorld.Spawn(bot,state,hq)then break end end
  else state.WaitReason="army-limit" end
  state.NextSpawn=now+20
 end
 if now>=state.Deadline and table.getn(state.Pending)>=12 then
  S5MartialWorld.Release(bot,state,army,now)
 else
  for i=1,table.getn(state.Pending)do
   if S5MartialWorld.Identity(state.Pending[i],bot)then Logic.GroupStand(state.Pending[i].ID)end
  end
 end
end
function S5MartialWorld.Present()
 if S5ForestReinforcements then S5ForestReinforcements.Present(); return end
 if type(GUI)~="table" or type(XGUIEng)~="table" then return end
 local player=GUI.GetPlayerID();local selected=nil
 for bot=1,8 do
  local state=S5MartialWorld.Bots[bot]
  if state~=nil and not state.Paused and Logic.GetDiplomacyState(bot,player)==Diplomacy.Hostile
   and Logic.GetTechnologyState(player,Technologies.T_S5MartialLaw)==4 then selected=state;break end
 end
 XGUIEng.ShowWidget("S5MartialWaveTimer",selected~=nil and 1 or 0)
 if selected==nil then return end
 local left=math.max(0,math.ceil(selected.Deadline-Logic.GetTime()))
 local text="Сбор подкреплений: "..table.getn(selected.Pending).."/12"
 if selected.Error~=nil or S5MartialWorld.LastError~=nil then text="Не удалось создать подкрепления. Сообщи об ошибке."
 elseif selected.WaitReason=="site"then text="Подкрепления: ожидается место у замка"
 elseif selected.WaitReason=="hq"then text="Подкрепления: нет точки сбора"
 elseif selected.WaitReason=="army-limit"then text="Подкрепления: армия укомплектована"
 elseif left>0 then
  local seconds=math.mod(left,60)
  text="Наступление через "..math.floor(left/60)..":"..(seconds<10 and "0"or"")..seconds
 end
 XGUIEng.SetText("S5MartialWaveTimer","@color:255,220,140 "..text)
 if S5MartialWorld.View[player]~=selected.Batches then
  S5MartialWorld.View[player]=selected.Batches
  GUI.AddNote(selected.Batches==0 and "Противник постоянно собирает подкрепления." or "Подкрепления присоединились к вражеской армии!")
 end
end
function S5MartialWorld.Step()
 local now=Logic.GetTime()
 if S5ForestReinforcements then S5ForestReinforcements.Step(now); return end
 for bot=1,8 do S5MartialWorld.Bot(bot,now)end
end
function S5MartialWorld_Tick()
 S5MartialWorld.EnableMilestone()
 if S5ForestReinforcements then
  S5MartialWorld.Step()
  S5ForestReinforcements.Present()
  return false
 end
 local ok,errorMessage=pcall(S5MartialWorld.Step)
 if not ok then S5MartialWorld.LastError=tostring(errorMessage) else S5MartialWorld.LastError=nil end
 pcall(S5MartialWorld.Present)
 return false
end
-- Retire the finite v1 action by name, preserving a loaded trigger's identity.
function S5MartialWaves_Tick() S5MartialWorld.Ensure();return true end
function S5MartialWaves.OnResearch(player,tech)
 if tech~=Technologies.T_S5MartialLaw then return end
 if S5ForestReinforcements then S5ForestReinforcements.OnResearch(player,tech) end
 S5MartialWorld.Ensure()
end
