S5GlobalProduction = S5GlobalProduction or {Commands={}, Pending={}}
S5GlobalProduction.Families={"Alchemist","Bank","Blacksmith","Brickworks","Sawmill","StoneMason","Mines"}
S5GlobalProduction.Indices={}
for index,key in ipairs(S5GlobalProduction.Families) do S5GlobalProduction.Indices[key]=index end

local g=S5GlobalProduction

local function nativeReady()
    return S5NativeProductionStatus and S5NativeProductionSetLevel and S5NativeProductionSetTemplate
        and S5NativeProductionReset and S5NativeProductionActivate and S5NativeProductionIsActive
        and S5NativeProductionStatus()=="installed"
end

function g.Ready()
    return g.Active==true and nativeReady() and S5NativeProductionIsActive()
end

function g.Eligible(player)
    return g.Ready() and S5Bastion.HasMartialLaw(player) and
        Logic.PlayerGetGameState(player)==1 and S5ForestReinforcements.Human(player)
end

local world={HasMartialLaw=g.Eligible}
function world.Amount(player,resource)
    return Logic.GetPlayersGlobalResource(player,ResourceType[resource])+
        Logic.GetPlayersGlobalResource(player,ResourceType[resource.."Raw"])
end
function world.Apply(player,family,level,cost)
    if not S5NativeProductionSetLevel(player,g.Indices[family],level) then return false end
    for _, row in ipairs(cost) do
        local name, price=row[1],row[2]
        local resource=ResourceType[name]
        local refined=math.min(price,Logic.GetPlayersGlobalResource(player,resource))
        if refined>0 then Logic.AddToPlayersGlobalResource(player,resource,-refined) end
        if refined<price then Logic.AddToPlayersGlobalResource(player,ResourceType[name.."Raw"],refined-price) end
    end
    return true
end

function g.Quote(player,family,level)
    local chain=S5ProductionCatalog[family]
    local step=chain and chain[level]
    if not step or not g.Eligible(player) or S5ProductionPurchases.Level(player,family)+1~=level then
        return false
    end
    for _, row in ipairs(step.Cost) do
        if world.Amount(player,row[1])<row[2] then return false end
    end
    return true
end

function g.CommandID(player,family,level)
    return 32100+((player-1)*table.getn(g.Families)+g.Indices[family]-1)*5+level
end

function g.Register(player,family)
    local level=S5ProductionPurchases.Level(player,family)+1
    if not S5ProductionCatalog[family][level] then return nil end
    local id=g.CommandID(player,family,level)
    if not g.Commands[id] then
        Logic.AddTribute(player,id,0,0,"",ResourceType.Gold,0)
        g.Commands[id]={Owner=player,Family=family,Level=level}
    end
    return id
end

function g.Request(family)
    if not g.Indices[family] then return false end
    local player=GUI.GetPlayerID()
    local level=S5ProductionPurchases.Level(player,family)+1
    if not g.Quote(player,family,level) then return false end
    local id=g.CommandID(player,family,level)
    if not g.Commands[id] or g.Pending[id] then return false end
    GUI.PayTribute(player,id)
    return true
end

function g.Fulfill(player,id)
    local cmd=g.Commands[id]
    if not cmd or cmd.Owner~=player or g.Pending[id] or not g.Quote(player,cmd.Family,cmd.Level) then return 0 end
    g.Pending[id]=player
    return 1
end

function S5GlobalProductionPaid()
    local id=Event.GetTributeUniqueID()
    local cmd=g.Commands[id]
    if cmd and g.Pending[id]==cmd.Owner then
        g.Commands[id]=nil
        g.Pending[id]=nil
        S5ProductionPurchases.Purchase(world,cmd.Owner,cmd.Family,cmd.Level)
        g.Register(cmd.Owner,cmd.Family)
    end
    return false
end

function g.Install()
    g.Active=false
    if not nativeReady() then return false end
    S5NativeProductionReset()
    for index,family in ipairs(g.Families) do
        if family~="Mines" and not S5NativeProductionSetTemplate(index,Entities["PB_S5Prod_"..family.."_1"]) then
            return false
        end
    end
    for player=1,8 do
        for index,family in ipairs(g.Families) do
            if not S5NativeProductionSetLevel(player,index,S5ProductionPurchases.Level(player,family)) then
                return false
            end
            if Logic.PlayerGetGameState(player)==1 and S5ForestReinforcements.Human(player) then
                g.Register(player,family)
            end
        end
    end
    local enabled=g.Trigger and Trigger.IsTriggerEnabled(g.Trigger)
    if enabled~=1 and enabled~=true then
        g.Trigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_TRIBUTE_PAID,"","S5GlobalProductionPaid",1)
    end
    g.Active=S5NativeProductionActivate()==true
    return g.Active
end
