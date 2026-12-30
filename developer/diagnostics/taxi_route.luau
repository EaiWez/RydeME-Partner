--!nonstrict
-- Opt-in only. Attach in the Developer test build after Pick.init, never ship.
-- Call tick each frame and stop on unload. Do not scan or clear other IDs.
local D={}
local create,delete="PATH::_SIMULATED_ROUTE_CREATE","PATH::_SIMULATED_ROUTE_DELETE"
local exists,loaded="PATH::_SIMULATED_ROUTE_EXISTS","PATH::SIMULATED_ROUTE_IS_LOADED"
function D.new(call,clock,log,session,developer)
    local owned,created,deleted,failed={},0,0,0
    local pending={}
    local once,probe,deadline=false,nil,0
    local function read(name,sig,...)
        local ok,v=call(name,sig,...)
        if ok then return v end
        return "unknown"
    end
    local function report(reason)
        local ids={}
        for id in owned do table.insert(ids,tostring(id)) end
        log(string.format("GPS session=%s t=%.3f created=%d deleted=%d failed=%d outstanding=[%s] waypoint=%s %s",
            tostring(session),clock(),created,deleted,failed,table.concat(ids,","),
            tostring(read("MAP::IS_WAYPOINT_ACTIVE","->b")),reason))
    end
    local function observe(name,sig,...)
        if name~=create and name~=delete then return call(name,sig,...) end
        local id=...
        if name==create then
            local ok,v=call(name,sig,...)
            if developer() then
                if ok and type(v)=="number" and v>=0 then
                    pending[v]=nil
                    owned[v]=true
                    created+=1
                else failed+=1 end
                report("create raw="..tostring(v).." ok="..tostring(ok))
            end
            return ok,v
        end
        local ok,v=call(name,sig,...)
        if owned[id] then
            local remains=read(exists,"i32->b",id)
            if ok and remains==false then deleted+=1 owned[id]=nil
            elseif ok then pending[id]=clock()+1 end
            report("delete id="..id.." call="..tostring(ok).." existsAfter="..tostring(remains))
        end
        return ok,v
    end
    local function stop()
        local id=probe
        probe=nil
        if id~=nil and owned[id] then observe(delete,"i32->",id) end
    end
    local function tick()
        -- GTA may finish deleting on a later tick. Never delete an ID twice.
        for id,untilTime in pending do
            if read(exists,"i32->b",id)==false then
                pending[id],owned[id]=nil,nil
                deleted+=1
                report("release confirmed id="..id)
            elseif clock()>=untilTime then
                pending[id]=nil
                report("release unconfirmed id="..id)
            end
        end
        if not probe then return end
        if not developer() then stop() return end
        local id=probe
        local ready=read(loaded,"i32->b",id)
        if ready==false and clock()<deadline then return end
        local present=read(exists,"i32->b",id)
        local eta=if ready==true and present==true then read("PATH::SIMULATED_ROUTE_GET_ETA","i32->f32",id) else "unknown"
        stop()
        report(string.format("probe id=%d exists=%s loaded=%s ETA_native=%s length_m=%s",
            id,tostring(present),tostring(ready),tostring(eta),if type(eta)=="number" and eta>0 then tostring(eta) else "unknown"))
    end
    local function start()
        if once or not developer() then return false end
        once=true
        report("probe VCIA North 5609 -> 5969 (rounded historical endpoint)")
        deadline=clock()+1
        local ok,id=observe(create,"v3,v3->i32",-2156.15,-621.37,1.92,-1666,-2362.6,3)
        if ok and type(id)=="number" and id>=0 then probe=id end
        return true
    end
    local function decision(reason)
        if developer() then report("checked offer "..tostring(reason)) end
    end
    return {start=start,tick=tick,stop=stop,observe=observe,decision=decision}
end
-- The existing ride planner logs Context.describe and Context retry. Preserve
-- those lines, including checked rejection reasons, alongside the ID ledger.
-- In a local diagnostic entry only, attach once after Pick.load_saved().
-- Start manually while parked in Developer, then call detach before unloading.
function D.attach()
    local P=require("rydeme/career/profiles")
    local Pick=require("rydeme/locations/pick")
    local U=require("rydeme/core/util")
    local d=D.new(U.call,vise.time.clock,U.log,Pick.session,P.dev)
    Pick.init(d.observe,function(line)
        U.log(line)
        if line:find("^C .-: none ") then d.decision(line) end
    end)
    function d.detach()
        d.stop()
        Pick.init(U.call,U.log)
    end
    return d
end
return D
