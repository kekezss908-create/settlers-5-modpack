-- Shared named functions only: no captured callbacks, no free paid research.
S5ForestDevelopment=S5ForestDevelopment or {Requested={},Military={},Version=2}
function S5ForestDevelopment.CanPay(player,cost)
 for _,name in ipairs({"Gold","Clay","Wood","Stone","Iron","Sulfur"})do
  local key=ResourceType[name];local need=cost[key]or 0
  local amount=Logic.GetPlayersGlobalResource(player,key)
  local raw=ResourceType[name.."Raw"]
  if type(raw)=="number"then amount=amount+Logic.GetPlayersGlobalResource(player,raw)end
  if amount<need then return false end
 end
 return true
end
function S5ForestDevelopment.Plan(player)
 if S5ForestDevelopment.Planned==nil then S5ForestDevelopment.Planned={}end
 if S5ForestDevelopment.Planned[player]then return end
 S5ForestDevelopment.Planned[player]=true
 local names={"GT_Construction","GT_GearWheel","GT_ChainBlock","GT_Architecture",
  "GT_Literacy","GT_Trading","GT_Alchemy","GT_Alloying","GT_Metallurgy","GT_Chemistry",
  "GT_Mercenaries","GT_StandingArmy","GT_Tactics","GT_Strategies",
  "T_UpgradeSword1","T_UpgradeSword2","T_UpgradeSword3",
  "T_UpgradeSpear1","T_UpgradeSpear2","T_UpgradeSpear3",
  "T_UpgradeBow1","T_UpgradeBow2","T_UpgradeBow3","T_S5MartialLaw"}
 for i=1,table.getn(names)do
  local t=Technologies[names[i]]
  if type(t)=="number"then
   local state=Logic.GetTechnologyState(player,t)
   if state==0 or state==1 then Logic.SetTechnologyState(player,t,2)end
   if state~=4 then
    if names[i]=="T_S5MartialLaw"then AI.Village_StartResearch(player,t,100,1,UpgradeCategories.Headquarters)
    else AI.Village_StartResearch(player,t,100,1)end
   end
  end
 end
end
function S5ForestDevelopment.Upgrades(player,state,now)
 if state.NextDevelopment~=nil and now<state.NextDevelopment then return end
 state.NextDevelopment=now+(S5ForestReinforcements and 10 or 20)
 S5ForestDevelopment.Plan(player)
 local requested=S5ForestDevelopment.Requested[player]
 if requested==nil then requested={};S5ForestDevelopment.Requested[player]=requested end
 for id in pairs(requested)do if not S5MartialWorld.Alive(id,player)then requested[id]=nil end end
 for i=1,table.getn(S5ForestDevelopment.UpgradeTypes)do
  local info=S5ForestDevelopment.UpgradeTypes[i];local kind=Entities[info.Key]
  local allowed=not info.Efficiency or S5Bastion.HasMartialLaw(player)
  if allowed and type(kind)=="number"then
   local ids={Logic.GetPlayerEntities(player,kind,48)}
   for n=2,(ids[1]or 0)+1 do
    local id=ids[n]
    if S5MartialWorld.Alive(id,player,kind) and Logic.IsConstructionComplete(id)==1
     and requested[id]~=kind and InterfaceTool_IsBuildingDoingSomething(id)~=true then
     local costs={};Logic.FillBuildingUpgradeCostsTable(kind,costs)
     local canPay=S5ForestPolicy and S5ForestPolicy.CanPayOptional or S5ForestDevelopment.CanPay
     if canPay(player,costs)then
      -- Stock village queue performs the actual native upgrade and its payment.
      AI.Village_StartResearch(player,kind,100,0)
      requested[id]=kind
      return
     end
    end
   end
  end
 end
end
function S5ForestDevelopment.ResearchedRanks(player)
 local batch=S5MartialWorld.Bots[player]
 -- Defer the category transition until the full pending batch has been handed over.
 if batch~=nil and table.getn(batch.Pending)>0 then return end
 local specs={{Stem="Sword",Tech="Sword"},{Stem="PoleArm",Tech="Spear"},{Stem="Bow",Tech="Bow"}}
 for _,spec in ipairs(specs)do
  local target=1
  for stage=1,3 do
   local tech=Technologies["T_Upgrade"..spec.Tech..stage]
   if type(tech)=="number"and Logic.GetTechnologyState(player,tech)==4 then target=stage+1 else break end
  end
  local category=UpgradeCategories["Leader"..spec.Stem]
  local current=Logic.GetSettlerTypeByUpgradeCategory(category,player);local rank=nil
  for n=1,4 do if current==Entities["PU_Leader"..spec.Stem..n]then rank=n end end
  if rank~=nil and rank<target then
   -- Advance ONLY after native paid research has really finished.
   Logic.UpgradeSettlerCategory(category,player)
   Logic.UpgradeSettlerCategory(UpgradeCategories["Soldier"..spec.Stem],player)
  end
 end
end
-- Adopt purchased leaders explicitly without absorbing scenario waves.
function S5ForestDevelopment.ConnectPaidLeaders(player,army,categories)
 for _,category in ipairs(categories) do
  local kind=Logic.GetSettlerTypeByUpgradeCategory(category,player)
  if type(kind)=="number" and kind>0 then
   local ids={Logic.GetPlayerEntities(player,kind,48)}
   for i=2,(ids[1] or 0)+1 do
    local id=ids[i]
    if S5MartialWorld.Alive(id,player,kind) and Logic.IsLeader(id)==1 then
     local name=Logic.GetEntityName(id) or ""
     local assigned=AI.Entity_GetConnectedArmy(id)
     if not string.find(name,"^S5ForestWave_") and not string.find(name,"^S5MartialV2_")
      and assigned~=army.id and (not army.fieldID or assigned~=army.fieldID)
      and (not army.reserveID or assigned~=army.reserveID)
      and (not army.fieldReserveID or assigned~=army.fieldReserveID) then
      local garrison=army.reserveID and AI.Army_GetNumberOfTroops(player,army.id)>=8
          and army.reserveID or army.id
      AI.Entity_ConnectLeader(id,garrison)
     end
    end
   end
  end
 end
end
function S5ForestDevelopment.Tick(player,state,now)
 local army=state.army
 if type(army)~="table"then return end
 -- Retire only this bot's old stock generator, which steals unassigned pending groups.
 if army.generatorID~=nil and not state.GeneratorMigrated then
  local enabled=Trigger.IsTriggerEnabled(army.generatorID)
  if enabled==1 or enabled==true then Trigger.UnrequestTrigger(army.generatorID)end
  army.generatorID=nil;state.GeneratorMigrated=true
 end
 local reinforced=S5ForestReinforcements~=nil
 local front=state.MapArmyOrders and S5ForestFront
 if reinforced then
  army.strength=now>=720 and 28 or (now>=360 and 20 or (now>=180 and 14 or 10))
 end
 if now>=(state.NextPurchase or 0)then
  state.NextPurchase=now+(front and 5 or (reinforced and 6 or 10))
  local cats={UpgradeCategories.LeaderSword,UpgradeCategories.LeaderPoleArm,UpgradeCategories.LeaderBow}
  if reinforced and not front then S5ForestDevelopment.ConnectPaidLeaders(player,army,cats) end
  local troops=AI.Army_GetNumberOfTroops(player,army.id)
  if state.FieldArmyInitialized then troops=troops+AI.Army_GetNumberOfTroops(player,army.fieldID) end
  local garrison=army.id
  local quota=army.strength
  if army.reserveID then
   troops=0
   for _,id in ipairs(S5ForestPolicy.PaidLeaders(player,army)) do
    if not (state.FieldRoster and state.FieldRoster[id])
        and not (state.RearmDefense and state.RearmDefense[id]) then troops=troops+1 end
   end
   if front then
    quota=front.HomeQuota(state,now)
    garrison=front.PurchaseArmy(player)
   else
    quota=S5ForestPolicy.AttackBatch
    if AI.Army_GetNumberOfTroops(player,army.id)>=8 then garrison=army.reserveID end
   end
  end
  local buy=army.reserveID and S5ForestPolicy.BuyRegularLeader or AI.Army_BuyLeader
  if garrison and troops<quota then
   state.PurchaseIndex=math.mod((state.PurchaseIndex or 0),3)+1
   local category=cats[state.PurchaseIndex]
   local reserve=S5ForestPolicy and S5ForestPolicy.HasWoodReserve and S5ForestPolicy.HasWoodReserve(player)
   if not reserve or state.DefendUntil then
    buy(player,garrison,category)
   elseif Logic.GetSettlerTypeByUpgradeCategory(category,player)>0 then
    local costs={};Logic.FillLeaderCostsTable(player,category,costs)
    if S5ForestPolicy.CanPayOptional(player,costs) then buy(player,garrison,category) end
   end
  end
 end
 local waveState=reinforced and S5ForestReinforcements.State.Bots[player]
 if reinforced and not state.MapArmyOrders and now>=240 and not (waveState and waveState.LastRelease) then
  local target=S5ForestReinforcements.Target(player,S5MartialWorld.HQ(player))
  army.AttackAllowed=target~=nil
  if target then army.AttackPos={X=target.X,Y=target.Y} end
 elseif not reinforced and now>=360 then
  army.AttackAllowed=true
  local best=nil;local distance=nil;local hq=S5MartialWorld.HQ(player)
  if hq~=nil then
   local bx,by=Logic.GetEntityPosition(hq)
   for other=1,8 do
    if other~=player and not S5MartialWorld.IsBot(other) and Logic.PlayerGetGameState(other)==1
     and Logic.GetDiplomacyState(player,other)==Diplomacy.Hostile then
     local enemy=S5MartialWorld.HQ(other)
     if enemy~=nil then
      local x,y=Logic.GetEntityPosition(enemy);local d=(x-bx)*(x-bx)+(y-by)*(y-by)
      if distance==nil or d<distance then distance=d;best={X=x,Y=y}end
     end
    end
   end
  end
  if best~=nil then army.AttackPos=best end
 end
 if not reinforced then
  army.strength=now>=1080 and 24 or (now>=720 and 18 or (now>=360 and 12 or 8))
 end
 army.retreatStrength=math.max(2,math.floor(army.strength/4))
 if not state.MapArmyOrders and now>=(state.nextArmyThink or 0)then
  TickOffensiveAIController(army);state.nextArmyThink=now+5
 end
 S5ForestDevelopment.Upgrades(player,state,now)
 S5ForestDevelopment.ResearchedRanks(player)
end

S5ForestDevelopment.UpgradeTypes={
{Key="PB_Headquarters1",Efficiency=false},
{Key="PB_Headquarters2",Efficiency=false},
{Key="PB_Headquarters3",Efficiency=false},
{Key="PB_VillageCenter1",Efficiency=false},
{Key="PB_VillageCenter2",Efficiency=false},
{Key="PB_Farm1",Efficiency=false},
{Key="PB_Farm2",Efficiency=false},
{Key="PB_Residence1",Efficiency=false},
{Key="PB_Residence2",Efficiency=false},
{Key="PB_Barracks1",Efficiency=false},
{Key="PB_Archery1",Efficiency=false},
{Key="PB_Stable1",Efficiency=false},
{Key="PB_Foundry1",Efficiency=false},
{Key="PB_Sawmill1",Efficiency=false},
{Key="PB_Sawmill2",Efficiency=true},
{Key="PB_Brickworks1",Efficiency=false},
{Key="PB_Brickworks2",Efficiency=true},
{Key="PB_Blacksmith1",Efficiency=false},
{Key="PB_Blacksmith2",Efficiency=false},
{Key="PB_Blacksmith3",Efficiency=true},
{Key="PB_Alchemist1",Efficiency=false},
{Key="PB_Alchemist2",Efficiency=true},
{Key="PB_StoneMason1",Efficiency=false},
{Key="PB_StoneMason2",Efficiency=true},
{Key="PB_Bank1",Efficiency=false},
{Key="PB_Bank2",Efficiency=true},
{Key="PB_ClayMine1",Efficiency=false},
{Key="PB_ClayMine2",Efficiency=false},
{Key="PB_ClayMine3",Efficiency=true},
{Key="PB_StoneMine1",Efficiency=false},
{Key="PB_StoneMine2",Efficiency=false},
{Key="PB_StoneMine3",Efficiency=true},
{Key="PB_IronMine1",Efficiency=false},
{Key="PB_IronMine2",Efficiency=false},
{Key="PB_IronMine3",Efficiency=true},
{Key="PB_SulfurMine1",Efficiency=false},
{Key="PB_SulfurMine2",Efficiency=false},
{Key="PB_SulfurMine3",Efficiency=true},
{Key="PB_S5Prod_Blacksmith_1",Efficiency=true},
{Key="PB_S5Prod_Blacksmith_2",Efficiency=true},
{Key="PB_S5Prod_Blacksmith_3",Efficiency=true},
{Key="PB_S5Prod_Blacksmith_4",Efficiency=true},
{Key="PB_S5Prod_Sawmill_1",Efficiency=true},
{Key="PB_S5Prod_Sawmill_2",Efficiency=true},
{Key="PB_S5Prod_Sawmill_3",Efficiency=true},
{Key="PB_S5Prod_Sawmill_4",Efficiency=true},
{Key="PB_S5Prod_Alchemist_1",Efficiency=true},
{Key="PB_S5Prod_Alchemist_2",Efficiency=true},
{Key="PB_S5Prod_Alchemist_3",Efficiency=true},
{Key="PB_S5Prod_Alchemist_4",Efficiency=true},
{Key="PB_S5Prod_Brickworks_1",Efficiency=true},
{Key="PB_S5Prod_Brickworks_2",Efficiency=true},
{Key="PB_S5Prod_Brickworks_3",Efficiency=true},
{Key="PB_S5Prod_Brickworks_4",Efficiency=true},
{Key="PB_S5Prod_StoneMason_1",Efficiency=true},
{Key="PB_S5Prod_StoneMason_2",Efficiency=true},
{Key="PB_S5Prod_StoneMason_3",Efficiency=true},
{Key="PB_S5Prod_StoneMason_4",Efficiency=true},
{Key="PB_S5Prod_Bank_1",Efficiency=true},
{Key="PB_S5Prod_Bank_2",Efficiency=true},
{Key="PB_S5Prod_Bank_3",Efficiency=true},
{Key="PB_S5Prod_Bank_4",Efficiency=true},
{Key="PB_S5MineProd_Clay_1",Efficiency=true},
{Key="PB_S5MineProd_Clay_2",Efficiency=true},
{Key="PB_S5MineProd_Clay_3",Efficiency=true},
{Key="PB_S5MineProd_Clay_4",Efficiency=true},
{Key="PB_S5MineProd_Stone_1",Efficiency=true},
{Key="PB_S5MineProd_Stone_2",Efficiency=true},
{Key="PB_S5MineProd_Stone_3",Efficiency=true},
{Key="PB_S5MineProd_Stone_4",Efficiency=true},
{Key="PB_S5MineProd_Iron_1",Efficiency=true},
{Key="PB_S5MineProd_Iron_2",Efficiency=true},
{Key="PB_S5MineProd_Iron_3",Efficiency=true},
{Key="PB_S5MineProd_Iron_4",Efficiency=true},
{Key="PB_S5MineProd_Sulfur_1",Efficiency=true},
{Key="PB_S5MineProd_Sulfur_2",Efficiency=true},
{Key="PB_S5MineProd_Sulfur_3",Efficiency=true},
{Key="PB_S5MineProd_Sulfur_4",Efficiency=true}
}
