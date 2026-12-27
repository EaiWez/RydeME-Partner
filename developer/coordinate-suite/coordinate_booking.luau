-- Optional Partner-side controller. Only the Suite owns persistent survey data.
local U=require("rydeme/core/util")
local P=require("rydeme/career/profiles")
local Stats=require("rydeme/storage/stats")
local Pick=require("rydeme/locations/pick")
local Vans=require("rydeme/vans/control")
local Cabs=require("rydeme/vehicles/cabs")
local Travel=require("coordinate_travel")
local Locations=require("coordinate_locations")
local B={}
local pending,active,serial=nil,nil,0
local last={active=false,reason="Ready",developer=true}

local function coord(p)
    if not Travel.valid(p) then return end
    return {x=p.x,y=p.y,z=p.groundZ or p.z}
end

-- Project only accepted primitive fields. Never pass storage objects into dispatch.
local function snapshot(r,requested)
    if type(r)~="table" or r.disabled or (r.schema~=1 and r.schema~=2)
        or (r.category~="Airport" and r.category~="Hotel") or type(r.name)~="string"
        or #r.name>144 or not r.name:find("%S") or r.name:find("[%c~]") then return end
    local stop=coord(r.stop)
    if not stop then return end
    local points=if r.schema==1 then {r.wait} else r.waitingPoints
    if type(points)~="table" or #points<1 or #points>64 then return end
    local seen,eligible={},{}
    local signature={tostring(r.schema),r.name,r.category}
    local function add(p)
        table.insert(signature,string.format("%.17g/%.17g/%.17g/%.17g/%.17g",p.x,p.y,p.z,p.groundZ or p.z,p.heading or 0))
    end
    add(r.stop)
    for i=1,#points do
        local raw=points[i]
        local q=coord(raw)
        if not q then return end
        local id=if r.schema==1 then "W1" else raw.id
        if type(id)~="string" or not id:match("^W[1-9]%d*$") or seen[id] then return end
        seen[id]=true
        table.insert(signature,id)
        add(raw)
        if (requested=="Random" or requested==id) and U.distance(stop,q)<=10 and math.abs(stop.z-q.z)<=2 then
            q.id=id
            table.insert(eligible,q)
        end
    end
    if #eligible==0 then return end
    stop.surveyName=r.name
    stop.name,stop.tag=r.name,if r.category=="Airport" then 1 else 2
    return {place=stop,points=eligible,signature=table.concat(signature,"\n")}
end

-- Saved keys are scoped to the Suite. DB slots always come from Partner;
-- neither a caller-provided eligibility flag nor a caller-provided XYZ is trusted.
local function endpoint(input,requested,localSlot)
    if type(input)~="table" or type(input.key)~="string" then return end
    local key=input.key
    local a=snapshot(input.record,requested)
    if not a then return end
    a.key=key
    if key:match("^survey_%d+$") then
        a.slot=localSlot
    else
        local row=Locations.get(key)
        if not row or not row.eligible then return end
        local canonical=snapshot(row,requested)
        if not canonical or canonical.signature~=a.signature then return end
        a=canonical
        a.slot,a.key=tonumber(key:sub(4)),key
    end
    local wait=table.remove(a.points,if localSlot==-1 then math.random(#a.points) else 1)
    a.place.wait,a.place.front,a.waitId=wait,wait,wait.id
    return a
end

local function currentCopy(a)
    local r
    if a.slot>0 then
        r=Locations.get(a.key)
        if not r or not r.eligible then return false end
    else
        r=vise.exports.call("rydeme.survey.read.v1",a.key)
    end
    local s=snapshot(r,a.waitId)
    return s and s.signature==a.signature
end

local function pair(data)
    local pickup,drop=data.pickup,data.drop
    -- Keep the original single-survey contract for an older panel during reload.
    local legacy=not pickup and not drop
    if legacy then
        if type(data.reverse)~="boolean" or type(data.record)~="table"
            or data.reference~=(if data.record.category=="Airport" then 6185 else 5585) then return end
        local key="db_"..data.reference
        local reference={key=key,record=Locations.get(key)}
        pickup=if data.reverse then reference else data
        drop=if data.reverse then data else reference
    end
    local src=endpoint(pickup,if legacy and data.reverse then "W1" else data.waitId,-1)
    local dst=endpoint(drop,if legacy and data.reverse then data.waitId else "Random",-2)
    if not src or not dst then return end
    if src.place.tag==dst.place.tag then return nil,"Choose one Airport and one Hotel" end
    if src.key==dst.key or Pick.distance(src.place,dst.place)==0 then return nil,"Choose two different stops" end
    return {pickup=src,drop=dst,legacy=legacy}
end

-- Passive samples only. An inferred door is the intended door, not proof of opening.
function B.observe(result,j,state)
    local party=j.party
    if not party then return end
    result.riders=result.riders or {}
    for i,r in party.members do
        local row=result.riders[i] or {id=i}
        result.riders[i]=row
        if r.seat~=nil and row.seat~=r.seat then
            row.seat=r.seat
            row.door=if r.seat==0 then 1 elseif Cabs.side_of_seat(r.cab,r.seat)=="left" then 2 else 3
        end
        if r.confirmed~=nil and not row.seconds and party.started then row.seconds=U.clock-party.started end
        if not row.seconds then
            if r.failed then row.failure=tostring(r.failed)
            elseif state=="lost" or state=="blocked" then
                row.failure=if r.routeBlocked then "Door route blocked"
                    elseif r.delayed then "Door approach delayed"
                    elseif r.entryTrace then "Entry unconfirmed after door approach"
                    elseif r.seat==nil then "No seat assigned" else "Seat unconfirmed"
            end
        end
    end
end

function B.status()
    if not P.dev() then return {developer=false,active=false,reason="Select Developer"} end
    return last
end

function B.busy() return active~=nil end

function B.request(data,cab,why)
    if not P.dev() then return B.status() end
    if active then return last end
    local function reject(msg)
        return {active=false,developer=true,reason=msg}
    end
    if why then return reject(why) end
    if not Vans.enabled() or not cab then return reject("Enable RydeVans only and park the Shuttle") end
    if type(data)~="table" or type(data.count)~="number" or data.count%1~=0
        or data.count<1 or data.count>5 then return reject("Choose 1 to 5 passengers") end
    local ok,a,reason=pcall(pair,data)
    if not ok or not a then return reject(reason or "Check endpoints and waiting point within 10 m") end
    local src,dst=a.pickup,a.drop
    a.cab,a.count=cab,data.count
    local focus=if a.legacy and data.reverse then dst else src
    local epoch,generation=P.epoch,Stats.generation()
    serial+=1
    local result={attempt=string.format("%s/%d",tostring(Pick.session),serial),
        developer=true,active=true,key=focus.key,waitId=focus.waitId,reverse=data.reverse,count=a.count,
        pickupKey=src.key,dropKey=dst.key,requestedWaitId=data.waitId,boarded=0,
        reference=data.reference,riders={},reason="Checking saved location"}
    function a.current()
        return Vans.enabled() and epoch==P.epoch and generation==Stats.generation()
    end
    function a.valid()
        if not a.current() or not Stats.current(generation) then return false end
        local read,match=pcall(function() return currentCopy(src) and currentCopy(dst) end)
        return read and match==true
    end
    -- Only Random may change anchor, and only before Party or any actor exists.
    function a.retryWalk()
        if #src.points==0 or not a.valid() then return end
        local q=table.remove(src.points,math.random(#src.points))
        U.log("Survey walk failed "..src.waitId..", trying "..q.id)
        src.waitId,result.waitId=q.id,q.id
        return q
    end
    function a.observe(j,state)
        B.observe(result,j,state)
        local boarded=0
        for _,r in result.riders do if r.seconds then boarded+=1 end end
        result.boarded=boarded
    end
    function a.finish(outcome,reason)
        if a.done then return end
        a.done=true
        result.active,result.outcome,result.reason=false,outcome,reason or outcome
        result.exited=a.exited
        active,pending=nil,nil
        U.log(string.format("Survey booking %s %s %s -> %s %s boarded=%d exited=%s %s",
            result.attempt,src.key,src.waitId,dst.key,outcome,result.boarded,tostring(result.exited),result.reason))
    end
    last,active,pending=result,a,a
    return last
end

-- Never call back into the Suite while servicing one of its own exports.
function B.tick(start,cab,why)
    local a=pending
    if not a then return end
    pending=nil
    if why or cab~=a.cab then a.finish("Failed",why or "Driver changed") return end
    Cabs.refreshLayout(cab)
    local ok,started=pcall(start,a)
    if not ok or not started then
        if not ok then U.log("Survey booking: "..tostring(started)) end
        a.finish("Failed","Check saved revision, driver and Shuttle seats")
        return
    end
    last.reason="One test booking / close menus"
end

function B.pending() return pending~=nil end
function B.stop(reason)
    if active then active.finish("Cancelled",reason) end
end
return B
