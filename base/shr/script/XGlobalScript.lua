--------------------------------------------------------------------------------
-- Global script
--------------------------------------------------------------------------------
-- Set default values 

function GameCallback_SetDefaultValues()
    S5Bastion_InitializeTechnology()
    S5Bastion_InitializeCitadelMilestone()
end

--------------------------------------------------------------------------------


--------------------------------------------------------------------------------
-- Summer
--------------------------------------------------------------------------------

function GlobalScript_InitSummer()
	Logic.StopPrecipitation()
	Logic.SetWeatherState( 0 )
	Display.SetSnowStatusVelocity(-0.6)	
end

--------------------------------------------------------------------------------
-- Winter
--------------------------------------------------------------------------------
function GlobalScript_InitWinter()
	Logic.StartSnow()
	Display.SetSnowStatusVelocity(0.2)
	Logic.SetWeatherState( 2 )	
end
-- Called only by the global new-game default callback, never by GUI updates.
-- Research progress, completed research and map-provided allowed states survive.
function S5Bastion_InitializeTechnology()
 if type(Technologies)~="table" or type(Technologies.T_S5MartialLaw)~="number" then return end
 local tech=Technologies.T_S5MartialLaw
 for player=1,8 do
  local state=Logic.GetTechnologyState(player,tech)
  if state==0 or state==1 then Logic.SetTechnologyState(player,tech,2) end
 end
end

-- Native automatic milestone; never grant completed research from script.
function S5Bastion_InitializeCitadelMilestone()
 if type(Technologies)~="table" or type(Technologies.T_S5CitadelTierReached)~="number" then return end
 for player=1,8 do
  local state=Logic.GetTechnologyState(player,Technologies.T_S5CitadelTierReached)
  if state==0 or state==1 then Logic.SetTechnologyState(player,Technologies.T_S5CitadelTierReached,2) end
 end
end
