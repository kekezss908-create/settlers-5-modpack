-- Two synchronized Forest Dwellers opponents, fixed to seats 3 and 4.
S5ForestAI = S5ForestAI or { players = {
    [3] = { army = nil, nextArmyThink = 0, firstRaidStarted = false, strengthStep = 0, upgradeStep = 0 },
    [4] = { army = nil, nextArmyThink = 0, firstRaidStarted = false, strengthStep = 0, upgradeStep = 0 }
} }

function S5ForestAI_InitializePlayer(player)
    local count, headquarters = Logic.GetPlayerEntities(player, Entities.PB_Headquarters1, 1)
    if count == 0 or headquarters == nil or headquarters == 0 then
        return
    end

    local basePosition = GetPosition(headquarters)
    Logic.SetPlayerRawName(player, "Forest AI " .. player)
    Logic.PlayerSetIsHumanFlag(player, 0)
    Logic.PlayerSetGameStateToPlaying(player)

    local aiDescription = {
        serfLimit = 24,
        resourceFocus = ResourceType.WoodRaw,
        extracting = true,
        constructing = true,
        repairing = true,
        rebuild = { delay = 8, randomTime = 12 },
        resources = { gold = 2500, clay = 2200, iron = 1400, sulfur = 1200, stone = 1800, wood = 2400 },
        refresh = { gold = 10, clay = 10, iron = 10, sulfur = 10, stone = 10, wood = 15, updateTime = 10 }
    }
    SetupPlayerAi(player, aiDescription)
    AI.Player_SetResourceLimits(player, 300, 300, 250, 150, 300, 300)

    local buildPlan = {
        { type = Entities.PB_Sawmill1, pos = invalidPosition },
        { type = Entities.PB_Residence1, pos = invalidPosition },
        { type = Entities.PB_Farm1, pos = invalidPosition },
        { type = Entities.PB_ClayMine1, pos = invalidPosition },
        { type = Entities.PB_Brickworks1, pos = invalidPosition },
        { type = Entities.PB_StoneMine1, pos = invalidPosition },
        { type = Entities.PB_Barracks1, pos = invalidPosition },
        { type = Entities.PB_University1, pos = invalidPosition },
        { type = Entities.PB_IronMine1, pos = invalidPosition },
        { type = Entities.PB_Blacksmith1, pos = invalidPosition },
        { type = Entities.PB_Residence1, pos = invalidPosition },
        { type = Entities.PB_Farm1, pos = invalidPosition },
        { type = Entities.PB_Archery1, pos = invalidPosition },
        { type = Entities.PB_SulfurMine1, pos = invalidPosition },
        { type = Entities.PB_Residence1, pos = invalidPosition },
        { type = Entities.PB_Market1, pos = invalidPosition },
        { type = Entities.PB_Tower1, pos = invalidPosition },
        { type = Entities.PB_Tower1, pos = invalidPosition },
        { type = Entities.PB_Farm1, pos = invalidPosition },
        { type = Entities.PB_Residence1, pos = invalidPosition },
        { type = Entities.PB_Barracks1, pos = invalidPosition },
        { type = Entities.PB_Monastery1, pos = invalidPosition },
        { type = Entities.PB_StoneMason1, pos = invalidPosition },
        { type = Entities.PB_Alchemist1, pos = invalidPosition },
        { type = Entities.PB_Bank1, pos = invalidPosition },
        { type = Entities.PB_Farm1, pos = invalidPosition },
        { type = Entities.PB_Residence1, pos = invalidPosition },
        { type = Entities.PB_Farm1, pos = invalidPosition },
        { type = Entities.PB_Residence1, pos = invalidPosition },
        { type = Entities.PB_VillageCenter1, pos = invalidPosition }
    }
    FeedAiWithConstructionPlanFile(player, buildPlan)

    local researchPlan = {
        { type = Entities.PB_Residence1, prob = 100, command = UPGRADE },
        { type = Entities.PB_Farm1, prob = 100, command = UPGRADE },
        { type = Technologies.GT_Construction, prob = 100, command = TECHNOLOGY },
        { type = Entities.PB_Barracks1, prob = 100, command = UPGRADE },
        { type = Entities.PB_University1, prob = 100, command = UPGRADE },
        { type = Technologies.GT_Architecture, prob = 100, command = TECHNOLOGY },
        { type = Entities.PB_Blacksmith1, prob = 100, command = UPGRADE },
        { type = Technologies.GT_Mercenaries, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_StandingArmy, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Tactics, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Alchemy, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Alloying, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Metallurgy, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Chemistry, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Trading, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Literacy, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Laws, prob = 100, command = TECHNOLOGY },
        { type = Technologies.GT_Strategies, prob = 100, command = TECHNOLOGY },
        { type = Entities.PB_Tower1, prob = 100, command = UPGRADE },
        { type = Entities.PB_StoneMine1, prob = 100, command = UPGRADE },
        { type = Entities.PB_IronMine1, prob = 100, command = UPGRADE },
        { type = Entities.PB_SulfurMine1, prob = 100, command = UPGRADE }
    }
    FeedAiWithResearchPlanFile(player, researchPlan)

    local army = {
        player = player,
        id = 0,
        position = basePosition,
        rodeLength = 48000,
        strength = 8,
        retreatStrength = 3,
        baseDefenseRange = 3500,
        outerDefenseRange = 18000,
        AttackAllowed = false,
        Attack = false,
        AllowedTypes = {
            UpgradeCategories.LeaderPoleArm,
            UpgradeCategories.LeaderSword,
            UpgradeCategories.LeaderBow
        }
    }
    S5ForestAI.players[player].army = army
    SetupArmy(army)
    -- Named development tick buys regular troops without stealing pending reinforcements.
end

function S5ForestAI_HumanAttached(player)
    return XNetwork.Manager_IsGameRunning()==1 and XNetwork.GameInformation_IsHumanPlayerAttachedToPlayerID(player)==1
end
function S5ForestAI_RemoveUnusedSlot(player)
    if (player==3 or player==4) and not S5ForestAI_HumanAttached(player) then return end
    return S5ForestAI.SavedRemoveUnusedSlot(player)
end
function S5ForestAI_SetUpGameLogic()
    S5ForestAI.SavedRemoveUnusedSlot=MultiplayerTools.RemoveAllPlayerEntities
    MultiplayerTools.RemoveAllPlayerEntities=S5ForestAI_RemoveUnusedSlot
    local ok,err=pcall(MultiplayerTools.SetUpGameLogicOnMPGameConfig)
    MultiplayerTools.RemoveAllPlayerEntities=S5ForestAI.SavedRemoveUnusedSlot
    S5ForestAI.SavedRemoveUnusedSlot=nil
    if not ok then error(err) end
end
function S5ForestAI_Initialize()
    for _,player in ipairs({3,4}) do
        S5ForestAI.players[player]=nil
        if not S5ForestAI_HumanAttached(player) then
            S5ForestAI.players[player]={nextArmyThink=0}
            S5ForestAI_InitializePlayer(player)
            if S5ForestAI.players[player].army==nil then S5ForestAI.players[player]=nil end
        end
    end
    if S5ForestAI.players[3]~=nil and S5ForestAI.players[4]~=nil then
        Logic.SetDiplomacyState(3,4,Diplomacy.Friendly)
        Logic.SetShareExplorationWithPlayerFlag(3,4,1)
        Logic.SetShareExplorationWithPlayerFlag(4,3,1)
    end
    for bot=1,6 do
        if S5ForestAI.players[bot]~=nil then
            for other=1,6 do
                if S5ForestAI.players[other]==nil then
                    Logic.SetDiplomacyState(bot,other,Diplomacy.Hostile)
                    Logic.SetShareExplorationWithPlayerFlag(bot,other,0)
                    Logic.SetShareExplorationWithPlayerFlag(other,bot,0)
                end
            end
        end
    end
    Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_SECOND,nil,"S5ForestAI_Tick",1)
end

function S5ForestAI_UpgradeTroops(player)
    S5ForestDevelopment.ResearchedRanks(player)
end
function S5ForestAI_Tick()
    local now=Logic.GetTime()
    for player=1,8 do
        local state=S5ForestAI.players[player]
        if state~=nil and S5MartialWorld.IsBot(player) then
            local ok,err=pcall(S5ForestDevelopment.Tick,player,state,now)
            if not ok then state.DevelopmentError=tostring(err) else state.DevelopmentError=nil end
        end
    end
    return false
end
S5ForestAI.Revision="paid-development-2"

if S5PaladinRecruit and S5PaladinRecruit.enabled then
    Script.Load("Data\\Script\\S5Paladins\\NativeHealth.lua")
    S5PaladinNativeHealth.RestoreSavedGame()
end
