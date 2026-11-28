S5PaladinSouls=S5PaladinSouls or {Balance={}}

function S5PaladinSouls.Get(player)
    return S5PaladinSouls.Balance[player] or 0
end

function S5PaladinSouls.IsAttached(id,leader,kind,owner)
    if not leader or leader<=0 or Logic.GetEntityType(leader)~=kind or Logic.EntityGetPlayer(leader)~=owner
        or Logic.GetEntityHealth(leader)<=0 or Logic.IsEntityDestroyed(leader)==1
        or Logic.IsEntityDestroyed(leader)==true then return false end
    local soldiers={Logic.GetSoldiersAttachedToLeader(leader)}
    for i=2,(soldiers[1] or 0)+1 do if soldiers[i]==id then return true end end
    return false
end

function S5PaladinSouls.Source(id,owner)
    if type(id)~="number" or id<=0 or owner<1 or owner>8 or Logic.EntityGetPlayer(id)~=owner then return nil end
    if Logic.IsEntityDestroyed(id)==1 or Logic.IsEntityDestroyed(id)==true or Logic.GetEntityHealth(id)<=0 then return nil end
    local kind=Logic.GetEntityType(id)
    for rank=1,4 do
        if kind==Entities["PU_S5PaladinLeader"..rank] then return kind end
        if kind==Entities["PU_S5PaladinSoldier"..rank] then
            local d=S5PaladinSouls
            local leaderType=Entities["PU_S5PaladinLeader"..rank]
            if type(leaderType)~="number" or leaderType<=0 then return nil end
            local leader=Logic.SoldierGetLeaderEntityID(id)
            if d.IsAttached(id,leader,leaderType,owner) then return kind end
            -- The cyclic leader selector can repeat an entry. Read the owned
            -- rank-specific roster and still require full attachment identity.
            local count=Logic.GetNumberOfEntitiesOfTypeOfPlayer(owner,leaderType)
            if count<=0 then return nil end
            local candidates={Logic.GetPlayerEntities(owner,leaderType,count)}
            for i=2,(candidates[1] or 0)+1 do
                if d.IsAttached(id,candidates[i],leaderType,owner) then return kind end
            end
            return nil
        end
    end
end

local function bindKillCallback()
    GameCallback_SettlerKilled=S5PaladinSoulsDispatch
    S5NativeBoundaryWatch(S5PaladinSoulsDispatch)
end

function S5PaladinSoulsBeforeHit()
    local d=S5PaladinSouls
    d.Before=nil
    local source,target=Event.GetEntityID1(),Event.GetEntityID2()
    if not source or source<=0 or not target or target<=0 or Logic.IsBuilding(target)~=0 then return false end
    local owner,victim=Logic.EntityGetPlayer(source),Logic.EntityGetPlayer(target)
    if not owner or owner<1 or owner>8 or not victim or owner==victim or victim<1 or victim>8 or
        Logic.GetDiplomacyState(owner,victim)~=Diplomacy.Hostile or
        Logic.GetDiplomacyState(victim,owner)~=Diplomacy.Hostile then return false end
    local kind=d.Source(source,owner)
    if not kind then return false end
    local count=S5NativePlayerKilledCount(owner)
    if type(count)~="number" or count<0 then return false end
    -- Stock multiplayer scoring can reload Score.lua after this listener was
    -- installed. Rebind before the engine dispatches the casualty of this hit.
    -- Keep the previously verified stock forwarding target for old saves.
    if GameCallback_SettlerKilled~=S5PaladinSoulsDispatch then bindKillCallback() end
    d.Before={Source=source,Target=target,Owner=owner,Victim=victim,Type=kind,Tally=count,At=Logic.GetTimeMs()}
    return false
end

-- The original local battle score handler for saves predating stable forwarding.
function S5PaladinSouls.LegacyKillScore(owner,victim)
    LocalMusic.CallbackSettlerKilled(owner,victim)
    local score=Score.Player[owner]
    score.battle=score.battle+Score.BattleSettlersPoints
    score.all=score.all+Score.BattleSettlersPoints
end

function S5PaladinSoulsDispatch(owner,victim)
    local d=S5PaladinSouls
    if owner==nil and victim==nil then return false end
    local before=d.Before
    d.Before=nil
    if before and before.Owner==owner and before.Victim==victim and before.At==Logic.GetTimeMs() then
        local trace=S5NativeBoundaryRead()
        local event=trace and trace.records[trace.count]
        local frame=event and event.damage_frame
        if frame and frame.source_id==before.Source and frame.target_id==before.Target and frame.damage>0
            and d.Source(before.Source,owner)==before.Type then
            local tally=S5NativePlayerKilledCount(owner)
            if type(tally)=="number" and tally>before.Tally and tally-before.Tally<=64 then
                d.Balance[owner]=d.Get(owner)+tally-before.Tally
            end
        end
    end
    S5NativeBoundaryWatch(S5PaladinSoulsDispatch)
    if d.LegacyKillCallback then return d.LegacyKillScore(owner,victim) end
    if d.StockKilled and not d.ForwardingKill then
        d.ForwardingKill=true
        local result=d.StockKilled(owner,victim)
        d.ForwardingKill=nil
        return result
    end
end

function S5PaladinSouls.Ensure()
    if type(S5NativePlayerKilledCount)~="function" or type(S5NativeBoundaryRead)~="function"
        or type(S5NativeBoundaryWatch)~="function" then return false end
    local d=S5PaladinSouls
    if not d.StableKillCallback then
        -- Older saves could deserialize the same Lua closure as separate objects.
        -- Retaining a previous dispatcher as the stock callback can call itself.
        if d.Trigger then
            d.StockKilled=nil
            d.LegacyKillCallback=true
        elseif GameCallback_SettlerKilled~=S5PaladinSoulsDispatch then
            d.StockKilled=GameCallback_SettlerKilled
        end
        d.StableKillCallback=true
    end
    d.ForwardingKill=nil
    bindKillCallback()
    d.Before=nil
    local enabled=d.Trigger and Trigger.IsTriggerEnabled(d.Trigger)
    if enabled~=1 and enabled~=true then
        d.Trigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_ENTITY_HURT_ENTITY,"","S5PaladinSoulsBeforeHit",1)
    end
    return true
end

function S5PaladinSouls.UpdateHUD()
    local player=GUI.GetPlayerID()
    if not player or player<1 or player>8 then return end
    local widget=XGUIEng.GetWidgetID("S5PaladinSoulCounter")
    if not widget or widget<=0 then return end
    local balance=S5PaladinSouls.Get(player)
    XGUIEng.SetText(widget,"@center "..balance)
end

