S5PaladinNativeHealth=S5PaladinNativeHealth or {}

function S5PaladinNativeHealth.DisableLegacyJob()
    return true
end

function S5PaladinNativeHealth.DisableLegacySchedule()
    local r=S5PaladinRecruit
    if r and r.capacity then r.capacity[4]=16 end
end

-- The engine's save format retains the activation ledger and native IDs, but
-- discards the function values inside that ledger. Verify the entire cohort
-- before restoring any flag from such a save. The running-game path still
-- uses the original observer and deactivation checks.
function S5PaladinNativeHealth.RestoreSerializedActivation(state)
    local registry=S5HybridActivation
    if state.schema~=1 or type(state.epoch)~="string" or state.epoch=="" or
        type(state.order)~="table" or type(state.rows)~="table" or registry.observer_state~=state or
        state.setter_error or state.setter_observer or state.setter_base or
        type(Logic.SetEntityInvulnerabilityFlag)~="function" or type(S5NativeTroopRead)~="function" then
        return nil,"saved-activation-evidence-incomplete"
    end
    local n=table.getn(state.order)
    if n<1 or n>64 then return nil,"saved-activation-size" end
    local pending,seen={},{}
    for _,id in ipairs(state.order) do
        local row=state.rows[id]
        if type(id)~="number" or id<1 or id~=math.floor(id) or seen[id] or type(row)~="table" or row.id~=id or
            type(row.owner)~="number" or row.owner<1 or row.owner>8 or row.owner~=math.floor(row.owner) or
            (row.rank~=3 and row.rank~=4) or row.type~=Entities["PU_S5PaladinLeader"..row.rank] or
            (row.was~=true and row.was~=false) or (row.was==true)==(row.set==true) or
            (row.scenario_intent~=nil and type(row.scenario_intent)~="boolean") or row.setter_error then
            return nil,"saved-activation-row-invalid"
        end
        seen[id]=true
        local dead=Logic.IsEntityDestroyed(id)
        if dead~=1 and dead~=true then
            local native,why=S5NativeTroopRead(id,row.type,row.owner)
            if not native or Logic.GetEntityType(id)~=row.type or Logic.EntityGetPlayer(id)~=row.owner or
                native.id~=id or native.type~=row.type or native.owner~=row.owner or native.invulnerable~=1 or
                native.leader<=0 or native.leader~=Logic.GetEntityHealth(id) then
                return nil,why or "saved-activation-native-identity"
            end
            local keep=row.scenario_intent
            if keep==nil then keep=row.was end
            table.insert(pending,{id=id,row=row,flag=keep and 1 or 0})
        end
    end
    for id in pairs(state.rows) do
        if not seen[id] then return nil,"saved-activation-order-mismatch" end
    end
    for _,item in ipairs(pending) do
        if item.flag==0 then Logic.SetEntityInvulnerabilityFlag(item.id,0) end
    end
    for _,item in ipairs(pending) do
        local native=S5NativeTroopRead(item.id,item.row.type,item.row.owner)
        if not native or native.id~=item.id or native.invulnerable~=item.flag then
            return nil,"saved-activation-restore-unconfirmed"
        end
        item.row.set=false
        item.row.restored=true
        item.row.restored_value=item.flag
    end
    registry.observer_state=nil
    state.active=false
    return true
end

function S5PaladinNativeHealth.Ensure()
    if not S5PaladinRecruit then return false end
    S5PaladinNativeHealth.DisableLegacySchedule()
    local combat=S5PaladinGlobalCombat
    if combat then
        combat.scheduled=false
        combat.Schedule=S5PaladinNativeHealth.DisableLegacySchedule
        S5PaladinGlobalCombatJob=S5PaladinNativeHealth.DisableLegacyJob
        S5PaladinGlobalCombatMonitor=S5PaladinNativeHealth.DisableLegacyJob
        local scene=S5HybridScene
        if scene and scene.global_mode then
            scene.running=false
            if scene.trigger then Trigger.UnrequestTrigger(scene.trigger);scene.trigger=nil end
        end
        local activation=combat.activation
        if activation and activation.active then
            local ok,reason
            if not S5HybridActivation then
                reason="saved-activation-registry-missing"
            elseif not activation.setter_observer and not activation.setter_base and
                type(S5HybridActivation.Deactivate)~="function" then
                ok,reason=S5PaladinNativeHealth.RestoreSerializedActivation(activation)
            elseif type(S5HybridActivation.Deactivate)=="function" and
                type(S5HybridActivation.VerifyRestored)=="function" then
                ok,reason=S5HybridActivation.Deactivate(activation)
                if ok then ok,reason=S5HybridActivation.VerifyRestored(activation) end
            else
                reason="activation-observer-unavailable"
            end
            if not ok then
                combat.status="failed-closed"
                S5PaladinNativeHealth.Status=reason or "guard-restore-failed"
                return false
            end
        end
        combat.status="native"
    end
    if S5PaladinSouls then S5PaladinSouls.LegacyHurt=nil end
    S5PaladinNativeHealth.Status="native"
    return true
end

S5PaladinLocale.strings["RANK_DESCRIPTION_1"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\032\064\099\114\032\208\146\208\190\208\184\208\189\032\209\129\032\208\180\209\131\208\177\208\184\208\189\208\186\208\190\208\185\032\208\184\032\209\137\208\184\209\130\208\190\208\188\046\032\064\099\114\032\208\159\208\176\209\129\209\129\208\184\208\178\208\189\209\139\208\185\032\208\189\208\176\208\178\209\139\208\186\032\194\171\208\151\208\176\209\133\208\178\208\176\209\130\032\208\180\209\131\209\136\208\184\194\187\046",cp1251="\207\224\235\224\228\232\237\032\073\032\064\099\114\032\194\238\232\237\032\241\032\228\243\225\232\237\234\238\233\032\232\032\249\232\242\238\236\046\032\064\099\114\032\207\224\241\241\232\226\237\251\233\032\237\224\226\251\234\032\171\199\224\245\226\224\242\032\228\243\248\232\187\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_2"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\032\064\099\114\032\208\163\208\187\209\131\209\135\209\136\208\181\208\189\208\189\208\176\209\143\032\208\177\209\128\208\190\208\189\209\143\046\032\064\099\114\032\208\159\208\176\209\129\209\129\208\184\208\178\208\189\209\139\208\185\032\208\189\208\176\208\178\209\139\208\186\032\194\171\208\151\208\176\209\133\208\178\208\176\209\130\032\208\180\209\131\209\136\208\184\194\187\046",cp1251="\207\224\235\224\228\232\237\032\073\073\032\064\099\114\032\211\235\243\247\248\229\237\237\224\255\032\225\240\238\237\255\046\032\064\099\114\032\207\224\241\241\232\226\237\251\233\032\237\224\226\251\234\032\171\199\224\245\226\224\242\032\228\243\248\232\187\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_3"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\073\032\064\099\114\032\208\159\208\176\209\129\209\129\208\184\208\178\208\189\209\139\208\185\032\208\189\208\176\208\178\209\139\208\186\032\194\171\208\151\208\176\209\133\208\178\208\176\209\130\032\208\180\209\131\209\136\208\184\194\187\046",cp1251="\207\224\235\224\228\232\237\032\073\073\073\032\064\099\114\032\207\224\241\241\232\226\237\251\233\032\237\224\226\251\234\032\171\199\224\245\226\224\242\032\228\243\248\232\187\046"}
S5PaladinLocale.strings["RANK_DESCRIPTION_4"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\086\032\064\099\114\032\208\163\208\187\209\131\209\135\209\136\208\181\208\189\208\189\209\139\208\181\032\208\176\209\130\208\176\208\186\208\176\032\208\184\032\208\183\208\176\209\137\208\184\209\130\208\176\046\032\064\099\114\032\208\159\208\176\209\129\209\129\208\184\208\178\208\189\209\139\208\185\032\208\189\208\176\208\178\209\139\208\186\032\194\171\208\151\208\176\209\133\208\178\208\176\209\130\032\208\180\209\131\209\136\208\184\194\187\046",cp1251="\207\224\235\224\228\232\237\032\073\086\032\064\099\114\032\211\235\243\247\248\229\237\237\251\229\032\224\242\224\234\224\032\232\032\231\224\249\232\242\224\046\032\064\099\114\032\207\224\241\241\232\226\237\251\233\032\237\224\226\251\234\032\171\199\224\245\226\224\242\032\228\243\248\232\187\046"}
S5PaladinLocale.strings["RANK_UPGRADE_3"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\073\073\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\209\143\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\032\073\073\032\209\128\208\176\208\189\208\179\208\176\032\208\184\032\208\179\208\190\209\130\208\190\208\178\208\176\209\143\032\208\186\209\131\208\183\208\189\208\184\209\134\208\176\046",cp1251="\207\224\235\224\228\232\237\032\073\073\073\032\064\099\114\032\210\240\229\225\238\226\224\237\232\255\058\032\239\224\235\224\228\232\237\251\032\073\073\032\240\224\237\227\224\032\232\032\227\238\242\238\226\224\255\032\234\243\231\237\232\246\224\046"}
S5PaladinLocale.strings["RANK_UPGRADE_4"]={utf8="\208\159\208\176\208\187\208\176\208\180\208\184\208\189\032\073\086\032\064\099\114\032\208\162\209\128\208\181\208\177\208\190\208\178\208\176\208\189\208\184\209\143\058\032\208\191\208\176\208\187\208\176\208\180\208\184\208\189\209\139\032\073\073\073\032\209\128\208\176\208\189\208\179\208\176\032\208\184\032\208\179\208\190\209\130\208\190\208\178\209\139\208\185\032\208\177\208\176\209\129\209\130\208\184\208\190\208\189\046",cp1251="\207\224\235\224\228\232\237\032\073\086\032\064\099\114\032\210\240\229\225\238\226\224\237\232\255\058\032\239\224\235\224\228\232\237\251\032\073\073\073\032\240\224\237\227\224\032\232\032\227\238\242\238\226\251\233\032\225\224\241\242\232\238\237\046"}
-- Old save callbacks may still call this former widget update.
S5PaladinRefillAll={UpdateVisibility=function() end}
GUIAction_BuySoldierForAllSelected=nil

function S5PaladinNativeHealth.RestoreSavedGame()
    if not S5PaladinNativeHealth.Ensure() then
        if S5GoldPlayTrace then S5GoldPlayTrace.Log("paladin-health:restore:"..tostring(S5PaladinNativeHealth.Status)) end
        return false
    end
    Script.Load("Data\\Script\\S5Paladins\\Souls.lua")
    local ready=S5PaladinSouls.Ensure()
    Script.Load("Data\\Script\\S5Paladins\\Veterans.lua")
    if S5ForestDiplomacy then
        Script.Load("Data\\Maps\\Multiplayer\\S5PaladinForestCells\\S5ForestDiplomacy.lua")
    end
    if ready then S5Veterans.Install() end
    return ready
end
