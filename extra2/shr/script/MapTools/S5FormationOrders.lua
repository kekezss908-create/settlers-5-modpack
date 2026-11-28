-- Use the stock attack-move command for every actor and map the group's
-- requested endpoints onto the same three-deep layout as manual selection.
S5FormationOrders=S5FormationOrders or {}

function S5FormationOrders.Plan(units,x,y)
    local destinations={}
    local count=table.getn(units)
    if count<2 or type(S5NativeFrontageWalkable)~="function" then return destinations end
    local sx,sy=0,0
    for _,id in ipairs(units) do
        local px,py=Logic.GetEntityPosition(id)
        sx=sx+px
        sy=sy+py
    end
    local dx,dy=x-sx/count,y-sy/count
    local length=math.sqrt(dx*dx+dy*dy)
    if length<500 then return destinations end
    dx,dy=dx/length,dy/length

    local depth=count>3 and 3 or 1
    local largest=math.ceil(count/depth)
    local spacing=math.min(500,4200/largest)
    local worldX,worldY=Logic.WorldGetSize()
    local standOff=S5NativeFrontageWalkable(x,y) and 0 or 600
    for i,id in ipairs(units) do
        local index=i-1
        local row=math.mod(index,depth)
        local column=math.floor(index/depth)
        local width=math.floor((count-1-row)/depth)+1
        local across=(column-(width-1)/2)*spacing
        local back=row*400+standOff
        local px=math.floor(x-dx*back-dy*across+0.5)
        local py=math.floor(y-dy*back+dx*across+0.5)
        if px>0 and py>0 and px<worldX and py<worldY and S5NativeFrontageWalkable(px,py) then
            destinations[id]={X=px,Y=py}
        end
    end
    return destinations
end

function S5FormationOrders.AttackMove(id,slots,x,y)
    local slot=slots[id]
    Logic.GroupAttackMove(id,slot and slot.X or x,slot and slot.Y or y,-1)
end
