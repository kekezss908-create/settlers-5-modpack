-- Separate duel map: TWO squads only, no gallery/heroes/serfs/other troops.
-- Shared Paladin code remains global. No copied class implementation here.
Script.Load("Data\\Script\\MapTools\\Main.lua")
S5PaladinDuel={phase="waiting",known={},hits=0,foreign_hits=0}
function Mission_InitDiplomacy()
    for p=1,8 do for other=1,8 do
        if p~=other then Logic.SetDiplomacyState(p,other,Diplomacy.Neutral) end
    end end
end
function Mission_InitPlayerColorMapping() end
function Mission_InitResources() Tools.GiveResouces(1,10000,10000,10000,10000,10000,10000) end
function Mission_InitTechnologies() end
function Mission_InitAI() end
function Mission_InitWeatherGfxSets() Display.SetRenderUseGfxSets(1);WeatherSets_SetupNormal(1) end
function Mission_InitWeather() Logic.AddWeatherElement(1,700,1,1,5,10) end
function Mission_FirstMapAction() StartSimpleJob("S5PaladinDuelJob") end
function S5PaladinDuelAlive(id)
    if type(id)~="number" or id<=0 then return false end
    local dead=Logic.IsEntityDestroyed(id);return dead~=true and dead~=1
end
function S5PaladinDuelHurt()
    local a=S5PaladinDuel
    local source,target=Event.GetEntityID1(),Event.GetEntityID2()
    a.hits=a.hits+1
    if not a.known[source] or not a.known[target] then a.foreign_hits=a.foreign_hits+1 end
    return false
end
function S5PaladinDuelStart()
    local a=S5PaladinDuel
    if a.phase~="ready" then return false end
    Logic.SetDiplomacyState(1,8,Diplomacy.Hostile);Logic.SetDiplomacyState(8,1,Diplomacy.Hostile)
    a.phase="fighting";a.started=Logic.GetTime()
    Logic.GroupAttack(a.paladin,a.sword);Logic.GroupAttack(a.sword,a.paladin)
    return true
end
function S5PaladinDuelJob()
    local a=S5PaladinDuel;local now=Logic.GetTime()
    if a.phase=="waiting" then
        if not S5PaladinGlobal or S5PaladinGlobal.status~="ready" then return false end
        if GUI.GetPlayerID()~=1 then a.phase="failed-owner";return true end
        a.paladin=AI.Entity_CreateFormation(1,Entities.PU_S5PaladinLeader4,0,8,25000,27400,0,0,0,8)
        a.sword=AI.Entity_CreateFormation(8,Entities.PU_LeaderSword4,0,8,25800,27400,0,0,0,8)
        a.groups={a.paladin,a.sword}
        for group=1,2 do
            local id=a.groups[group]
            if not S5PaladinDuelAlive(id) then a.phase="failed-create";return true end
            local members={Logic.GetSoldiersAttachedToLeader(id)}
            if members[1]~=8 then a.phase="failed-count";return true end
            a.known[id]=true
            for i=2,members[1]+1 do a.known[members[i]]=true end
        end
        Logic.SetEntityName(a.paladin,"DuelPaladinIV");Logic.SetEntityName(a.sword,"DuelSwordIV")
        a.trigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_ENTITY_HURT_ENTITY,"","S5PaladinDuelHurt",1)
        a.ready_at=now;a.phase="ready"
        GUI.ClearSelection();GUI.SetSelectedEntity(a.paladin)
        Input.GameMode();GUI.ActivateSelectionState();Mouse.CursorShow();Mouse.CursorSet(10)
        gvCamera.DefaultFlag=1;Camera.ScrollSetLookAt(25400,27400);Camera.ZoomSetFactor(0.8)
        return false
    elseif a.phase=="ready" then
        -- Automatic benches own the start/flag sequence; manual map waits5s.
        if not S5BenchConfig and now>=a.ready_at+5 then S5PaladinDuelStart() end
    elseif a.phase=="fighting" then
        local own,enemy=S5PaladinDuelAlive(a.paladin),S5PaladinDuelAlive(a.sword)
        if not own or not enemy then
            a.ended=now;a.winner=own and "Paladins" or enemy and "Swords" or "Draw"
            Logic.SetDiplomacyState(1,8,Diplomacy.Neutral);Logic.SetDiplomacyState(8,1,Diplomacy.Neutral)
            a.phase="finished";return true
        end
    end
    return false
end
