-- Standalone Legends test map. Class code is loaded by the shared addon
-- bootstrap, never embedded here. No campaign armies/quests/briefings.
Script.Load("Data\\Script\\MapTools\\Main.lua")
S5AddonArena={phase="waiting",leaders={},checks={}}
function Mission_InitDiplomacy()
    for p=1,8 do for other=1,8 do
        if p~=other then Logic.SetDiplomacyState(p,other,Diplomacy.Neutral) end
    end end
end
function Mission_InitPlayerColorMapping() end
function Mission_InitResources() Tools.GiveResouces(1,10000,10000,10000,10000,10000,10000) end
function Mission_InitTechnologies()
    -- Test-map permissions only; never modify stock mission scripts.
    for name,id in pairs(Technologies) do
        if type(name)=="string" and string.sub(name,1,3)=="MU_" then Logic.SetTechnologyState(1,id,2) end
    end
    Logic.SetTechnologyState(1,Technologies.T_BetterTrainingBarracks,2)
end
function Mission_InitAI() end
function Mission_InitWeatherGfxSets()
    Display.SetRenderUseGfxSets(1);WeatherSets_SetupNormal(1)
end
function Mission_InitWeather() Logic.AddWeatherElement(1,700,1,1,5,10) end
function Mission_FirstMapAction() StartSimpleJob("S5AddonArenaJob") end
function S5AddonArenaJob()
    local a=S5AddonArena
    if not S5PaladinGlobal or S5PaladinGlobal.status~="ready" then return false end
    if a.phase=="waiting" then
        if GUI.GetPlayerID()~=1 then a.phase="refused-owner";return true end
        a.phase="placing";a.start=Logic.GetTime()
        for rank=1,4 do
            local cap=rank<=2 and 4 or 8
            local id=AI.Entity_CreateFormation(1,Entities["PU_S5PaladinLeader"..rank],0,cap,24400+rank*600,25400,0,0,0,cap)
            if type(id)~="number" or id<=0 then a.phase="refused-create-"..rank;return true end
            a.leaders[rank]=id
            Logic.SetEntityName(id,"ArenaPaladin"..rank)
        end
        -- One representative of every stock top-panel class, separate from
        -- the four full Paladin squads. Existing serfs occupy their own cell.
        a.stockTypes={"PU_LeaderSword1","PU_LeaderPoleArm1","PU_LeaderBow1","PU_LeaderCavalry1",
            "PU_LeaderHeavyCavalry1","PU_LeaderRifle1","PV_Cannon1","PU_Scout","PU_Thief"}
        a.stockUnits={}
        for i=1,table.getn(a.stockTypes) do
            local typ=Entities[a.stockTypes[i]]
            if type(typ)~="number" then a.phase="refused-stock-type-"..i;return true end
            local id=Logic.CreateEntity(typ,23000+i*550,26400,0,1)
            if type(id)~="number" or id<=0 then a.phase="refused-stock-create-"..i;return true end
            a.stockUnits[i]=id
        end
        return false
    elseif a.phase=="placing" and Logic.GetTime()>=a.start+3 then
        local sector=nil
        for rank=1,4 do
            local id=a.leaders[rank];local cap=rank<=2 and 4 or 8
            local x,y=Logic.GetEntityPosition(id)
            local valid=Logic.GetEntityType(id)==Entities["PU_S5PaladinLeader"..rank] and
                Logic.LeaderGetNumberOfSoldiers(id)==cap and Logic.LeaderGetMaxNumberOfSoldiers(id)==cap and
                math.abs(x-(24400+rank*600))<=30 and math.abs(y-25400)<=30 and Logic.GetSector(id)>0
            if sector and Logic.GetSector(id)~=sector then valid=false end
            sector=sector or Logic.GetSector(id)
            a.checks[rank]=valid
            if not valid then a.phase="refused-placement-"..rank;return true end
        end
        a.phase="ready";a.sector=sector
        GUI.ClearSelection();GUI.SetSelectedEntity(a.leaders[1])
        Input.GameMode();GUI.ActivateSelectionState();Mouse.CursorShow();Mouse.CursorSet(10)
        gvCamera.DefaultFlag=1;Camera.ScrollSetLookAt(25900,25400);Camera.ZoomSetFactor(0.7)
        return true
    end
    return false
end

-- Temporary visual gallery, appended ONLY to the standalone test arena.
-- No gameplay/research/save hooks, campaign edits, instant-exit or healing.
S5TexturePilot={phase="waiting",ids={}}
S5TexturePilot.first=Mission_FirstMapAction
function Mission_FirstMapAction()
    S5TexturePilot.first()
    StartSimpleJob("S5TexturePilotJob")
end
function S5TexturePilotJob()
    local a=S5TexturePilot
    if a.phase=="waiting" then
        if not S5AddonArena or S5AddonArena.phase~="ready" then return false end
        if GUI.GetPlayerID()~=1 then a.phase="refused-player";return true end
        a.phase="placing"
        a.ids[1]=AI.Entity_CreateFormation(1,Entities.PU_LeaderSword3,0,8,25000,27600,0,0,0,8)
        if type(a.ids[1])~="number" or a.ids[1]<=0 then a.phase="refused-sword";return true end
        a.ids[2]=Logic.CreateEntity(Entities.PU_Serf,26200,27600,180,1)
        if type(a.ids[2])~="number" or a.ids[2]<=0 then a.phase="refused-serf";return true end
        a.ids[3]=Logic.CreateEntity(Entities.PU_Hero1c,27400,27600,180,1)
        if type(a.ids[3])~="number" or a.ids[3]<=0 then a.phase="refused-dario";return true end
        for i=1,3 do Logic.SetEntityName(a.ids[i],"TexturePilot"..i) end
        return false
    elseif a.phase=="placing" then
        local types={Entities.PU_LeaderSword3,Entities.PU_Serf,Entities.PU_Hero1c}
        for i=1,3 do
            if Logic.GetEntityType(a.ids[i])~=types[i] or Logic.GetSector(a.ids[i])<=0 then
                a.phase="refused-placement";return true
            end
        end
        if Logic.LeaderGetNumberOfSoldiers(a.ids[1])~=8 then a.phase="refused-squad";return true end
        a.phase="ready"
        GUI.ClearSelection();GUI.SetSelectedEntity(a.ids[1])
        Camera.ScrollSetLookAt(26300,27600);Camera.ZoomSetFactor(0.65)
        return true
    end
    return true
end
