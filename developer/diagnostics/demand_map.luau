-- Non-shipping VISE 1.2.0 diagnostic. No action on import.
-- Preflight the matched build outside Luau. One style lease per module.
local M={}
local name="rydeme_demand_probe_071"
local leased=false
local function invoke(fn,...)
    if type(fn)~="function" then return nil end
    local ok,v=pcall(fn,...)
    return if ok then v else nil
end
local function finite(v)
    return type(v)=="number" and math.abs(v)<math.huge
end
local function valid(v)
    return finite(v) and v~=0 and v%1==0
end

function M.new(bundle,build,ui,native,bridge)
    if bundle~="1.2.0" or build~="1.0.2.1" or not ui or not ui.capabilities
        or ui.capabilities.map_styles~="native" or not ui.map or not native or not bridge
        or invoke(native.available)~=true or invoke(bridge.available)~=true then return nil end
    local map=ui.map
    local generation=invoke(bridge.generation)
    if not finite(generation) or type(map.style)~="function" or type(map.remove_style)~="function"
        or type(native.call)~="function" then return nil end
    local function ready()
        return invoke(bridge.generation)==generation and invoke(bridge.available)==true
            and invoke(native.available)==true
    end
    local function supported(key)
        local addr=invoke(native.resolve,key)
        return addr~=nil and addr~=false and addr~=0
    end
    for _,key in {"MAP::GET_BLIP_COORDS","MAP::DOES_BLIP_EXIST","MAP::REMOVE_BLIP"} do
        if not supported(key) then return nil end
    end
    local id,style,point=nil,nil,nil
    local mismatch=false
    -- Existence alone can be false under another game script. Refuse to
    -- remove a moved/reused handle, even when it answers true for this script.
    local function state()
        if not ready() then return "bridge changed" end
        local ok,x,y,z=pcall(native.call,"MAP::GET_BLIP_COORDS","i32->v3",id)
        if not ok or not finite(x) or not finite(y) or not finite(z) then return "unknown" end
        local here=invoke(native.call,"MAP::DOES_BLIP_EXIST","i32->b",id)
        if x==0 and y==0 and z==0 then return if here==false then "gone" else "unknown" end
        if mismatch or math.abs(x-point.x)>0.1 or math.abs(y-point.y)>0.1 or math.abs(z-point.z)>0.1 then
            mismatch=true
            return "coordinate mismatch"
        end
        return if here==true then "owned" else "waiting for creator"
    end
    local function clear()
        if id then
            local status=state()
            if status=="owned" then
                -- Avoid a facade retry queue acting later on a recycled handle.
                local b=buffer.create(4)
                buffer.writei32(b,0,id)
                invoke(native.call,"MAP::REMOVE_BLIP","buf->",b)
                status=state()
            end
            if status~="gone" then return false,status end
            id,point,mismatch=nil,nil,false
        end
        if style then
            if not ready() or invoke(map.remove_style,name)~=true then return false,"style pending" end
            style,leased=nil,false
        end
        return true,"clear"
    end
    local function show(tip,mode,radius)
        if leased or not ready() or type(tip)~="table" or type(tip.point)~="table"
            or not finite(tip.rate) or tip.rate<1 or tip.rate>2 then return false,"invalid or busy" end
        local p=tip.point
        for _,axis in {"x","y","z"} do
            if not finite(p[axis]) then return false,"bad point" end
        end
        if p.x==0 and p.y==0 then return false,"origin" end
        local key
        if mode=="point" and radius==nil then key="MAP::BLIP_ADD_FOR_COORDS"
        elseif mode=="radius" and (radius==300 or radius==750) then key="MAP::BLIP_ADD_FOR_RADIUS"
        else return false,"invalid sample" end
        if not supported(key) then return false,"missing native" end
        local colour=if tip.rate>=1.5 then 0xE85540 elseif tip.rate>1 then 0xEBA937 else 0x478BC9
        local styleId=invoke(map.style,name,{parent=0x1857A152,sprite_color=colour,frame_color=colour})
        if not valid(styleId) or styleId<0 or styleId>0xFFFFFFFF then return false,"no style" end
        style,leased=styleId,true
        local handle
        if mode=="point" then
            handle=invoke(native.call,key,"u32,v3->i32",style,p.x,p.y,p.z)
        else
            handle=invoke(native.call,key,"u32,v3,f32,b->i32",style,p.x,p.y,p.z,radius,false)
        end
        if not valid(handle) or handle< -2147483648 or handle>2147483647 then
            clear()
            return false,"no handle"
        end
        id,point=handle,{x=p.x,y=p.y,z=p.z}
        local status=state()
        if status~="owned" then clear() return false,status end
        return true,string.format("id=%d rgb=%06X",id,colour)
    end
    return table.freeze({show=show,clear=clear})
end

-- Read-only SDK WeatherState out parameters. Unwritten outputs are invalid.
function M.weather(native)
    local key="MISC::GET_CURR_WEATHER_STATE"
    if not native or invoke(native.available)~=true or not invoke(native.resolve,key) then return nil end
    local a,b,t=buffer.create(4),buffer.create(4),buffer.create(4)
    for _,v in {a,b,t} do buffer.writeu32(v,0,0xFFFFFFFF) end
    if not pcall(native.call,key,"buf,buf,buf->",a,b,t) then return nil end
    local prev,nextHash,blend=buffer.readu32(a,0),buffer.readu32(b,0),buffer.readf32(t,0)
    if prev==0 or prev==0xFFFFFFFF or nextHash==0 or nextHash==0xFFFFFFFF
        or not finite(blend) or blend<0 or blend>1 then return nil end
    return string.format("prev=%08X next=%08X blend=%.3f",prev,nextHash,blend)
end
return table.freeze(M)
