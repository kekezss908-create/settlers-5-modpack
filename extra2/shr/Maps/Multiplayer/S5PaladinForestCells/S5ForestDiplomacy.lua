local oldForestFulfill=S5ForestDiplomacyFulfill
S5ForestDiplomacy = S5ForestDiplomacy or {Spent={}, Offers={}, Commands={}, NextCommand=12000}

function S5ForestDiplomacy.Active(player)
    return type(player)=="number" and player>=1 and player<=6 and
        Logic.PlayerGetGameState(player)==1 and
        (S5ForestReinforcements.Human(player) or S5MartialWorld.IsBot(player))
end

function S5ForestDiplomacy.CanAct(actor,target,action)
    local d=S5ForestDiplomacy
    if actor==target or not d.Active(actor) or not d.Active(target) or
        not S5ForestReinforcements.Human(actor) then return false end
    local hostile=Logic.GetDiplomacyState(actor,target)==Diplomacy.Hostile or
        Logic.GetDiplomacyState(target,actor)==Diplomacy.Hostile
    if action=="war" then return not hostile end
    if action~="peace" or not hostile then return false end
    return not d.Spent[actor] or (d.Offers[target]==actor and not d.Spent[target])
end

function S5ForestDiplomacy.RefreshBot(bot, other)
    if not S5MartialWorld.IsBot(bot) then return end
    local state=S5ForestAI.players[bot]
    if state.DefendTargetID and Logic.EntityGetPlayer(state.DefendTargetID)==other then
        state.DefendUntil,state.DefendTown,state.DefendTargetID=nil,nil,nil
        state.DefendX,state.DefendY=nil,nil
    end
    local home=S5MartialWorld.HQ(bot)
    if not home then return end
    S5ForestPolicy.CommandArmy(bot,state,Logic.GetTime(),home)
    local wave=S5ForestReinforcements.State.Bots[bot]
    if wave then
        local roster={}
        for _,row in ipairs(wave.Roster) do
            if S5ForestReinforcements.Owned(row,bot) then table.insert(roster,row) end
        end
        wave.Roster=roster
        S5ForestReinforcements.Command(bot,wave,S5ForestReinforcements.Target(bot,home),false)
    end
end

function S5ForestDiplomacy.Apply(actor,target,action)
    local d=S5ForestDiplomacy
    if not d.CanAct(actor,target,action) then return false end
    local spent
    if action=="peace" then
        if S5ForestReinforcements.Human(target) then
            if d.Offers[target]~=actor or d.Spent[target] then
                d.Offers[actor]=target
                return true
            end
            spent=target
        else
            spent=actor
        end
    end
    local peace=action=="peace"
    local state=peace and Diplomacy.Friendly or Diplomacy.Hostile
    local share=peace and 1 or 0
    Logic.SetDiplomacyState(actor,target,state)
    Logic.SetDiplomacyState(target,actor,state)
    Logic.SetShareExplorationWithPlayerFlag(actor,target,share)
    Logic.SetShareExplorationWithPlayerFlag(target,actor,share)
    if spent then d.Spent[spent]=true;d.Offers[spent]=nil end
    if d.Offers[actor]==target then d.Offers[actor]=nil end
    if d.Offers[target]==actor then d.Offers[target]=nil end
    if action=="peace" then d.RefreshBot(actor,target);d.RefreshBot(target,actor) end
    return true
end

function S5ForestDiplomacy.CommandFor(actor,target,action)
    for id,row in pairs(S5ForestDiplomacy.Commands) do
        if row.Actor==actor and row.Target==target and row.Action==action then return id end
    end
end

function S5ForestDiplomacy.Register(actor,target,action)
    local d=S5ForestDiplomacy
    d.NextCommand=d.NextCommand+1
    d.Commands[d.NextCommand]={Actor=actor,Target=target,Action=action}
    local label=action=="peace" and "Мир" or "Объявить войну"
    Logic.AddTribute(actor,d.NextCommand,0,0,label.." — "..target,ResourceType.Gold,0)
end

function S5ForestDiplomacyFulfill(player,id)
    if S5CannonCancellation and id>=40000 and id<=65535 then
        return S5CannonCancellation.Fulfill(player,id)
    end
    if S5GlobalProduction and S5GlobalProduction.Commands[id] then
        return S5GlobalProduction.Fulfill(player,id)
    end
    if S5Veterans and S5Veterans.Commands[id] then
        return S5VeteransFulfill(player,id)
    end
    local d=S5ForestDiplomacy
    local row=d.Commands[id]
    if row then
        if row.Actor~=player or not d.CanAct(player,row.Target,row.Action) then return 0 end
        row.PaidBy=player
        return 1
    end
    if d.PreviousFulfill then return d.PreviousFulfill(player,id) end
    return 0
end

function S5ForestDiplomacyPaid()
    local d=S5ForestDiplomacy
    local id=Event.GetTributeUniqueID()
    local row=d.Commands[id]
    if row and row.PaidBy==row.Actor then
        d.Commands[id]=nil
        d.Apply(row.Actor,row.Target,row.Action)
        d.Register(row.Actor,row.Target,row.Action)
    end
    return false
end

function S5ForestDiplomacy.Install()
    local d=S5ForestDiplomacy
    if GameCallback_FulfillTribute~=S5ForestDiplomacyFulfill then
        local previous=GameCallback_FulfillTribute
        if S5VeteransFulfill and previous==S5VeteransFulfill then previous=S5VeteransPreviousFulfill end
        d.PreviousFulfill=previous
        GameCallback_FulfillTribute=S5ForestDiplomacyFulfill
    end
    local enabled=d.Trigger and Trigger.IsTriggerEnabled(d.Trigger)
    if enabled~=1 and enabled~=true then
        d.Trigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_TRIBUTE_PAID,"","S5ForestDiplomacyPaid",1)
    end
    for actor=1,6 do
        if d.Active(actor) and S5ForestReinforcements.Human(actor) then
            for target=1,6 do
                if actor~=target and d.Active(target) then
                    for _,action in ipairs({"peace","war"}) do
                        if not d.CommandFor(actor,target,action) then d.Register(actor,target,action) end
                    end
                end
            end
        end
    end
end

function S5ForestDiplomacy.Click(target,action)
    local player=GUI.GetPlayerID()
    if not S5ForestDiplomacy.CanAct(player,target,action) then return false end
    local id=S5ForestDiplomacy.CommandFor(player,target,action)
    if not id then return false end
    GUI.PayTribute(player,id)
    return true
end

function S5ForestDiplomacy.Update(widget,target,action)
    local player=GUI.GetPlayerID()
    local shown=target~=player and S5ForestDiplomacy.Active(target) and S5ForestReinforcements.Human(player)
    XGUIEng.ShowWidget(widget,shown and 1 or 0)
    if shown then XGUIEng.DisableButton(widget,S5ForestDiplomacy.CanAct(player,target,action) and 0 or 1) end
end

function S5ForestDiplomacy.Tooltip(target,action)
    local d=S5ForestDiplomacy
    local player=GUI.GetPlayerID()
    local label="Объявить войну"
    if action=="peace" then
        if d.Offers[target]==player and not d.Spent[target] then label="Принять мир"
        elseif d.Spent[player] then label="Бесплатный мир уже использован"
        elseif S5ForestReinforcements.Human(target) then label="Предложить бесплатный мир"
        else label="Заключить бесплатный мир" end
    end
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,"")
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,label)
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

if oldForestFulfill and GameCallback_FulfillTribute==oldForestFulfill then
    GameCallback_FulfillTribute=S5ForestDiplomacyFulfill
end
