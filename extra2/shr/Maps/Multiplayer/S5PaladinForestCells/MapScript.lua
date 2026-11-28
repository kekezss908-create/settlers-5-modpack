function S5ForestCannonCancellationInstall()
    if not S5CannonCancellation then IncludeLocals("S5CannonCancellation") end
    S5CannonCancellation.Install()
end

function S5GlobalProductionInstall()
    if not S5ProductionCatalog then IncludeLocals("S5GlobalProductionCatalog") end
    if not S5ProductionPurchases then IncludeLocals("S5GlobalProductionPurchases") end
    if not S5GlobalProduction then IncludeLocals("S5GlobalProductionRuntime") end
    if not S5GlobalProductionUI then IncludeLocals("S5GlobalProductionUI") end
    return S5GlobalProduction.Install()
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Map Name : 			(6) IntoTheForrest
-- Author : 			Frank "dread_man" Hoffmeister
-- Script : 			Andreas Suika
--------------------------------------------------------------------------------
-- Terrain Set : 		Highland
-- Dynamic Weather : 	None (summer)
-- Weather machine : 	Disabled 
-- Fast Game Map : 		Yes 
-- Game Mode : 			DM, TR, CH, PT 
-- Free alliances : 	Yes
-- Heroes : 			3
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- Soul tracking belongs to the synchronized map, including remote and AI seats.
function S5ForestEnsureSouls()
    if S5PaladinNativeHealth and not S5PaladinNativeHealth.Ensure() then return false end
    if not S5PaladinSouls then Script.Load("Data\\Script\\S5Paladins\\Souls.lua") end
    if S5PaladinSouls then return S5PaladinSouls.Ensure() end
    return false
end

function GameCallback_OnGameStart() 	
	
	-- Include global tool script functions	
	Script.Load( "Data\\Script\\MapTools\\MultiPlayer\\MultiplayerTools.lua" )	
	Script.Load( "Data\\Script\\MapTools\\Tools.lua" )	
	Script.Load( "Data\\Script\\MapTools\\WeatherSets.lua" )
	Script.Load( "Data\\Script\\MapTools\\Counter.lua" )
	IncludeLocals("S5PaladinAI")
	
	--Init local map stuff
	Mission_InitWeatherGfxSets()
	Mission_InitWeather()
	Mission_InitDiplomacy()	
	Mission_InitGroups()	
	
	-- Init  global MP stuff
	MultiplayerTools.InitCameraPositionsForPlayers()	
	S5ForestAI_SetUpGameLogic()
	MultiplayerTools.GiveBuyableHerosToHumanPlayer( 3 )
	
	if XNetwork.Manager_DoesExist() == 0 then		
		for i=1,6,1 do
			MultiplayerTools.DeleteFastGameStuff(i)
		end
		
		local PlayerID = GUI.GetPlayerID()
		Logic.PlayerSetIsHumanFlag( PlayerID, 1 )
		Logic.PlayerSetGameStateToPlaying( PlayerID )
	end

	-- Players 3 and 4 are allied built-in opponents; humans use seats 1, 2, 5 and 6.
	Script.Load("Data\\Script\\MapTools\\S5MartialWorld.lua")
	Script.Load("Data\\Script\\MapTools\\S5ForestDevelopment.lua")
	S5ForestAI_Initialize()
    for player=1,8 do
        Logic.SetTechnologyState(player,Technologies.B_Weathermachine,0)
    end
	S5ForestApplyOpeningStocks()
	IncludeLocals("S5ForestDiplomacy")
	S5ForestDiplomacy.Install()
	S5GlobalProductionInstall()
	S5ForestCannonCancellationInstall()
	S5MartialWorld.Ensure()

	-- Multiplayer maps define their own startup callback, so explicitly ensure
	-- the global Paladins runtime is scheduled for this cloned map as well.
	if S5PaladinMapBootstrap ~= nil and S5PaladinMapBootstrap.Ensure ~= nil then
		S5PaladinMapBootstrap.Ensure("forest-dwellers-ai-map-start")
	else
		if S5PaladinGlobal == nil then
			Script.Load("Data\\Script\\S5Paladins\\Runtime.lua")
		end
		if S5PaladinGlobal ~= nil then
			S5PaladinGlobal.Schedule("forest-dwellers-ai-map-start")
		end
	end
	
	S5ForestEnsureSouls()
	LocalMusic.UseSet = HIGHLANDMUSIC
		
end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called on game start and after save game is loaded, setup your weather gfx
-- sets here
function Mission_InitWeatherGfxSets()
	
	-- Use gfx sets
	Display.SetRenderUseGfxSets(1)
	WeatherSets_SetupHighland(1)
	WeatherSets_SetupHighlandRain(2)
	WeatherSets_SetupHighlandSnow(3)

end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called on game start you should setup your weather periods here
function Mission_InitWeather()
	
	-- Init with gfx set 1
	Logic.SetupGfxSet(1)
	
    -- The only scheduled weather on this map is summer.
    Logic.AddWeatherElement(1, 480, 1, 1, 5, 10)

end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- Build Groups and attach Leaders
function Mission_InitGroups()
	
	
	
end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- Set local diplomacy states. Will be overwritten by options
--------------------------------------------------------------------------------
function
Mission_InitDiplomacy()
	
	--Logic.SetDiplomacyState( 1, 2, Diplomacy.Hostile )
	--Logic.SetDiplomacyState( 1, 3, Diplomacy.Hostile )
	--Logic.SetDiplomacyState( 2, 3, Diplomacy.Hostile )
	
end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- Limit the Technologies here. For example Weathermashine.
function
Mission_InitTechnologies()
	--no limitation in this map
end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- Set local resources
function S5ForestApplyOpeningStocks()
    if S5ForestOpeningStocksApplied then return end
    local resources={"Gold","Clay","Wood","Stone","Iron","Sulfur"}
    for player=1,6 do
        if Logic.PlayerGetGameState(player)==1 and
            (S5ForestReinforcements.Human(player) or S5MartialWorld.IsBot(player)) then
            for _,name in ipairs(resources) do
                local refined=ResourceType[name]
                local raw=ResourceType[name.."Raw"]
                local prior=Logic.GetPlayersGlobalResource(player,refined)
                if prior~=0 then Logic.AddToPlayersGlobalResource(player,refined,-prior) end
                local missing=10000-Logic.GetPlayersGlobalResource(player,raw)
                if missing~=0 then Logic.AddToPlayersGlobalResource(player,raw,missing) end
            end
        end
    end
    S5ForestOpeningStocksApplied=true
end

-- Read-only diagnostic observers for a regular Forest Cells game.
-- Keep callbacks compatible with saved Lua state. Resolve callback state globally.
S5GoldPlayTrace = S5GoldPlayTrace or {}

function S5GoldPlayTrace.Log(text)
    if S5GoldPlayTraceWrite then S5GoldPlayTraceWrite(text) end
end

function S5GoldPlayTrace.Tag(id)
    if not id or id==0 then return "0" end
    local dead=Logic.IsEntityDestroyed(id)
    if dead==true or dead==1 then return id..":gone" end
    return id..":"..Logic.EntityGetPlayer(id)..":"..Logic.GetEntityType(id)
end

function S5GoldPlayTrace.Active()
    return S5GoldPlayTraceWrite and XNetwork.Manager_IsGameRunning()~=1
end

function S5GoldPlayTrace_Hit()
    local trace=S5GoldPlayTrace
    trace.Hits=(trace.Hits or 0)+1
    trace.Attacker=Event.GetEntityID1()
    trace.Defender=Event.GetEntityID2 and Event.GetEntityID2() or 0
    return false
end

function S5GoldPlayTrace_Create()
    local trace=S5GoldPlayTrace
    trace.Creates=(trace.Creates or 0)+1
    trace.Created=Event.GetEntityID()
    return false
end

function S5GoldPlayTrace_Remove()
    local trace=S5GoldPlayTrace
    trace.Removes=(trace.Removes or 0)+1
    trace.Removed=Event.GetEntityID()
    return false
end

function S5GoldPlayTrace_Tick()
    local trace=S5GoldPlayTrace
    if not trace.Active() then return false end
    local tag=trace.Tag
    local player=GUI.GetPlayerID()
    local hq=S5MartialWorld.HQ(player)
    local wave=S5ForestReinforcements.State
    local parts={
        "tick t="..math.floor(Logic.GetTime()), "speed="..Game.GameTimeGetFactor(),
        "player="..player, "hq="..tag(hq),
        "leaders="..Logic.GetNumberOfLeader(player),
        "hits="..(trace.Hits or 0), "attacker="..tag(trace.Attacker), "defender="..tag(trace.Defender),
        "created="..(trace.Creates or 0), "last_created="..tag(trace.Created),
        "removed="..(trace.Removes or 0), "last_removed="..(trace.Removed or 0),
        "law="..Logic.GetTechnologyState(player,Technologies.T_S5MartialLaw),
        "wave="..(wave.Cycle or 0), "deadline="..math.floor(wave.Deadline or 0)
    }
    for bot=3,4 do
        local state=S5ForestAI.players[bot]
        if state and state.army then
            local army,order=state.army,state.ArmyOrder or {}
            local reserve=AI.Army_GetNumberOfTroops(bot,army.id)
            local sent=state.FieldArmyInitialized and AI.Army_GetNumberOfTroops(bot,army.fieldID) or 0
            local waveBot=wave.Bots[bot]
            table.insert(parts,"bot"..bot.."="..(order.Mode or "init")..":"..reserve..":"..sent
                ..":"..tag(order.ID)..":"..(state.DefendTown or 0)..":"..(waveBot and waveBot.LastRelease or 0))
        end
    end
    trace.Log(table.concat(parts," "))
    trace.Hits,trace.Creates,trace.Removes=0,0,0
    trace.Attacker,trace.Defender,trace.Created,trace.Removed=nil,nil,nil,nil
    return false
end

function S5GoldPlayTrace_Buy(category)
    local trace=S5GoldPlayTrace
    if trace.Active() then
        local selected=GUI.GetSelectedEntity()
        trace.Log("recruit t="..math.floor(Logic.GetTime()).." player="..GUI.GetPlayerID()
            .." building="..trace.Tag(selected).." category="..tostring(category))
    end
    return trace.OriginalBuy(category)
end

function S5GoldPlayTrace.Register(index,event,callback)
    local trace=S5GoldPlayTrace
    if not event then return end
    local prior=trace[index]
    local enabled=prior and Trigger.IsTriggerEnabled(prior)
    if enabled~=1 and enabled~=true then
        trace[index]=Trigger.RequestTrigger(event,"",callback,1)
    end
end

function S5GoldPlayTrace.Install(reason)
    local trace=S5GoldPlayTrace
    if not trace.Active() then return end
    if GUIAction_BuyMilitaryUnit and GUIAction_BuyMilitaryUnit~=S5GoldPlayTrace_Buy then
        trace.OriginalBuy=GUIAction_BuyMilitaryUnit
        GUIAction_BuyMilitaryUnit=S5GoldPlayTrace_Buy
    end
    trace.Register("HitTrigger",Events.LOGIC_EVENT_ENTITY_HURT_ENTITY,"S5GoldPlayTrace_Hit")
    trace.Register("CreateTrigger",Events.LOGIC_EVENT_ENTITY_CREATED,"S5GoldPlayTrace_Create")
    trace.Register("RemoveTrigger",Events.LOGIC_EVENT_ENTITY_DESTROYED,"S5GoldPlayTrace_Remove")
    trace.Register("TickTrigger",Events.LOGIC_EVENT_EVERY_SECOND,"S5GoldPlayTrace_Tick")
    trace.Log("map:"..reason.." name=ForestCells hit="..tostring(trace.HitTrigger~=nil)
        .." create="..tostring(trace.CreateTrigger~=nil).." remove="..tostring(trace.RemoveTrigger~=nil)
        .." formation_guard="..(S5GoldAIFormationStatus and S5GoldAIFormationStatus() or "missing"))
end

function S5GoldPlayTrace.OnLoad()
    local trace=S5GoldPlayTrace
    if trace.OriginalLoad then trace.OriginalLoad() end
    if not S5ForestDiplomacy then IncludeLocals("S5ForestDiplomacy") end
    S5ForestDiplomacy.Install()
    S5GlobalProductionInstall()
    S5ForestCannonCancellationInstall()
    S5ForestEnsureSouls()
    trace.Install("load")
end

S5GoldPlayTrace.OriginalStart=GameCallback_OnGameStart
function GameCallback_OnGameStart()
    local trace=S5GoldPlayTrace
    trace.OriginalStart()
    trace.Install("start")
    if Mission_OnSaveGameLoaded~=trace.OnLoad then
        trace.OriginalLoad=Mission_OnSaveGameLoaded
        Mission_OnSaveGameLoaded=trace.OnLoad
    end
end
