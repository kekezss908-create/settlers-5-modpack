--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Map Name : 			(6) IntoTheForrest
-- Author : 			Frank "dread_man" Hoffmeister
-- Script : 			Andreas Suika
--------------------------------------------------------------------------------
-- Terrain Set : 		Highland
-- Dynamic Weather : 	Summer, Rain, snow
-- Weathermashine : 	Yes 
-- Fast Game Map : 		Yes 
-- Game Mode : 			DM, TR, CH, PT 
-- Free alliances : 	Yes
-- Heroes : 			3
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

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
	--Mission_InitLocalResources()
	
	-- Init  global MP stuff
	MultiplayerTools.InitResources("normal")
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

	-- Give the test seat a large one-time starting stock in every resource.
	local IsPlayerOneHuman = false
	if XNetwork.Manager_DoesExist() == 0 then
		IsPlayerOneHuman = GUI.GetPlayerID() == 1
	else
		IsPlayerOneHuman = XNetwork.GameInformation_IsHumanPlayerAttachedToPlayerID(1) == 1
	end
	if IsPlayerOneHuman then
		Tools.GiveResouces(1, 10000, 10000, 10000, 10000, 10000, 10000)
	end

	-- Players 3 and 4 are allied built-in opponents; humans use seats 1, 2, 5 and 6.
	Script.Load("Data\\Script\\MapTools\\S5MartialWorld.lua")
	Script.Load("Data\\Script\\MapTools\\S5ForestDevelopment.lua")
	S5ForestAI_Initialize()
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
	
	-- Only summer and snow weather period
	Logic.AddWeatherElement(1, 480, 1, 1, 5, 10)
	Logic.AddWeatherElement(2, 480, 1, 2, 5, 10)
	Logic.AddWeatherElement(3, 180, 1, 3, 5, 10)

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
function
Mission_InitLocalResources()


	local HumenPlayer = XNetwork.GameInformation_GetMapMaximumNumberOfHumanPlayer()
	
	
	-- Initial Resources
	local InitGoldRaw 		= 150
	local InitClayRaw 		= 1600	
	local InitWoodRaw 		= 900
	local InitStoneRaw 		= 600
	local InitIronRaw 		= 0
	local InitSulfurRaw		= 200

	
	--Add Players Resources
	local i
	for i=1,HumenPlayer,1
	do
		Tools.GiveResouces(i, InitGoldRaw , InitClayRaw,InitWoodRaw, InitStoneRaw,InitIronRaw,InitSulfurRaw)
	end
end