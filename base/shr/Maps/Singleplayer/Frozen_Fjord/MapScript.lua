S5BenchConfig={["auto_quit"]=false,["capacities"]={4,4,8,8},["combat"]=false,["exit_delay"]=0,["formation"]=false,["game_timeout"]=35,["leaders"]={"PU_S5PaladinLeader1","PU_S5PaladinLeader2","PU_S5PaladinLeader3","PU_S5PaladinLeader4"},["log_path"]="D:\092GhidraProjects\092Settlers5Mod\092runtime\092bench\092paladins-v6-manual-20261017-134830-ff2e7eb0\092game-events.jsonl",["quiet"]=true,["retain_units"]=true,["run_id"]="paladins-v6-manual-20261017-134830-ff2e7eb0",["sample_seconds"]=1,["screen_transport"]=false,["show_units"]=false,["skip_intro"]=true,["spawn_units"]=true,["verification_token"]="612264"}
-- Authored rectangular destination planner. This is not the recovered native algorithm.
S5FormationGrid = {}

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < 1000000000
end

function S5FormationGrid.Plan(ids, options)
    local n = table.getn(ids)
    if n < 1 or n > 256 then error("Expected 1..256 leader IDs") end
    local columns = options.columns
    if not finite(columns) or columns < 1 or columns > 256 or columns ~= math.floor(columns) then
        error("columns must be an integer in 1..256")
    end
    local rows = math.ceil(n / columns)
    if options.rows ~= nil then
        if not finite(options.rows) or options.rows < rows or options.rows > 256 or options.rows ~= math.floor(options.rows) then
            error("rows must cover every leader and be at most 256")
        end
        rows = options.rows
    end
    for _, key in ipairs({"x", "y", "angle", "columnSpacing", "rowSpacing"}) do
        if not finite(options[key]) then error("Invalid " .. key) end
    end
    if options.columnSpacing <= 0 or options.rowSpacing <= 0 then error("Spacing must be positive") end
    local seen = {}
    for i = 1, n do
        local id = ids[i]
        if not finite(id) or id < 1 or id ~= math.floor(id) or seen[id] then error("Invalid or duplicate ID") end
        seen[id] = true
    end
    local result = {columns = columns, rows = rows, usedRows = math.ceil(n / columns), slots = {}}
    local radians = options.angle * math.pi / 180
    local c, s = math.cos(radians), math.sin(radians)
    for i = 1, n do
        local row = math.floor((i - 1) / columns)
        local column = math.mod(i - 1, columns)
        local inRow = math.min(columns, n - row * columns)
        local dx = (column - (inRow - 1) / 2) * options.columnSpacing
        local dy = (row - (rows - 1) / 2) * options.rowSpacing
        local x = options.x + dx * c - dy * s
        local y = options.y + dx * s + dy * c
        if not finite(x) or not finite(y) then error("Destination exceeds numeric bounds") end
        result.slots[i] = {id = ids[i], x = x, y = y, row = row, column = column}
    end
    return result
end

-- Configuration-driven singleplayer bench layered over working Paladins.
-- io is used only if the game already exposes it; no libraries are injected.
S5Bench={phase=0,sequence=0,owned={},checks={},lastStep="start",lastBeat=0}

function S5Bench.Json(value,depth)
    depth=depth or 0
    if depth>12 then error("telemetry depth") end
    local t=type(value)
    if t=="nil" then return "null" end
    if t=="boolean" then return value and "true" or "false" end
    if t=="number" then
        if value~=value or math.abs(value)>1000000000000 then return "null" end
        return tostring(value)
    end
    if t=="string" then
        local s=string.gsub(value,"\\","\\\\")
        s=string.gsub(s,'"','\\"');s=string.gsub(s,"\n","\\n");s=string.gsub(s,"\r","\\r");s=string.gsub(s,"\t","\\t")
        return '"'..s..'"'
    end
    if t~="table" then return '"unsupported"' end
    -- Lua5.0 table.getn honors a named 'n' field. Such a record is an object,
    -- not an array of nils; check named keys before applying legacy getn.
    local named=false;for key in pairs(value) do if type(key)=="string" then named=true;break end end
    local n=not named and table.getn(value) or 0;local items={}
    if n>0 then
        for i=1,n do table.insert(items,S5Bench.Json(value[i],depth+1)) end
        return "["..table.concat(items,",").."]"
    end
    local keys={};for key in pairs(value) do if type(key)=="string" then table.insert(keys,key) end end
    table.sort(keys)
    for i=1,table.getn(keys) do table.insert(items,S5Bench.Json(keys[i])..":"..S5Bench.Json(value[keys[i]],depth+1)) end
    return "{"..table.concat(items,",").."}"
end

function S5Bench.Emit(kind,data)
    local b=S5Bench;b.sequence=b.sequence+1
    local record={schema=1,run=S5BenchConfig.run_id,sequence=b.sequence,time=Logic.GetTime(),kind=kind,data=data or {}}
    table.insert(b.events,record)
    local line=S5Bench.Json(record).."\n"
    if type(io)=="table" and type(io.open)=="function" then
        local file=io.open(S5BenchConfig.log_path,"a")
        if file then
            local ok=file:write(line);file:close()
            if ok then b.logTransport="file" end
        end
    end
    if b.logTransport~="file" then b.logTransport="screen" end
    if not S5BenchConfig.quiet then GUI.AddNote("BENCH "..kind.." "..(data and data.status or "")) end
end

function S5Bench.Check(name,ok,data)
    local result={name=name,pass=ok}
    -- Preserve failure details in the final CRC packet; the preceding frame may
    -- be replaced before the host can sample it. Successful checks stay compact.
    if not ok and data then result.observed=data end
    table.insert(S5Bench.checks,result)
    S5Bench.Emit("check",{name=name,status=ok and "pass" or "fail",observed=data or {}})
    return ok
end

function S5Bench.Dead(id)
    local v=Logic.IsEntityDestroyed(id)
    return v==true or v==1
end

function S5Bench.Snapshot(id)
    if S5Bench.Dead(id) then return {id=id,destroyed=true} end
    local x,y=Logic.GetEntityPosition(id)
    local record={id=id,type=Logic.GetEntityType(id),owner=Logic.EntityGetPlayer(id),x=x,y=y,
        hp=Logic.GetEntityHealth(id),max_hp=Logic.GetEntityMaxHealth(id)}
    if Logic.IsLeader(id)==1 then
        record.soldiers=Logic.LeaderGetNumberOfSoldiers(id);record.capacity=Logic.LeaderGetMaxNumberOfSoldiers(id)
        record.damage=Logic.GetEntityDamage(id);record.armor=Logic.GetEntityArmor(id)
    end
    return record
end

function S5Bench.Points(count)
    local hero=Logic.GetEntityIDByName("Dario");local x,y=Logic.GetEntityPosition(hero)
    local xmax,ymax=Logic.WorldGetSize();local result={}
    local offsets={{1,0},{0,1},{-1,0},{0,-1},{0.7,0.7},{-0.7,0.7},{0.7,-0.7},{-0.7,-0.7}}
    for ring=1,4 do
        local radius=700+ring*450
        for i=1,8 do
            local px,py=x+offsets[i][1]*radius,y+offsets[i][2]*radius
            local clear=px>600 and py>600 and px<xmax-600 and py<ymax-600
            for j=1,table.getn(result) do
                local dx,dy=px-result[j].x,py-result[j].y
                if dx*dx+dy*dy<490000 then clear=false end
            end
            if clear then
                for player=1,8 do
                    local list={Logic.GetPlayerEntitiesInArea(player,0,px,py,500,16)}
                    if type(list[1])~="number" or list[1]>=16 then clear=false;break end
                    for k=2,list[1]+1 do if Logic.IsBuilding(list[k])==1 then clear=false end end
                    if not clear then break end
                end
            end
            if clear then table.insert(result,{x=px,y=py});if table.getn(result)==count then return result end end
        end
    end
    return nil
end

function S5Bench.Cleanup()
    for i=1,table.getn(S5Bench.owned) do
        local row=S5Bench.owned[i]
        if not S5Bench.Dead(row.id) and Logic.EntityGetPlayer(row.id)==row.owner then Logic.DestroyGroupByLeader(row.id) end
    end
end

function S5Bench.Finish(status)
    local b=S5Bench
    if b.finished then return true end
    for i=1,table.getn(b.checks) do if not b.checks[i].pass then status="failed" end end
    b.phase=-99;b.lastStep="finish-summary"
    local passed=0;for i=1,table.getn(b.checks) do if b.checks[i].pass then passed=passed+1 end end
    if not S5BenchConfig.quiet then
        GUI.AddNote("S5BENCH RESULT "..status.." "..passed.."/"..table.getn(b.checks))
        GUI.AddNote("S5BENCH RUN "..S5BenchConfig.run_id)
    end
    local outcome=string.sub(status,1,6)=="passed" and passed==table.getn(b.checks) and "PASS" or "FAIL"
    if not S5BenchConfig.quiet then GUI.AddNote("TEST "..(S5BenchConfig.verification_token or "000000").." RESULT "..passed.." / "..table.getn(b.checks).." "..outcome) end
    b.lastStep="finish-emit"
    S5Bench.Emit("finished",{status=status,checks=b.checks,transport=b.logTransport,
        animation_validation="manual-required",pathfinding_attribution="not-inferred",multiplayer="not-tested"})
    b.lastStep="finish-cleanup"
    if not S5BenchConfig.retain_units then S5Bench.Cleanup() end
    b.lastStep="finish-screen"
    if S5BenchConfig.screen_transport then S5BenchScreenJob() end
    if S5BenchConfig.retain_units then gvCamera.DefaultFlag=1 end
    b.finished=true;b.phase=90;b.finishTime=Logic.GetTime();b.lastStep="finished"
    return true
end

function S5BenchJob()
    local b=S5Bench;b.lastBeat=Logic.GetTime()
    if b.finished or b.phase==-99 then return true end
    if b.phase==0 then
        if S5BenchConfig.skip_intro and not b.introSkipped and type(briefingBook)=="table" and
           briefingBook[1]~=nil and type(EndBriefing)=="function" and IsBriefingActive() then
            b.lastStep="end-briefing";b.phase=-99
            -- EndBriefing clears jobId but only its natural caller ends the trigger.
            -- Stop it first: a skipped briefing must not keep running on a nil book.
            if briefingState.jobId ~= nil then EndJob(briefingState.jobId) end
            EndBriefing();b.introSkipped=true;b.phase=0
            S5Bench.Emit("intro-ended",{status="observed"})
            return false -- resume normal input on the following game tick
        end
        if S5BenchConfig.skip_intro and b.introSkipped and not b.cursorRestored then
            if IsBriefingActive() or gvInterfaceCinematicFlag == 1 then return false end
            Input.GameMode()
            GUI.ActivateSelectionState()
            Mouse.CursorShow()
            Mouse.CursorSet(10)
            b.cursorRestored=true
            S5Bench.Emit("cursor-restored",{status="calls-completed",visibility="manual-check-required"})
        end
        if not S5PaladinRecruit or not S5PaladinRecruit.enabled then return false end
        b.phase=-99;b.lastStep="ready"
        local mode=XNetwork.Manager_DoesExist()
        if (mode~=0 and mode~=false) or GUI.GetPlayerID()~=1 then
            S5Bench.Check("singleplayer",false);return S5Bench.Finish("failed")
        end
        S5Bench.Emit("ready",{status="observed",class="Paladins",retained_identifiers=true})
        local barracks=S5Bench.Snapshot(S5PaladinRecruit.barracks)
        local forge=S5Bench.Snapshot(S5PaladinRecruit.forge)
        S5Bench.Check("barracks-II",barracks.type==Entities.PB_Barracks2 and Logic.IsConstructionComplete(barracks.id)==1,barracks)
        S5Bench.Check("forge-III",forge.type==Entities.PB_Blacksmith3 and Logic.IsConstructionComplete(forge.id)==1,forge)
        for rank=1,4 do
            local typ=Entities[S5BenchConfig.leaders[rank]]
            if not S5Bench.Check("class-rank-registered-"..rank,type(typ)=="number" and typ>0) then
                return S5Bench.Finish("failed")
            end
        end
        if not S5BenchConfig.spawn_units then return S5Bench.Finish("passed-observation") end
        b.lastStep="placement"
        local points=S5Bench.Points(S5BenchConfig.combat and 5 or 4)
        if not points then S5Bench.Check("arena-positions",false);return S5Bench.Finish("failed") end
        for rank=1,4 do
            b.lastStep="create-rank-"..rank
            local p=points[rank];local typ=Entities[S5BenchConfig.leaders[rank]];local capacity=S5BenchConfig.capacities[rank]
            local id=AI.Entity_CreateFormation(1,typ,0,capacity,p.x,p.y,0,0,0,capacity)
            if type(id)~="number" or id<=0 then S5Bench.Check("spawn-"..rank,false);return S5Bench.Finish("failed") end
            table.insert(b.owned,{id=id,owner=1});local row=S5Bench.Snapshot(id)
            if not S5Bench.Check("spawn-"..rank,row.type==typ and row.owner==1 and row.soldiers==capacity,row) then return S5Bench.Finish("failed") end
            local expected=S5PaladinStatProfile and S5PaladinStatProfile[rank] or {hp=260,damage=14+2*rank,armor=rank+1}
            if not S5Bench.Check("stats-"..rank,row.hp==expected.hp and row.max_hp==expected.hp and row.damage==expected.damage and row.armor==expected.armor,row) then return S5Bench.Finish("failed") end
        end
        if S5BenchConfig.formation then
            local ids={};for i=1,4 do ids[i]=b.owned[i].id end
            local p=points[1]
            local xmax,ymax=Logic.WorldGetSize()
            local centerX=math.max(1000,math.min(xmax-1000,p.x));local centerY=math.max(1000,math.min(ymax-1000,p.y))
            local plan=S5FormationGrid.Plan(ids,{columns=4,x=centerX,y=centerY,angle=0,columnSpacing=400,rowSpacing=500})
            for i=1,4 do Logic.GroupAttackMove(plan.slots[i].id,plan.slots[i].x,plan.slots[i].y,-1) end
            S5Bench.Emit("formation-issued",{status="command-issued",method="authored-grid-not-native-recovery",plan=plan})
        end
        if S5BenchConfig.combat then
            b.lastStep="combat-create"
            local p=points[5];local id=AI.Entity_CreateFormation(2,Entities.PU_LeaderSword4,0,8,p.x,p.y,0,0,0,8)
            if type(id)~="number" or id<=0 then S5Bench.Check("enemy-spawn",false);return S5Bench.Finish("failed") end
            table.insert(b.owned,{id=id,owner=2});b.enemy=id;b.target=b.owned[1].id
            Logic.GroupAttack(id,b.target)
            S5Bench.Emit("attack-issued",{status="command-issued",enemy=id,target=b.target})
        end
        if S5BenchConfig.show_units and S5BenchConfig.auto_quit then
            b.motionOrigins={}
            for i=1,4 do
                local id=b.owned[i].id;local x,y=Logic.GetEntityPosition(id)
                b.motionOrigins[i]={x=x,y=y};Logic.GroupAttackMove(id,x+80,y+80,-1)
            end
            S5Bench.Emit("movement-issued",{status="command-issued",native_outcome="not-yet-observed"})
        end
        if S5BenchConfig.show_units then
            local x,y=Logic.GetEntityPosition(b.owned[1].id);Camera.ScrollSetLookAt(x,y);GUI.SetSelectedEntity(b.owned[1].id)
            gvCamera.DefaultFlag=0
            Camera.ZoomSetDistanceGameTimeSynced(1200);Camera.ZoomSetFOV(48);Camera.ZoomSetAngle(36)
        end
        b.started=Logic.GetTime();b.phase=1;b.lastStep="sampling"
        return false
    end
    if b.phase==1 then
        b.phase=-99;b.lastStep="snapshot"
        if S5BenchConfig.show_units then
            local rank=math.min(4,1+math.floor((Logic.GetTime()-b.started)/2))
            local id=b.owned[rank].id
            if not S5Bench.Dead(id) then
                local x,y=Logic.GetEntityPosition(id);Camera.ScrollSetLookAt(x,y);GUI.SetSelectedEntity(id)
                Camera.ZoomSetDistanceGameTimeSynced(1200)
            end
        end
        local records={}
        for i=1,table.getn(b.owned) do table.insert(records,S5Bench.Snapshot(b.owned[i].id)) end
        S5Bench.Emit("sample",{status="observed",entities=records,damage_attribution="not-asserted"})
        if b.enemy and not S5Bench.Dead(b.enemy) and not S5Bench.Dead(b.target) then Logic.GroupAttack(b.enemy,b.target) end
        if Logic.GetTime()>=b.started+S5BenchConfig.sample_seconds then
            if b.motionOrigins then
                local moved=0
                for i=1,4 do
                    local row=records[i];local p=b.motionOrigins[i]
                    if row.x and (row.x-p.x)^2+(row.y-p.y)^2>100 then moved=moved+1 end
                end
                S5Bench.Check("native-movement-observed",moved>0,{moved=moved,total=4,all_paths_required=false})
            end
            return S5Bench.Finish("passed-structure-observed-behavior")
        end
        b.phase=1;return false
    end
    return true
end

function S5BenchWatchJob()
    local b=S5Bench;local now=Logic.GetTime()
    if b.finished then
        if S5BenchConfig.auto_quit and now>b.finishTime then Framework.ExitGame();return true end
        if S5BenchConfig.auto_quit and now>=b.bootTime+S5BenchConfig.game_timeout+S5BenchConfig.exit_delay then Framework.ExitGame();return true end
        return not S5BenchConfig.auto_quit
    end
    if (b.phase==-99 and now>=b.lastBeat+5) or now>=b.bootTime+S5BenchConfig.game_timeout then
        S5Bench.Finish("runtime-incomplete-"..b.lastStep)
    end
    return false
end

function S5Bench.Start()
    S5Bench.events={};S5Bench.bootTime=Logic.GetTime();S5Bench.lastBeat=S5Bench.bootTime
    S5Bench.Emit("boot",{status="observed",io_open_available=type(io)=="table" and type(io.open)=="function"})
    if S5BenchConfig.screen_transport then StartSimpleJob("S5BenchScreenJob") end
    StartSimpleJob("S5BenchJob");StartSimpleJob("S5BenchWatchJob")
end

-- S5_PALADIN_TECHNOLOGIES_BEGIN
-- ASCII Lua source with explicit UTF-8/CP1251 UI byte strings.
S5PaladinLocale={strings={},encoding=nil}
S5PaladinLocale.strings[" -> "]={utf8="\032\226\134\146\032",cp1251="\032\045\062\032"}
S5PaladinLocale.strings[" HP="]={utf8="\032\208\183\208\180\208\190\209\128\208\190\208\178\209\140\208\181\061",cp1251="\032\231\228\238\240\238\226\252\229\061"}
S5PaladinLocale.strings[" armor="]={utf8="\032\208\177\209\128\208\190\208\189\209\143\061",cp1251="\032\225\240\238\237\255\061"}
S5PaladinLocale.strings[" attached="]={utf8="\032\208\191\209\128\208\184\209\129\208\190\208\181\208\180\208\184\208\189\208\181\208\189\208\190\061",cp1251="\032\239\240\232\241\238\229\228\232\237\229\237\238\061"}
S5PaladinLocale.strings[" enemy HP drops="]={utf8="\032\208\191\208\190\209\130\208\181\209\128\209\143\032\208\183\208\180\208\190\209\128\208\190\208\178\209\140\209\143\032\208\178\209\128\208\176\208\179\208\190\208\178\061",cp1251="\032\239\238\242\229\240\255\032\231\228\238\240\238\226\252\255\032\226\240\224\227\238\226\061"}
S5PaladinLocale.strings[" enemy removals="]={utf8="\032\208\191\208\190\208\179\208\184\208\177\208\187\208\190\032\208\178\209\128\208\176\208\179\208\190\208\178\061",cp1251="\032\239\238\227\232\225\235\238\032\226\240\224\227\238\226\061"}
S5PaladinLocale.strings[" groups=3; no weak wave"]={utf8="\059\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\209\133\032\208\190\209\130\209\128\209\143\208\180\208\190\208\178\032\226\128\148\032\051",cp1251="\059\032\226\240\224\230\229\241\234\232\245\032\238\242\240\255\228\238\226\032\151\032\051"}
S5PaladinLocale.strings[" guard soldier removals="]={utf8="\032\208\191\208\190\208\179\208\184\208\177\208\187\208\190\032\209\129\208\178\208\190\208\184\209\133\032\208\177\208\190\208\185\209\134\208\190\208\178\061",cp1251="\032\239\238\227\232\225\235\238\032\241\226\238\232\245\032\225\238\233\246\238\226\061"}
S5PaladinLocale.strings[" soldiers=4 damage="]={utf8="\032\208\177\208\190\208\185\209\134\208\190\208\178\061\052\032\209\131\209\128\208\190\208\189\061",cp1251="\032\225\238\233\246\238\226\061\052\032\243\240\238\237\061"}
S5PaladinLocale.strings[" x="]={utf8="\032\208\186\208\190\208\190\209\128\208\180\208\184\208\189\208\176\209\130\208\176\032\208\165\061",cp1251="\032\234\238\238\240\228\232\237\224\242\224\032\213\061"}
S5PaladinLocale.strings[" y="]={utf8="\032\208\186\208\190\208\190\209\128\208\180\208\184\208\189\208\176\209\130\208\176\032\208\163\061",cp1251="\032\234\238\238\240\228\232\237\224\242\224\032\211\061"}
S5PaladinLocale.strings["<nil>"]={utf8="\060\208\189\208\181\209\130\032\208\183\208\189\208\176\209\135\208\181\208\189\208\184\209\143\062",cp1251="\060\237\229\242\032\231\237\224\247\229\237\232\255\062"}
S5PaladinLocale.strings["CHECK_APIS"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\191\209\128\208\190\208\178\208\181\209\128\209\143\209\142\032\209\128\208\181\208\182\208\184\208\188\032\208\184\208\179\209\128\209\139\032\208\184\032\209\132\209\131\208\189\208\186\209\134\208\184\208\184\032\208\176\209\130\208\176\208\186\208\184",cp1251="\207\224\235\224\228\232\237\058\032\239\240\238\226\229\240\255\254\032\240\229\230\232\236\032\232\227\240\251\032\232\032\244\243\237\234\246\232\232\032\224\242\224\234\232"}
S5PaladinLocale.strings["DEAD "]={utf8="\208\159\208\190\208\179\208\184\208\177\058\032",cp1251="\207\238\227\232\225\058\032"}
S5PaladinLocale.strings["DISPLAY_TEST"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\226\128\148\032\208\191\209\128\208\190\208\178\208\181\209\128\208\186\208\176\032\209\128\209\131\209\129\209\129\208\186\208\190\208\179\208\190\032\209\130\208\181\208\186\209\129\209\130\208\176",cp1251="\207\224\235\224\228\232\237\032\151\032\239\240\238\226\229\240\234\224\032\240\243\241\241\234\238\227\238\032\242\229\234\241\242\224"}
S5PaladinLocale.strings["Dario absent"]={utf8="\208\148\208\176\209\128\208\184\208\190\032\208\189\208\181\032\208\189\208\176\208\185\208\180\208\181\208\189",cp1251="\196\224\240\232\238\032\237\229\032\237\224\233\228\229\237"}
S5PaladinLocale.strings["ENEMY_TIMER"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\180\208\190\032\208\191\208\190\209\143\208\178\208\187\208\181\208\189\208\184\209\143\032\209\130\209\128\209\145\209\133\032\208\178\209\128\208\176\208\179\208\190\208\178\032\208\190\209\129\209\130\208\176\208\187\208\190\209\129\209\140\032\053\032\208\184\208\179\209\128\208\190\208\178\209\139\209\133\032\209\129\208\181\208\186\209\131\208\189\208\180",cp1251="\207\224\235\224\228\232\237\058\032\228\238\032\239\238\255\226\235\229\237\232\255\032\242\240\184\245\032\226\240\224\227\238\226\032\238\241\242\224\235\238\241\252\032\053\032\232\227\240\238\226\251\245\032\241\229\234\243\237\228"}
S5PaladinLocale.strings["GUARD SOLDIERS "]={utf8="\208\145\208\190\208\185\209\134\208\190\208\178\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\058\032",cp1251="\193\238\233\246\238\226\032\239\224\235\224\228\232\237\224\058\032"}
S5PaladinLocale.strings["Guard v3"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189",cp1251="\207\224\235\224\228\232\237"}
S5PaladinLocale.strings["HP "]={utf8="\208\151\208\180\208\190\209\128\208\190\208\178\209\140\208\181\058\032",cp1251="\199\228\238\240\238\226\252\229\058\032"}
S5PaladinLocale.strings["HP contract differs"]={utf8="\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\208\191\209\128\208\190\209\135\208\184\209\130\208\176\209\130\209\140\032\208\183\208\180\208\190\209\128\208\190\208\178\209\140\208\181",cp1251="\237\229\032\243\228\224\235\238\241\252\032\239\240\238\247\232\242\224\242\252\032\231\228\238\240\238\226\252\229"}
S5PaladinLocale.strings["PLACEMENT_BAD"]={utf8="\208\159\208\190\208\184\209\129\208\186\032\208\188\208\181\209\129\209\130\208\176\058\032\209\132\209\131\208\189\208\186\209\134\208\184\209\143\032\208\191\209\128\208\190\208\178\208\181\209\128\208\186\208\184\032\208\183\208\180\208\176\208\189\208\184\208\185\032\208\178\208\181\209\128\208\189\209\131\208\187\208\176\032\208\189\208\181\208\191\208\190\208\189\209\143\209\130\208\189\208\190\208\181\032\208\183\208\189\208\176\209\135\208\181\208\189\208\184\208\181",cp1251="\207\238\232\241\234\032\236\229\241\242\224\058\032\244\243\237\234\246\232\255\032\239\240\238\226\229\240\234\232\032\231\228\224\237\232\233\032\226\229\240\237\243\235\224\032\237\229\239\238\237\255\242\237\238\229\032\231\237\224\247\229\237\232\229"}
S5PaladinLocale.strings["POSITIONS_READY"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\130\209\128\208\184\032\208\188\208\181\209\129\209\130\208\176\032\208\189\208\176\208\185\208\180\208\181\208\189\209\139\044\032\209\129\208\190\208\183\208\180\208\176\209\142\032\208\191\209\128\208\190\209\130\208\184\208\178\208\189\208\184\208\186\208\190\208\178",cp1251="\207\224\235\224\228\232\237\058\032\242\240\232\032\236\229\241\242\224\032\237\224\233\228\229\237\251\044\032\241\238\231\228\224\254\032\239\240\238\242\232\226\237\232\234\238\226"}
S5PaladinLocale.strings["Paladin"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189",cp1251="\207\224\235\224\228\232\237"}
S5PaladinLocale.strings["Paladin soldier"]={utf8="\208\145\208\190\208\181\209\134\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176",cp1251="\193\238\229\246\032\239\224\235\224\228\232\237\224"}
S5PaladinLocale.strings["S5 GUARD BATTLE "]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\177\208\190\208\185\032\226\128\148\032",cp1251="\207\224\235\224\228\232\237\058\032\225\238\233\032\151\032"}
S5PaladinLocale.strings["S5 GUARD CREATE leader"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\129\208\190\208\183\208\180\208\176\208\189\208\184\208\181\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\176",cp1251="\207\224\235\224\228\232\237\058\032\241\238\231\228\224\237\232\229\032\234\238\236\224\237\228\232\240\224"}
S5PaladinLocale.strings["S5 GUARD CREATE soldier "]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\129\208\190\208\183\208\180\208\176\208\189\208\184\208\181\032\208\177\208\190\208\185\209\134\208\176\032\226\132\150",cp1251="\207\224\235\224\228\232\237\058\032\241\238\231\228\224\237\232\229\032\225\238\233\246\224\032\185"}
S5PaladinLocale.strings["S5 GUARD GROUP VERIFIED leader="]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\190\209\130\209\128\209\143\208\180\032\208\179\208\190\209\130\208\190\208\178\044\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\032\226\132\150",cp1251="\207\224\235\224\228\232\237\058\032\238\242\240\255\228\032\227\238\242\238\226\044\032\234\238\236\224\237\228\232\240\032\185"}
S5PaladinLocale.strings["S5 GUARD PLAY TEST READY; select group, inspect name/portrait/movement/combat"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\208\179\208\190\209\130\208\190\208\178\046\032\208\167\208\181\209\128\208\181\208\183\032\053\032\208\184\208\179\209\128\208\190\208\178\209\139\209\133\032\209\129\208\181\208\186\209\131\208\189\208\180\032\208\191\208\190\209\143\208\178\209\143\209\130\209\129\209\143\032\209\130\209\128\208\184\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\209\133\032\208\190\209\130\209\128\209\143\208\180\208\176",cp1251="\207\224\235\224\228\232\237\032\227\238\242\238\226\046\032\215\229\240\229\231\032\053\032\232\227\240\238\226\251\245\032\241\229\234\243\237\228\032\239\238\255\226\255\242\241\255\032\242\240\232\032\226\240\224\230\229\241\234\232\245\032\238\242\240\255\228\224"}
S5PaladinLocale.strings["S5 GUARD REFUSED: "]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\191\209\128\208\190\208\178\208\181\209\128\208\186\208\176\032\208\190\209\129\209\130\208\176\208\189\208\190\208\178\208\187\208\181\208\189\208\176\032\226\128\148\032",cp1251="\207\224\235\224\228\232\237\058\032\239\240\238\226\229\240\234\224\032\238\241\242\224\237\238\226\235\229\237\224\032\151\032"}
S5PaladinLocale.strings["S5 GUARD SUMMARY guard HP drops="]={utf8="\208\152\209\130\208\190\208\179\058\032\208\191\208\190\209\130\208\181\209\128\209\143\032\208\183\208\180\208\190\209\128\208\190\208\178\209\140\209\143\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\061",cp1251="\200\242\238\227\058\032\239\238\242\229\240\255\032\231\228\238\240\238\226\252\255\032\239\224\235\224\228\232\237\238\226\061"}
S5PaladinLocale.strings["S5 GUARD THREE ATTACK target guard id="]={utf8="\208\146\209\128\208\176\208\179\208\184\032\208\176\209\130\208\176\208\186\209\131\209\142\209\130\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\032\226\132\150",cp1251="\194\240\224\227\232\032\224\242\224\234\243\254\242\032\239\224\235\224\228\232\237\224\032\185"}
S5PaladinLocale.strings["S5 GUARD THREE CREATE squad "]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\129\208\190\208\183\208\180\208\176\209\142\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\208\185\032\208\190\209\130\209\128\209\143\208\180\032\226\132\150",cp1251="\207\224\235\224\228\232\237\058\032\241\238\231\228\224\254\032\226\240\224\230\229\241\234\232\233\032\238\242\240\255\228\032\185"}
S5PaladinLocale.strings["S5 GUARD THREE: "]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032",cp1251="\207\224\235\224\228\232\237\058\032"}
S5PaladinLocale.strings["S5 GUARD UI name handler installed"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\128\209\131\209\129\209\129\208\186\208\190\208\181\032\208\189\208\176\208\183\208\178\208\176\208\189\208\184\208\181\032\208\191\208\190\208\180\208\186\208\187\209\142\209\135\208\181\208\189\208\190",cp1251="\207\224\235\224\228\232\237\058\032\240\243\241\241\234\238\229\032\237\224\231\226\224\237\232\229\032\239\238\228\234\235\254\247\229\237\238"}
S5PaladinLocale.strings["S5 GUARD UI name handler unavailable in this context"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\190\208\177\209\128\208\176\208\177\208\190\209\130\209\135\208\184\208\186\032\208\189\208\176\208\183\208\178\208\176\208\189\208\184\209\143\032\208\189\208\181\208\180\208\190\209\129\209\130\209\131\208\191\208\181\208\189",cp1251="\207\224\235\224\228\232\237\058\032\238\225\240\224\225\238\242\247\232\234\032\237\224\231\226\224\237\232\255\032\237\229\228\238\241\242\243\239\229\237"}
S5PaladinLocale.strings["S5 GUARD UI portrait handler installed (stock swordsman)"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\191\208\190\209\128\209\130\209\128\208\181\209\130\032\208\188\208\181\209\135\208\189\208\184\208\186\208\176\032\208\191\208\190\208\180\208\186\208\187\209\142\209\135\209\145\208\189",cp1251="\207\224\235\224\228\232\237\058\032\239\238\240\242\240\229\242\032\236\229\247\237\232\234\224\032\239\238\228\234\235\254\247\184\237"}
S5PaladinLocale.strings["S5 GUARD UI portrait handler unavailable in this context"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\190\208\177\209\128\208\176\208\177\208\190\209\130\209\135\208\184\208\186\032\208\191\208\190\209\128\209\130\209\128\208\181\209\130\208\176\032\208\189\208\181\208\180\208\190\209\129\209\130\209\131\208\191\208\181\208\189",cp1251="\207\224\235\224\228\232\237\058\032\238\225\240\224\225\238\242\247\232\234\032\239\238\240\242\240\229\242\224\032\237\229\228\238\241\242\243\239\229\237"}
S5PaladinLocale.strings["S5 GUARD leader id="]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\032\226\132\150",cp1251="\207\224\235\224\228\232\237\058\032\234\238\236\224\237\228\232\240\032\185"}
S5PaladinLocale.strings["S5 GUARD preflight complete; one leader plus four soldiers near Dario"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\129\208\190\208\183\208\180\208\176\209\142\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\176\032\208\184\032\209\135\208\181\209\130\209\139\209\128\209\145\209\133\032\208\177\208\190\208\185\209\134\208\190\208\178\032\208\178\208\190\208\183\208\187\208\181\032\208\148\208\176\209\128\208\184\208\190",cp1251="\207\224\235\224\228\232\237\058\032\241\238\231\228\224\254\032\234\238\236\224\237\228\232\240\224\032\232\032\247\229\242\251\240\184\245\032\225\238\233\246\238\226\032\226\238\231\235\229\032\196\224\240\232\238"}
S5PaladinLocale.strings["S5 GUARD soldier type="]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032",cp1251="\207\224\235\224\228\232\237\058\032"}
S5PaladinLocale.strings["SEARCH_POSITIONS"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\191\209\128\208\190\208\178\208\181\209\128\209\143\209\142\032\208\188\208\181\209\129\209\130\208\176\032\208\191\208\190\209\143\208\178\208\187\208\181\208\189\208\184\209\143\032\209\130\209\128\209\145\209\133\032\208\191\209\128\208\190\209\130\208\184\208\178\208\189\208\184\208\186\208\190\208\178",cp1251="\207\224\235\224\228\232\237\058\032\239\240\238\226\229\240\255\254\032\236\229\241\242\224\032\239\238\255\226\235\229\237\232\255\032\242\240\184\245\032\239\240\238\242\232\226\237\232\234\238\226"}
S5PaladinLocale.strings["after soldier "]={utf8="\208\191\208\190\209\129\208\187\208\181\032\209\129\208\190\208\183\208\180\208\176\208\189\208\184\209\143\032\208\177\208\190\208\185\209\134\208\176\032\226\132\150",cp1251="\239\238\241\235\229\032\241\238\231\228\224\237\232\255\032\225\238\233\246\224\032\185"}
S5PaladinLocale.strings["all three enemy groups destroyed"]={utf8="\208\178\209\129\208\181\032\209\130\209\128\208\184\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\209\133\032\208\190\209\130\209\128\209\143\208\180\208\176\032\209\131\208\189\208\184\209\135\209\130\208\190\208\182\208\181\208\189\209\139",cp1251="\226\241\229\032\242\240\232\032\226\240\224\230\229\241\234\232\245\032\238\242\240\255\228\224\032\243\237\232\247\242\238\230\229\237\251"}
S5PaladinLocale.strings["attached-list count differs"]={utf8="\209\129\208\191\208\184\209\129\208\190\208\186\032\208\177\208\190\208\185\209\134\208\190\208\178\032\208\184\208\188\208\181\208\181\209\130\032\208\189\208\181\208\178\208\181\209\128\208\189\209\139\208\185\032\209\128\208\176\208\183\208\188\208\181\209\128",cp1251="\241\239\232\241\238\234\032\225\238\233\246\238\226\032\232\236\229\229\242\032\237\229\226\229\240\237\251\233\032\240\224\231\236\229\240"}
S5PaladinLocale.strings["attached-list type differs"]={utf8="\208\189\208\181\208\178\208\181\209\128\208\189\209\139\208\185\032\209\130\208\184\208\191\032\208\191\209\128\208\184\209\129\208\190\208\181\208\180\208\184\208\189\209\145\208\189\208\189\208\190\208\179\208\190\032\208\177\208\190\208\185\209\134\208\176",cp1251="\237\229\226\229\240\237\251\233\032\242\232\239\032\239\240\232\241\238\229\228\232\237\184\237\237\238\227\238\032\225\238\233\246\224"}
S5PaladinLocale.strings["attack/cleanup/placement API absent"]={utf8="\208\189\208\181\032\208\189\208\176\208\185\208\180\208\181\208\189\209\139\032\209\132\209\131\208\189\208\186\209\134\208\184\208\184\032\208\176\209\130\208\176\208\186\208\184\032\208\184\208\187\208\184\032\209\128\208\176\208\183\208\188\208\181\209\137\208\181\208\189\208\184\209\143\032\208\178\209\128\208\176\208\179\208\190\208\178",cp1251="\237\229\032\237\224\233\228\229\237\251\032\244\243\237\234\246\232\232\032\224\242\224\234\232\032\232\235\232\032\240\224\231\236\229\249\229\237\232\255\032\226\240\224\227\238\226"}
S5PaladinLocale.strings["capacity below four"]={utf8="\208\178\208\188\208\181\209\129\209\130\208\184\208\188\208\190\209\129\209\130\209\140\032\208\190\209\130\209\128\209\143\208\180\208\176\032\208\188\208\181\208\189\209\140\209\136\208\181\032\209\135\208\181\209\130\209\139\209\128\209\145\209\133",cp1251="\226\236\229\241\242\232\236\238\241\242\252\032\238\242\240\255\228\224\032\236\229\237\252\248\229\032\247\229\242\251\240\184\245"}
S5PaladinLocale.strings["coordinate contract differs"]={utf8="\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\208\191\208\190\208\187\209\131\209\135\208\184\209\130\209\140\032\208\186\208\190\208\190\209\128\208\180\208\184\208\189\208\176\209\130\209\139\032\208\186\208\176\209\128\209\130\209\139",cp1251="\237\229\032\243\228\224\235\238\241\252\032\239\238\235\243\247\232\242\252\032\234\238\238\240\228\232\237\224\242\251\032\234\224\240\242\251"}
S5PaladinLocale.strings["enemy attachment failed"]={utf8="\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\208\185\032\208\177\208\190\208\181\209\134\032\208\189\208\181\032\208\191\209\128\208\184\209\129\208\190\208\181\208\180\208\184\208\189\208\184\208\187\209\129\209\143\032\208\186\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\209\131",cp1251="\226\240\224\230\229\241\234\232\233\032\225\238\229\246\032\237\229\032\239\240\232\241\238\229\228\232\237\232\235\241\255\032\234\032\234\238\236\224\237\228\232\240\243"}
S5PaladinLocale.strings["enemy commander "]={utf8="\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\208\185\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\032\226\132\150",cp1251="\226\240\224\230\229\241\234\232\233\032\234\238\236\224\237\228\232\240\032\185"}
S5PaladinLocale.strings["enemy config mismatch"]={utf8="\208\189\208\181\208\178\208\181\209\128\208\189\209\139\208\181\032\208\189\208\176\209\129\209\130\209\128\208\190\208\185\208\186\208\184\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\190\208\179\208\190\032\208\190\209\130\209\128\209\143\208\180\208\176",cp1251="\237\229\226\229\240\237\251\229\032\237\224\241\242\240\238\233\234\232\032\226\240\224\230\229\241\234\238\227\238\032\238\242\240\255\228\224"}
S5PaladinLocale.strings["enemy leader creation failed"]={utf8="\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\209\129\208\190\208\183\208\180\208\176\209\130\209\140\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\190\208\179\208\190\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\176",cp1251="\237\229\032\243\228\224\235\238\241\252\032\241\238\231\228\224\242\252\032\226\240\224\230\229\241\234\238\227\238\032\234\238\236\224\237\228\232\240\224"}
S5PaladinLocale.strings["enemy owner/class mismatch"]={utf8="\208\189\208\181\208\178\208\181\209\128\208\189\209\139\208\185\032\208\178\208\187\208\176\208\180\208\181\208\187\208\181\209\134\032\208\184\208\187\208\184\032\208\186\208\187\208\176\209\129\209\129\032\208\178\209\128\208\176\208\179\208\176",cp1251="\237\229\226\229\240\237\251\233\032\226\235\224\228\229\235\229\246\032\232\235\232\032\234\235\224\241\241\032\226\240\224\227\224"}
S5PaladinLocale.strings["enemy soldier "]={utf8="\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\208\185\032\208\177\208\190\208\181\209\134\032\226\132\150",cp1251="\226\240\224\230\229\241\234\232\233\032\225\238\229\246\032\185"}
S5PaladinLocale.strings["enemy soldier creation failed"]={utf8="\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\209\129\208\190\208\183\208\180\208\176\209\130\209\140\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\190\208\179\208\190\032\208\177\208\190\208\185\209\134\208\176",cp1251="\237\229\032\243\228\224\235\238\241\252\032\241\238\231\228\224\242\252\032\226\240\224\230\229\241\234\238\227\238\032\225\238\233\246\224"}
S5PaladinLocale.strings["false"]={utf8="\208\189\208\181\209\130",cp1251="\237\229\242"}
S5PaladinLocale.strings["final attached count="]={utf8="\208\178\032\208\190\209\130\209\128\209\143\208\180\208\181\032\208\191\209\128\208\184\209\129\208\190\208\181\208\180\208\184\208\189\208\181\208\189\208\190\032\208\177\208\190\208\185\209\134\208\190\208\178\058\032",cp1251="\226\032\238\242\240\255\228\229\032\239\240\232\241\238\229\228\232\237\229\237\238\032\225\238\233\246\238\226\058\032"}
S5PaladinLocale.strings["foreign Dario"]={utf8="\208\148\208\176\209\128\208\184\208\190\032\208\191\209\128\208\184\208\189\208\176\208\180\208\187\208\181\208\182\208\184\209\130\032\208\180\209\128\209\131\208\179\208\190\208\188\209\131\032\208\184\208\179\209\128\208\190\208\186\209\131",cp1251="\196\224\240\232\238\032\239\240\232\237\224\228\235\229\230\232\242\032\228\240\243\227\238\236\243\032\232\227\240\238\234\243"}
S5PaladinLocale.strings["guard commander"]={utf8="\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178",cp1251="\234\238\236\224\237\228\232\240\032\239\224\235\224\228\232\237\238\226"}
S5PaladinLocale.strings["guard commander destroyed; attackers removed"]={utf8="\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\208\191\208\190\208\179\208\184\208\177\059\032\209\130\208\181\209\129\209\130\208\190\208\178\209\139\208\181\032\208\178\209\128\208\176\208\179\208\184\032\209\131\208\177\209\128\208\176\208\189\209\139",cp1251="\234\238\236\224\237\228\232\240\032\239\224\235\224\228\232\237\238\226\032\239\238\227\232\225\059\032\242\229\241\242\238\226\251\229\032\226\240\224\227\232\032\243\225\240\224\237\251"}
S5PaladinLocale.strings["guard group incomplete"]={utf8="\208\190\209\130\209\128\209\143\208\180\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\208\189\208\181\208\191\208\190\208\187\208\189\209\139\208\185",cp1251="\238\242\240\255\228\032\239\224\235\224\228\232\237\238\226\032\237\229\239\238\235\237\251\233"}
S5PaladinLocale.strings["guard not created"]={utf8="\208\190\209\130\209\128\209\143\208\180\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\032\208\189\208\181\032\209\129\208\190\208\183\208\180\208\176\208\189",cp1251="\238\242\240\255\228\032\239\224\235\224\228\232\237\224\032\237\229\032\241\238\231\228\224\237"}
S5PaladinLocale.strings["guard soldier "]={utf8="\208\177\208\190\208\181\209\134\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\032\226\132\150",cp1251="\225\238\229\246\032\239\224\235\224\228\232\237\224\032\185"}
S5PaladinLocale.strings["guard/owner changed"]={utf8="\208\184\208\183\208\188\208\181\208\189\208\184\208\187\209\129\209\143\032\208\178\208\187\208\176\208\180\208\181\208\187\208\181\209\134\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176",cp1251="\232\231\236\229\237\232\235\241\255\032\226\235\224\228\229\235\229\246\032\239\224\235\224\228\232\237\224"}
S5PaladinLocale.strings["leader returned no ID"]={utf8="\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\209\129\208\190\208\183\208\180\208\176\209\130\209\140\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\176",cp1251="\237\229\032\243\228\224\235\238\241\252\032\241\238\231\228\224\242\252\032\234\238\236\224\237\228\232\240\224"}
S5PaladinLocale.strings["leader type/class mismatch"]={utf8="\208\189\208\181\208\178\208\181\209\128\208\189\209\139\208\185\032\209\130\208\184\208\191\032\209\129\208\190\208\183\208\180\208\176\208\189\208\189\208\190\208\179\208\190\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\176",cp1251="\237\229\226\229\240\237\251\233\032\242\232\239\032\241\238\231\228\224\237\237\238\227\238\032\234\238\236\224\237\228\232\240\224"}
S5PaladinLocale.strings["network guard unavailable"]={utf8="\208\191\209\128\208\190\208\178\208\181\209\128\208\186\208\176\032\208\190\208\180\208\184\208\189\208\190\209\135\208\189\208\190\208\185\032\208\184\208\179\209\128\209\139\032\208\189\208\181\208\180\208\190\209\129\209\130\209\131\208\191\208\189\208\176",cp1251="\239\240\238\226\229\240\234\224\032\238\228\232\237\238\247\237\238\233\032\232\227\240\251\032\237\229\228\238\241\242\243\239\237\224"}
S5PaladinLocale.strings["new soldier type mismatch at "]={utf8="\208\189\208\181\208\178\208\181\209\128\208\189\209\139\208\185\032\209\130\208\184\208\191\032\208\177\208\190\208\185\209\134\208\176\032\226\132\150",cp1251="\237\229\226\229\240\237\251\233\032\242\232\239\032\225\238\233\246\224\032\185"}
S5PaladinLocale.strings["new type IDs absent"]={utf8="\209\130\208\184\208\191\209\139\032\208\189\208\190\208\178\208\190\208\179\208\190\032\208\190\209\130\209\128\209\143\208\180\208\176\032\208\189\208\181\032\208\183\208\176\209\128\208\181\208\179\208\184\209\129\209\130\209\128\208\184\209\128\208\190\208\178\208\176\208\189\209\139",cp1251="\242\232\239\251\032\237\238\226\238\227\238\032\238\242\240\255\228\224\032\237\229\032\231\224\240\229\227\232\241\242\240\232\240\238\226\224\237\251"}
S5PaladinLocale.strings["outside map"]={utf8="\208\188\208\181\209\129\209\130\208\190\032\208\191\208\190\209\143\208\178\208\187\208\181\208\189\208\184\209\143\032\208\178\208\189\208\181\032\208\186\208\176\209\128\209\130\209\139",cp1251="\236\229\241\242\238\032\239\238\255\226\235\229\237\232\255\032\226\237\229\032\234\224\240\242\251"}
S5PaladinLocale.strings["player2 not hostile"]={utf8="\208\178\209\130\208\190\209\128\208\190\208\185\032\208\184\208\179\209\128\208\190\208\186\032\208\189\208\181\032\209\143\208\178\208\187\209\143\208\181\209\130\209\129\209\143\032\208\191\209\128\208\190\209\130\208\184\208\178\208\189\208\184\208\186\208\190\208\188",cp1251="\226\242\238\240\238\233\032\232\227\240\238\234\032\237\229\032\255\226\235\255\229\242\241\255\032\239\240\238\242\232\226\237\232\234\238\236"}
S5PaladinLocale.strings["singleplayer not confirmed"]={utf8="\208\190\208\180\208\184\208\189\208\190\209\135\208\189\209\139\208\185\032\209\128\208\181\208\182\208\184\208\188\032\208\189\208\181\032\208\191\208\190\208\180\209\130\208\178\208\181\209\128\208\182\208\180\209\145\208\189",cp1251="\238\228\232\237\238\247\237\251\233\032\240\229\230\232\236\032\237\229\032\239\238\228\242\226\229\240\230\228\184\237"}
S5PaladinLocale.strings["singleplayer player1 required"]={utf8="\208\189\209\131\208\182\208\181\208\189\032\208\190\208\180\208\184\208\189\208\190\209\135\208\189\209\139\208\185\032\209\128\208\181\208\182\208\184\208\188\032\208\183\208\176\032\208\191\208\181\209\128\208\178\208\190\208\179\208\190\032\208\184\208\179\209\128\208\190\208\186\208\176",cp1251="\237\243\230\229\237\032\238\228\232\237\238\247\237\251\233\032\240\229\230\232\236\032\231\224\032\239\229\240\226\238\227\238\032\232\227\240\238\234\224"}
S5PaladinLocale.strings["soldier association mismatch"]={utf8="\209\131\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\176\032\208\189\208\181\208\178\208\181\209\128\208\189\209\139\208\185\032\209\130\208\184\208\191\032\208\177\208\190\208\185\209\134\208\190\208\178",cp1251="\243\032\234\238\236\224\237\228\232\240\224\032\237\229\226\229\240\237\251\233\032\242\232\239\032\225\238\233\246\238\226"}
S5PaladinLocale.strings["soldier creation failed at "]={utf8="\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\209\129\208\190\208\183\208\180\208\176\209\130\209\140\032\208\177\208\190\208\185\209\134\208\176\032\226\132\150",cp1251="\237\229\032\243\228\224\235\238\241\252\032\241\238\231\228\224\242\252\032\225\238\233\246\224\032\185"}
S5PaladinLocale.strings["strong stock types absent"]={utf8="\209\130\208\184\208\191\209\139\032\209\131\209\129\208\184\208\187\208\181\208\189\208\189\209\139\209\133\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\209\133\032\208\178\208\190\208\185\209\129\208\186\032\208\189\208\181\208\180\208\190\209\129\209\130\209\131\208\191\208\189\209\139",cp1251="\242\232\239\251\032\243\241\232\235\229\237\237\251\245\032\226\240\224\230\229\241\234\232\245\032\226\238\233\241\234\032\237\229\228\238\241\242\243\239\237\251"}
S5PaladinLocale.strings["target/owner changed"]={utf8="\208\184\208\183\208\188\208\181\208\189\208\184\208\187\208\176\209\129\209\140\032\209\134\208\181\208\187\209\140\032\208\184\208\187\208\184\032\208\178\208\187\208\176\208\180\208\181\208\187\208\181\209\134\032\208\190\209\130\209\128\209\143\208\180\208\176",cp1251="\232\231\236\229\237\232\235\224\241\252\032\246\229\235\252\032\232\235\232\032\226\235\224\228\229\235\229\246\032\238\242\240\255\228\224"}
S5PaladinLocale.strings["test timeout; attackers removed"]={utf8="\208\178\209\128\208\181\208\188\209\143\032\208\191\209\128\208\190\208\178\208\181\209\128\208\186\208\184\032\208\184\209\129\209\130\208\181\208\186\208\187\208\190\059\032\209\130\208\181\209\129\209\130\208\190\208\178\209\139\208\181\032\208\178\209\128\208\176\208\179\208\184\032\209\131\208\177\209\128\208\176\208\189\209\139",cp1251="\226\240\229\236\255\032\239\240\238\226\229\240\234\232\032\232\241\242\229\234\235\238\059\032\242\229\241\242\238\226\251\229\032\226\240\224\227\232\032\243\225\240\224\237\251"}
S5PaladinLocale.strings["three clear nearby points not found; no enemies created"]={utf8="\208\189\208\181\032\208\189\208\176\208\185\208\180\208\181\208\189\208\190\032\209\130\209\128\208\184\032\208\188\208\181\209\129\209\130\208\176\032\209\128\209\143\208\180\208\190\208\188\032\208\177\208\181\208\183\032\208\183\208\180\208\176\208\189\208\184\208\185\059\032\208\178\209\128\208\176\208\179\208\184\032\208\189\208\181\032\209\129\208\190\208\183\208\180\208\176\208\189\209\139",cp1251="\237\229\032\237\224\233\228\229\237\238\032\242\240\232\032\236\229\241\242\224\032\240\255\228\238\236\032\225\229\231\032\231\228\224\237\232\233\059\032\226\240\224\227\232\032\237\229\032\241\238\231\228\224\237\251"}
S5PaladinLocale.strings["true"]={utf8="\208\180\208\176",cp1251="\228\224"}
S5PaladinLocale.strings["unexpected existing soldiers"]={utf8="\209\131\032\208\189\208\190\208\178\208\190\208\179\208\190\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\176\032\209\131\208\182\208\181\032\208\181\209\129\209\130\209\140\032\208\177\208\190\208\185\209\134\209\139",cp1251="\243\032\237\238\226\238\227\238\032\234\238\236\224\237\228\232\240\224\032\243\230\229\032\229\241\242\252\032\225\238\233\246\251"}
S5PaladinLocale.strings["unexpected phase"]={utf8="\208\189\208\181\208\190\208\182\208\184\208\180\208\176\208\189\208\189\209\139\208\185\032\209\141\209\130\208\176\208\191",cp1251="\237\229\238\230\232\228\224\237\237\251\233\032\253\242\224\239"}
S5PaladinLocale.strings["unknown phase"]={utf8="\208\189\208\181\208\184\208\183\208\178\208\181\209\129\209\130\208\189\209\139\208\185\032\209\141\209\130\208\176\208\191",cp1251="\237\229\232\231\226\229\241\242\237\251\233\032\253\242\224\239"}

function S5PaladinLocale.EncodingFor(sample)
    if type(sample)~="string" or type(string)~="table" or type(string.byte)~="function" then return "utf8" end
    local i,n,nonascii=1,string.len(sample),false
    while i<=n do
        local b=string.byte(sample,i)
        if b<128 then i=i+1
        elseif b>=194 and b<=223 then
            nonascii=true
            local nextByte=string.byte(sample,i+1)
            if nextByte==nil or nextByte<128 or nextByte>191 then return "cp1251" end
            i=i+2
        else return "cp1251" end
    end
    return "utf8"
end
function S5PaladinLocale.Text(key)
    if S5PaladinLocale.encoding==nil then
        local sample=""
        if type(XGUIEng)=="table" and type(XGUIEng.GetStringTableText)=="function" then
            sample=XGUIEng.GetStringTableText("names/PU_Hero1")
        end
        S5PaladinLocale.encoding=S5PaladinLocale.EncodingFor(sample)
    end
    local item=S5PaladinLocale.strings[key]
    if item==nil then return key end
    return item[S5PaladinLocale.encoding]
end

S5PaladinLocale.buildingNames={"CB_Abbey01","CB_Abbey02","CB_Abbey03","CB_Abbey04","CB_BarmeciaCastle","CB_Bastille1","CB_Camp01","CB_Camp02","CB_Camp03","CB_Camp04","CB_Camp05","CB_Camp06","CB_Camp07","CB_Camp08","CB_Camp09","CB_Camp10","CB_Camp11","CB_Camp12","CB_Camp13","CB_Camp14","CB_Camp15","CB_Camp16","CB_Camp17","CB_Camp18","CB_Camp19","CB_Camp20","CB_Camp21","CB_Camp22","CB_Camp23","CB_Camp24","CB_Castle1","CB_Castle2","CB_CleycourtCastle","CB_CrawfordCastle","CB_DarkCastle","CB_FolklungCastle","CB_HermitHut1","CB_InventorsHut1","CB_KaloixCastle","CB_MinerCamp1","CB_MinerCamp2","CB_MinerCamp3","CB_MinerCamp4","CB_MinerCamp5","CB_MinerCamp6","CB_Mint1","CB_MonasteryBuildingSite1","CB_OldKingsCastle","CB_OldKingsCastleRuin","CB_RobberyTower1","PB_Alchemist1","PB_Alchemist2","PB_Archery1","PB_Archery2","PB_Bank1","PB_Bank2","PB_Barracks1","PB_Barracks2","PB_Beautification01","PB_Beautification02","PB_Beautification03","PB_Beautification04","PB_Beautification05","PB_Beautification06","PB_Beautification07","PB_Beautification08","PB_Beautification09","PB_Beautification10","PB_Beautification11","PB_Beautification12","PB_Blacksmith1","PB_Blacksmith2","PB_Blacksmith3","PB_Brickworks1","PB_Brickworks2","PB_ClayMine1","PB_ClayMine2","PB_ClayMine3","PB_DarkTower1","PB_DarkTower2","PB_DarkTower3","PB_Farm1","PB_Farm2","PB_Farm3","PB_Foundry1","PB_Foundry2","PB_GenericMine","PB_Headquarters1","PB_Headquarters2","PB_Headquarters3","PB_IronMine1","PB_IronMine2","PB_IronMine3","PB_Market1","PB_Market2","PB_Monastery1","PB_Monastery2","PB_Monastery3","PB_Outpost1","PB_Outpost2","PB_Outpost3","PB_PowerPlant1","PB_Residence1","PB_Residence2","PB_Residence3","PB_Sawmill1","PB_Sawmill2","PB_Stable1","PB_Stable2","PB_StoneMason1","PB_StoneMason2","PB_StoneMine1","PB_StoneMine2","PB_StoneMine3","PB_SulfurMine1","PB_SulfurMine2","PB_SulfurMine3","PB_Tower1","PB_Tower2","PB_Tower3","PB_University1","PB_University2","PB_VillageCenter1","PB_VillageCenter2","PB_VillageCenter3","PB_WeatherTower1","PB_Weathermachine","PB_Weathermachine_Activated","PU_Hero2_Foundation1","PU_Hero3_Foundation1","PU_Hero3_Trap","XD_DarkWallCorner","XD_DarkWallDistorted","XD_DarkWallStraight","XD_DarkWallStraightGate","XD_DarkWallStraightGate_Closed","XD_VillageCenter","XD_WallCorner","XD_WallDistorted","XD_WallStraight","XD_WallStraightGate","XD_WallStraightGate_Closed"}
S5PaladinLocale.strings["API_MISSING"]={utf8="\208\157\208\181\032\208\189\208\176\208\185\208\180\208\181\208\189\208\176\032\209\132\209\131\208\189\208\186\209\134\208\184\209\143\058\032",cp1251="\205\229\032\237\224\233\228\229\237\224\032\244\243\237\234\246\232\255\058\032"}
S5PaladinLocale.strings["CHECK_HOSTILITY"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\191\209\128\208\190\208\178\208\181\209\128\209\143\209\142\032\208\191\209\128\208\190\209\130\208\184\208\178\208\189\208\184\208\186\208\176\032\208\184\032\208\179\208\190\209\130\208\190\208\178\208\189\208\190\209\129\209\130\209\140\032\208\190\209\130\209\128\209\143\208\180\208\176",cp1251="\207\224\235\224\228\232\237\058\032\239\240\238\226\229\240\255\254\032\239\240\238\242\232\226\237\232\234\224\032\232\032\227\238\242\238\226\237\238\241\242\252\032\238\242\240\255\228\224"}
S5PaladinLocale.strings["ATTACH_ENEMY"]={utf8="\208\146\209\128\208\176\208\182\208\181\209\129\208\186\208\184\208\185\032\208\190\209\130\209\128\209\143\208\180\058\032\209\129\208\190\208\183\208\180\208\176\209\142\032\208\184\032\208\191\209\128\208\184\209\129\208\190\208\181\208\180\208\184\208\189\209\143\209\142\032\208\177\208\190\208\185\209\134\208\190\208\178\044\032\208\190\209\130\209\128\209\143\208\180\032\226\132\150",cp1251="\194\240\224\230\229\241\234\232\233\032\238\242\240\255\228\058\032\241\238\231\228\224\254\032\232\032\239\240\232\241\238\229\228\232\237\255\254\032\225\238\233\246\238\226\044\032\238\242\240\255\228\032\185"}
S5PaladinLocale.strings["ATTACH_DETAIL"]={utf8="\208\161\208\190\208\183\208\180\208\176\208\189\208\184\208\181\047\208\191\209\128\208\184\209\129\208\190\208\181\208\180\208\184\208\189\208\181\208\189\208\184\208\181\032\208\177\208\190\208\185\209\134\208\176\058\032",cp1251="\209\238\231\228\224\237\232\229\047\239\240\232\241\238\229\228\232\237\229\237\232\229\032\225\238\233\246\224\058\032"}
S5PaladinLocale.strings["ORDER_ATTACK"]={utf8="\208\162\209\128\208\184\032\208\190\209\130\209\128\209\143\208\180\208\176\032\209\129\208\190\208\183\208\180\208\176\208\189\209\139\046\032\208\158\209\130\208\180\208\176\209\142\032\208\191\209\128\208\184\208\186\208\176\208\183\032\208\176\209\130\208\176\208\186\208\190\208\178\208\176\209\130\209\140\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176",cp1251="\210\240\232\032\238\242\240\255\228\224\032\241\238\231\228\224\237\251\046\032\206\242\228\224\254\032\239\240\232\234\224\231\032\224\242\224\234\238\226\224\242\252\032\239\224\235\224\228\232\237\224"}
S5PaladinLocale.strings["ORDER_ONE"]={utf8="\208\159\209\128\208\184\208\186\208\176\208\183\032\208\176\209\130\208\176\208\186\208\190\208\178\208\176\209\130\209\140\044\032\208\190\209\130\209\128\209\143\208\180\032\226\132\150",cp1251="\207\240\232\234\224\231\032\224\242\224\234\238\226\224\242\252\044\032\238\242\240\255\228\032\185"}
S5PaladinLocale.strings["COMBAT_FINISHED"]={utf8="\208\159\209\128\208\190\208\178\208\181\209\128\208\186\208\176\032\208\183\208\176\208\178\208\181\209\128\209\136\208\181\208\189\208\176\058\032\209\129\208\190\208\183\208\180\208\176\208\189\208\189\209\139\208\181\032\208\178\209\128\208\176\208\179\208\184\032\209\131\208\177\209\128\208\176\208\189\209\139",cp1251="\207\240\238\226\229\240\234\224\032\231\224\226\229\240\248\229\237\224\058\032\241\238\231\228\224\237\237\251\229\032\226\240\224\227\232\032\243\225\240\224\237\251"}
S5PaladinLocale.strings["WATCH_STEP"]={utf8="\208\161\208\190\208\183\208\180\208\176\208\189\208\184\208\181\032\208\178\209\128\208\176\208\179\208\190\208\178\032\208\190\209\129\209\130\208\176\208\189\208\190\208\178\208\184\208\187\208\190\209\129\209\140\032\208\189\208\176\032\209\136\208\176\208\179\208\181\032",cp1251="\209\238\231\228\224\237\232\229\032\226\240\224\227\238\226\032\238\241\242\224\237\238\226\232\235\238\241\252\032\237\224\032\248\224\227\229\032"}
S5PaladinLocale.strings["ENEMY_SCHEDULED"]={utf8="\208\159\209\128\208\190\208\178\208\181\209\128\208\186\208\176\032\208\178\209\128\208\176\208\179\208\190\208\178\032\208\191\208\190\208\180\208\186\208\187\209\142\209\135\208\181\208\189\208\176\059\032\208\190\208\182\208\184\208\180\208\176\209\142\032\208\191\208\190\208\187\208\189\208\190\208\179\208\190\032\208\190\209\130\209\128\209\143\208\180\208\176\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176",cp1251="\207\240\238\226\229\240\234\224\032\226\240\224\227\238\226\032\239\238\228\234\235\254\247\229\237\224\059\032\238\230\232\228\224\254\032\239\238\235\237\238\227\238\032\238\242\240\255\228\224\032\239\224\235\224\228\232\237\224"}
S5PaladinLocale.strings["FORMATION_CREATE"]={utf8="\208\161\208\190\208\183\208\180\208\176\209\142\032\208\191\208\190\208\187\208\189\209\139\208\185\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\208\185\032\208\190\209\130\209\128\209\143\208\180\032\226\132\150",cp1251="\209\238\231\228\224\254\032\239\238\235\237\251\233\032\226\240\224\230\229\241\234\232\233\032\238\242\240\255\228\032\185"}
S5PaladinLocale.strings["FORMATION_RETURN"]={utf8="\208\146\209\128\208\176\208\182\208\181\209\129\208\186\208\184\208\185\032\208\190\209\130\209\128\209\143\208\180\032\209\129\208\190\208\183\208\180\208\176\208\189\058\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\032\226\132\150",cp1251="\194\240\224\230\229\241\234\232\233\032\238\242\240\255\228\032\241\238\231\228\224\237\058\032\234\238\236\224\237\228\232\240\032\185"}
S5PaladinLocale.strings["FORMATION_COUNT"]={utf8="\208\157\208\181\208\190\208\182\208\184\208\180\208\176\208\189\208\189\208\190\208\181\032\209\135\208\184\209\129\208\187\208\190\032\208\178\209\128\208\176\208\182\208\181\209\129\208\186\208\184\209\133\032\208\177\208\190\208\185\209\134\208\190\208\178\058\032",cp1251="\205\229\238\230\232\228\224\237\237\238\229\032\247\232\241\235\238\032\226\240\224\230\229\241\234\232\245\032\225\238\233\246\238\226\058\032"}
S5PaladinLocale.strings["FORMATION_TYPES"]={utf8="\208\157\208\181\208\178\208\181\209\128\208\189\209\139\208\185\032\209\130\208\184\208\191\032\208\184\208\187\208\184\032\208\178\208\187\208\176\208\180\208\181\208\187\208\181\209\134\032\208\177\208\190\208\185\209\134\208\176\032\208\191\208\190\208\187\208\189\208\190\208\179\208\190\032\208\190\209\130\209\128\209\143\208\180\208\176",cp1251="\205\229\226\229\240\237\251\233\032\242\232\239\032\232\235\232\032\226\235\224\228\229\235\229\246\032\225\238\233\246\224\032\239\238\235\237\238\227\238\032\238\242\240\255\228\224"}
S5PaladinLocale.strings["FORMATION_API_MISSING"]={utf8="\208\157\208\181\208\180\208\190\209\129\209\130\209\131\208\191\208\189\208\176\032\209\132\209\131\208\189\208\186\209\134\208\184\209\143\032\209\129\208\190\208\183\208\180\208\176\208\189\208\184\209\143\032\208\191\208\190\208\187\208\189\208\190\208\179\208\190\032\208\190\209\130\209\128\209\143\208\180\208\176\032\065\073\046\069\110\116\105\116\121\095\067\114\101\097\116\101\070\111\114\109\097\116\105\111\110",cp1251="\205\229\228\238\241\242\243\239\237\224\032\244\243\237\234\246\232\255\032\241\238\231\228\224\237\232\255\032\239\238\235\237\238\227\238\032\238\242\240\255\228\224\032\065\073\046\069\110\116\105\116\121\095\067\114\101\097\116\101\070\111\114\109\097\116\105\111\110"}
S5PaladinLocale.strings["FORMATION_ATTACHED"]={utf8="\208\146\209\128\208\176\208\182\208\181\209\129\208\186\208\184\208\185\032\208\190\209\130\209\128\209\143\208\180\032\208\179\208\190\209\130\208\190\208\178\059\032\208\177\208\190\208\185\209\134\208\190\208\178\061",cp1251="\194\240\224\230\229\241\234\232\233\032\238\242\240\255\228\032\227\238\242\238\226\059\032\225\238\233\246\238\226\061"}
S5PaladinLocale.strings["HIRE_UNAVAILABLE"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\189\208\176\208\185\208\188\032\209\129\208\181\208\185\209\135\208\176\209\129\032\208\189\208\181\208\180\208\190\209\129\209\130\209\131\208\191\208\181\208\189",cp1251="\207\224\235\224\228\232\237\058\032\237\224\233\236\032\241\229\233\247\224\241\032\237\229\228\238\241\242\243\239\229\237"}
S5PaladinLocale.strings["MOTIVATION_LOW"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\189\208\184\208\183\208\186\208\176\209\143\032\208\188\208\190\209\130\208\184\208\178\208\176\209\134\208\184\209\143\044\032\208\180\208\181\209\128\208\181\208\178\208\181\208\189\209\129\208\186\208\184\208\185\032\209\134\208\181\208\189\209\130\209\128\032\208\183\208\176\208\186\209\128\209\139\209\130",cp1251="\207\224\235\224\228\232\237\058\032\237\232\231\234\224\255\032\236\238\242\232\226\224\246\232\255\044\032\228\229\240\229\226\229\237\241\234\232\233\032\246\229\237\242\240\032\231\224\234\240\251\242"}
S5PaladinLocale.strings["HIRE_REQUEST"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\183\208\176\208\186\208\176\208\183\032\208\189\208\176\208\185\208\188\208\176\032\209\128\208\176\208\189\208\179\208\176\032",cp1251="\207\224\235\224\228\232\237\058\032\231\224\234\224\231\032\237\224\233\236\224\032\240\224\237\227\224\032"}
S5PaladinLocale.strings["HIRE_TOOLTIP"]={utf8="\208\157\208\176\208\189\209\143\209\130\209\140\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\032",cp1251="\205\224\237\255\242\252\032\239\224\235\224\228\232\237\224\032"}
S5PaladinLocale.strings["CAPACITY_TOOLTIP"]={utf8="\046\032\208\146\208\188\208\181\209\129\209\130\208\184\208\188\208\190\209\129\209\130\209\140\032\208\177\208\190\208\185\209\134\208\190\208\178\058\032",cp1251="\046\032\194\236\229\241\242\232\236\238\241\242\252\032\225\238\233\246\238\226\058\032"}
S5PaladinLocale.strings["UPGRADE_TOOLTIP"]={utf8="\208\163\208\187\209\131\209\135\209\136\208\184\209\130\209\140\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\208\184\032\208\188\208\181\209\135\208\189\208\184\208\186\208\190\208\178\032\208\180\208\190\032\209\128\208\176\208\189\208\179\208\176\032",cp1251="\211\235\243\247\248\232\242\252\032\239\224\235\224\228\232\237\238\226\032\232\032\236\229\247\237\232\234\238\226\032\228\238\032\240\224\237\227\224\032"}
S5PaladinLocale.strings["UPGRADE_SENT"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\186\208\190\208\188\208\176\208\189\208\180\208\176\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\184\209\143\032\208\180\208\190\032\209\128\208\176\208\189\208\179\208\176\032",cp1251="\207\224\235\224\228\232\237\058\032\234\238\236\224\237\228\224\032\243\235\243\247\248\229\237\232\255\032\228\238\032\240\224\237\227\224\032"}
S5PaladinLocale.strings["RECRUIT_CHECK"]={utf8="\208\154\049\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\191\209\128\208\190\208\178\208\181\209\128\209\143\209\142\032\208\186\208\176\209\130\208\181\208\179\208\190\209\128\208\184\208\184\032\208\189\208\176\208\185\208\188\208\176",cp1251="\202\049\032\207\224\235\224\228\232\237\058\032\239\240\238\226\229\240\255\254\032\234\224\242\229\227\238\240\232\232\032\237\224\233\236\224"}
S5PaladinLocale.strings["RECRUIT_MODE"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\189\209\131\208\182\208\189\208\176\032\208\190\208\180\208\184\208\189\208\190\209\135\208\189\208\176\209\143\032\208\184\208\179\209\128\208\176\032\208\183\208\176\032\208\191\208\181\209\128\208\178\208\190\208\179\208\190\032\208\184\208\179\209\128\208\190\208\186\208\176",cp1251="\207\224\235\224\228\232\237\058\032\237\243\230\237\224\032\238\228\232\237\238\247\237\224\255\032\232\227\240\224\032\231\224\032\239\229\240\226\238\227\238\032\232\227\240\238\234\224"}
S5PaladinLocale.strings["CATEGORY_MISSING"]={utf8="\208\154\033\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\189\208\190\208\178\208\176\209\143\032\208\186\208\176\209\130\208\181\208\179\208\190\209\128\208\184\209\143\032\208\189\208\176\208\185\208\188\208\176\032\208\189\208\181\032\208\183\208\176\209\128\208\181\208\179\208\184\209\129\209\130\209\128\208\184\209\128\208\190\208\178\208\176\208\189\208\176",cp1251="\202\033\032\207\224\235\224\228\232\237\058\032\237\238\226\224\255\032\234\224\242\229\227\238\240\232\255\032\237\224\233\236\224\032\237\229\032\231\224\240\229\227\232\241\242\240\232\240\238\226\224\237\224"}
S5PaladinLocale.strings["RANK_MISSING"]={utf8="\208\154\033\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\189\208\181\032\208\183\208\176\209\128\208\181\208\179\208\184\209\129\209\130\209\128\208\184\209\128\208\190\208\178\208\176\208\189\032\209\128\208\176\208\189\208\179\032",cp1251="\202\033\032\207\224\235\224\228\232\237\058\032\237\229\032\231\224\240\229\227\232\241\242\240\232\240\238\226\224\237\032\240\224\237\227\032"}
S5PaladinLocale.strings["CATEGORY_FIRST_WRONG"]={utf8="\208\154\033\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\186\208\176\209\130\208\181\208\179\208\190\209\128\208\184\209\143\032\208\189\208\176\208\185\208\188\208\176\032\208\178\208\190\208\183\208\178\209\128\208\176\209\137\208\176\208\181\209\130\032\208\189\208\181\208\178\208\181\209\128\208\189\209\139\208\185\032\209\130\208\184\208\191",cp1251="\202\033\032\207\224\235\224\228\232\237\058\032\234\224\242\229\227\238\240\232\255\032\237\224\233\236\224\032\226\238\231\226\240\224\249\224\229\242\032\237\229\226\229\240\237\251\233\032\242\232\239"}
S5PaladinLocale.strings["BARRACKS_CREATE"]={utf8="\208\154\050\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\129\208\190\208\183\208\180\208\176\209\142\032\208\179\208\190\209\130\208\190\208\178\209\131\209\142\032\208\186\208\176\208\183\208\176\209\128\208\188\209\131\032\208\178\209\130\208\190\209\128\208\190\208\179\208\190\032\209\131\209\128\208\190\208\178\208\189\209\143",cp1251="\202\050\032\207\224\235\224\228\232\237\058\032\241\238\231\228\224\254\032\227\238\242\238\226\243\254\032\234\224\231\224\240\236\243\032\226\242\238\240\238\227\238\032\243\240\238\226\237\255"}
S5PaladinLocale.strings["BARRACKS_FAILED"]={utf8="\208\154\033\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\209\129\208\190\208\183\208\180\208\176\209\130\209\140\032\208\179\208\190\209\130\208\190\208\178\209\131\209\142\032\208\186\208\176\208\183\208\176\209\128\208\188\209\131",cp1251="\202\033\032\207\224\235\224\228\232\237\058\032\237\229\032\243\228\224\235\238\241\252\032\241\238\231\228\224\242\252\032\227\238\242\238\226\243\254\032\234\224\231\224\240\236\243"}
S5PaladinLocale.strings["FORGE_CREATE"]={utf8="\208\154\051\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\129\208\190\208\183\208\180\208\176\209\142\032\208\186\209\131\208\183\208\189\208\184\209\134\209\131\032\208\180\208\187\209\143\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\184\208\185",cp1251="\202\051\032\207\224\235\224\228\232\237\058\032\241\238\231\228\224\254\032\234\243\231\237\232\246\243\032\228\235\255\032\243\235\243\247\248\229\237\232\233"}
S5PaladinLocale.strings["FORGE_FAILED"]={utf8="\208\154\033\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\209\129\208\190\208\183\208\180\208\176\209\130\209\140\032\208\186\209\131\208\183\208\189\208\184\209\134\209\131",cp1251="\202\033\032\207\224\235\224\228\232\237\058\032\237\229\032\243\228\224\235\238\241\252\032\241\238\231\228\224\242\252\032\234\243\231\237\232\246\243"}
S5PaladinLocale.strings["CALLBACK_MISSING"]={utf8="\208\154\033\032\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\189\208\181\208\190\208\177\209\133\208\190\208\180\208\184\208\188\209\139\208\181\032\208\190\208\177\209\128\208\176\208\177\208\190\209\130\209\135\208\184\208\186\208\184\032\208\184\208\189\209\130\208\181\209\128\209\132\208\181\208\185\209\129\208\176\032\208\189\208\181\208\180\208\190\209\129\209\130\209\131\208\191\208\189\209\139",cp1251="\202\033\032\207\224\235\224\228\232\237\058\032\237\229\238\225\245\238\228\232\236\251\229\032\238\225\240\224\225\238\242\247\232\234\232\032\232\237\242\229\240\244\229\233\241\224\032\237\229\228\238\241\242\243\239\237\251"}
S5PaladinLocale.strings["RECRUIT_READY"]={utf8="\208\154\052\032\208\147\208\190\209\130\208\190\208\178\208\190\058\032\208\186\208\176\208\183\208\176\209\128\208\188\208\176\032\073\073\046\032\208\151\208\190\208\187\208\190\209\130\208\176\209\143\032\208\186\208\189\208\190\208\191\208\186\208\176\032\208\188\208\181\209\135\208\189\208\184\208\186\208\176\032\226\128\148\032\208\189\208\176\208\185\208\188\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\059\032\209\129\208\190\209\129\208\181\208\180\208\189\209\143\209\143\032\226\128\148\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\184\208\181",cp1251="\202\052\032\195\238\242\238\226\238\058\032\234\224\231\224\240\236\224\032\073\073\046\032\199\238\235\238\242\224\255\032\234\237\238\239\234\224\032\236\229\247\237\232\234\224\032\151\032\237\224\233\236\032\239\224\235\224\228\232\237\224\059\032\241\238\241\229\228\237\255\255\032\151\032\243\235\243\247\248\229\237\232\229"}
S5PaladinLocale.strings["RANK_NOW"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\180\208\190\209\129\209\130\209\131\208\191\208\189\209\139\208\185\032\209\128\208\176\208\189\208\179\032\208\189\208\176\208\185\208\188\208\176\032",cp1251="\207\224\235\224\228\232\237\058\032\228\238\241\242\243\239\237\251\233\032\240\224\237\227\032\237\224\233\236\224\032"}
S5PaladinLocale.strings["RECRUIT_OBSERVED"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\208\189\208\176\208\189\209\143\209\130\058\032\209\128\208\176\208\189\208\179\044\032\208\189\208\190\208\188\208\181\209\128\044\032\208\177\208\190\208\185\209\134\208\190\208\178\047\208\178\208\188\208\181\209\129\209\130\208\184\208\188\208\190\209\129\209\130\209\140\058\032",cp1251="\207\224\235\224\228\232\237\032\237\224\237\255\242\058\032\240\224\237\227\044\032\237\238\236\229\240\044\032\225\238\233\246\238\226\047\226\236\229\241\242\232\236\238\241\242\252\058\032"}
S5PaladinLocale.strings["UPGRADE_TOOLTIP"]={utf8="\208\163\208\187\209\131\209\135\209\136\208\184\209\130\209\140\032\209\130\208\190\208\187\209\140\208\186\208\190\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\208\180\208\190\032\209\128\208\176\208\189\208\179\208\176\032",cp1251="\211\235\243\247\248\232\242\252\032\242\238\235\252\234\238\032\239\224\235\224\228\232\237\238\226\032\228\238\032\240\224\237\227\224\032"}
S5PaladinLocale.strings["RECRUIT_READY"]={utf8="\208\154\052\032\208\147\208\190\209\130\208\190\208\178\208\190\058\032\208\190\209\130\208\180\208\181\208\187\209\140\208\189\209\139\208\181\032\209\128\208\176\208\189\208\179\208\184\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\208\178\032\208\186\208\176\208\183\208\176\209\128\208\188\208\181\044\032\208\177\209\128\208\190\208\189\209\143\032\208\184\032\209\131\209\128\208\190\208\189\032\208\178\032\208\186\209\131\208\183\208\189\208\184\209\134\208\181",cp1251="\202\052\032\195\238\242\238\226\238\058\032\238\242\228\229\235\252\237\251\229\032\240\224\237\227\232\032\239\224\235\224\228\232\237\238\226\032\226\032\234\224\231\224\240\236\229\044\032\225\240\238\237\255\032\232\032\243\240\238\237\032\226\032\234\243\231\237\232\246\229"}
S5PaladinLocale.strings["TECH_MISSING"]={utf8="\208\154\033\032\208\157\208\181\032\208\183\208\176\209\128\208\181\208\179\208\184\209\129\209\130\209\128\208\184\209\128\208\190\208\178\208\176\208\189\208\176\032\209\130\208\181\209\133\208\189\208\190\208\187\208\190\208\179\208\184\209\143\058\032",cp1251="\202\033\032\205\229\032\231\224\240\229\227\232\241\242\240\232\240\238\226\224\237\224\032\242\229\245\237\238\235\238\227\232\255\058\032"}
S5PaladinLocale.strings["PALADIN_ARMOR"]={utf8="\208\145\209\128\208\190\208\189\209\143\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\209\139\058\032\043\050\032\208\186\032\208\177\209\128\208\190\208\189\208\181\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\190\208\178\032\208\184\032\208\177\208\190\208\185\209\134\208\190\208\178\032\208\178\209\129\208\181\209\133\032\209\135\208\181\209\130\209\139\209\128\209\145\209\133\032\209\128\208\176\208\189\208\179\208\190\208\178\046\032\208\162\208\190\208\187\209\140\208\186\208\190\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\046",cp1251="\193\240\238\237\255\032\239\224\235\224\228\232\237\238\226\032\064\099\114\032\194\251\227\238\228\251\058\032\043\050\032\234\032\225\240\238\237\229\032\234\238\236\224\237\228\232\240\238\226\032\232\032\225\238\233\246\238\226\032\226\241\229\245\032\247\229\242\251\240\184\245\032\240\224\237\227\238\226\046\032\210\238\235\252\234\238\032\239\224\235\224\228\232\237\251\046"}
S5PaladinLocale.strings["PALADIN_DAMAGE"]={utf8="\208\158\209\128\209\131\208\182\208\184\208\181\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\209\139\058\032\043\050\032\208\186\032\209\131\209\128\208\190\208\189\209\131\032\208\186\208\190\208\188\208\176\208\189\208\180\208\184\209\128\208\190\208\178\032\208\184\032\208\177\208\190\208\185\209\134\208\190\208\178\032\208\178\209\129\208\181\209\133\032\209\135\208\181\209\130\209\139\209\128\209\145\209\133\032\209\128\208\176\208\189\208\179\208\190\208\178\046\032\208\162\208\190\208\187\209\140\208\186\208\190\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\046",cp1251="\206\240\243\230\232\229\032\239\224\235\224\228\232\237\238\226\032\064\099\114\032\194\251\227\238\228\251\058\032\043\050\032\234\032\243\240\238\237\243\032\234\238\236\224\237\228\232\240\238\226\032\232\032\225\238\233\246\238\226\032\226\241\229\245\032\247\229\242\251\240\184\245\032\240\224\237\227\238\226\046\032\210\238\235\252\234\238\032\239\224\235\224\228\232\237\251\046"}
S5PaladinLocale.strings["PALADIN_STATS"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\209\131\209\128\208\190\208\189\032\047\032\208\177\209\128\208\190\208\189\209\143\032\061\032",cp1251="\207\224\235\224\228\232\237\058\032\243\240\238\237\032\047\032\225\240\238\237\255\032\061\032"}
S5PaladinLocale.strings["PALADIN_TECH_DONE"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\058\032\208\184\209\129\209\129\208\187\208\181\208\180\208\190\208\178\208\176\208\189\208\184\208\181\032\208\183\208\176\208\178\208\181\209\128\209\136\208\181\208\189\208\190\032\226\128\148\032",cp1251="\207\224\235\224\228\232\237\058\032\232\241\241\235\229\228\238\226\224\237\232\229\032\231\224\226\229\240\248\229\237\238\032\151\032"}
S5PaladinLocale.strings["MARCH_DONE"]={utf8="\208\156\208\176\209\128\209\136\208\184\209\128\208\190\208\178\208\186\208\176\032\208\184\209\129\209\129\208\187\208\181\208\180\208\190\208\178\208\176\208\189\208\176\058\032\209\128\208\176\209\129\209\135\209\145\209\130\208\189\208\176\209\143\032\209\129\208\186\208\190\209\128\208\190\209\129\209\130\209\140\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\051\054\048\032\043\032\051\048\032\061\032\051\057\048\046",cp1251="\204\224\240\248\232\240\238\226\234\224\032\232\241\241\235\229\228\238\226\224\237\224\058\032\240\224\241\247\184\242\237\224\255\032\241\234\238\240\238\241\242\252\032\239\224\235\224\228\232\237\238\226\032\051\054\048\032\043\032\051\048\032\061\032\051\057\048\046"}

-- Native barracks recruitment candidate. No scripted spawning of Paladins.
S5PaladinRecruit={enabled=false,phase=0,rankByType={},soldierRankByType={},seenTech={},observed={}}

function S5PaladinRecruit.Note(key,detail)
    GUI.AddNote(S5PaladinLocale.Text(key)..(detail or ""))
end

function S5PaladinRecruit.Fail(key,detail)
    S5PaladinRecruit.phase=99
    S5PaladinRecruit.Note(key,detail)
    return true
end

function S5PaladinRecruit.Rank()
    if not S5PaladinRecruit.enabled then return nil end
    return S5PaladinRecruit.rankByType[Logic.GetSettlerTypeByUpgradeCategory(UpgradeCategories.LeaderS5Paladin,1)]
end

function S5PaladinRecruit.IsBarracks(id)
    if type(id)~="number" or id<=0 then return false end
    local t=Logic.GetEntityType(id)
    return (t==Entities.PB_Barracks1 or t==Entities.PB_Barracks2) and Logic.EntityGetPlayer(id)==1
end

function S5PaladinRecruit.CanBuy()
    if not S5PaladinRecruit.enabled or GUI.GetPlayerID()~=1 then return false end
    local id=GUI.GetSelectedEntity()
    if not S5PaladinRecruit.IsBarracks(id) or Logic.IsConstructionComplete(id)~=1 then return false end
    if Logic.GetRemainingUpgradeTimeForBuilding(id)~=Logic.GetTotalUpgradeTimeForBuilding(id) then return false end
    if Logic.GetTechnologyResearchedAtBuilding(id)~=0 then return false end
    local rank=S5PaladinRecruit.Rank()
    if rank==nil then return false end
    local state=Logic.GetTechnologyState(1,S5PaladinRecruit.militaryTech[rank])
    return state==2 or state==4
end

function S5PaladinRecruit.Buy()
    if not S5PaladinRecruit.CanBuy() then S5PaladinRecruit.Note("HIRE_UNAVAILABLE");return end
    if Logic.GetAverageMotivation(1)<Logic.GetLogicPropertiesMotivationThresholdVCLock() then
        S5PaladinRecruit.Note("MOTIVATION_LOW");return
    end
    local typ=Logic.GetSettlerTypeByUpgradeCategory(UpgradeCategories.LeaderS5Paladin,1)
    local places=Logic.GetAttractionLimitValueByEntityType(typ)
    if Logic.GetPlayerAttractionUsage(1)+places>Logic.GetPlayerAttractionLimit(1) then
        GUI.SendPopulationLimitReachedFeedbackEvent(1);return
    end
    Logic.FillLeaderCostsTable(1,UpgradeCategories.LeaderS5Paladin,InterfaceGlobals.CostTable)
    if InterfaceTool_HasPlayerEnoughResources_Feedback(InterfaceGlobals.CostTable)~=1 then return end
    S5PaladinRecruit.Note("HIRE_REQUEST",S5PaladinRecruit.roman[S5PaladinRecruit.Rank()])
    GUI.BuyLeader(GUI.GetSelectedEntity(),UpgradeCategories.LeaderS5Paladin)
end

function S5PaladinRecruit.BuyUpdate()
    XGUIEng.ShowWidget("Buy_S5Paladin",S5PaladinRecruit.enabled and 1 or 0)
    XGUIEng.DisableButton("Buy_S5Paladin",S5PaladinRecruit.CanBuy() and 0 or 1)
end

function S5PaladinRecruit.BuyTooltip()
    local rank=S5PaladinRecruit.Rank()
    if rank==nil then return end
    Logic.FillLeaderCostsTable(1,UpgradeCategories.LeaderS5Paladin,InterfaceGlobals.CostTable)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(InterfaceGlobals.CostTable))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,S5PaladinLocale.Text("HIRE_TOOLTIP")..S5PaladinRecruit.roman[rank]..
        S5PaladinLocale.Text("CAPACITY_TOOLTIP")..S5PaladinRecruit.capacity[rank])
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

function S5PaladinRecruit.Upgrade()
    if not S5PaladinRecruit.CanBuy() then return end
    local rank=S5PaladinRecruit.Rank()
    if rank==nil or rank>=4 then return end
    -- Same research and cost as Sword; the callback upgrades both branches.
    GUIAction_ReserachTechnology(S5PaladinRecruit.upgradeTech[rank])
end

function S5PaladinRecruit.UpgradeUpdate()
    local rank=S5PaladinRecruit.Rank()
    local available=rank~=nil and rank<4
    XGUIEng.ShowWidget("Upgrade_S5Paladin",available and 1 or 0)
    if not available then return end
    local state=Logic.GetTechnologyState(1,S5PaladinRecruit.upgradeTech[rank])
    XGUIEng.DisableButton("Upgrade_S5Paladin",(S5PaladinRecruit.CanBuy() and state==2) and 0 or 1)
end

function S5PaladinRecruit.UpgradeTooltip()
    local rank=S5PaladinRecruit.Rank()
    if rank==nil or rank>=4 then return end
    Logic.FillTechnologyCostsTable(S5PaladinRecruit.upgradeTech[rank],InterfaceGlobals.CostTable)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(InterfaceGlobals.CostTable))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,S5PaladinLocale.Text("UPGRADE_TOOLTIP")..S5PaladinRecruit.roman[rank+1])
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

function S5PaladinRecruit.InstallCallbacks()
    local r=S5PaladinRecruit
    r.baseTech=GameCallback_OnTechnologyResearched
    GameCallback_OnTechnologyResearched=function(player,technology)
        r.baseTech(player,technology)
        if not r.enabled or player~=1 or r.seenTech[technology] then return end
        for rank=1,3 do
            if technology==r.upgradeTech[rank] then
                r.seenTech[technology]=true
                GUI.UpgradeSettlerCategory(UpgradeCategories.LeaderS5Paladin,player)
                GUI.UpgradeSettlerCategory(UpgradeCategories.SoldierS5Paladin,player)
                S5PaladinRecruit.Note("UPGRADE_SENT",r.roman[rank+1])
            end
        end
    end
    r.baseName=GUIUpdate_SelectionName
    GUIUpdate_SelectionName=function()
        local id=GUI.GetSelectedEntity()
        if id==0 then return r.baseName() end
        local t=Logic.GetEntityType(id)
        local rank=r.rankByType[t] or r.soldierRankByType[t]
        if rank then
            XGUIEng.SetText(gvGUI_WidgetID.SelectionName,S5PaladinLocale.Text("Paladin").." "..r.roman[rank])
        else return r.baseName() end
    end
    r.baseSelection=GameCallback_GUI_SelectionChanged
    GameCallback_GUI_SelectionChanged=function()
        r.baseSelection()
        local id=GUI.GetSelectedEntity()
        if id==0 then return end
        local rank=r.rankByType[Logic.GetEntityType(id)] or r.soldierRankByType[Logic.GetEntityType(id)]
        if rank then
            local widget=gvGUI_WidgetID.VideoPreview
            XGUIEng.StopVideoPlayback(widget);XGUIEng.ShowWidget(widget,1)
            -- Model-derived static Paladin portrait replaces the Sword video.
            GUIUpdate_SelectionName()
        end
    end
end

function S5PaladinRecruit.ClearBuildingPoint(x,y)
    local xmax,ymax=Logic.WorldGetSize()
    if x<1800 or y<1800 or x>=xmax-1800 or y>=ymax-1800 then return false end
    for player=1,8 do
        local rows={Logic.GetPlayerEntitiesInArea(player,0,x,y,1700,16)}
        if type(rows[1])~="number" or rows[1]>=16 then return false end
        for i=2,rows[1]+1 do if Logic.IsBuilding(rows[i])==1 then return false end end
    end
    return true
end

function S5PaladinRecruit.PlaceBuilding(typ,x,y)
    local offsets={{2200,0},{0,2200},{-2200,0},{0,-2200},{2200,2200},{-2200,2200},{2200,-2200},{-2200,-2200},
        {3800,0},{0,3800},{-3800,0},{0,-3800},{3800,2200},{-3800,2200},{3800,-2200},{-3800,-2200}}
    for i=1,table.getn(offsets) do
        local px,py=x+offsets[i][1],y+offsets[i][2]
        if S5PaladinRecruit.ClearBuildingPoint(px,py) then
            local id=Logic.CreateEntity(typ,px,py,0,1)
            if type(id)~="number" or id<=0 then return nil end
            if Logic.GetEntityType(id)~=typ or Logic.EntityGetPlayer(id)~=1 or Logic.IsConstructionComplete(id)~=1 then return nil end
            return id
        end
    end
    return nil
end

function S5PaladinRecruitSetupJob()
    local r=S5PaladinRecruit
    if r.phase==99 then return true end
    if gvInterfaceCinematicFlag==1 or (type(IsBriefingActive)=="function" and IsBriefingActive()) then return false end
    r.phase=99
    S5PaladinRecruit.Note("RECRUIT_CHECK")
    local newTechNames={"T_S5PaladinRank2","T_S5PaladinRank3","T_S5PaladinRank4","T_S5PaladinArmor","T_S5PaladinDamage"}
    for i=1,table.getn(newTechNames) do
        local id=Technologies[newTechNames[i]]
        if type(id)~="number" or id<=0 then return S5PaladinRecruit.Fail("TECH_MISSING",newTechNames[i]) end
    end
    if GUI.GetPlayerID()~=1 or (XNetwork.Manager_DoesExist()~=0 and XNetwork.Manager_DoesExist()~=false) then
        return S5PaladinRecruit.Fail("RECRUIT_MODE")
    end
    if type(UpgradeCategories.LeaderS5Paladin)~="number" or type(UpgradeCategories.SoldierS5Paladin)~="number" then
        return S5PaladinRecruit.Fail("CATEGORY_MISSING")
    end
    for rank=1,4 do
        local leader=Entities["PU_S5PaladinLeader"..rank]
        local soldier=Entities["PU_S5PaladinSoldier"..rank]
        if type(leader)~="number" or type(soldier)~="number" then return S5PaladinRecruit.Fail("RANK_MISSING",""..rank) end
        r.rankByType[leader]=rank;r.soldierRankByType[soldier]=rank
    end
    if Logic.GetSettlerTypeByUpgradeCategory(UpgradeCategories.LeaderS5Paladin,1)~=Entities.PU_S5PaladinLeader1 or
       Logic.GetSettlerTypeByUpgradeCategory(UpgradeCategories.SoldierS5Paladin,1)~=Entities.PU_S5PaladinSoldier1 then
        return S5PaladinRecruit.Fail("CATEGORY_FIRST_WRONG")
    end
    local hero=Logic.GetEntityIDByName("Dario")
    if type(hero)~="number" or hero<=0 then return S5PaladinRecruit.Fail("Dario absent") end
    local x,y=Logic.GetEntityPosition(hero)
    S5PaladinRecruit.Note("BARRACKS_CREATE")
    r.barracks=S5PaladinRecruit.PlaceBuilding(Entities.PB_Barracks2,x,y)
    if not r.barracks then return S5PaladinRecruit.Fail("BARRACKS_FAILED") end
    S5PaladinRecruit.Note("FORGE_CREATE")
    r.forge=S5PaladinRecruit.PlaceBuilding(Entities.PB_Blacksmith3,x,y)
    if not r.forge then return S5PaladinRecruit.Fail("FORGE_FAILED") end
    local resources={"Gold","Iron","Clay","Wood","Stone","Sulfur"}
    for i=1,table.getn(resources) do
        Logic.AddToPlayersGlobalResource(1,ResourceType[resources[i]],10000)
    end
    for rank=1,4 do Logic.SetTechnologyState(1,r.militaryTech[rank],2) end
    for rank=1,3 do Logic.SetTechnologyState(1,r.upgradeTech[rank],rank==1 and 2 or 0) end
    if type(GameCallback_OnTechnologyResearched)~="function" or type(GUIUpdate_SelectionName)~="function" or
       type(GameCallback_GUI_SelectionChanged)~="function" then return S5PaladinRecruit.Fail("CALLBACK_MISSING") end
    Logic.SetTechnologyState(1,Technologies.T_S5PaladinArmor,2)
    Logic.SetTechnologyState(1,Technologies.T_S5PaladinDamage,2)
    Logic.SetTechnologyState(1,Technologies.T_BetterTrainingBarracks,2)
    S5PaladinRecruit.InitSwordResearch()
    r.enabled=true
    S5PaladinRecruit.InstallCallbacks()
    local bx,by=Logic.GetEntityPosition(r.barracks)
    Camera.ScrollSetLookAt(bx,by);GUI.SetSelectedEntity(r.barracks)
    S5PaladinRecruit.Note("RECRUIT_READY")
    StartSimpleJob("S5PaladinRecruitObserveJob")
    return true
end

function S5PaladinRecruitObserveJob()
    local r=S5PaladinRecruit
    local rank=S5PaladinRecruit.Rank()
    if rank==nil then S5PaladinRecruit.Note("CATEGORY_FIRST_WRONG");return true end
    if rank~=r.observedRank then r.observedRank=rank;S5PaladinRecruit.Note("RANK_NOW",r.roman[rank] or "?") end
    for level=1,4 do
        local typ=Entities["PU_S5PaladinLeader"..level]
        local list={Logic.GetPlayerEntities(1,typ,16)}
        for i=2,list[1]+1 do
            local id=list[i];local n=Logic.LeaderGetNumberOfSoldiers(id)
            if r.observed[id]~=n then
                r.observed[id]=n
                S5PaladinRecruit.Note("RECRUIT_OBSERVED",r.roman[level].." "..id.." "..n.."/"..Logic.LeaderGetMaxNumberOfSoldiers(id))
            end
        end
    end
    return false
end

function S5PaladinRecruit.Start()
    S5PaladinRecruit.roman={"I","II","III","IV"};S5PaladinRecruit.capacity={4,4,8,8}
    S5PaladinRecruit.militaryTech={Technologies.MU_LeaderSword,Technologies.MU_LeaderSword2,Technologies.MU_LeaderSword3,Technologies.MU_LeaderSword4}
    S5PaladinRecruit.upgradeTech={Technologies.T_S5PaladinRank2,Technologies.T_S5PaladinRank3,Technologies.T_S5PaladinRank4}
    StartSimpleJob("S5PaladinRecruitSetupJob")
end

-- Separate smith technologies. Their modifiers are native XML properties.
function S5PaladinRecruit.InitSwordResearch()
    local current=Logic.GetSettlerTypeByUpgradeCategory(UpgradeCategories.LeaderSword,1)
    local level=nil
    for i=1,4 do if current==Entities["PU_LeaderSword"..i] then level=i end end
    if level==nil then return end
    local techs={Technologies.T_UpgradeSword1,Technologies.T_UpgradeSword2,Technologies.T_UpgradeSword3}
    for i=level,3 do Logic.SetTechnologyState(1,techs[i],i==level and 2 or 0) end
end

function S5PaladinRecruit.UnlockNextResearch(technology)
    local r=S5PaladinRecruit
    local sword={Technologies.T_UpgradeSword1,Technologies.T_UpgradeSword2,Technologies.T_UpgradeSword3}
    for i=1,2 do
        local nextTech=nil
        if technology==r.upgradeTech[i] then nextTech=r.upgradeTech[i+1]
        elseif technology==sword[i] then nextTech=sword[i+1] end
        if nextTech then
            local state=Logic.GetTechnologyState(1,nextTech)
            if state==0 or state==1 then Logic.SetTechnologyState(1,nextTech,2) end
        end
    end
end

function S5PaladinRecruit.SmithInfo(which)
    if which=="Armor" then
        return {id=Technologies.T_S5PaladinArmor,widget="Research_S5PaladinArmor",text="PALADIN_ARMOR"}
    elseif which=="Damage" then
        return {id=Technologies.T_S5PaladinDamage,widget="Research_S5PaladinDamage",text="PALADIN_DAMAGE"}
    end
    return nil
end

function S5PaladinRecruit.IsSmithContext()
    if not S5PaladinRecruit.enabled or GUI.GetPlayerID()~=1 then return false end
    local id=GUI.GetSelectedEntity()
    if type(id)~="number" or id<=0 then return false end
    local t=Logic.GetEntityType(id)
    return (t==Entities.PB_Blacksmith1 or t==Entities.PB_Blacksmith2 or t==Entities.PB_Blacksmith3) and
        Logic.EntityGetPlayer(id)==1 and Logic.IsConstructionComplete(id)==1
end

function S5PaladinRecruit.SmithResearch(which)
    local info=S5PaladinRecruit.SmithInfo(which)
    if info==nil or not S5PaladinRecruit.IsSmithContext() then return end
    if Logic.GetTechnologyResearchedAtBuilding(GUI.GetSelectedEntity())~=0 then return end
    if Logic.GetTechnologyState(1,info.id)~=2 then return end
    GUIAction_ReserachTechnology(info.id)
end

function S5PaladinRecruit.SmithUpdate(which)
    local info=S5PaladinRecruit.SmithInfo(which)
    if info==nil then return end
    XGUIEng.ShowWidget(info.widget,S5PaladinRecruit.enabled and 1 or 0)
    if not S5PaladinRecruit.IsSmithContext() then XGUIEng.DisableButton(info.widget,1);return end
    local state=Logic.GetTechnologyState(1,info.id)
    XGUIEng.HighLightButton(info.widget,state==4 and 1 or 0)
    local building=GUI.GetSelectedEntity()
    local busy=Logic.GetTechnologyResearchedAtBuilding(building)~=0
    XGUIEng.DisableButton(info.widget,(state==2 and not busy) and 0 or 1)
end

function S5PaladinRecruit.SmithTooltip(which)
    local info=S5PaladinRecruit.SmithInfo(which)
    if info==nil or not S5PaladinRecruit.enabled then return end
    Logic.FillTechnologyCostsTable(info.id,InterfaceGlobals.CostTable)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(InterfaceGlobals.CostTable))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,S5PaladinLocale.Text(info.text))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

S5PaladinRecruit.OriginalInstallCallbacks=S5PaladinRecruit.InstallCallbacks
function S5PaladinRecruit.InstallCallbacks()
    S5PaladinRecruit.OriginalInstallCallbacks()
    local previous=GameCallback_OnTechnologyResearched
    GameCallback_OnTechnologyResearched=function(player,tech)
        previous(player,tech)
        if not S5PaladinRecruit.enabled or player~=1 then return end
        S5PaladinRecruit.UnlockNextResearch(tech)
        if tech==Technologies.T_S5PaladinArmor then S5PaladinRecruit.Note("PALADIN_TECH_DONE",S5PaladinLocale.Text("PALADIN_ARMOR"))
        elseif tech==Technologies.T_S5PaladinDamage then S5PaladinRecruit.Note("PALADIN_TECH_DONE",S5PaladinLocale.Text("PALADIN_DAMAGE"))
        elseif tech==Technologies.T_BetterTrainingBarracks then S5PaladinRecruit.Note("MARCH_DONE") end
    end
end

S5PaladinRecruit.OriginalObserve=S5PaladinRecruitObserveJob
function S5PaladinRecruitObserveJob()
    if S5PaladinRecruit.OriginalObserve() then return true end
    if type(Logic.GetEntityDamage)~="function" or type(Logic.GetEntityArmor)~="function" then return false end
    local r=S5PaladinRecruit
    r.statSnapshot=r.statSnapshot or {}
    for rank=1,4 do
        local leaders={Logic.GetPlayerEntities(1,Entities["PU_S5PaladinLeader"..rank],16)}
        for i=2,leaders[1]+1 do
            local id=leaders[i]
            local snapshot=""..Logic.GetEntityDamage(id).." / "..Logic.GetEntityArmor(id)
            if r.statSnapshot[id]~=snapshot then
                r.statSnapshot[id]=snapshot
                S5PaladinRecruit.Note("PALADIN_STATS",snapshot.." ("..r.roman[rank]..", "..id..")")
            end
        end
    end
    return false
end

-- Progression text; reuse detected game UI encoding.
S5PaladinLocale.strings["CHURCH_CREATE_FAILED"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\209\139\058\032\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\209\129\208\190\208\183\208\180\208\176\209\130\209\140\032\209\130\208\181\209\129\209\130\208\190\208\178\209\131\209\142\032\209\134\208\181\209\128\208\186\208\190\208\178\209\140\046",cp1251="\207\224\235\224\228\232\237\251\058\032\237\229\032\243\228\224\235\238\241\252\032\241\238\231\228\224\242\252\032\242\229\241\242\238\226\243\254\032\246\229\240\234\238\226\252\046"}
S5PaladinLocale.strings["PALADIN_BLESSING"]={utf8="\208\145\208\187\208\176\208\179\208\190\209\129\208\187\208\190\208\178\208\181\208\189\208\184\208\181\032\064\099\114\032\208\163\208\187\209\131\209\135\209\136\208\176\208\181\209\130\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\208\180\208\190\032\073\086\032\209\128\208\176\208\189\208\179\208\176\046\032\064\099\114\032\208\148\208\176\209\128\209\131\208\181\209\130\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\208\188\032\208\178\208\190\208\183\208\188\208\190\208\182\208\189\208\190\209\129\209\130\209\140\032\208\178\208\190\209\129\208\191\208\190\208\187\208\189\209\143\209\130\209\140\032\208\183\208\180\208\190\209\128\208\190\208\178\209\140\208\181\044\032\208\189\208\176\208\189\208\190\209\129\209\143\032\209\131\209\128\208\190\208\189\032\208\178\209\128\208\176\208\179\209\131\046\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\032\209\131\209\129\208\184\208\187\208\184\208\178\208\176\208\181\209\130\209\129\209\143\046\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\209\143\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\032\073\073\073\032\209\128\208\176\208\189\208\179\208\176\044\032\208\191\208\190\209\129\209\130\209\128\208\190\208\181\208\189\208\189\208\176\209\143\032\209\134\208\181\209\128\208\186\208\190\208\178\209\140\046\032\064\099\114\032\208\146\032\209\141\209\130\208\190\208\185\032\208\178\208\181\209\128\209\129\208\184\208\184\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\193\235\224\227\238\241\235\238\226\229\237\232\229\032\064\099\114\032\211\235\243\247\248\224\229\242\032\239\224\235\224\228\232\237\238\226\032\228\238\032\073\086\032\240\224\237\227\224\046\032\064\099\114\032\196\224\240\243\229\242\032\239\224\235\224\228\232\237\224\236\032\226\238\231\236\238\230\237\238\241\242\252\032\226\238\241\239\238\235\237\255\242\252\032\231\228\238\240\238\226\252\229\044\032\237\224\237\238\241\255\032\243\240\238\237\032\226\240\224\227\243\046\032\064\099\114\032\194\251\227\238\228\224\058\032\226\224\236\239\232\240\232\231\236\032\239\224\235\224\228\232\237\224\032\243\241\232\235\232\226\224\229\242\241\255\046\032\064\099\114\032\210\240\229\225\238\226\224\237\232\255\058\032\239\224\235\224\228\232\237\251\032\073\073\073\032\240\224\237\227\224\044\032\239\238\241\242\240\238\229\237\237\224\255\032\246\229\240\234\238\226\252\046\032\064\099\114\032\194\032\253\242\238\233\032\226\229\240\241\232\232\032\226\224\236\239\232\240\232\231\236\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_1"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\032\064\099\114\032\208\159\208\181\209\128\208\178\209\139\208\185\032\209\128\208\176\208\189\208\179\046\032\208\146\208\190\208\184\208\189\032\209\129\032\208\180\209\131\208\177\208\184\208\189\208\186\208\190\208\185\032\208\184\032\209\137\208\184\209\130\208\190\208\188\046",cp1251="\207\224\235\224\228\232\237\032\073\032\064\099\114\032\207\229\240\226\251\233\032\240\224\237\227\046\032\194\238\232\237\032\241\032\228\243\225\232\237\234\238\233\032\232\032\249\232\242\238\236\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_2"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\032\226\128\148\032\209\129\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\189\208\190\208\185\032\208\183\208\176\209\137\208\184\209\130\208\190\208\185\046\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\189\208\176\209\143\032\208\177\209\128\208\190\208\189\209\143\046",cp1251="\207\224\235\224\228\232\237\032\073\073\032\045\032\241\032\243\235\243\247\248\229\237\237\238\233\032\231\224\249\232\242\238\233\046\032\064\099\114\032\194\251\227\238\228\224\058\032\243\235\243\247\248\229\237\237\224\255\032\225\240\238\237\255\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_3"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\073\032\226\128\148\032\209\129\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\208\190\208\188\046\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\208\191\208\190\208\187\209\131\209\135\208\176\208\181\209\130\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\046\032\064\099\114\032\208\146\032\209\141\209\130\208\190\208\185\032\208\178\208\181\209\128\209\129\208\184\208\184\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\207\224\235\224\228\232\237\032\073\073\073\032\045\032\241\032\226\224\236\239\232\240\232\231\236\238\236\046\032\064\099\114\032\194\251\227\238\228\224\058\032\239\238\235\243\247\224\229\242\032\226\224\236\239\232\240\232\231\236\046\032\064\099\114\032\194\032\253\242\238\233\032\226\229\240\241\232\232\032\226\224\236\239\232\240\232\231\236\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_4"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\086\032\226\128\148\032\209\129\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\189\209\139\208\188\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\208\190\208\188\046\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\209\131\209\129\208\184\208\187\208\184\208\178\208\176\208\181\209\130\209\129\209\143\046\032\064\099\114\032\208\146\032\209\141\209\130\208\190\208\185\032\208\178\208\181\209\128\209\129\208\184\208\184\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\207\224\235\224\228\232\237\032\073\086\032\045\032\241\032\243\235\243\247\248\229\237\237\251\236\032\226\224\236\239\232\240\232\231\236\238\236\046\032\064\099\114\032\194\251\227\238\228\224\058\032\226\224\236\239\232\240\232\231\236\032\243\241\232\235\232\226\224\229\242\241\255\046\032\064\099\114\032\194\032\253\242\238\233\032\226\229\240\241\232\232\032\226\224\236\239\232\240\232\231\236\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
S5PaladinLocale.strings["RANK_UPGRADE_2"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\032\226\128\148\032\209\129\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\189\208\190\208\185\032\208\183\208\176\209\137\208\184\209\130\208\190\208\185\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\032\208\191\208\190\208\187\209\131\209\135\208\176\208\181\209\130\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\189\209\131\209\142\032\208\177\209\128\208\190\208\189\209\142\046\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\209\143\058\032\208\191\208\190\209\129\209\130\209\128\208\190\208\181\208\189\208\189\208\176\209\143\032\208\186\209\131\208\183\208\189\208\184\209\134\208\176\046",cp1251="\207\224\235\224\228\232\237\032\073\073\032\045\032\241\032\243\235\243\247\248\229\237\237\238\233\032\231\224\249\232\242\238\233\032\064\099\114\032\194\251\227\238\228\224\058\032\239\224\235\224\228\232\237\032\239\238\235\243\247\224\229\242\032\243\235\243\247\248\229\237\237\243\254\032\225\240\238\237\254\046\032\064\099\114\032\210\240\229\225\238\226\224\237\232\255\058\032\239\238\241\242\240\238\229\237\237\224\255\032\234\243\231\237\232\246\224\046"}
S5PaladinLocale.strings["RANK_UPGRADE_3"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\073\032\226\128\148\032\209\129\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\208\190\208\188\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\032\208\191\208\190\208\187\209\131\209\135\208\176\208\181\209\130\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\046\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\209\143\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\032\073\073\032\209\128\208\176\208\189\208\179\208\176\044\032\208\191\208\190\209\129\209\130\209\128\208\190\208\181\208\189\208\189\208\176\209\143\032\208\186\209\131\208\183\208\189\208\184\209\134\208\176\046\032\064\099\114\032\208\146\032\209\141\209\130\208\190\208\185\032\208\178\208\181\209\128\209\129\208\184\208\184\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\207\224\235\224\228\232\237\032\073\073\073\032\045\032\241\032\226\224\236\239\232\240\232\231\236\238\236\032\064\099\114\032\194\251\227\238\228\224\058\032\239\224\235\224\228\232\237\032\239\238\235\243\247\224\229\242\032\226\224\236\239\232\240\232\231\236\046\032\064\099\114\032\210\240\229\225\238\226\224\237\232\255\058\032\239\224\235\224\228\232\237\251\032\073\073\032\240\224\237\227\224\044\032\239\238\241\242\240\238\229\237\237\224\255\032\234\243\231\237\232\246\224\046\032\064\099\114\032\194\032\253\242\238\233\032\226\229\240\241\232\232\032\226\224\236\239\232\240\232\231\236\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
S5PaladinLocale.strings["RANK_UPGRADE_4"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\086\032\226\128\148\032\209\129\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\189\209\139\208\188\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\208\190\208\188\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\176\032\209\131\209\129\208\184\208\187\208\184\208\178\208\176\208\181\209\130\209\129\209\143\046\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\209\143\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\032\073\073\073\032\209\128\208\176\208\189\208\179\208\176\044\032\208\191\208\190\209\129\209\130\209\128\208\190\208\181\208\189\208\189\208\176\209\143\032\209\134\208\181\209\128\208\186\208\190\208\178\209\140\046\032\064\099\114\032\208\163\208\187\209\131\209\135\209\136\208\181\208\189\208\184\208\181\032\194\171\208\145\208\187\208\176\208\179\208\190\209\129\208\187\208\190\208\178\208\181\208\189\208\184\208\181\194\187\032\208\184\209\129\209\129\208\187\208\181\208\180\209\131\208\181\209\130\209\129\209\143\032\208\178\032\209\134\208\181\209\128\208\186\208\178\208\184\046\032\064\099\114\032\208\146\032\209\141\209\130\208\190\208\185\032\208\178\208\181\209\128\209\129\208\184\208\184\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\207\224\235\224\228\232\237\032\073\086\032\045\032\241\032\243\235\243\247\248\229\237\237\251\236\032\226\224\236\239\232\240\232\231\236\238\236\032\064\099\114\032\194\251\227\238\228\224\058\032\226\224\236\239\232\240\232\231\236\032\239\224\235\224\228\232\237\224\032\243\241\232\235\232\226\224\229\242\241\255\046\032\064\099\114\032\210\240\229\225\238\226\224\237\232\255\058\032\239\224\235\224\228\232\237\251\032\073\073\073\032\240\224\237\227\224\044\032\239\238\241\242\240\238\229\237\237\224\255\032\246\229\240\234\238\226\252\046\032\064\099\114\032\211\235\243\247\248\229\237\232\229\032\171\193\235\224\227\238\241\235\238\226\229\237\232\229\187\032\232\241\241\235\229\228\243\229\242\241\255\032\226\032\246\229\240\234\226\232\046\032\064\099\114\032\194\032\253\242\238\233\032\226\229\240\241\232\232\032\226\224\236\239\232\240\232\231\236\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
-- Layer over the user-accepted Paladins. No healing/damage event handlers.
S5PaladinProgression={}

function S5PaladinProgression.HasBuilding(types)
    for i=1,table.getn(types) do
        local ids={Logic.GetPlayerEntities(1,types[i],16)}
        for j=2,ids[1]+1 do
            local id=ids[j]
            if Logic.EntityGetPlayer(id)==1 and Logic.IsConstructionComplete(id)==1 then return true end
        end
    end
    return false
end

function S5PaladinProgression.HasForge()
    return S5PaladinProgression.HasBuilding({Entities.PB_Blacksmith1,Entities.PB_Blacksmith2,Entities.PB_Blacksmith3})
end

function S5PaladinProgression.HasChurch()
    return S5PaladinProgression.HasBuilding({Entities.PB_Monastery1,Entities.PB_Monastery2,Entities.PB_Monastery3})
end

function S5PaladinProgression.ChurchContext()
    if not S5PaladinRecruit.enabled or GUI.GetPlayerID()~=1 then return false end
    local id=GUI.GetSelectedEntity()
    if type(id)~="number" or id<=0 then return false end
    local typ=Logic.GetEntityType(id)
    return (typ==Entities.PB_Monastery1 or typ==Entities.PB_Monastery2 or typ==Entities.PB_Monastery3) and
        Logic.EntityGetPlayer(id)==1 and Logic.IsConstructionComplete(id)==1
end

function S5PaladinRecruit.BuyTooltip()
    local rank=S5PaladinRecruit.Rank()
    if rank==nil then return end
    Logic.FillLeaderCostsTable(1,UpgradeCategories.LeaderS5Paladin,InterfaceGlobals.CostTable)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(InterfaceGlobals.CostTable))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,S5PaladinLocale.Text("RANK_DESCRIPTION_"..rank)..
        S5PaladinLocale.Text("CAPACITY_TOOLTIP")..S5PaladinRecruit.capacity[rank])
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

function S5PaladinRecruit.Upgrade()
    if not S5PaladinRecruit.CanBuy() then return end
    local rank=S5PaladinRecruit.Rank()
    if rank==nil or rank>=3 then return end -- III -> IV belongs to church only
    if rank==2 and not S5PaladinProgression.HasForge() then return end
    local tech=S5PaladinRecruit.upgradeTech[rank]
    if Logic.GetTechnologyState(1,tech)~=2 then return end
    if Logic.GetTechnologyResearchedAtBuilding(GUI.GetSelectedEntity())~=0 then return end
    GUIAction_ReserachTechnology(tech)
end

function S5PaladinRecruit.UpgradeUpdate()
    local rank=S5PaladinRecruit.Rank()
    local available=rank~=nil and rank<3 and S5PaladinRecruit.enabled
    XGUIEng.ShowWidget("Upgrade_S5Paladin",available and 1 or 0)
    if not available then return end
    local state=Logic.GetTechnologyState(1,S5PaladinRecruit.upgradeTech[rank])
    local ready=S5PaladinRecruit.CanBuy() and state==2
    if rank==2 and not S5PaladinProgression.HasForge() then ready=false end
    XGUIEng.DisableButton("Upgrade_S5Paladin",ready and 0 or 1)
end

function S5PaladinRecruit.UpgradeTooltip()
    local rank=S5PaladinRecruit.Rank()
    if rank==nil or rank>=3 then return end
    Logic.FillTechnologyCostsTable(S5PaladinRecruit.upgradeTech[rank],InterfaceGlobals.CostTable)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(InterfaceGlobals.CostTable))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,S5PaladinLocale.Text("RANK_UPGRADE_"..(rank+1)))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

function S5PaladinProgression.Bless()
    if not S5PaladinProgression.ChurchContext() or S5PaladinRecruit.Rank()~=3 then return end
    local tech=Technologies.T_S5PaladinRank4
    if Logic.GetTechnologyState(1,tech)~=2 then return end
    if Logic.GetTechnologyResearchedAtBuilding(GUI.GetSelectedEntity())~=0 then return end
    GUIAction_ReserachTechnology(tech) -- existing, tested native rank callback
end

function S5PaladinProgression.BlessUpdate()
    local r=S5PaladinRecruit
    XGUIEng.ShowWidget("Research_S5PaladinBlessing",r.enabled and 1 or 0)
    if not r.enabled then return end
    local state=Logic.GetTechnologyState(1,Technologies.T_S5PaladinRank4)
    XGUIEng.HighLightButton("Research_S5PaladinBlessing",state==4 and 1 or 0)
    local ready=S5PaladinProgression.ChurchContext() and r.Rank()==3 and state==2
    if ready and Logic.GetTechnologyResearchedAtBuilding(GUI.GetSelectedEntity())~=0 then ready=false end
    XGUIEng.DisableButton("Research_S5PaladinBlessing",ready and 0 or 1)
end

function S5PaladinProgression.BlessTooltip()
    if not S5PaladinRecruit.enabled then return end
    Logic.FillTechnologyCostsTable(Technologies.T_S5PaladinRank4,InterfaceGlobals.CostTable)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(InterfaceGlobals.CostTable))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,S5PaladinLocale.Text("PALADIN_BLESSING"))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

-- Only the Frozen_Fjord test setup creates buildings; no global creation hook.
S5PaladinProgression.BaseSetup=S5PaladinRecruitSetupJob
function S5PaladinRecruitSetupJob()
    local done=S5PaladinProgression.BaseSetup()
    if done and S5PaladinRecruit.enabled and not S5PaladinRecruit.church then
        local x,y=Logic.GetEntityPosition(S5PaladinRecruit.barracks)
        S5PaladinRecruit.church=S5PaladinRecruit.PlaceBuilding(Entities.PB_Monastery1,x,y)
        if not S5PaladinRecruit.church then return S5PaladinRecruit.Fail("CHURCH_CREATE_FAILED") end
    end
    return done
end


-- Independent research + passive icon localization.
S5PaladinLocale.strings["PALADIN_BLESSING"]={utf8="\208\145\208\187\208\176\208\179\208\190\209\129\208\187\208\190\208\178\208\181\208\189\208\184\208\181\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\058\032\208\146\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\064\099\114\032\208\158\209\130\208\180\208\181\208\187\209\140\208\189\208\190\208\181\032\208\184\209\129\209\129\208\187\208\181\208\180\208\190\208\178\208\176\208\189\208\184\208\181\032\208\180\208\187\209\143\032\208\191\208\176\209\129\209\129\208\184\208\178\208\189\208\190\208\185\032\209\129\208\191\208\190\209\129\208\190\208\177\208\189\208\190\209\129\209\130\208\184\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\208\190\208\178\032\073\073\073\032\208\184\032\073\086\032\209\128\208\176\208\189\208\179\208\176\046\032\064\099\114\032\208\157\208\181\032\208\191\208\190\208\178\209\139\209\136\208\176\208\181\209\130\032\209\128\208\176\208\189\208\179\032\208\184\032\208\189\208\181\032\208\183\208\176\208\188\208\181\208\189\209\143\208\181\209\130\032\208\177\208\187\208\176\208\179\208\190\209\129\208\187\208\190\208\178\208\181\208\189\208\184\209\143\032\209\134\208\181\209\128\208\186\208\178\208\184\046\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\208\181\058\032\208\179\208\190\209\130\208\190\208\178\208\176\209\143\032\209\134\208\181\209\128\208\186\208\190\208\178\209\140\046\032\064\099\114\032\208\162\208\181\209\129\209\130\032\208\184\208\189\209\130\208\181\209\128\209\132\208\181\208\185\209\129\208\176\058\032\208\187\208\181\209\135\208\181\208\189\208\184\208\181\032\208\190\209\130\032\209\131\209\128\208\190\208\189\208\176\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\193\235\224\227\238\241\235\238\226\229\237\232\229\032\239\224\235\224\228\232\237\238\226\058\032\194\224\236\239\232\240\232\231\236\032\064\099\114\032\206\242\228\229\235\252\237\238\229\032\232\241\241\235\229\228\238\226\224\237\232\229\032\228\235\255\032\239\224\241\241\232\226\237\238\233\032\241\239\238\241\238\225\237\238\241\242\232\032\239\224\235\224\228\232\237\238\226\032\073\073\073\032\232\032\073\086\032\240\224\237\227\224\046\032\064\099\114\032\205\229\032\239\238\226\251\248\224\229\242\032\240\224\237\227\032\232\032\237\229\032\231\224\236\229\237\255\229\242\032\225\235\224\227\238\241\235\238\226\229\237\232\255\032\246\229\240\234\226\232\046\032\064\099\114\032\210\240\229\225\238\226\224\237\232\229\058\032\227\238\242\238\226\224\255\032\246\229\240\234\238\226\252\046\032\064\099\114\032\210\229\241\242\032\232\237\242\229\240\244\229\233\241\224\058\032\235\229\247\229\237\232\229\032\238\242\032\243\240\238\237\224\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_3"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\073\032\064\099\114\032\208\156\208\190\208\182\208\181\209\130\032\208\191\208\190\208\187\209\131\209\135\208\184\209\130\209\140\032\208\178\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\191\208\190\209\129\208\187\208\181\032\208\190\209\130\208\180\208\181\208\187\209\140\208\189\208\190\208\179\208\190\032\208\184\209\129\209\129\208\187\208\181\208\180\208\190\208\178\208\176\208\189\208\184\209\143\032\208\178\032\209\134\208\181\209\128\208\186\208\178\208\184\046\032\064\099\114\032\208\155\208\181\209\135\208\181\208\189\208\184\208\181\032\208\190\209\130\032\209\131\209\128\208\190\208\189\208\176\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\207\224\235\224\228\232\237\032\073\073\073\032\064\099\114\032\204\238\230\229\242\032\239\238\235\243\247\232\242\252\032\226\224\236\239\232\240\232\231\236\032\239\238\241\235\229\032\238\242\228\229\235\252\237\238\227\238\032\232\241\241\235\229\228\238\226\224\237\232\255\032\226\032\246\229\240\234\226\232\046\032\064\099\114\032\203\229\247\229\237\232\229\032\238\242\032\243\240\238\237\224\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_4"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\086\032\064\099\114\032\208\163\209\129\208\184\208\187\208\181\208\189\208\189\208\176\209\143\032\208\178\208\181\209\128\209\129\208\184\209\143\032\208\191\208\176\209\129\209\129\208\184\208\178\208\189\208\190\208\185\032\209\129\208\191\208\190\209\129\208\190\208\177\208\189\208\190\209\129\209\130\208\184\032\208\191\208\190\209\129\208\187\208\181\032\208\190\209\130\208\180\208\181\208\187\209\140\208\189\208\190\208\179\208\190\032\208\184\209\129\209\129\208\187\208\181\208\180\208\190\208\178\208\176\208\189\208\184\209\143\032\208\178\032\209\134\208\181\209\128\208\186\208\178\208\184\046\032\064\099\114\032\208\155\208\181\209\135\208\181\208\189\208\184\208\181\032\208\190\209\130\032\209\131\209\128\208\190\208\189\208\176\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\207\224\235\224\228\232\237\032\073\086\032\064\099\114\032\211\241\232\235\229\237\237\224\255\032\226\229\240\241\232\255\032\239\224\241\241\232\226\237\238\233\032\241\239\238\241\238\225\237\238\241\242\232\032\239\238\241\235\229\032\238\242\228\229\235\252\237\238\227\238\032\232\241\241\235\229\228\238\226\224\237\232\255\032\226\032\246\229\240\234\226\232\046\032\064\099\114\032\203\229\247\229\237\232\229\032\238\242\032\243\240\238\237\224\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
S5PaladinLocale.strings["RANK_UPGRADE_3"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\073\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\189\209\139\208\181\032\209\133\208\176\209\128\208\176\208\186\209\130\208\181\209\128\208\184\209\129\209\130\208\184\208\186\208\184\032\208\184\032\208\180\208\190\209\129\209\130\209\131\208\191\032\208\186\032\208\191\208\176\209\129\209\129\208\184\208\178\208\189\208\190\208\185\032\209\129\208\191\208\190\209\129\208\190\208\177\208\189\208\190\209\129\209\130\208\184\046\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\209\143\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\032\073\073\032\209\128\208\176\208\189\208\179\208\176\044\032\208\179\208\190\209\130\208\190\208\178\208\176\209\143\032\208\186\209\131\208\183\208\189\208\184\209\134\208\176\046\032\064\099\114\032\208\146\208\176\208\188\208\191\208\184\209\128\208\184\208\183\208\188\032\208\184\209\129\209\129\208\187\208\181\208\180\209\131\208\181\209\130\209\129\209\143\032\208\190\209\130\208\180\208\181\208\187\209\140\208\189\208\190\044\032\208\187\208\181\209\135\208\181\208\189\208\184\208\181\032\208\191\208\190\208\186\208\176\032\208\189\208\181\032\208\180\208\181\208\185\209\129\209\130\208\178\209\131\208\181\209\130\046",cp1251="\207\224\235\224\228\232\237\032\073\073\073\032\064\099\114\032\194\251\227\238\228\224\058\032\243\235\243\247\248\229\237\237\251\229\032\245\224\240\224\234\242\229\240\232\241\242\232\234\232\032\232\032\228\238\241\242\243\239\032\234\032\239\224\241\241\232\226\237\238\233\032\241\239\238\241\238\225\237\238\241\242\232\046\032\064\099\114\032\210\240\229\225\238\226\224\237\232\255\058\032\239\224\235\224\228\232\237\251\032\073\073\032\240\224\237\227\224\044\032\227\238\242\238\226\224\255\032\234\243\231\237\232\246\224\046\032\064\099\114\032\194\224\236\239\232\240\232\231\236\032\232\241\241\235\229\228\243\229\242\241\255\032\238\242\228\229\235\252\237\238\044\032\235\229\247\229\237\232\229\032\239\238\234\224\032\237\229\032\228\229\233\241\242\226\243\229\242\046"}
S5PaladinLocale.strings["RANK_UPGRADE_4"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\086\032\064\099\114\032\208\146\209\139\208\179\208\190\208\180\208\176\058\032\209\131\208\187\209\131\209\135\209\136\208\181\208\189\208\189\209\139\208\181\032\209\133\208\176\209\128\208\176\208\186\209\130\208\181\209\128\208\184\209\129\209\130\208\184\208\186\208\184\032\208\184\032\208\183\208\190\208\187\208\190\209\130\208\190\208\181\032\209\129\208\189\208\176\209\128\209\143\208\182\208\181\208\189\208\184\208\181\046\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\209\143\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\032\073\073\073\032\209\128\208\176\208\189\208\179\208\176\044\032\208\186\208\176\208\183\208\176\209\128\208\188\208\176\032\073\073\046\032\064\099\114\032\208\159\208\190\208\178\209\139\209\136\208\181\208\189\208\184\208\181\032\209\128\208\176\208\189\208\179\208\176\032\208\189\208\181\032\208\183\208\176\208\178\208\184\209\129\208\184\209\130\032\208\190\209\130\032\209\134\208\181\209\128\208\186\208\190\208\178\208\189\208\190\208\179\208\190\032\208\184\209\129\209\129\208\187\208\181\208\180\208\190\208\178\208\176\208\189\208\184\209\143\046",cp1251="\207\224\235\224\228\232\237\032\073\086\032\064\099\114\032\194\251\227\238\228\224\058\032\243\235\243\247\248\229\237\237\251\229\032\245\224\240\224\234\242\229\240\232\241\242\232\234\232\032\232\032\231\238\235\238\242\238\229\032\241\237\224\240\255\230\229\237\232\229\046\032\064\099\114\032\210\240\229\225\238\226\224\237\232\255\058\032\239\224\235\224\228\232\237\251\032\073\073\073\032\240\224\237\227\224\044\032\234\224\231\224\240\236\224\032\073\073\046\032\064\099\114\032\207\238\226\251\248\229\237\232\229\032\240\224\237\227\224\032\237\229\032\231\224\226\232\241\232\242\032\238\242\032\246\229\240\234\238\226\237\238\227\238\032\232\241\241\235\229\228\238\226\224\237\232\255\046"}
-- Independent research + passive UI only. No healing or damage callbacks.
S5PaladinHeraldry={}
function S5PaladinRecruit.Upgrade()
    local r=S5PaladinRecruit;local rank=r.Rank()
    if not r.CanBuy() or rank==nil or rank>=4 then return end
    if rank==2 and not S5PaladinProgression.HasForge() then return end
    if rank==3 and Logic.GetEntityType(GUI.GetSelectedEntity())~=Entities.PB_Barracks2 then return end
    local tech=r.upgradeTech[rank]
    if Logic.GetTechnologyState(1,tech)~=2 or Logic.GetTechnologyResearchedAtBuilding(GUI.GetSelectedEntity())~=0 then return end
    GUIAction_ReserachTechnology(tech)
end
function S5PaladinRecruit.UpgradeUpdate()
    local r=S5PaladinRecruit;local rank=r.Rank();local available=r.enabled and rank~=nil and rank<4
    XGUIEng.ShowWidget("Upgrade_S5Paladin",available and 1 or 0)
    if not available then return end
    local ready=r.CanBuy() and Logic.GetTechnologyState(1,r.upgradeTech[rank])==2
    if rank==2 and not S5PaladinProgression.HasForge() then ready=false end
    if rank==3 and Logic.GetEntityType(GUI.GetSelectedEntity())~=Entities.PB_Barracks2 then ready=false end
    XGUIEng.DisableButton("Upgrade_S5Paladin",ready and 0 or 1)
end
function S5PaladinRecruit.UpgradeTooltip()
    local rank=S5PaladinRecruit.Rank();if rank==nil or rank>=4 then return end
    Logic.FillTechnologyCostsTable(S5PaladinRecruit.upgradeTech[rank],InterfaceGlobals.CostTable)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,InterfaceTool_CreateCostString(InterfaceGlobals.CostTable))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,S5PaladinLocale.Text("RANK_UPGRADE_"..(rank+1)))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end
function S5PaladinProgression.Bless() end
function S5PaladinProgression.BlessUpdate() end
function S5PaladinProgression.BlessTooltip() end
function S5PaladinHeraldry.PassiveUpdate() end
function S5PaladinHeraldry.PassiveTooltip() end

-- Runtime-only inspection arena: no TerrainData.bin, saves or original maps edited.
S5PaladinHeraldry.BasePoints=S5Bench.Points
function S5Bench.Points(count)
    if count~=4 then return S5PaladinHeraldry.BasePoints(count) end
    if S5PaladinHeraldry.points then return S5PaladinHeraldry.points end
    local x,y=12200,14000
    local maxx,maxy=Logic.WorldGetSize()
    if x<2400 or y<1200 or x+2400>=maxx or y+1200>=maxy then return nil end
    -- Native row073609: exact XY and stability confirmed. Equal elevation is
    -- not proved. No neutral-player queries, terrain edits or tree removal.
    local points={}
    for i=1,4 do points[i]={x=x+(i-2.5)*600,y=y} end
    S5PaladinHeraldry.points=points;S5PaladinHeraldry.center={x=x,y=y}
    return points
end
S5PaladinHeraldry.BaseFinish=S5Bench.Finish
function S5Bench.Finish(status)
    local done=S5PaladinHeraldry.BaseFinish(status)
    if S5BenchConfig.retain_units and S5PaladinHeraldry.center then
        GUI.ClearSelection();Camera.ScrollSetLookAt(S5PaladinHeraldry.center.x,S5PaladinHeraldry.center.y)
        gvCamera.DefaultFlag=1;Camera.ZoomSetFactor(0.7)
    end
    return done
end

S5PaladinPanel={counts={}}
function S5PaladinPanel.TopUpdate()
    local enabled=S5PaladinRecruit.enabled and GUI.GetPlayerID()==1
    for rank=1,4 do
        local name="FindS5Paladin"..rank
        XGUIEng.ShowWidget(name,enabled and 1 or 0)
        if enabled then
            local count=Logic.GetNumberOfEntitiesOfTypeOfPlayer(1,Entities["PU_S5PaladinLeader"..rank])
            if S5PaladinPanel.counts[rank]~=count then
                S5PaladinPanel.counts[rank]=count
                XGUIEng.SetText("S5PaladinCount"..rank,"@center "..count)
                XGUIEng.DisableButton("FindS5PaladinButton"..rank,count>0 and 0 or 1)
            end
        end
    end
end
function S5PaladinPanel.Select(rank)
    if not S5PaladinRecruit.enabled then return end
    local ids={Logic.GetPlayerEntities(1,Entities["PU_S5PaladinLeader"..rank],16)}
    if ids[1]==0 then return end
    if XGUIEng.IsModifierPressed(Keys.ModifierControl)==1 then
        local x,y=Logic.GetEntityPosition(ids[2]);Camera.ScrollSetLookAt(x,y);return
    end
    if XGUIEng.IsModifierPressed(Keys.ModifierShift)~=1 then GUI.ClearSelection() end
    for i=2,ids[1]+1 do GUI.SelectEntity(ids[i]) end
end
function S5PaladinPanel.TopTooltip(rank)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,"")
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,S5PaladinLocale.Text("RANK_DESCRIPTION_"..rank))
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end
function S5PaladinPanel.MultiUpdate(previous)
    local current=XGUIEng.GetCurrentWidgetID();local parent=XGUIEng.GetWidgetsMotherID(current)
    local id=XGUIEng.GetBaseWidgetUserVariable(parent,0);local rank=nil
    if id and id>0 and S5PaladinRecruit.enabled then rank=S5PaladinRecruit.rankByType[Logic.GetEntityType(id)] end
    if rank then XGUIEng.TransferMaterials("MultiSelectionSource_S5Paladin"..rank,current)
    else previous() end
end
S5PaladinPanel.BaseBuyUpdate=S5PaladinRecruit.BuyUpdate
function S5PaladinRecruit.BuyUpdate()
    S5PaladinPanel.BaseBuyUpdate()
    if S5PaladinRecruit.enabled then XGUIEng.TransferMaterials("MultiSelectionSource_S5Paladin1",XGUIEng.GetWidgetID("Buy_S5Paladin")) end
end
S5PaladinPanel.BaseRankUpdate=S5PaladinRecruit.UpgradeUpdate
function S5PaladinRecruit.UpgradeUpdate()
    S5PaladinPanel.BaseRankUpdate();local rank=S5PaladinRecruit.Rank()
    if rank and rank<4 then XGUIEng.TransferMaterials("MultiSelectionSource_S5Paladin"..(rank+1),XGUIEng.GetWidgetID("Upgrade_S5Paladin")) end
end
function S5PaladinPanel.PortraitUpdate()
    local id=GUI.GetSelectedEntity();local r=S5PaladinRecruit;local rank=nil
    if r.enabled and id and id>0 then rank=r.rankByType[Logic.GetEntityType(id)] or r.soldierRankByType[Logic.GetEntityType(id)] end
    for i=1,4 do XGUIEng.ShowWidget("S5PaladinPortrait"..i,rank==i and 1 or 0) end
    if rank then
        XGUIEng.StopVideoPlayback(gvGUI_WidgetID.VideoPreview)
        XGUIEng.ShowWidget(gvGUI_WidgetID.VideoPreview,0)
    end
end
S5PaladinPanel.BaseInstall=S5PaladinRecruit.InstallCallbacks
function S5PaladinRecruit.InstallCallbacks()
    S5PaladinPanel.BaseInstall()
    -- Stock interface scripts load after MapScript. Bind here, once they are
    -- ready, rather than letting their load overwrite our global callbacks.
    local p=S5PaladinPanel
    if GUIUpdate_FindView~=p.findWrapper then
        local base=GUIUpdate_FindView
        p.findWrapper=function() base();p.TopUpdate() end
        GUIUpdate_FindView=p.findWrapper
    end
    if GUIUpdate_MultiSelectionButton~=p.multiWrapper then
        local base=GUIUpdate_MultiSelectionButton
        p.multiWrapper=function() return p.MultiUpdate(base) end
        GUIUpdate_MultiSelectionButton=p.multiWrapper
    end
    local previous=GameCallback_GUI_SelectionChanged
    GameCallback_GUI_SelectionChanged=function() previous();S5PaladinPanel.PortraitUpdate() end
end


S5PaladinStatProfile={
  {hp=240,damage=8,armor=3},
  {hp=260,damage=9,armor=4},
  {hp=280,damage=10,armor=5},
  {hp=300,damage=11,armor=6},
}
-- S5_PALADIN_TECHNOLOGIES_END

-- Include main function
Script.Load( "Data\\Script\\MapTools\\Main.lua" )

	IncludeLocals("gameControl")
	
	IncludeLocals("player_1")
	IncludeLocals("player_2")
	IncludeLocals("player_3")
	IncludeLocals("player_5")
	
	IncludeLocals("briefing_prelude")
	IncludeLocals("briefing_merchant1")
	
	IncludeLocals("army_tools")
	IncludeLocals("army_defend")
	IncludeLocals("army_spawn")
	
	IncludeLocals("quest_defeat")
	IncludeLocals("quest_victory")
	IncludeLocals("quest_viking")


--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called from main script to initialize the diplomacy states
function Mission_InitDiplomacy()

	Logic.SetDiplomacyState( 1, 2, Diplomacy.Hostile )		-- North
	Logic.SetDiplomacyState( 1, 3, Diplomacy.Hostile )		-- Other side of fjord
	Logic.SetDiplomacyState( 1, 5, Diplomacy.Hostile )		-- robbers on small island

	Logic.SetDiplomacyState( 1, 4, Diplomacy.Neutral )

	end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called on game start and after save game to initialize player colors
function Mission_InitPlayerColorMapping()

	-- Set Colors

		Display.SetPlayerColorMapping(2, ENEMY_COLOR1)		
		Display.SetPlayerColorMapping(3, ENEMY_COLOR2)		
		Display.SetPlayerColorMapping(4, NPC_COLOR)		
		Display.SetPlayerColorMapping(5, ROBBERS_COLOR)		

		Display.SetPlayerColorMapping(8, ENEMY_COLOR1)		

	
end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called from main script to init all resources for player(s)
function Mission_InitResources()
end


--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called to setup Technology states on mission start
function Mission_InitTechnologies()
end


--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called on game start to initialize ai for all ai players
function Mission_InitAI()
end


--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called on game start and after save game is loaded, setup your weather gfx
-- sets here
function Mission_InitWeatherGfxSets()

	Display.SetRenderUseGfxSets(1)
	
	WeatherSets_SetupNormal(1)
	WeatherSets_SetupRain(2)
	WeatherSets_SetupSnow(3)
	WeatherSets_SetupNormal(4, 0, 1)
	WeatherSets_SetupRain(5, 1, 1)
	WeatherSets_SetupSnow(6, 0, 0)
	WeatherSets_SetupSnow(7, 1, 0)
	WeatherSets_SetupSnow(8, 1, 1)
end

--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called on game start you should setup your weather periods here
function Mission_InitWeather()

	Logic.AddWeatherElement(1, 700, 1, 1, 5, 10)	-- Sommer
	Logic.AddWeatherElement(2, 140, 1, 2, 5, 10)	-- Foggy with Rain
	Logic.AddWeatherElement(1, 320, 1, 1, 5, 10)	-- Sommer
	Logic.AddWeatherElement(2, 60, 1, 2, 5, 10)		-- Foggy with Rain
	Logic.AddWeatherElement(2, 60, 1, 5, 5, 10)		-- Foggy with Rain and Snow
	Logic.AddWeatherElement(2, 60, 1, 4, 5, 10)		-- Foggy with Snow
	Logic.AddWeatherElement(3, 320, 1, 3, 5, 10)	-- Winter with Snow
	Logic.AddWeatherElement(3, 120, 1, 6, 5, 10)		-- Winter
	Logic.AddWeatherElement(3, 200, 1, 3, 5, 10)	-- Winter with Snow
	Logic.AddWeatherElement(3, 90, 1, 8, 5, 10)		-- Winter with Rain and Snow
	Logic.AddWeatherElement(3, 60, 1, 7, 5, 10)		-- Winter with Rain
	Logic.AddWeatherElement(2, 90, 1, 2, 5, 10)		-- Foggy with Rain
	Logic.AddWeatherElement(1, 300, 1, 1, 5, 10)		-- Sommer
	Logic.AddWeatherElement(2, 130, 1, 2, 5, 10)	-- Foggy with Rain

end
	
--++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
-- This function is called on game start after all initialization is done
function Mission_FirstMapAction()
	S5Bench.Start()
	S5PaladinRecruit.Start()


	String.Init("SP01_04_FrozenFjord")

	mainQuestCount = 1
	uniqueTributeCount = 1
	
	armyPlayer2Count = 1
	armyPlayer3Count = 1

	--	create players
	
		createPlayer1()
		createPlayer2()
		createPlayer3()
		createPlayer5()

	
	-- set player names
	
		Logic.SetPlayerName(GetHumanPlayer(), String.MainKey.."_Player1Name")
		Logic.SetPlayerName(2, String.MainKey.."_Player2Name")
		Logic.SetPlayerName(3, String.MainKey.."_Player3Name")
		Logic.SetPlayerName(4, String.MainKey.."_Player4Name")
		Logic.SetPlayerName(5, String.MainKey.."_Player5Name")



	--	chest handling

		CreateChestOpener("Dario")
		CreateChestOpener("Erec")
		CreateChestOpener("Pilgrim")
		CreateChestOpener("Ari")
	
		CreateRandomGoldChests()
		CreateRandomChests()
	
		StartChestQuest()
	

	-- music set
	
       LocalMusic.UseSet = HIGHLANDMUSIC 

	--	exploring
	
		--	Logic.SetShareExplorationWithPlayerFlag(1, 3, 1)
	
	--	start quest
	
		create1stQuest()


--	EnableDebugging()

		    	
end

-- Manual visual handoff only: keep v6 gameplay; no telemetry, menu autorun or auto-exit.
function S5Bench.Emit(kind,data)
    return
end
