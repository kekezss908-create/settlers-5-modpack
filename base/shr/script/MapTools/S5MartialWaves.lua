if S5FormationOrders==nil then Script.Load("Data\\Script\\MapTools\\S5FormationOrders.lua") end
-- Native formations only. No GUI selection, local player or randomness in simulation.
S5MartialWaves = S5MartialWaves or {States={}}
S5MartialWavesView = S5MartialWavesView or {}

function S5MartialWaves.Alive(id, owner, kind)
 if type(id)~="number" or id<=0 then return false end
 local dead=Logic.IsEntityDestroyed(id)
 if dead~=0 and dead~=false then return false end
 return Logic.EntityGetPlayer(id)==owner and (kind==nil or Logic.GetEntityType(id)==kind)
end

function S5MartialWaves.Human(player)
 if XNetwork~=nil and XNetwork.Manager_IsGameRunning() == 1 then
  return XNetwork.GameInformation_IsHumanPlayerAttachedToPlayerID(player)==1
   or XNetwork.GameInformation_IsHumanPlayerThatLeftAttachedToPlayerID(player)==1
 end
 -- This is the stock SP mission's controlling slot, not a GUI selection.
 if type(gvMission)~="table" or type(gvMission.PlayerID)~="number" then return nil end
 return gvMission.PlayerID==player
end

function S5MartialWaves.Hostile(a,b)
 local state=Logic.PlayerGetGameState(b)
 return a~=b and state~=2 and state~=3 and state~=4
  and S5MartialWaves.Human(b)==false
  and Logic.GetDiplomacyState(a,b)==Diplomacy.Hostile
  and Logic.GetDiplomacyState(b,a)==Diplomacy.Hostile
end

function S5MartialWaves.Bastion(player)
 if type(Entities.PB_S5Bastion4)~="number" then return nil end
 local ids={Logic.GetPlayerEntities(player,Entities.PB_S5Bastion4,48)}
 local best=nil
 for i=2,(ids[1] or 0)+1 do
  local id=ids[i]
  if S5MartialWaves.Alive(id,player,Entities.PB_S5Bastion4)
   and Logic.IsConstructionComplete(id)==1 and (best==nil or id<best) then best=id end
 end
 return best
end

function S5MartialWaves.Identity(row,owner)
 return S5MartialWaves.Alive(row.ID,owner,row.Type)
  and Logic.IsLeader(row.ID)==1 and Logic.GetEntityName(row.ID)==row.Name
end

function S5MartialWaves.Witness(player, building)
 local x,y=Logic.GetEntityPosition(building)
 local ids={Logic.GetPlayerEntitiesInArea(player,0,x,y,2000,16)}
 local best=nil
 for i=2,(ids[1] or 0)+1 do
  local id=ids[i]
  if S5MartialWaves.Alive(id,player) and Logic.IsSettler(id)==1
   and (Logic.IsLeader(id)==1 or Logic.GetEntityType(id)==Entities.PU_Serf)
   and Logic.GetSector(id)>0 then
   local name=Logic.GetEntityName(id) or ""
   if string.find(name,"S5Martial_",1,true)~=1 and (best==nil or id<best) then best=id end
  end
 end
 return best
end

function S5MartialWaves.FindEnemy(player, target)
 local tx,ty=Logic.GetEntityPosition(target)
 local targetWitness=S5MartialWaves.Witness(player,target)
 if targetWitness==nil then return nil end
 local targetSector=Logic.GetSector(targetWitness)
 local best=nil
 local types={"PB_Barracks1","PB_Barracks2","PB_Archery1","PB_Archery2",
  "PB_Stable1","PB_Stable2","PB_Foundry1","PB_Foundry2"}
 for enemy=1,8 do
  if S5MartialWaves.Hostile(player,enemy) then
   for k=1,table.getn(types) do
    local t=Entities[types[k]]
    if type(t)=="number" then
     local ids={Logic.GetPlayerEntities(enemy,t,48)}
     for i=2,(ids[1] or 0)+1 do
      local id=ids[i]
      if S5MartialWaves.Alive(id,enemy,t) and Logic.IsConstructionComplete(id)==1 then
       local witness=S5MartialWaves.Witness(enemy,id)
       if witness~=nil and Logic.GetSector(witness)==targetSector then
        local x,y=Logic.GetEntityPosition(id)
        local distance=(x-tx)*(x-tx)+(y-ty)*(y-ty)
        if best==nil or distance<best.Distance or (distance==best.Distance and id<best.Building) then
         best={Enemy=enemy,Building=id,BuildingType=t,Distance=distance}
        end
       end
      end
     end
    end
   end
  end
 end
 return best
end

function S5MartialWaves.Dependencies()
 local functions={"IsEntityDestroyed","EntityGetPlayer","GetEntityType","IsLeader",
  "GetEntityName","SetEntityName","IsSettler","GetSector","GetEntityPosition",
  "GetPlayerEntities","GetPlayerEntitiesInArea","IsConstructionComplete",
  "PlayerGetGameState","GetDiplomacyState","GetTime","WorldGetSize",
  "GetTechnologyState","GetSoldiersAttachedToLeader","LeaderGetSoldiersType",
  "GroupStand","GroupDefend","GroupAttackMove","DestroyGroupByLeader"}
 for i=1,table.getn(functions) do if type(Logic[functions[i]])~="function" then return false end end
 if type(AI)~="table" or type(AI.Entity_CreateFormation)~="function" then return false end
 if type(Trigger)~="table" or type(Trigger.RequestTrigger)~="function" then return false end
 if type(Events)~="table" or type(Events.LOGIC_EVENT_EVERY_SECOND)~="number" then return false end
 if type(Diplomacy)~="table" or type(Diplomacy.Hostile)~="number" then return false end
 for _,key in ipairs({"PU_LeaderSword3","PU_LeaderPoleArm3","PU_LeaderBow3"}) do
  if type(Entities[key])~="number" then return false end
 end
 if type(XNetwork)~="table" or type(XNetwork.Manager_IsGameRunning)~="function" then return false end
 if XNetwork.Manager_IsGameRunning()==1 then
  return type(XNetwork.GameInformation_IsHumanPlayerAttachedToPlayerID)=="function"
   and type(XNetwork.GameInformation_IsHumanPlayerThatLeftAttachedToPlayerID)=="function"
 end
 return type(gvMission)=="table" and type(gvMission.PlayerID)=="number"
end

function S5MartialWaves.OnResearch(player,tech)
 if type(Technologies)~="table" or tech~=Technologies.T_S5MartialLaw then return end
 if type(player)~="number" or player<1 or player>8 then return end
 if S5MartialWaves.States[player]~=nil then return end
 if not S5MartialWaves.Dependencies() then
  S5MartialWaves.States[player]={Status="unavailable",Reason="api",Groups={}}
  pcall(S5MartialWaves.Present)
  return
 end
 S5MartialWaves.States[player]={Status="pending",Groups={},Created=0,Wave=0}
 if S5MartialWaves.TriggerID==nil then
  S5MartialWaves.TriggerID=Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_SECOND,"","S5MartialWaves_Tick",1)
  if type(S5MartialWaves.TriggerID)~="number" or S5MartialWaves.TriggerID<=0 then
   S5MartialWaves.TriggerID=nil
   S5MartialWaves.States[player].Status="unavailable"
   pcall(S5MartialWaves.Present)
  end
 end
end

function S5MartialWaves.Cancel(s,reason)
 s.Status="cancelled";s.Reason=reason
 for i=1,table.getn(s.Groups) do
  if S5MartialWaves.Identity(s.Groups[i],s.Enemy) then Logic.GroupDefend(s.Groups[i].ID) end
 end
end

function S5MartialWaves.Start(s,player,now)
 if Logic.GetTechnologyState(player,Technologies.T_S5MartialLaw)~=4 then
  S5MartialWaves.Cancel(s,"research");return
 end
 local target=S5MartialWaves.Bastion(player)
 if target==nil then S5MartialWaves.Cancel(s,"target");return end
 local found=S5MartialWaves.FindEnemy(player,target)
 if found==nil then S5MartialWaves.Cancel(s,"noenemy");return end
 s.Target=target;s.TargetType=Entities.PB_S5Bastion4
 s.Enemy=found.Enemy;s.Building=found.Building;s.BuildingType=found.BuildingType
 s.Started=now;s.Deadline=now+120;s.NextWave=now+10;s.Status="gathering"
end

function S5MartialWaves.Spawn(s,player)
 local witness=S5MartialWaves.Witness(s.Enemy,s.Building)
 if witness==nil then return false,"site" end
 local x,y=Logic.GetEntityPosition(witness)
 local xmax,ymax=Logic.WorldGetSize()
 if x<450 or y<450 or x>=xmax-450 or y>=ymax-450 then return false,"site" end
 local sector=Logic.GetSector(witness)
 if sector<=0 then return false,"site" end
 local targetWitness=S5MartialWaves.Witness(player,s.Target)
 if targetWitness==nil or Logic.GetSector(targetWitness)~=sector then return false,"site" end
 local index=s.Created+1
 local slot=math.mod(index-1,4)
 local kind=Entities.PU_LeaderSword3
 if slot==2 then kind=Entities.PU_LeaderPoleArm3 elseif slot==3 then kind=Entities.PU_LeaderBow3 end
 -- Active stock CreateTroop signature; full native group, no manual attachment or HP writes.
 local id=AI.Entity_CreateFormation(s.Enemy,kind,0,8,x,y,0,0,0,8)
 if not S5MartialWaves.Alive(id,s.Enemy,kind) or Logic.IsLeader(id)~=1 then return false,"formation" end
 local name="S5Martial_"..player.."_"..index
 Logic.SetEntityName(id,name)
 local row={ID=id,Type=kind,Name=name}
 table.insert(s.Groups,row)
 local soldiers={Logic.GetSoldiersAttachedToLeader(id)}
 local expected=Logic.LeaderGetSoldiersType(id)
 local valid=soldiers[1]==8 and Logic.GetSector(id)==sector and expected>0
 for i=2,(soldiers[1] or 0)+1 do
  if not S5MartialWaves.Alive(soldiers[i],s.Enemy,expected)
   or Logic.GetSector(soldiers[i])~=sector then valid=false end
 end
 if not valid then
  -- Destroy only this freshly-created, fully identified group; never existing map troops.
  if S5MartialWaves.Identity(row,s.Enemy) then Logic.DestroyGroupByLeader(id) end
  return false,"formation"
 end
 Logic.GroupStand(id)
 s.Created=index
 return true
end

function S5MartialWaves.Order(s)
 local x,y=Logic.GetEntityPosition(s.Target)
 local ready={}
 for _,row in ipairs(s.Groups) do
  if S5MartialWaves.Identity(row,s.Enemy) then table.insert(ready,row.ID) end
 end
 local slots=S5FormationOrders.Plan(ready,x,y)
 for _,id in ipairs(ready) do S5FormationOrders.AttackMove(id,slots,x,y) end
end

function S5MartialWaves.Step(s,player,now)
 if s.Status=="pending" then S5MartialWaves.Start(s,player,now) end
 if s.Status~="gathering" and s.Status~="attacking" then return end
 local game=Logic.PlayerGetGameState(player)
 if game==2 or game==3 or game==4 or not S5MartialWaves.Hostile(player,s.Enemy)
  or not S5MartialWaves.Alive(s.Target,player,s.TargetType) then
  S5MartialWaves.Cancel(s,"target");return
 end
 if s.Status=="gathering" then
  if not S5MartialWaves.Alive(s.Building,s.Enemy,s.BuildingType) then
   S5MartialWaves.Cancel(s,"site");return
  end
  if now>=s.NextWave and s.Wave<12 then
   for i=1,2 do
    local ok,reason=S5MartialWaves.Spawn(s,player)
    if not ok then S5MartialWaves.Cancel(s,reason);return end
   end
   s.Wave=s.Wave+1;s.NextWave=s.Started+(s.Wave+1)*10
  end
  if now>=s.Deadline and s.Wave==12 then
   s.Status="attacking";s.Released=now;s.NextOrder=now+15
   S5MartialWaves.Order(s)
  else
   for i=1,table.getn(s.Groups) do
    local row=s.Groups[i]
    if S5MartialWaves.Identity(row,s.Enemy) then Logic.GroupStand(row.ID) end
   end
  end
 elseif now>=s.NextOrder then
  local remaining=0
  for i=1,table.getn(s.Groups) do
   if S5MartialWaves.Identity(s.Groups[i],s.Enemy) then remaining=remaining+1 end
  end
  if remaining==0 or now>=s.Released+600 then s.Status="finished";return end
  S5MartialWaves.Order(s);s.NextOrder=now+15
 end
end

function S5MartialWaves.Present()
 if type(GUI)~="table" or type(GUI.GetPlayerID)~="function" or type(XGUIEng)~="table" then return end
 local player=GUI.GetPlayerID();local s=S5MartialWaves.States[player]
 local show=s~=nil and s.Status=="gathering"
 XGUIEng.ShowWidget("S5MartialWaveTimer",show and 1 or 0)
 if s==nil then return end
 if show then
  local left=math.max(0,math.ceil(s.Deadline-Logic.GetTime()))
  local minutes=math.floor(left/60);local seconds=math.mod(left,60)
  local padding=seconds<10 and "0" or ""
  XGUIEng.SetText("S5MartialWaveTimer","@color:255,220,140 Наступление через "..minutes..":"..padding..seconds)
 end
 if S5MartialWavesView[player]~=s.Status then
  S5MartialWavesView[player]=s.Status
  if s.Status=="gathering" then GUI.AddNote("Противник собирает армию. До наступления две минуты.")
  elseif s.Status=="attacking" then GUI.AddNote("Вражеская армия начала наступление!")
  elseif s.Status=="unavailable" then GUI.AddNote("Подкрепления недоступны: необходимые функции карты не найдены.")
  elseif s.Status=="cancelled" then
   if s.Reason=="noenemy" then GUI.AddNote("Подкрепления не созданы: нет подходящего противника или места сбора.")
   else GUI.AddNote("Сбор вражеских подкреплений прекращён.") end
  end
 end
end

function S5MartialWaves_Tick()
 local active=false
 local now=Logic.GetTime()
 for player=1,8 do
  local s=S5MartialWaves.States[player]
  if s~=nil and (s.Status=="pending" or s.Status=="gathering" or s.Status=="attacking") then
   local ok,err=pcall(S5MartialWaves.Step,s,player,now)
   if not ok then
    s.Error=tostring(err)
    local cleaned=pcall(S5MartialWaves.Cancel,s,"script")
    if not cleaned then s.Status="cancelled";s.Reason="script" end
   end
   if s.Status=="pending" or s.Status=="gathering" or s.Status=="attacking" then active=true end
  end
 end
 -- Rendering is isolated: a missing widget cannot stop simulation or generate troops.
 pcall(S5MartialWaves.Present)
 if not active then S5MartialWaves.TriggerID=nil;return true end
 return false
end
