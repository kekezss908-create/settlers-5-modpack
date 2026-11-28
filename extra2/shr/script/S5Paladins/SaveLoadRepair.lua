-- Incremental repair for saved games containing the old captured-entry hooks.
-- All exported functions and generated slot wrappers have ZERO upvalues.
-- Saved gameplay/research/unit state is never reset by this component.
S5PaladinSaveLoadRepair=S5PaladinSaveLoadRepair or {}
S5PaladinSaveLoadRepair.version="save-load-repair-1"
S5PaladinSaveLoadRepair.limit=64
S5PaladinSaveLoadRepair.names={{"GameCallback_OnTechnologyResearched","research"},
    {"GUIUpdate_SelectionName","name"},
    {"GameCallback_GUI_SelectionChanged","selection"},
    {"GUIUpdate_FindView","find"},
    {"GUIUpdate_MultiSelectionButton","multi"}}

function S5PaladinSaveLoadRepair.Run(slot,a,b)
    local entry=S5PaladinGlobal.hookGenerations[slot]
    if type(entry)~="table" or type(entry.base)~="function" then
        S5PaladinSaveLoadRepair.status="missing-generation-base"
        return
    end
    if entry.kind=="research" then
        entry.base(a,b)
        S5PaladinGlobal.OnResearch(a,b)
    elseif entry.kind=="name" then
        return S5PaladinGlobal.Name(entry.base)
    elseif entry.kind=="selection" then
        entry.base()
        local id=GUI.GetSelectedEntity()
        if id and id>0 then
            local typ=Logic.GetEntityType(id)
            if S5PaladinRecruit.rankByType[typ] or S5PaladinRecruit.soldierRankByType[typ] then
                local widget=gvGUI_WidgetID.VideoPreview
                XGUIEng.StopVideoPlayback(widget)
                XGUIEng.ShowWidget(widget,1)
                GUIUpdate_SelectionName()
            end
        end
        S5PaladinHeraldry.PassiveUpdate()
        S5PaladinPanel.PortraitUpdate()
    elseif entry.kind=="find" then
        entry.base()
        S5PaladinPanel.TopUpdate()
    elseif entry.kind=="multi" then
        return S5PaladinPanel.MultiUpdate(entry.base)
    end
end

-- SLOT FUNCTIONS: emitted as literal indices, never closures over loop locals.
function S5PaladinSaveLoadRepair.Hook1(a,b) return S5PaladinSaveLoadRepair.Run(1,a,b) end
function S5PaladinSaveLoadRepair.Hook2(a,b) return S5PaladinSaveLoadRepair.Run(2,a,b) end
function S5PaladinSaveLoadRepair.Hook3(a,b) return S5PaladinSaveLoadRepair.Run(3,a,b) end
function S5PaladinSaveLoadRepair.Hook4(a,b) return S5PaladinSaveLoadRepair.Run(4,a,b) end
function S5PaladinSaveLoadRepair.Hook5(a,b) return S5PaladinSaveLoadRepair.Run(5,a,b) end
function S5PaladinSaveLoadRepair.Hook6(a,b) return S5PaladinSaveLoadRepair.Run(6,a,b) end
function S5PaladinSaveLoadRepair.Hook7(a,b) return S5PaladinSaveLoadRepair.Run(7,a,b) end
function S5PaladinSaveLoadRepair.Hook8(a,b) return S5PaladinSaveLoadRepair.Run(8,a,b) end
function S5PaladinSaveLoadRepair.Hook9(a,b) return S5PaladinSaveLoadRepair.Run(9,a,b) end
function S5PaladinSaveLoadRepair.Hook10(a,b) return S5PaladinSaveLoadRepair.Run(10,a,b) end
function S5PaladinSaveLoadRepair.Hook11(a,b) return S5PaladinSaveLoadRepair.Run(11,a,b) end
function S5PaladinSaveLoadRepair.Hook12(a,b) return S5PaladinSaveLoadRepair.Run(12,a,b) end
function S5PaladinSaveLoadRepair.Hook13(a,b) return S5PaladinSaveLoadRepair.Run(13,a,b) end
function S5PaladinSaveLoadRepair.Hook14(a,b) return S5PaladinSaveLoadRepair.Run(14,a,b) end
function S5PaladinSaveLoadRepair.Hook15(a,b) return S5PaladinSaveLoadRepair.Run(15,a,b) end
function S5PaladinSaveLoadRepair.Hook16(a,b) return S5PaladinSaveLoadRepair.Run(16,a,b) end
function S5PaladinSaveLoadRepair.Hook17(a,b) return S5PaladinSaveLoadRepair.Run(17,a,b) end
function S5PaladinSaveLoadRepair.Hook18(a,b) return S5PaladinSaveLoadRepair.Run(18,a,b) end
function S5PaladinSaveLoadRepair.Hook19(a,b) return S5PaladinSaveLoadRepair.Run(19,a,b) end
function S5PaladinSaveLoadRepair.Hook20(a,b) return S5PaladinSaveLoadRepair.Run(20,a,b) end
function S5PaladinSaveLoadRepair.Hook21(a,b) return S5PaladinSaveLoadRepair.Run(21,a,b) end
function S5PaladinSaveLoadRepair.Hook22(a,b) return S5PaladinSaveLoadRepair.Run(22,a,b) end
function S5PaladinSaveLoadRepair.Hook23(a,b) return S5PaladinSaveLoadRepair.Run(23,a,b) end
function S5PaladinSaveLoadRepair.Hook24(a,b) return S5PaladinSaveLoadRepair.Run(24,a,b) end
function S5PaladinSaveLoadRepair.Hook25(a,b) return S5PaladinSaveLoadRepair.Run(25,a,b) end
function S5PaladinSaveLoadRepair.Hook26(a,b) return S5PaladinSaveLoadRepair.Run(26,a,b) end
function S5PaladinSaveLoadRepair.Hook27(a,b) return S5PaladinSaveLoadRepair.Run(27,a,b) end
function S5PaladinSaveLoadRepair.Hook28(a,b) return S5PaladinSaveLoadRepair.Run(28,a,b) end
function S5PaladinSaveLoadRepair.Hook29(a,b) return S5PaladinSaveLoadRepair.Run(29,a,b) end
function S5PaladinSaveLoadRepair.Hook30(a,b) return S5PaladinSaveLoadRepair.Run(30,a,b) end
function S5PaladinSaveLoadRepair.Hook31(a,b) return S5PaladinSaveLoadRepair.Run(31,a,b) end
function S5PaladinSaveLoadRepair.Hook32(a,b) return S5PaladinSaveLoadRepair.Run(32,a,b) end
function S5PaladinSaveLoadRepair.Hook33(a,b) return S5PaladinSaveLoadRepair.Run(33,a,b) end
function S5PaladinSaveLoadRepair.Hook34(a,b) return S5PaladinSaveLoadRepair.Run(34,a,b) end
function S5PaladinSaveLoadRepair.Hook35(a,b) return S5PaladinSaveLoadRepair.Run(35,a,b) end
function S5PaladinSaveLoadRepair.Hook36(a,b) return S5PaladinSaveLoadRepair.Run(36,a,b) end
function S5PaladinSaveLoadRepair.Hook37(a,b) return S5PaladinSaveLoadRepair.Run(37,a,b) end
function S5PaladinSaveLoadRepair.Hook38(a,b) return S5PaladinSaveLoadRepair.Run(38,a,b) end
function S5PaladinSaveLoadRepair.Hook39(a,b) return S5PaladinSaveLoadRepair.Run(39,a,b) end
function S5PaladinSaveLoadRepair.Hook40(a,b) return S5PaladinSaveLoadRepair.Run(40,a,b) end
function S5PaladinSaveLoadRepair.Hook41(a,b) return S5PaladinSaveLoadRepair.Run(41,a,b) end
function S5PaladinSaveLoadRepair.Hook42(a,b) return S5PaladinSaveLoadRepair.Run(42,a,b) end
function S5PaladinSaveLoadRepair.Hook43(a,b) return S5PaladinSaveLoadRepair.Run(43,a,b) end
function S5PaladinSaveLoadRepair.Hook44(a,b) return S5PaladinSaveLoadRepair.Run(44,a,b) end
function S5PaladinSaveLoadRepair.Hook45(a,b) return S5PaladinSaveLoadRepair.Run(45,a,b) end
function S5PaladinSaveLoadRepair.Hook46(a,b) return S5PaladinSaveLoadRepair.Run(46,a,b) end
function S5PaladinSaveLoadRepair.Hook47(a,b) return S5PaladinSaveLoadRepair.Run(47,a,b) end
function S5PaladinSaveLoadRepair.Hook48(a,b) return S5PaladinSaveLoadRepair.Run(48,a,b) end
function S5PaladinSaveLoadRepair.Hook49(a,b) return S5PaladinSaveLoadRepair.Run(49,a,b) end
function S5PaladinSaveLoadRepair.Hook50(a,b) return S5PaladinSaveLoadRepair.Run(50,a,b) end
function S5PaladinSaveLoadRepair.Hook51(a,b) return S5PaladinSaveLoadRepair.Run(51,a,b) end
function S5PaladinSaveLoadRepair.Hook52(a,b) return S5PaladinSaveLoadRepair.Run(52,a,b) end
function S5PaladinSaveLoadRepair.Hook53(a,b) return S5PaladinSaveLoadRepair.Run(53,a,b) end
function S5PaladinSaveLoadRepair.Hook54(a,b) return S5PaladinSaveLoadRepair.Run(54,a,b) end
function S5PaladinSaveLoadRepair.Hook55(a,b) return S5PaladinSaveLoadRepair.Run(55,a,b) end
function S5PaladinSaveLoadRepair.Hook56(a,b) return S5PaladinSaveLoadRepair.Run(56,a,b) end
function S5PaladinSaveLoadRepair.Hook57(a,b) return S5PaladinSaveLoadRepair.Run(57,a,b) end
function S5PaladinSaveLoadRepair.Hook58(a,b) return S5PaladinSaveLoadRepair.Run(58,a,b) end
function S5PaladinSaveLoadRepair.Hook59(a,b) return S5PaladinSaveLoadRepair.Run(59,a,b) end
function S5PaladinSaveLoadRepair.Hook60(a,b) return S5PaladinSaveLoadRepair.Run(60,a,b) end
function S5PaladinSaveLoadRepair.Hook61(a,b) return S5PaladinSaveLoadRepair.Run(61,a,b) end
function S5PaladinSaveLoadRepair.Hook62(a,b) return S5PaladinSaveLoadRepair.Run(62,a,b) end
function S5PaladinSaveLoadRepair.Hook63(a,b) return S5PaladinSaveLoadRepair.Run(63,a,b) end
function S5PaladinSaveLoadRepair.Hook64(a,b) return S5PaladinSaveLoadRepair.Run(64,a,b) end

function S5PaladinSaveLoadRepair.MakeHook(entry,kind)
    local g=S5PaladinGlobal
    g.hookGenerations=g.hookGenerations or {}
    local slot=table.getn(g.hookGenerations)+1
    if slot>S5PaladinSaveLoadRepair.limit then
        -- Preserve stock/foreign behavior if the finite generation bank is full.
        -- Do not replace the active hook with nil or create a recursive chain.
        S5PaladinSaveLoadRepair.status="generation-bank-full"
        return nil
    end
    entry.kind=kind
    entry.slot=slot
    g.hookGenerations[slot]=entry
    return S5PaladinSaveLoadRepair["Hook"..slot]
end

function S5PaladinSaveLoadRepair.InstallCallbacks()
    local g=S5PaladinGlobal
    local names=S5PaladinSaveLoadRepair.names
    local plans={}
    -- Preflight every base before replacing any global. Never fabricate a stock
    -- callback or reload whole Interface folders over mission-specific changes.
    for i=1,table.getn(names) do
        local name=names[i][1]
        local previous=_G[name]
        local old=g.hooks[name]
        local missing=type(previous)~="function"
        local owned=old and old.slot and g.hookGenerations and
            g.hookGenerations[old.slot]==old
        if owned and (missing or previous==old.wrapper or
                previous==S5PaladinSaveLoadRepair["Hook"..old.slot]) then
            if type(old.base)~="function" then return false,name end
            plans[i]={name=name,existing=old}
        else
            if missing or (old and previous==old.wrapper) then
                if not old or type(old.base)~="function" then return false,name end
                previous=old.base
            end
            plans[i]={name=name,base=previous,kind=names[i][2]}
        end
    end
    local needed=0
    for i=1,table.getn(plans) do
        if not plans[i].existing then needed=needed+1 end
    end
    if table.getn(g.hookGenerations or {})+needed>S5PaladinSaveLoadRepair.limit then
        return false,"generation-bank-full"
    end
    for i=1,table.getn(plans) do
        local plan=plans[i]
        local entry=plan.existing
        if entry then
            entry.wrapper=S5PaladinSaveLoadRepair["Hook"..entry.slot]
        else
            entry={base=plan.base}
            entry.wrapper=S5PaladinSaveLoadRepair.MakeHook(entry,plan.kind)
            g.hooks[plan.name]=entry
        end
        _G[plan.name]=entry.wrapper
    end
    return true
end

function S5PaladinSaveLoadRepair.Ready()
    local g=S5PaladinGlobal
    if not g.hookGenerations then return false end
    for i=1,table.getn(S5PaladinSaveLoadRepair.names) do
        local name=S5PaladinSaveLoadRepair.names[i][1]
        local entry=g.hooks[name]
        if not entry or not entry.slot or g.hookGenerations[entry.slot]~=entry or
                type(entry.wrapper)~="function" or _G[name]~=entry.wrapper then
            return false
        end
    end
    return true
end

function S5PaladinSaveLoadRepair.Ensure()
    local s=S5PaladinSaveLoadRepair
    if type(S5PaladinGlobal)~="table" or type(S5PaladinRecruit)~="table" or
            type(S5PaladinGlobal.hooks)~="table" then
        s.status="waiting-for-class"
        return false
    end
    S5PaladinGlobal.MakeHook=s.MakeHook
    S5PaladinRecruit.InstallCallbacks=s.InstallCallbacks
    -- The normal GUI update path performs five identity checks, allocates no
    -- callback plans and schedules no jobs. Rebind only after an actual change.
    if s.Ready() then s.status="callbacks-ready";return true end
    local ok,missing=s.InstallCallbacks()
    if not ok then s.status="missing-callback-"..missing;return false end
    s.repairCount=(s.repairCount or 0)+1
    s.status="callbacks-ready"
    return true
end

S5PaladinSaveLoadRepair.Ensure()
