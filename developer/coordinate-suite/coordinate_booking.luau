-- Optional Partner-side controller. Only the Suite owns persistent survey data.
local U=require("rydeme/core/util")
local P=require("rydeme/career/profiles")
local Stats=require("rydeme/storage/stats")
local Pick=require("rydeme/locations/pick")
local Vans=require("rydeme/vans/control")
local Cabs=require("rydeme/vehicles/cabs")
local Travel=require("coordinate_travel")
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
    stop.name,stop.tag=r.name,if r.category=="Airport" then 1 else 2
    return {place=stop,points=eligible,signature=table.concat(signature,"\n")}
end

local function currentCopy(a)
    local r=vise.exports.call("rydeme.survey.read.v1",a.key)
    local s=snapshot(r,a.waitId)
    return s and s.signature==a.signature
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
    if type(data)~="table" or type(data.key)~="string" or not data.key:match("^survey_%d+$")
        or type(data.reverse)~="boolean" or type(data.count)~="number" or data.count%1~=0
        or data.count<1 or data.count>5 then return reject("Invalid booking request") end
    local ok,a=pcall(snapshot,data.record,data.waitId)
    if not ok or not a then return reject("Check saved stop and waiting point within 10 m") end
    if data.reference~=(if a.place.tag==1 then 6185 else 5585) then return reject("Invalid reference stop") end
    local wait=table.remove(a.points,math.random(#a.points))
    a.place.wait,a.place.front=wait,wait
    a.waitId,a.cab,a.key=wait.id,cab,data.key
    a.reverse,a.reference,a.count=data.reverse,data.reference,data.count
    local epoch,generation=P.epoch,Stats.generation()
    serial+=1
    local result={attempt=string.format("%s/%d",tostring(Pick.session),serial),
        developer=true,active=true,key=a.key,waitId=a.waitId,reverse=a.reverse,count=a.count,
        reference=a.reference,riders={},reason="Checking saved location"}
    function a.current()
        return Vans.enabled() and epoch==P.epoch and generation==Stats.generation()
    end
    function a.valid()
        if not a.current() or not Stats.current(generation) then return false end
        local read,match=pcall(currentCopy,a)
        return read and match==true
    end
    -- Only Random may change anchor, and only before Party or any actor exists.
    function a.retryWalk()
        if a.reverse or #a.points==0 or not a.valid() then return end
        local q=table.remove(a.points,math.random(#a.points))
        U.log("Survey walk failed "..a.waitId..", trying "..q.id)
        a.waitId,result.waitId=q.id,q.id
        return q
    end
    function a.observe(j,state)
        B.observe(result,j,state)
    end
    function a.finish(outcome,reason)
        if a.done then return end
        a.done=true
        result.active,result.outcome,result.reason=false,outcome,reason or outcome
        active,pending=nil,nil
        U.log(string.format("Survey booking %s %s %s %s %s",result.attempt,a.key,a.waitId,outcome,result.reason))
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
