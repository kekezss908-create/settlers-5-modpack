S5CannonCancellation=S5CannonCancellation or {
    Orders={}, Commands={}, Retired={}, LastCancelled={}, NextID=40000,
}
local cancellation=S5CannonCancellation

local function ownFoundry(id,player)
    if type(id)~="number" or id<=0 or not player or player<1 or player>8
        or Logic.EntityGetPlayer(id)~=player then return false end
    local dead=Logic.IsEntityDestroyed(id)
    if dead~=0 and dead~=false then return false end
    local kind=Logic.GetEntityType(id)
    return (kind==Entities.PB_Foundry1 or kind==Entities.PB_Foundry2)
        and Logic.IsConstructionComplete(id)==1
end

local function cannonType(kind)
    return kind==Entities.PV_Cannon1 or kind==Entities.PV_Cannon2
        or kind==Entities.PV_Cannon3 or kind==Entities.PV_Cannon4
end

local function retire(building,order)
    if not order.Pending then cancellation.Retired[order.ID]=order.Owner end
    cancellation.Commands[order.ID]=nil
    cancellation.Orders[building]=nil
end

function S5CannonCancellationOnOrdered(building,kind)
    if not cancellation.Enabled or not cannonType(kind) then return end
    local player=Logic.EntityGetPlayer(building)
    if not ownFoundry(building,player) then return end
    local previous=cancellation.Orders[building]
    if previous then retire(building,previous) end
    local id=cancellation.NextID
    if id>65535 then return end
    cancellation.NextID=id+1
    Logic.AddTribute(player,id,0,0,"",ResourceType.Gold,0)
    cancellation.Orders[building]={Owner=player,Kind=kind,ID=id}
    cancellation.Commands[id]=building
end

function cancellation.Offer(building,player)
    if not cancellation.Enabled or not ownFoundry(building,player) then return end
    return cancellation.Orders[building]
end

function cancellation.Request()
    local player=GUI.GetPlayerID()
    local order=cancellation.Offer(GUI.GetSelectedEntity(),player)
    if not order or order.Pending or order.Approved then return false end
    GUI.PayTribute(player,order.ID)
    return true
end

function cancellation.Fulfill(player,id)
    local building=cancellation.Commands[id]
    local order=building and cancellation.Offer(building,player)
    if not order or order.ID~=id or order.Owner~=player or order.Pending or order.Approved then return 0 end
    order.Approved=true
    return 1
end

function S5CannonCancellationOnTributePaid()
    local id=Event.GetTributeUniqueID()
    local building=cancellation.Commands[id]
    local order=building and cancellation.Orders[building]
    if order and order.ID==id and order.Approved and not order.Pending then
        order.Approved=nil
        order.Pending=true
        cancellation.Commands[id]=nil
        if ownFoundry(building,order.Owner) then
            cancellation.LastCancelled[building]={Owner=order.Owner,Kind=order.Kind,ID=id}
        end
    end
    return false
end

function S5CannonCancellationShouldVeto(building,kind,player)
    local order=cancellation.Offer(building,player)
    return order and order.Pending==true and order.Owner==player and order.Kind==kind or false
end

function S5CannonCancellationOnTerminal(building,kind)
    local order=cancellation.Orders[building]
    if order and order.Kind==kind then
        if order.Pending and S5Veterans and S5Veterans.Foundries then
            local veteranOrder=S5Veterans.Foundries[building]
            if veteranOrder and veteranOrder.Player==order.Owner and veteranOrder.Type==kind then
                S5Veterans.Foundries[building]=nil
            end
        end
        retire(building,order)
    end
end

function S5CannonCancellationCleanup()
    for building,order in pairs(cancellation.Orders) do
        if not ownFoundry(building,order.Owner) then retire(building,order) end
    end
    for building,accepted in pairs(cancellation.LastCancelled) do
        if not ownFoundry(building,accepted.Owner) then cancellation.LastCancelled[building]=nil end
    end
    local ids={}
    for id in pairs(cancellation.Retired) do table.insert(ids,id) end
    table.sort(ids)
    for _,id in ipairs(ids) do
        Logic.RemoveTribute(cancellation.Retired[id],id)
        cancellation.Retired[id]=nil
    end
    return false
end

function cancellation.Install()
    if not S5VeteranNativeHireStatus or S5VeteranNativeHireStatus()~="installed"
        or not S5NativeCannonCancellationBridge or not S5NativeCannonCancellationBridge() then
        cancellation.Enabled=false
        return false
    end
    local payment=cancellation.PaymentTrigger and Trigger.IsTriggerEnabled(cancellation.PaymentTrigger)
    if payment~=1 and payment~=true then
        cancellation.PaymentTrigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_TRIBUTE_PAID,"",
            "S5CannonCancellationOnTributePaid",1)
    end
    local cleanup=cancellation.CleanupTrigger and Trigger.IsTriggerEnabled(cancellation.CleanupTrigger)
    if cleanup~=1 and cleanup~=true then
        cancellation.CleanupTrigger=Trigger.RequestTrigger(Events.LOGIC_EVENT_EVERY_SECOND,"",
            "S5CannonCancellationCleanup",1)
    end
    cancellation.Enabled=true
    return true
end


S5CannonCancellationUI={Seen={}}
local ui=S5CannonCancellationUI
local button="S5CancelCannon"

function ui.Request()
    if S5CannonCancellation then S5CannonCancellation.Request() end
end

function ui.Refresh()
    local cancellation=S5CannonCancellation
    local widget=XGUIEng.GetWidgetID(button)
    if not widget or widget<=0 then return end
    local player,building=GUI.GetPlayerID(),GUI.GetSelectedEntity()
    local order=cancellation and cancellation.Offer(building,player)
    XGUIEng.ShowWidget(widget,order and 1 or 0)
    if order then
        if XGUIEng.IsWidgetShown("CannonInProgress")~=1 then
            XGUIEng.ShowWidget("CannonInProgress",1)
        end
        ui.ProgressFor=building
        XGUIEng.DisableButton(widget,order.Pending and 1 or 0)
    elseif ui.ProgressFor then
        if ui.ProgressFor==building and Logic.GetCannonProgress(building)==100 then
            XGUIEng.ShowWidget("CannonInProgress",0)
        end
        ui.ProgressFor=nil
    end
end

function ui.Tooltip()
    local cancellation=S5CannonCancellation
    local order=cancellation and cancellation.Offer(GUI.GetSelectedEntity(),GUI.GetPlayerID())
    if not order then return end
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomCosts,"")
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomText,
        order.Pending and "Отмена производства пушки" or "Отменить производство пушки")
    XGUIEng.SetText(gvGUI_WidgetID.TooltipBottomShortCut,"")
end

function ui.Disarm()
    local cancellation=S5CannonCancellation
    local repeatHire=S5RepeatRecruitment
    local repeatGame=S5RepeatRecruitmentGame
    if not cancellation or not repeatHire or not repeatGame then return end
    local player=GUI.GetPlayerID()
    for building,order in pairs(cancellation.LastCancelled) do
        if order.Owner==player and ui.Seen[building]~=order.ID then
            local index
            for i=1,4 do
                if order.Kind==Entities["PV_Cannon"..i] then index=i; break end
            end
            if index then
                local key="cannon"..index
                if repeatHire.Active(building,key) then repeatHire.Toggle(repeatGame,player,building,key) end
            end
            ui.Seen[building]=order.ID
        end
    end
end
