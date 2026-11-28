local barracks = {"PB_Barracks1", "PB_Barracks2"}
local archery = {"PB_Archery1", "PB_Archery2"}
local stables = {"PB_Stable1", "PB_Stable2"}
local rows = {
    {"sword", "PU_LeaderSword", 1, 4, barracks},
    {"pike", "PU_LeaderPoleArm", 1, 4, barracks},
    {"bow", "PU_LeaderBow", 1, 2, archery},
    {"crossbow", "PU_LeaderBow", 3, 4, archery},
    {"rifle", "PU_LeaderRifle", 1, 2, archery},
    {"cavalry", "PU_LeaderCavalry", 1, 2, stables},
    {"heavy_cavalry", "PU_LeaderHeavyCavalry", 1, 2, stables},
    {"paladin", "PU_S5PaladinLeader", 1, 4, {"PB_S5Bastion4"}},
    {"cannon", "PV_Cannon", 1, 4, {}},
}

S5TroopFamilies = {Definitions={}, SquadTypes={}, SoldierTypes={}}
local families = S5TroopFamilies

function families.Build()
    local squadTypes, soldierTypes = {}, {}
    for _, row in ipairs(rows) do
        local soldierStem = row[1] ~= "cannon" and string.gsub(row[2], "Leader", "Soldier")
        for rank=row[3],row[4] do
            local id = Entities[row[2]..rank]
            if id then squadTypes[id] = row[1] end
            local soldier = soldierStem and Entities[soldierStem..rank]
            if soldier then soldierTypes[soldier] = row[1] end
        end
    end
    families.SquadTypes, families.SoldierTypes = squadTypes, soldierTypes
end

for _, row in ipairs(rows) do
    families.Definitions[row[1]] = {Buildings=row[5]}
end

local function livingType(id)
    if type(id) ~= "number" or id <= 0 then return end
    local dead = Logic.IsEntityDestroyed(id)
    if dead == 0 or dead == false then return Logic.GetEntityType(id) end
end

function families.Get(id)
    local kind = livingType(id)
    return families.SquadTypes[kind] or families.SoldierTypes[kind]
end

function families.Squad(id)
    return families.SquadTypes[livingType(id)]
end

function families.IsSquad(id)
    return families.Squad(id) ~= nil
end

if type(Entities) == "table" then families.Build() end
