-- A single user-requested move. No camera focus, player switch, freeze or altitude sweep.
local H=require("vise_helpers")
local U=require("rydeme/core/util")
local Travel={}
local pending

function Travel.active() return pending~=nil end

function Travel.cancel(reason)
    local p=pending
    pending=nil
    if p and p.scene then H.load_scene_stop() end
    if p and p.moved and reason~="Teleport verified" then return "Move unconfirmed - check position" end
    return reason or "Teleport cancelled"
end

local function number(n,limit)
    return type(n)=="number" and math.abs(n)<limit
end

function Travel.valid(q)
    return type(q)=="table" and number(q.x,20000) and number(q.y,20000)
        and number(q.z,3000) and number(q.heading,361) and q.heading>=0 and q.heading<=360
        and (q.groundZ==nil or (number(q.groundZ,3000) and math.abs(q.z-q.groundZ)<=1.6))
end

function Travel.parse(text)
    local a,b,c,d=text:match("^%s*([%d.+%-]+)%s*,%s*([%d.+%-]+)%s*,%s*([%d.+%-]+)%s*,%s*([%d.+%-]+)%s*$")
    if not a then return nil end
    local q={x=tonumber(a),y=tonumber(b),z=tonumber(c),heading=tonumber(d)}
    if Travel.valid(q) then return q end
end

local function ground(q)
    local out=buffer.create(4)
    local ok,hit=U.call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",
        q.x,q.y,(q.groundZ or q.z)+2.5,out,buffer.create(16))
    local z=buffer.readf32(out,0)
    return if ok and hit==true and number(z,3000) then z else nil
end

local function clearFlag(native)
    local ok,active=U.call(native,"->b")
    return ok and active==false
end

local function actor()
    local ped=H.player_ped()
    if not ped or not clearFlag("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS")
        or not clearFlag("PLAYER::IS_PLAYER_TELEPORT_ACTIVE") then return end
    local car=H.current_vehicle(ped)
    local known,inCar=U.call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,false,false,false)
    if not known or inCar~=(car~=nil) then return end
    if car then
        local ok,driver=U.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,-1)
        if not ok or driver~=ped then return end
    end
    local entity=car or ped
    local ok,dead=U.call("ENTITY::IS_ENTITY_DEAD","h->b",entity)
    if not ok or dead~=false or not U.exists(entity) then return end
    return entity,ped,U.model_of(entity)
end

local function permission()
    local ok,token,reason=pcall(vise.exports.call,"rydeme.coordinates.v1","travelGate")
    if not ok or type(token)~="string" then return nil,reason or "Partner travel gate unavailable" end
    return token
end

function Travel.start(q,footOnly)
    if pending then return Travel.cancel() end
    if not Travel.valid(q) then return "Invalid destination" end
    local token,why=permission()
    if not token then return why end
    local entity,ped,model=actor()
    if not entity or not model or U.speed(entity)>=0.5 then return "Stop on foot or in driver seat" end
    if footOnly and entity~=ped then return "Stand on foot for this point" end
    if not clearFlag("STREAMING::IS_LOAD_SCENE_ACTIVE") then return "Another scene is loading" end
    local origin=U.position(entity)
    local z=origin and ground(origin)
    if not z or origin.z-z< -0.2 or origin.z-z>2 then return "Start on solid ground" end
    -- Preserve the entity origin's height above the ground, including the Shuttle.
    pending={entity=entity,ped=ped,model=model,token=token,origin=origin,
        height=math.max(0,origin.z-z),q=table.clone(q),untilAt=vise.time.clock()+8}
    return "Checking destination"
end

local function vacant(p,z)
    local Peds=require("rydeme/passengers/peds")
    local q=p.q
    local r=if p.entity==p.ped then 1.3 else 4
    for kind=1,2 do
        local scan=Peds.scan(q.x,q.y,z,r,kind,if kind==2 then "MISC::_GET_VEHICLE_FROM_INDEXED_ITEM" else nil)
        if not scan or scan.err or scan.size~=#scan.handles then return false end
        for _,handle in scan.handles do
            if handle~=p.ped and handle~=p.entity then return false end
        end
    end
    return true
end

local function advance()
    local p=pending
    local now=vise.time.clock()
    if now<(p.nextAt or 0) then return end
    p.nextAt=now+0.1
    local token,reason=permission()
    if token~=p.token then return Travel.cancel(reason or "Partner changed") end
    local entity,ped,model=actor()
    if entity~=p.entity or ped~=p.ped or model~=p.model then return Travel.cancel("Driver or vehicle changed") end
    local at=U.position(entity)
    local q=p.q
    if p.moved then
        local ok,h=U.call("ENTITY::GET_ENTITY_HEADING","h->f32",entity)
        if at and U.distance(at,q)<1 and math.abs(at.z-p.landing)<0.8
            and ok and number(h,1000) and math.abs((h-q.heading+180)%360-180)<8 then
            return Travel.cancel("Teleport verified")
        end
        if now>=p.untilAt then return Travel.cancel("Move unconfirmed - check position") end
        return
    end
    if now>=p.untilAt then return Travel.cancel("Terrain timeout - no move") end
    if not at or U.speed(entity)>=0.5 or U.distance(at,p.origin)>0.6 or math.abs(at.z-p.origin.z)>0.5 then
        return Travel.cancel("Stay stationary")
    end
    if not U.call("STREAMING::REQUEST_COLLISION_AT_COORD","v3->",q.x,q.y,q.z) then
        return Travel.cancel("Collision request failed")
    end
    if not p.scene then
        if not clearFlag("STREAMING::IS_LOAD_SCENE_ACTIVE") or not H.load_scene_start_sphere(q.x,q.y,q.z,60,0) then
            return Travel.cancel("Scene unavailable")
        end
        p.scene=true
        return
    end
    if not H.is_load_scene_active() then
        p.scene=false
        return Travel.cancel("Scene interrupted")
    end
    if not H.is_load_scene_loaded() then return end
    local z=ground(q)
    if not z then p.z=nil return end
    if math.abs(z-(q.groundZ or q.z))>0.8 then return Travel.cancel("Wrong deck - no move") end
    if not p.z or math.abs(p.z-z)>0.1 then p.z=z return end
    if not vacant(p,z) then return Travel.cancel("Landing occupied or unknown") end
    p.landing=z+p.height+0.08
    if not H.teleport_entity(entity,q.x,q.y,p.landing,q.heading%360) then return Travel.cancel("Move failed") end
    p.moved=true
    p.untilAt=now+1.5
    return "Verifying position"
end

function Travel.tick()
    if not pending then return end
    local ok,message=pcall(advance)
    if ok then return message end
    vise.log("Coordinate Suite travel: "..tostring(message))
    return Travel.cancel("Travel error - check position")
end

return Travel
