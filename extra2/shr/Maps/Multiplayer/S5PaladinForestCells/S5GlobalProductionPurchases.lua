S5ProductionPurchases = S5ProductionPurchases or {Levels={}}

function S5ProductionPurchases.Level(player, family)
    local levels=S5ProductionPurchases.Levels[player]
    return levels and levels[family] or 0
end

function S5ProductionPurchases.EffectiveLevel(player, entityType)
    local row=S5ProductionTypes[entityType]
    if not row or row[2]<0 then return nil end
    return math.max(row[2], S5ProductionPurchases.Level(player,row[1]))
end

function S5ProductionPurchases.Purchase(world, player, family, expectedLevel)
    if type(player)~="number" or player~=math.floor(player) or player<1 or player>8 then return false end
    local levels=S5ProductionCatalog[family]
    local step=levels and levels[expectedLevel]
    local purchases=S5ProductionPurchases
    if not step or expectedLevel~=purchases.Level(player,family)+1 or not world.HasMartialLaw(player) then
        return false
    end
    for _, row in ipairs(step.Cost) do
        if world.Amount(player,row[1])<row[2] then return false end
    end
    -- The concrete simulation adapter owns the atomic application and payment.
    if not world.Apply(player,family,expectedLevel,step.Cost) then return false end
    purchases.Levels[player]=purchases.Levels[player] or {}
    purchases.Levels[player][family]=expectedLevel
    return true
end
