--!nonstrict
-- Native overlay only. Never adopt a handle from GPS, the ride or another mod.
local D=require("rydeme/dispatch/demand")
local Drops=require("rydeme/locations/drops")
local C=require("rydeme/core/config").demand
-- Each layer owns its own handles, style leases, retry state and category.
local function newLayer(taxi)
local M={}
local owned,styles={},{}
local row=nil
local ROW=if taxi then "rydeme_stands" else "rydeme_demand"
local ROW_ICON=if taxi then "rydeme/media/icons/rydeme_taxi.png" else "rydeme/media/icons/rydeme_demand.png"
local ICONS={
    Hub="rydeme/media/icons/rydeme_hub.png",
    Office="rydeme/media/icons/rydeme_office.png",
    Taxi="rydeme/media/icons/rydeme_taxi.png",
    Airport="rydeme/media/icons/rydeme_airport.png",
    Business="rydeme/media/icons/rydeme_business.png",
    General="rydeme/media/icons/rydeme_general.png",
    Hotel="rydeme/media/icons/rydeme_hotel.png",
    Leisure="rydeme/media/icons/rydeme_leisure.png",
    Residential="rydeme/media/icons/rydeme_residential.png",
    Shopping="rydeme/media/icons/rydeme_shopping.png",
    Transport="rydeme/media/icons/rydeme_transport.png",
    Nightlife="rydeme/media/icons/rydeme_nightlife.png",
}
local epoch,generation,map=nil,nil,nil
local due,retry,attempts=0,0,0
local blocked,failed=false,false
local function call(fn,...)
    local ok,value=pcall(fn,...)
    return if ok then value else nil
end
local function warnOnce(reason)
    if not failed then vise.log("["..ROW.."] "..reason) end
    failed=true
end
local function ready()
    local bridge=vise.gameui
    return bridge and call(bridge.available)==true and call(bridge.generation)==generation
        and call(vise.native.available)==true
end
local function valid(hash)
    return type(hash)=="number" and hash>0 and hash<=0xFFFFFFFF and hash%1==0
end
local function init()
    local bridge=vise.gameui
    local ui=call(require,"game_ui")
    if not bridge or type(ui)~="table" or type(ui.map)~="table"
        or type(ui.capabilities)~="table" or ui.capabilities.map_styles~="native"
        or ui.capabilities.map_rows~="native" or ui.capabilities.map_sprites~="native"
        or ui.capabilities.text_keys~="native" then return false end
    local gen=call(bridge.generation)
    if type(gen)~="number" then return false end
    for _,n in {"GET_BLIP_COORDS","DOES_BLIP_EXIST","REMOVE_BLIP",if taxi then "BLIP_ADD_FOR_COORDS" else "BLIP_ADD_FOR_RADIUS","_BLIP_SET_TEXT_BY_HASH"} do
        if not call(vise.native.resolve,"MAP::"..n) then return false end
    end
    generation,map=gen,ui.map
    return ready()
end
local function status(item)
    local ok,x,y,z=pcall(vise.native.call,"MAP::GET_BLIP_COORDS","i32->v3",item.id)
    if not ok or type(x)~="number" or type(y)~="number" or type(z)~="number" then return "unknown" end
    local exists=call(vise.native.call,"MAP::DOES_BLIP_EXIST","i32->b",item.id)
    if x==0 and y==0 and z==0 then return if exists==false then "gone" else "unknown" end
    local p=item.point
    if not (math.abs(x-p.x)<=.1 and math.abs(y-p.y)<=.1 and math.abs(z-p.z)<=.1) then
        item.moved=true
    end
    if item.moved then return "foreign" end
    return if exists==true then "ours" else "unknown"
end
local function remove(item)
    local state=if item.gone then "gone" else status(item)
    if state=="ours" then
        local b=buffer.create(4)
        buffer.writei32(b,0,item.id)
        call(vise.native.call,"MAP::REMOVE_BLIP","buf->",b)
        state=status(item)
    end
    if state~="gone" then return false end
    item.gone=true
    return not item.key or call(vise.gameui.text_key_release,item.key)==true
end
-- Use only the catalog district, never the venue, long name or coordinates.
-- VISE has no utf8 library. Drop an unsafe prefix rather than split a glyph.
local function label(point)
    if taxi then return point.label end
    local suffix=point.zone.." | "..(if point.level=="Pickup" then "Pickup area" else point.level.." demand")
    local row=require("rydeme/dispatch/context").resolve(point.slot)
    local area=row and Drops.area_label(row[9] or 0) or 0
    local district=if area~=0 then require("rydeme/ui/text").words_of(area) else nil
    if not district or district=="" or district:find("[|~%c]") or #district+#suffix+3>64 then return suffix end
    return district.." | "..suffix
end
local function add(point)
    local icon=ICONS[point.zone]
    if not icon then return false end
    if not row then
        local id=call(map.row,ROW,{label=if taxi then "Taxi Stands" else "RydeME Demand",image=ROW_ICON})
        if not valid(id) then return false end
        row=id
    end
    local colour=point.colour
    local name=string.format("rydeme_%s_%06X",point.zone,colour)
    local style=styles[name]
    if not style then
        local sprite=call(map.sprite,name,{image=icon,shape="rounded",fit="inside",rim=10,rim_color=colour})
        if not valid(sprite) then return false end
        style={}
        styles[name]=style
        -- No stock parent or tint. Category-only filtering uses our own
        -- style hash and the baked rim leaves the original logo intact.
        local id=call(map.style,name,{category=row,sprite=sprite,frame_color=colour})
        if not valid(id) then return false end
        style.id=id
    end
    local id=if taxi then call(vise.native.call,"MAP::BLIP_ADD_FOR_COORDS","u32,v3->i32",
        style.id,point.x,point.y,point.z)
        else call(vise.native.call,"MAP::BLIP_ADD_FOR_RADIUS","u32,v3,f32,b->i32",
        style.id,point.x,point.y,point.z,point.radius,false)
    if type(id)~="number" or id==0 or id%1~=0 or id< -2147483648 or id>2147483647 then return false end
    local item={id=id,point=point,style=name}
    owned[point.slot]=item
    if status(item)~="ours" then return false end
    local key=call(vise.gameui.text_key,label(point))
    if not valid(key) then return false end
    item.key=key
    local ok,result=pcall(vise.native.call,"MAP::_BLIP_SET_TEXT_BY_HASH","i32,u32->",id,key)
    return ok and result~=false
end
local function trimStyles()
    local used={}
    for _,item in owned do used[item.style]=true end
    for name,style in styles do
        if used[name] then continue end
        if style.id and call(map.remove_style,name)==true then style.id=nil end
        if not style.id and call(map.remove_sprite,name)==true then styles[name]=nil end
        if styles[name] then return false end
    end
    return true
end
local function release()
    if next(owned) or next(styles) or row then
        if not ready() then return false end
        for slot,item in owned do if remove(item) then owned[slot]=nil end end
        if next(owned) then return false end
        trimStyles()
        if not next(styles) and row and call(map.remove_row,ROW)==true then row=nil end
    end
    return not next(styles) and not row
end
function M.stop(reason)
    epoch,due=nil,0
    if not blocked then attempts,retry=0,0 end
    if reason=="shutdown" then return end -- VISE has no native context at process shutdown.
    blocked=not release()
    if blocked then warnOnce("cleanup pending") end
end
function M.forget()
    -- A save load invalidates every former handle. Never remove a recycled ID.
    for _,item in owned do item.gone=true end
    M.stop()
end
function M.tick(now,enabled,driver,hubOnly)
    if blocked then
        if attempts>=120 or now<retry then return end
        attempts+=1
        retry=now+.1
        blocked=not release()
        if blocked then return end
        attempts=0
    end
    if not enabled or (not taxi and not C.dynamic) or (epoch and epoch~=driver) then
        if epoch then M.stop() end
        failed=false
        return
    end
    if taxi and M.hubOnly~=hubOnly then
        M.hubOnly=hubOnly
        due=0
    end
    if failed or now<due then return end
    due=now+C.refresh
    if not epoch then
        if not init() then warnOnce("native styles unavailable") return end
        epoch=driver
    end
    if not ready() then M.stop() warnOnce("bridge changed") return end
    local desired
    if taxi then
        desired=if hubOnly then {} else require("rydeme/dispatch/curb").standPoints()
        local context=require("rydeme/dispatch/context")
        table.insert(desired,context.taxiHub)
        table.insert(desired,context.gellhornHub)
        table.insert(desired,context.rentalOffice)
    else
        desired=D.displayZones(D.current())
    end
    if #desired==0 then
        blocked=not release()
        return
    end
    local wanted={}
    for _,p in desired do wanted[p.slot]=p end
    for slot,item in owned do
        local p=wanted[slot]
        if not p or p.zone~=item.point.zone or p.colour~=item.point.colour or p.radius~=item.point.radius then
            if not remove(item) then M.stop() warnOnce("zone replacement deferred") return end
            owned[slot]=nil
        else
            local state=status(item)
            if taxi and slot==-1 and state=="ours" and not item.verified then
                item.verified=true
                vise.log(string.format("[rydeme_stands] hub verified %.3f %.3f %.2f / %d markers",p.x,p.y,p.z,#desired))
            end
            if state=="gone" then
                item.gone=true
                if not remove(item) then M.stop() warnOnce("text release pending") return end
                owned[slot]=nil
            elseif state=="foreign" then
                M.stop() warnOnce("marker ownership changed") return
            end
        end
    end
    if not trimStyles() then M.stop() warnOnce("style release pending") return end
    for _,p in desired do
        if not owned[p.slot] and not add(p) then
            M.stop() warnOnce("marker unavailable") return
        end
    end
end
function M.contains(slot)
    return not blocked and owned[slot]~=nil and not owned[slot].gone
end
return M
end
local demand=newLayer(false)
demand.stands=newLayer(true)
return demand
