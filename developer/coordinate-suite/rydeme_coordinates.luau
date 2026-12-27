-- Optional VISE script. All persistent writes belong to this script's staging file.
local Bridge=require("menu_bridge")
local UI=require("ui_kit")
local H=require("vise_helpers")
local U=require("rydeme/core/util")
local Travel=require("coordinate_travel")
local bridge=Bridge.new()
local title="RydeME Coordinate Suite"
local page=bridge:add_menu("rydeme_coordinates",title,"F2 opens the suite. Search with Ctrl+F or /. Nearby shows names for up to four stops within 200 m.")
local menu={cursor=1,blur=false}
local categories={"Other","Airport","Hotel","Nightlife","Business","Shopping","Residential","Transport","Leisure"}
local purposes={"Standard","Airport transfer","Hospitality","Nightlife","Business","Shopping","Residential commute","Transport connection","Leisure"}
local enabled,hud,dirty=false,false,false
local survey,category,status
local editing,confirmUntil,confirmation,editKey,original
local popup,removed
local history={}
local booking={active=false,count=5,ids={"Random"},labels={"Select pickup"},index=1,eligible=0}
local browser={}
local logbook={recent={},draft={}}
local waitChoice,run=0,nil
local markers=true
local section="home"
local function go(name,index)
    popup=nil
    section,menu.cursor=name,index or 1
    confirmation,confirmUntil=nil,nil
end
local function confirmed(id)
    local now=vise.time.clock()
    if confirmation==id and now<=confirmUntil then
        confirmation,confirmUntil=nil,nil
        return true
    end
    confirmation,confirmUntil=id,now+4
    status="Select again to confirm"
    return false
end
local travelStatus="Ready"
local function blank(message)
    editKey,original=nil,nil
    logbook.source=nil
    table.clear(logbook.draft)
    table.clear(history)
    waitChoice,run=0,nil
    survey={schema=2,waitingPoints={},waitSerial=0,name="",count=1,tests={spawn="untested",board="untested"}}
    category,status=1,message
end
blank("Disabled")

local function sample()
    local ped=H.player_ped()
    if not ped then return end
    local cab=H.current_vehicle(ped)
    local ent=cab or ped
    local q=U.position(ent)
    local ok,h=U.call("ENTITY::GET_ENTITY_HEADING","h->f32",ent)
    if not q or not ok then return end
    for _,v in {q.x or false,q.y or false,q.z or false,h or false} do
        if type(v)~="number" or not (math.abs(v)<100000) then return end
    end
    q.heading=h%360
    return q,cab,ped
end

local function invalidate()
    survey.tests={spawn="untested",board="untested"}
end

-- A legacy wait is also the first point of a multi-point survey.
local function waiting(r)
    if type(r.waitingPoints)=="table" and #r.waitingPoints>0 then return r.waitingPoints end
    if not r.wait then return {} end
    local q=table.clone(r.wait)
    q.id="W1"
    return {q}
end

-- One key per result keeps even a five-rider report below VISE's per-value
-- node limit. Never evict a survey to make room for test history.
local capacity=24
local function reportKey(seq)
    return string.format("testRun_%02d",(seq-1)%capacity+1)
end
for i=1,capacity do
    local a=vise.storage.get(reportKey(i))
    if type(a)=="table" and type(a.seq)=="number" and type(a.key)=="string"
        and type(a.waitId)=="string" and type(a.outcome)=="string" then
        table.insert(logbook.recent,a)
    end
end
table.sort(logbook.recent,function(a,b) return a.seq>b.seq end)

local function riderResults(riders)
    if type(riders)~="table" then return end
    local result={}
    for _,r in ipairs(riders) do
        if type(r)~="table" or #result>=5 then break end
        table.insert(result,{id=r.id,seat=r.seat,door=r.door,seconds=r.seconds,
            failure=if r.failure then tostring(r.failure):sub(1,100) else nil})
    end
    if #result>0 then return result end
end

function logbook.add(a,key)
    if not key then
        table.insert(logbook.draft,a)
        if #logbook.draft>capacity then table.remove(logbook.draft,1) end
        return
    end
    local list=logbook.recent
    if a.attempt then
        for _,other in list do if other.attempt==a.attempt then return end end
    end
    a.key=key
    a.seq=if list[1] then list[1].seq+1 else 1
    local k=reportKey(a.seq)
    local ok,written=pcall(vise.storage.set,k,a)
    local read=ok and written and vise.storage.get(k)
    if not read or read.seq~=a.seq then
        logbook.warning="History unsaved / memory only"
        logbook.warnUntil=vise.time.clock()+5
        vise.log(logbook.warning)
    end
    table.insert(list,1,a)
    if #list>capacity then table.remove(list) end
end

function logbook.direct(r,fallback)
    local a=run.attempt
    if run.logged==a then return end
    local outcome=if fallback then "Fallback" elseif r.board=="passed" then "Seated"
        elseif r.reason=="Cleared" then "Dismissed" elseif r.spawn=="blocked" then "Blocked"
        elseif r.reason=="Test timed out" then "Timeout" else "Failed"
    logbook.add({waitId=a.id,mode=run.mode,category=categories[category],count=a.count,
        stop=survey.stop,point=run.point,lead=r.lead,walk=r.walk,spawn=r.spawn,board=r.board,
        spawned=r.spawned,seated=r.seated,outcome=outcome,reason=r.reason,riders=riderResults(r.riders)},
        logbook.source)
    run.logged=a
end

local function editWait(action,index,q)
    local points=survey.waitingPoints
    if action=="undo" then
        if not history.wait then return end
        survey.waitingPoints=history.wait
        history.wait=nil
        status="Waiting points restored"
    else
        if q then
            for i,other in points do
                if index~=i and U.distance(q,other)<0.5 and math.abs(q.z-other.z)<1 then
                    status="Already captured as "..other.id
                    return
                end
            end
        end
        history.wait=table.clone(points)
        if action=="remove" then
            status="Removed "..points[index].id
            table.remove(points,index)
        elseif index then
            q.id=points[index].id
            points[index]=q
            status="Updated "..q.id
        else
            survey.waitSerial+=1
            q.id="W"..survey.waitSerial
            table.insert(points,q)
            status="Added "..q.id.." / "..#points.." total"
        end
    end
    survey.wait=survey.waitingPoints[1]
    waitChoice=0
    invalidate()
end

local function capture(key,index)
    local prior={point=survey[key],roadNode=survey.roadNode}
    local q,cab,ped=sample()
    if not q then status="Position unavailable" return end
    if key=="stop" then
        if not cab then status="Park in the driver seat" return end
        local ok,driver=U.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",cab,-1)
        if not ok or driver~=ped or U.speed(cab)>=0.5 then status="Park in the driver seat" return end
        local read,node=pcall(vise.exports.call,"rydeme.coordinates.v1","road",q)
        survey.roadNode=if read and node then node else false
    elseif cab then status="Capture on foot" return end
    -- The entity origin can be about a metre above the walk surface.
    -- Preserve the measurement, and record only a nearby ground readback.
    local height=buffer.create(4)
    local ok,hit=U.call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",
        q.x,q.y,q.z+2.5,height,buffer.create(16))
    if ok and hit==true then
        local z=buffer.readf32(height,0)
        if z<=q.z+0.2 and z>=q.z-1.6 then q.groundZ=z end
    end
    if key=="wait" then editWait("capture",index,q) return end
    if key~="entrance" then invalidate() end
    history[key]=prior
    survey[key]=q
    status=if key=="stop" and not survey.roadNode then "Captured - no road node" else "Captured"
    if key=="stop" then browser.warn(q) end
end

local function nearStop(q,stop,bookingTest)
    local z=if bookingTest then stop.groundZ or stop.z else stop.z
    return Travel.valid(q) and U.distance(q,stop)<=10 and math.abs((q.groundZ or q.z)-z)<=2
end

-- Choose one anchor per group. Only a failed pre-spawn walk check may
-- consume another candidate. The host still owns all placement and boarding.
local function beginTest()
    local pool={}
    for i,q in survey.waitingPoints do
        if waitChoice~=0 and waitChoice~=i then continue end
        if not nearStop(q,survey.stop) then continue end
        table.insert(pool,q)
    end
    if #pool==0 then status="Need a point within 10 m on this level" return false end
    for i=#pool,2,-1 do
        local j=math.random(i)
        pool[i],pool[j]=pool[j],pool[i]
    end
    run={pool=pool,attempts={},mode=if waitChoice==0 then "random" else "fixed"}
    return true
end

local function test(cmd)
    if cmd=="spawn" and not beginTest() then return end
    if not run then return end
    local function send(action)
        if action=="spawn" then
            run.point=table.remove(run.pool)
            run.attempt={id=run.point.id,x=run.point.x,y=run.point.y,z=run.point.z,count=survey.count}
            table.insert(run.attempts,run.attempt)
        end
        local ok,r=pcall(vise.exports.call,"rydeme.coordinates.v1",action,
            {stop=survey.stop,wait=run.point,count=survey.count,purpose=purposes[category]})
        if not ok or type(r)~="table" then return nil end
        local a=run.attempt
        a.spawn,a.board,a.reason,a.lead=r.spawn,r.board,r.reason,r.lead
        a.spawned,a.seated=r.spawned,r.seated
        return r
    end
    if cmd=="board" then run.board=true end
    local value=send(cmd)
    if value and (cmd=="status" or cmd=="board") and not value.active
        and value.reason=="No local walk to waiting point" and value.spawned==0 and #run.pool>0 then
        logbook.direct(value,true)
        value=send("spawn")
        if value and value.active and run.board then value=send("board") end
    end
    if not value then
        local t=survey.tests
        t.active=false
        if t.spawn=="running" then t.spawn="incomplete" end
        if t.board=="running" then t.board="incomplete" end
        t.reason="Partner hook unavailable"
        logbook.direct(t,false)
        status=t.reason
        return
    end
    -- Tag the result with the category used at spawn, even if the draft is renamed later.
    local tested=if cmd=="spawn" then categories[category] else survey.tests.testedCategory
    survey.tests=table.clone(value)
    survey.tests.testedCategory=tested
    survey.tests.waitMode,survey.tests.waitId=run.mode,run.point.id
    survey.tests.attempts=run.attempts
    if value.active==false then logbook.direct(value,false) end
    status=value.reason or (if value.board=="passed" then "Boarding passed"
        elseif value.board=="running" then "Seated "..value.seated.." / "..survey.count
        elseif value.spawn=="passed" then "Spawn passed"
        else "Spawned "..value.spawned.." / "..survey.count)
    status..=" / "..run.point.id
end

local function clear()
    if survey.tests.active then test("clear") end
end

local function matches(a,b)
    if a==b then return true end
    if type(a)=="number" and type(b)=="number" then return math.abs(a-b)<0.00001 end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in a do if not matches(v,b[k]) then return false end end
    for k in b do if a[k]==nil then return false end end
    return true
end

local function persist()
    local last=tonumber(vise.storage.get("lastSurveyId")) or 0
    for _,key in vise.storage.keys() do
        last=math.max(last,tonumber(key:match("^survey_(%d+)$")) or 0)
    end
    local key=editKey or string.format("survey_%04d",last+1)
    if editKey then
        if not matches(vise.storage.get(key),original) then return end
    elseif vise.storage.get(key)~=nil or not vise.storage.set("lastSurveyId",last+1) then return end
    survey.category=categories[category]
    survey.purpose=purposes[category]
    if not vise.storage.set(key,survey) then return end
    local saved=vise.storage.get(key)
    if saved and matches(saved,survey) then
        for _,a in logbook.draft do logbook.add(a,key) end
        return key
    end
end

local preset={label="VCIA South Alternate",point={x=-1976.6,y=-916.7,z=1.9,heading=270}}
local target,custom=preset,nil
local records,recordIndex,selected={},1,nil
local function listSaved()
    records={}
    for _,key in vise.storage.keys() do
        if key:match("^survey_%d+$") then table.insert(records,key) end
    end
    table.sort(records,function(a,b) return a>b end)
    recordIndex=1
end
local function readSaved(key)
    if not key then return end
    local r=vise.storage.get(key)
    if type(r)=="table" and (r.schema==1 or r.schema==2) and type(r.name)=="string" then return r end
end
local function selectRecord(delta)
    if #records>0 then recordIndex=(recordIndex-1+delta)%#records+1 end
    selected=readSaved(records[recordIndex])
end
local function reloadList()
    listSaved()
    selectRecord(0)
end

-- Partner re-reads by key on its own tick. Never call Partner from this
-- export or expose settings, disabled entries, drafts or result keys.
local function enabledRecord(key)
    if type(key)~="string" or not key:match("^survey_%d+$") then return nil end
    local r=readSaved(key)
    if r and (r.disabled==nil or r.disabled==false) then return r end
    return nil
end
vise.exports.provide("rydeme.survey.read.v1",enabledRecord)

local function db(cmd,data)
    local ok,r=pcall(vise.exports.call,"rydeme.coordinates.v1",cmd,data)
    if ok and type(r)=="table" then return r end
end
local function endpoint(key)
    if type(key)~="string" then return end
    local r
    if key:match("^db_%d+$") then
        r=db("location",{key=key})
        if not r or r.key~=key then return end
    else r=enabledRecord(key) end
    if r then return {key=key,record=r} end
end
local function sameSite(a,b)
    if not a or not b or a.key~=b.key then return false end
    local x,y=a.record,b.record
    return x.category==y.category and x.name==y.name and x.eligible==y.eligible
        and matches(x.stop,y.stop) and matches(waiting(x),waiting(y))
end
local function suitable(e)
    if not e then return false end
    local r=e.record
    if r.category~="Airport" and r.category~="Hotel" or r.disabled
        or (e.key:match("^db_") and not r.eligible) or not Travel.valid(r.stop) then return false end
    local seen,ok={},false
    for _,q in waiting(r) do
        if not Travel.valid(q) or type(q.id)~="string" or not q.id:match("^W[1-9]%d*$") or seen[q.id] then return false end
        seen[q.id]=true
        if nearStop(q,r.stop,true) then ok=true end
    end
    return ok
end
local function configure(pickup,drop,count,id)
    booking.pickup,booking.drop,booking.count=pickup,drop,count
    local ids,labels,n={"Random"},{"Select pickup"},0
    if pickup then
        for _,q in waiting(pickup.record) do
            table.insert(ids,q.id)
            local close=nearStop(q,pickup.record.stop,true)
            if close then n+=1 end
            local d=U.distance(q,pickup.record.stop)
            table.insert(labels,string.format("%s    %.1f m    %s",q.id,d,if close then "In range" elseif d>10 then "Over 10 m" else "Wrong level"))
        end
        labels[1]=string.format("Random   /   %d in range",n)
    end
    booking.ids,booking.labels,booking.index,booking.eligible=ids,labels,table.find(ids,id or "Random") or 1,n
end
local function inRange()
    if booking.index==1 then return booking.eligible>0 end
    local r=booking.pickup.record
    return nearStop(waiting(r)[booking.index-1],r.stop,true)
end
local function routeIssue()
    if not booking.pickup then return "Choose pickup" end
    if not booking.drop then return "Choose destination" end
    if booking.pickup.record.category==booking.drop.record.category then return "Choose an Airport and a Hotel" end
    for _,e in {booking.pickup,booking.drop} do
        if not suitable(e) or not sameSite(e,endpoint(e.key)) then return "Location changed / reselect" end
    end
    if not inRange() then return "Need a point within 10 m on this level" end
end

local function findPoint(r,id)
    for _,q in waiting(r) do if q.id==id then return q end end
end
local function currentGeometry(a,r)
    return a.category==r.category and matches(a.stop,r.stop)
        and a.point~=nil and matches(a.point,findPoint(r,a.waitId))
end

-- Store compact role evidence separately from rotating detail reports.
-- An edited stop invalidates both roles. Moving a single wait affects only that W.
local function progress(e)
    local p=vise.storage.get("uat_"..e.key)
    if type(p)~="table" then return {points={}} end
    if p.category~=e.record.category or not matches(e.record.stop,p.stop) then return {points={},changed=true} end
    return p
end
local function noteRole(e,a,pickup)
    local previous=progress(e)
    local p={category=e.record.category,stop=e.record.stop,points={},drop=previous.drop}
    for _,q in waiting(e.record) do
        local old=previous.points[q.id]
        if old and matches(q,old.point) then p.points[q.id]=old end
    end
    local n=if pickup then a.boarded else a.exited
    -- A cancelled offer or route failure before any rider appears is not evidence against a curb.
    if a.outcome=="Cancelled" or (a.outcome~="Completed" and
        (n==nil or n==0 and pickup and not a.riders)) then return end
    local state=if n==a.count then "Passed" elseif n==nil then "Unverified" elseif n>0 then "Partial" else "Failed"
    local v={state=state,count=a.count,actual=n,attempt=a.attempt,cleanup=a.cleanup}
    if pickup then
        if not a.point then return end
        v.point=a.point
        p.points[a.waitId]=v
    else p.drop=v end
    local ok,wrote=pcall(vise.storage.set,"uat_"..e.key,p)
    if not ok or not wrote then
        logbook.warning="Progress unsaved / check storage"
        logbook.warnUntil=vise.time.clock()+5
    end
end
local function bookingCall(cmd,data)
    local ok,r=pcall(vise.exports.call,"rydeme.coordinates.v1",cmd,data)
    if ok and type(r)=="table" and type(r.active)=="boolean" and type(r.developer)=="boolean" then
        return r
    end
end

-- Only attach a terminal result to the exact snapshot sent to Partner.
-- A stale status, rejected click or lost connection is never a completion.
local function receive(r)
    booking.state=r
    if not r then return "Booking bridge unavailable" end
    booking.active=r.active
    local req=booking.request
    if not req then return r.reason end
    if (r.pickupKey or r.key) and (r.pickupKey or r.key)~=req.pickup.key
        or r.dropKey and r.dropKey~=req.drop.key or req.attempt and req.attempt~=r.attempt then
        if not r.active then booking.request=nil end
        return "Attempt changed / check Partner"
    end
    if r.active then
        req.attempt=r.attempt or req.attempt
        return r.reason or "Test in progress"
    end
    booking.request=nil
    if type(r.attempt)~="string" or r.attempt=="" or r.attempt==req.previous
        or not (r.outcome=="Completed" or r.outcome=="Cancelled" or r.outcome=="Failed") then
        return r.reason or "No terminal result"
    end
    local id=r.waitId or req.waitId
    local p,d=req.pickup.record,req.drop.record
    local q=findPoint(p,id)
    if id~="Random" and not q or req.waitId~="Random" and id~=req.waitId
        or r.count and r.count~=req.count then return "Unexpected test result" end
    for _,old in logbook.recent do if old.attempt==r.attempt then return "Result already recorded" end end
    local a={attempt=r.attempt,category=p.category,stop=p.stop,point=q,name=p.name,
        dropKey=req.drop.key,dropName=d.name,dropCategory=d.category,dropStop=d.stop,
        waitId=id,mode=req.waitId,count=req.count,boarded=r.boarded,exited=r.exited,cleanup=r.cleanup,
        outcome=r.outcome,reason=r.reason,riders=riderResults(r.riders)}
    logbook.add(a,req.pickup.key)
    noteRole(req.pickup,a,true)
    noteRole(req.drop,a,false)
    booking.last=a
    if section=="booking" or section=="testing" and not popup then go("result") end
    return r.outcome.." / "..id.." / "..(r.reason or "See result")
end

function booking.poll()
    local wasActive=booking.active
    local message=receive(bookingCall("bookingStatus"))
    if wasActive then
        status=message or "Check Partner"
        dirty=true
    end
    booking.nextPoll=vise.time.clock()+1
end

function booking.open(fromSaved)
    booking.poll()
    if not booking.state then status="Booking bridge unavailable" return end
    if not booking.state.developer then status="Select the Developer driver" return end
    if fromSaved then
        local e=endpoint(records[recordIndex])
        if not e or not matches(e.record,selected) then status="Reselect an enabled location" return end
        if not suitable(e) then status="Need eligible Airport or Hotel" return end
        local n=e.record.count
        configure(e,nil,if type(n)=="number" and n%1==0 and n>=1 and n<=5 then n else 5)
    end
    status=if booking.active then booking.state.reason else "Developer simulation / no payout"
    go("booking",if fromSaved then 2 else 1)
    if not UI.busy() then UI.focus(menu) end
end

function booking.start()
    booking.poll()
    local s=booking.state
    if not s then status="Booking bridge unavailable" return end
    if not s.developer then status="Select the Developer driver" return end
    if booking.active or survey.tests.active or Travel.active() then status="Finish current test first" return end
    local why=routeIssue()
    if why then status=why return end
    local req={pickup=booking.pickup,drop=booking.drop,waitId=booking.ids[booking.index],count=booking.count}
    local previous=s.attempt
    local result=bookingCall("booking",req)
    if not result then status="Booking bridge unavailable" return end
    booking.request=table.clone(req)
    booking.request.previous=previous
    status=receive(result) or "Check Partner"
end

local function manage(id,request)
    local key,r=records[recordIndex],selected
    if id=="remove" and request then
        key,r=request.key,request.record
        confirmation,confirmUntil=nil,nil
    end
    if not key or not r then status="No saved location" return end
    if not matches(readSaved(key),r) then reloadList() status="List changed / select again" return end
    if id=="remove" or id=="availability" then
        if key==editKey then status="Finish the current edit first" return end
        if id=="remove" then
            if not request and not confirmed(id) then return end
            -- Do not recycle IDs already referenced by other development chats.
            local n=tonumber(key:sub(8))
            if n>(tonumber(vise.storage.get("lastSurveyId")) or 0) and not vise.storage.set("lastSurveyId",n) then
                status="Storage full / kept location" return
            end
            if not vise.storage.remove(key) or vise.storage.get(key)~=nil then status="Removal failed" return end
            removed={key=key,record=r}
            reloadList()
            status="Removed "..key
        else
            local updated=table.clone(r)
            updated.disabled=not r.disabled
            if not vise.storage.set(key,updated) or not matches(readSaved(key),updated) then
                status="Update failed" return
            end
            selected=updated
            status=if updated.disabled then "Location disabled" else "Location enabled"
        end
        if target.key==key then target=preset travelStatus="Ready" end
        return
    end
    if r.disabled then status="Enable this location first" return end
    if not Travel.valid(r.stop) or not Travel.valid(r.wait) then status="Invalid saved points" return end
    if id=="visit" then
        target={point=r.stop,label=r.name.." / stop",key=key,id=key.."stop"}
        travelStatus="Stop selected / press Teleport"
        go("travel",3)
        return
    end
    if survey.stop or survey.wait or survey.entrance or survey.name~="" or category~=1 then
        status="Save or discard this draft first"
        return
    end
    blank("Loaded "..key)
    logbook.source=key
    survey.name=Bridge.sanitize_text(r.name,36)
    survey.stop=r.stop
    survey.waitingPoints=table.clone(waiting(r))
    survey.wait=survey.waitingPoints[1]
    survey.waitSerial=r.waitSerial or #survey.waitingPoints
    if Travel.valid(r.entrance) then survey.entrance=r.entrance end
    survey.roadNode=r.roadNode or false
    category=table.find(categories,r.category) or 1
    if type(r.count)=="number" and r.count%1==0 and r.count>=1 and r.count<=5 then survey.count=r.count end
    if id=="edit" then
        editKey,original=key,r
        if type(r.tests)=="table" then survey.tests=table.clone(r.tests) survey.tests.active=false end
        go("location")
    else
        go("test")
    end
end
local function destinations()
    local choices={preset}
    if custom then table.insert(choices,custom) end
    for _,key in records do
        local saved=readSaved(key)
        if not saved or saved.disabled then continue end
        for _,field in {"stop","wait","entrance"} do
            if field=="wait" then
                for _,q in waiting(saved) do
                    if Travel.valid(q) then
                        table.insert(choices,{key=key,id=key..q.id,label=saved.name.." / wait "..q.id,point=q,foot=true})
                    end
                end
            elseif Travel.valid(saved[field]) then
                table.insert(choices,{key=key,id=key..field,label=saved.name.." / "..field,point=saved[field],foot=field~="stop"})
            end
        end
    end
    for i,v in choices do
        if v==target or (v.id and v.id==target.id) then return choices,i end
    end
    return choices,1
end
local function cycleTarget(delta)
    local choices,i=destinations()
    target=choices[(i-1+delta)%#choices+1]
    travelStatus=if #choices==1 then "Preset only" else "Destination selected"
end

-- Page fetches are driven by navigation. Cache counts separately so an
-- open, idle browser has no continuing database work.
local filters={"All","Airport","Hotel","Hospitality","Inn","Motel","Resort","Nightlife","Business","Shopping","Residential","Transport","Leisure","Other"}
local listRows=8
browser.totals={}
local function firstRow(index,n)
    return math.clamp(index-3,1,math.max(1,n-listRows+1))
end

-- Keep a small window of DB pages. Moving the highlight inside a cached
-- page never calls Partner. Drawing never reads the database.
local function dbEntry(i)
    if i<1 or i>browser.total then return nil end
    local offset=math.floor((i-1)/8)*8
    local pageData=browser.cache[offset]
    if not pageData then
        local args=table.clone(browser.args)
        args.offset=offset
        local page=db("locations",args)
        if not page or not page.ready or page.total~=browser.total then return nil end
        pageData=page.items
        if #browser.queue>=6 then browser.cache[table.remove(browser.queue,1)]=nil end
        browser.cache[offset]=pageData
        table.insert(browser.queue,offset)
    end
    local r=pageData[i-offset]
    if r and type(r.key)=="string" and r.key:match("^db_%d+$") then return {key=r.key,record=r,db=i} end
end

local function distance(e)
    return U.distance(browser.near,e.record.stop)
end
local function savedFirst(s,d)
    return s and (not d or not browser.near or distance(s)<=distance(d))
end

-- Locate the split between saved and DB stops before the first visible
-- row. A jump to the end of Nearby never has to walk all previous pages.
local function window(start,n)
    local saved=browser.saved
    local skip=start-1
    local low,high=math.max(0,skip-browser.total),math.min(skip,#saved)
    if not browser.near then low=high end
    while low<high do
        local middle=math.ceil((low+high)/2)
        if savedFirst(saved[middle],dbEntry(skip-middle+1)) then low=middle else high=middle-1 end
    end
    local si,di=low+1,skip-low+1
    local entries={}
    for i=start,math.min(start+n-1,browser.size) do
        local s,d=saved[si],dbEntry(di)
        if savedFirst(s,d) then entries[i]=s si+=1 else entries[i]=d di+=1 end
    end
    return entries
end

local function previewNearby(focus)
    browser.preview={}
    browser.focusKey=focus and focus.key
    if not browser.near then return end
    local function add(e)
        if e and Travel.valid(e.record.stop) and distance(e)<=200 then table.insert(browser.preview,e) end
    end
    add(focus)
    for _,e in ipairs(browser.closest) do
        if #browser.preview>=4 then break end
        if not focus or focus.key~=e.key then add(e) end
    end
    dirty=true
end

local function moveResult(p,index)
    p.index=index
    browser.cursorIndex=index
    local first=math.clamp(index-math.floor((p.rows-1)/2),1,math.max(1,p.total-p.rows+1))
    if first~=p.first then
        p.first=first
        p.entries=window(first,p.rows)
        p.options={}
        for i,e in p.entries do
            local dist=if browser.near then string.format("%.0fm  ",distance(e)) else ""
            local source=if e.db then "DB " else "My "
            p.options[i]=dist..source..e.key:match("%d+$").."  "..e.record.name
        end
    end
    local e=p.entries[index]
    if e then browser.offset=if e.db then math.floor((e.db-1)/8)*8 else 0 end
    previewNearby(e)
end

function browser.showResults()
    browser.showAfterLoad=false
    local id=browser.role
    if browser.retry then browser.showAfterLoad=true return end
    if browser.size==0 then status="No matches / change filters" return end
    local index=browser.cursorIndex
    if not index and id and booking[id] then
        for i,e in window(1,math.min(browser.size,16)) do
            if e.key==booking[id].key then index=i break end
        end
    end
    popup={id="results",total=browser.size,title=if id=="pickup" then "Choose pickup" elseif id=="drop" then "Choose destination"
        elseif browser.progress then "UAT progress" elseif browser.mine then "My locations"
        elseif browser.filter>1 then filters[browser.filter] else "Locations"}
    -- Leave room for world labels within VISE's shared sprite limit.
    popup.rows=if markers then listRows-math.max(0,#browser.preview-1) else listRows
    moveResult(popup,index or 1)
end

function browser.load()
    browser.retry,browser.cursorIndex,browser.countsDone=nil,nil,false
    browser.offset=0
    local group=(if browser.role then "eligible:" else "all:")..browser.query
    if browser.group~=group then
        browser.group=group
        table.clear(browser.totals)
    end
    local cat=filters[browser.filter]
    local args={query=browser.query,category=if cat=="All" then nil else cat,near=browser.near,
        eligible=if browser.role then true else nil,offset=0}
    local pageData=db("locations",args)
    local saved,counts={},{}
    for _,k in records do
        local e=endpoint(k)
        if not e or not Travel.valid(e.record.stop) or browser.role and not suitable(e) then continue end
        local r=e.record
        if not (r.name.." "..k):lower():find(browser.query:lower(),1,true) then continue end
        if browser.only and r.category~=browser.only then continue end
        counts[r.category or "Other"]=(counts[r.category or "Other"] or 0)+1
        if not args.category or args.category==r.category then table.insert(saved,e) end
    end
    if browser.near then
        table.sort(saved,function(a,b)
            local x,y=distance(a),distance(b)
            if x==y then return a.key<b.key end
            return x<y
        end)
    end
    local ready=pageData and pageData.ready==true and type(pageData.items)=="table"
    browser.saved,browser.savedCounts,browser.args=saved,counts,args
    browser.savedCount=0
    for _,count in counts do browser.savedCount+=count end
    browser.fullTotal=browser.savedCount+(if ready then pageData.total else 0)
    if ready then browser.totals[browser.filter]=pageData.total end
    browser.ready=ready
    browser.total=if ready and not browser.mine then pageData.total else 0
    browser.pages=math.max(1,math.ceil(browser.total/8))
    browser.size=#saved+browser.total
    browser.cache,browser.queue={},{}
    if ready then
        browser.cache[0]=pageData.items
        browser.queue[1]=0
    elseif pageData and pageData.ready==false and not browser.mine then browser.retry=vise.time.clock()+1 end
    browser.closest=if browser.near then window(1,4) else {}
    previewNearby(browser.closest[1])
    status=if browser.retry then "Indexing locations..." elseif not ready then "DB unavailable / saved only"
        elseif browser.size==0 then "No matches / change filters" else #saved.." saved + "..browser.total.." database stops"
    dirty=true
    if browser.showAfterLoad and not browser.retry then browser.showResults() end
end

-- Fill category totals once per query, one request at a time while visible.
-- Never build the whole catalogue in the menu VM.
function browser.countNext()
    if browser.retry or not browser.ready or browser.only or browser.countsDone then return end
    local categoryTotals=browser.totals
    for i=1,if browser.role then 3 else #filters do
        if categoryTotals[i] then continue end
        local data=db("locations",{query=browser.query,category=if i>1 then filters[i] else nil,
            eligible=if browser.role then true else nil,offset=0})
        if data and data.ready then categoryTotals[i]=data.total else browser.countsDone=true end
        return
    end
    browser.countsDone=true
end

function browser.open(role)
    browser.parent,browser.cursor=section,menu.cursor
    browser.progress,browser.mine=false,false
    browser.showAfterLoad=role~=nil
    browser.role,browser.query,browser.near=role,"",nil
    local other=if role=="pickup" then booking.drop elseif role=="drop" then booking.pickup else nil
    browser.only=if not other then nil elseif other.record.category=="Hotel" then "Airport" else "Hotel"
    browser.filter=if browser.only then table.find(filters,browser.only) else 1
    go("browse",2)
    browser.load()
end
function browser.warn(q)
    local best,dist=nil,31
    local function consider(name,point)
        if not point then return end
        local d=U.distance(q,point)
        if d<dist and d<=30 then best,dist=name,d end
    end
    for _,key in records do
        local r=readSaved(key)
        if r and key~=editKey and Travel.valid(r.stop) then consider(r.name,r.stop) end
    end
    local data=db("locations",{near=q,offset=0})
    browser.pendingStop=nil
    if data and data.ready and data.items then
        for _,r in data.items do consider(r.name,r.stop) end
    elseif data and data.ready==false then
        browser.pendingStop,browser.warnAt=q,vise.time.clock()+1
    end
    if best then status=string.format("Nearby %.0fm / %s",dist,best) end
end
local function visitEndpoint(e)
    if not e or not sameSite(e,endpoint(e.key)) or not Travel.valid(e.record.stop) then
        status="Reselect a valid stop" return
    end
    target={key=e.key,label=e.record.name.." / stop",point=e.record.stop,id=e.key.."stop",source=e}
    travelStatus="Select Teleport to confirm"
    go("travel",3)
end
local function progressLines(e)
    local p=progress(e)
    local function label(v)
        if not v then return if p.changed then "Retest" else "Untested" end
        return v.state.."  "..(v.actual or "?").."/"..v.count
    end
    local lines={e.record.name,"Drop-off   "..label(p.drop)}
    for _,q in waiting(e.record) do
        local old=p.points[q.id]
        local state=if old and not matches(old.point,q) then "Retest" else label(old)
        table.insert(lines,"Pickup "..q.id.."   "..state)
    end
    return lines
end

-- Read physical keys only while editing. Never open a keyboard overlay.
local punctuation={SPACE=" ",MINUS="-",COMMA=",",PERIOD=".",APOSTROPHE="'"}
local typeKeys={"SPACE","MINUS","COMMA","PERIOD","APOSTROPHE"}
for i=65,90 do table.insert(typeKeys,string.char(i)) end
for i=0,9 do table.insert(typeKeys,tostring(i)) end
local function typeField()
    local e=editing
    local inp=vise.input
    if inp.just_pressed("ESCAPE") or (inp.pad_is_down and inp.pad_is_down("B")) then
        popup=e.previous
        editing=nil
    elseif inp.just_pressed("RETURN") then
        if e.id=="search" then
            browser.query=Bridge.sanitize_text(e.text,36)
            browser.offset=0
            browser.showAfterLoad=true
            browser.load()
        elseif e.id=="name" then
            survey.name=Bridge.sanitize_text(e.text,36)
            status="Name updated"
        else
            local q=Travel.parse(e.text)
            if not q then e.invalid=true return end
            custom={label=string.format("%.2f, %.2f, %.2f / %.1f",q.x,q.y,q.z,q.heading),point=q}
            target=custom
            travelStatus="Custom point selected"
        end
        editing=nil
    elseif inp.just_pressed("BACK") then
        e.text=if inp.is_down("CTRL") then "" else e.text:sub(1,-2)
        e.invalid=false
    else
        for _,key in typeKeys do
            if not inp.just_pressed(key) then continue end
            local ch=punctuation[key] or key
            if e.id=="custom" and not ch:match("[%d%.,%s%-]") then continue end
            if not inp.is_down("SHIFT") then ch=ch:lower() end
            if #e.text<(if e.id=="name" then 36 else 58) then e.text..=ch end
            e.invalid=false
        end
    end
    if not editing then dirty=true UI.input.settle() end
end

local function act(id,on,delta)
    local d=delta or 1
    if id~=confirmation then confirmation,confirmUntil=nil,nil end
    if booking.active and id~="hud" and id~="markers" and id~="bookings" then
        status="Test in progress / check Partner"
        return
    end
    if id=="enable" then
        enabled=on
        if not enabled then
            Travel.cancel() clear() hud=false travelStatus="Ready"
            go("home")
        end
        status=if enabled then "Ready" else "Disabled"
    elseif not enabled then status="Enable survey first"
    elseif id=="hud" then hud=on
    elseif id=="markers" then markers=on
    elseif id=="clear" then clear()
    elseif id=="board" then
        if survey.tests.active then test("board") else status="Spawn passengers first" end
    elseif id=="travel" then
        if survey.tests.active then travelStatus="Clear passengers first" return end
        if target.source and not sameSite(target.source,endpoint(target.key)) then travelStatus="Location changed / reselect" return end
        travelStatus=Travel.start(target.point,target.foot)
    elseif Travel.active() then travelStatus="Cancel teleport first"
    elseif id=="bookings" then
        if survey.tests.active then status="Clear passengers first" else booking.open(true) end
    elseif id=="destination" then cycleTarget(d)
    elseif id=="custom" or id=="name" then
        editing={id=id,text=if id=="name" then survey.name else ""}
        if not UI.busy() then
            go(if id=="name" then "location" else "travel",if id=="name" then 1 else 2)
            UI.focus(menu)
        end
    elseif id=="save" or id=="saveTest" then
        if survey.tests.active and survey.tests.board~="passed" then status="Finish or clear the test first" return end
        if survey.name=="" then status="Enter a location name" return end
        if not survey.stop or not survey.wait then status="Capture stop and wait point" return end
        if editKey and not confirmed(id) then return end
        clear()
        local ok,key=pcall(persist)
        if ok and key then
            if target.key==key then target=preset travelStatus="Ready" end
            blank("Saved "..key)
            reloadList()
            go("home",2)
            if id=="saveTest" then
                selectRecord((table.find(records,key) or 1)-1)
                booking.open(true)
            end
        else status="Save unverified - draft kept" end
    elseif survey.tests.active then status="Clear passengers first"
    elseif id=="reset" then
        if confirmed(id) then blank("Draft discarded") go("home",2) end
    elseif id=="restore" then
        if not removed then status="Nothing to restore" return end
        local k,r=removed.key,removed.record
        if vise.storage.get(k)~=nil or not vise.storage.set(k,r) or not matches(readSaved(k),r) then
            status="Restore failed" return
        end
        removed=nil
        reloadList()
        selectRecord((table.find(records,k) or 1)-1)
        status="Restored "..k
    elseif id=="removePoint" or id=="undoPoint" then
        local k=on
        local prior=history[k]
        if id=="removePoint" then
            history[k]={point=survey[k],roadNode=survey.roadNode}
            survey[k]=nil
            if k=="stop" then survey.roadNode=nil end
            status="Point removed / select to undo"
        elseif prior then
            survey[k]=prior.point
            if k=="stop" then survey.roadNode=prior.roadNode end
            history[k]=nil
            status="Last point change undone"
        else return end
        if k~="entrance" then invalidate() end
    elseif id=="deleteWait" then editWait("remove",on)
    elseif id=="restoreWait" then editWait("undo")
    elseif id=="anchor" then
        waitChoice=(waitChoice+d)%(#survey.waitingPoints+1)
        status=if waitChoice==0 then "Random point per group" else "Use "..survey.waitingPoints[waitChoice].id
    elseif id=="record" then selectRecord(d) status="Location selected"
    elseif id=="edit" or id=="remove" or id=="availability" or id=="retest" or id=="visit" then manage(id,on)
    elseif id=="category" then
        category=(category-1+d)%#categories+1
        status="Category updated"
    elseif id=="count" then
        survey.count=(survey.count-1+d)%5+1
        invalidate()
        status="Testing "..survey.count..(if survey.count==1 then " passenger" else " passengers")
    elseif id=="spawn" then
        if not survey.stop or not survey.wait then status="Capture stop and wait point" return end
        test("spawn")
    elseif id=="stop" or id=="wait" or id=="entrance" then capture(id,on) end
end

-- The F2 panel and VISE extension share actions. The installed menu bridge
-- provides actions and toggles only, so Enter cycles its selectors.
local pages={
    home={"COORDINATE TOOLS","enable","location","points","test","finish","saved","travel"},
    location={"01   LOCATION","name","category","points"},
    points={"02   CAPTURE POINTS","hud","markers","stop","wait","entrance","test","browse"},
    test={"03   PASSENGER TEST","count","anchor","spawn","board","clear","finish","directLog"},
    finish={"04   FINISH SURVEY","save","test","reset","saveTest"},
    saved={"SAVED LOCATIONS","record","bookings","retest","visit","edit","availability","remove","restore","savedLog"},
    testing={"RYDEME TESTING","setup","browse","progress","bookLog","checklist"},
    booking={"TEST BOOKING","pickup","drop","bookCount","bookWait","sendTest","swap","toPickup","checklist"},
    browse={"LOCATION BROWSER","search","results","mine","nearby","dbPage"},
    result={"TRIP RESULT","details","repeatTrip","reverseTrip","newTrip"},
    travel={"TELEPORT","destination","custom","travelAction"},
}
local homeAt={location=2,points=3,test=4,finish=5,saved=6,travel=7}
local rows={}
local function dispatch(id,on,delta)
    if editing or popup then return end
    dirty=true
    local ok,err=pcall(act,id,on,delta)
    if not ok then status="Action failed / see vise.log" vise.log(tostring(err)) end
end
local function row(id,text,help,kind,prefix)
    local r={id=id,text=text,help=help,kind=kind,prefix=prefix}
    rows[id]=r
    if kind=="link" then return end
    local key=if id=="travelAction" then "travel" else id
    if kind=="toggle" then
        page:add_toggle(key,text,help,false,function(on) dispatch(key,on) end)
    else
        page:add_action(key,text,help,function() dispatch(key) end)
    end
end
row("location","01   Location","Name the site and choose its category.","link")
row("points","02   Capture points","Park first. Capture the other points on foot.","link")
row("test","03   Passenger test","Developer off shift. Park at the captured stop.","link")
row("finish","04   Finish survey","Save the draft or return to the test.","link")
row("saved","Saved locations","Review, retest, edit or disable a saved site.","link")
row("travel","Teleport","Choose a destination before moving.","link")
row("enable","Survey","Enable the tools. Turn off to clear riders.","toggle")
row("name","Name","Type a name. Enter applies, Esc cancels.",nil,"01")
row("category","Category","Enter opens the list. Left or right cycles.","choice","01")
row("hud","Live XYZ and heading","Read XYZ here, or hide the panel to walk.","toggle","02")
row("markers","Point markers","Red stop, yellow waiting points, white entrance.","toggle","02")
row("stop","Vehicle stop","Park at the curb. Select a set point to edit.",nil,"02")
row("wait","Waiting points","Stand on foot. Select to add or edit a point.",nil,"02")
row("entrance","Entrance","Optional. Stand at the door on foot.",nil,"02")
row("count","Passengers","Enter opens the list. Left from 1 selects 5.","choice","03")
row("anchor","Spawn point","One point per group. Choose Random or a point.","choice","03")
row("spawn","Spawn passengers","Stay in the driver seat within 3 m of stop.",nil,"03")
row("board","Board passengers","Start boarding as passengers appear.",nil,"03")
row("clear","Clear riders","Keep points and results. Wait for riders to exit.",nil,"03")
row("save","Save and start new","Write to staging, then clear the draft.",nil,"04")
row("reset","Discard draft","Select twice. No saved record is deleted.",nil,"04")
row("record","Location","Open the list. Press Right to remove a site.","choice","Saved")
row("bookings","Test booking","Developer only. Configure one simulated trip.",nil,"Saved")
row("retest","Test as new survey","Copy points. Saving creates a new record.",nil,"Saved")
row("visit","Use stop for teleport","Select the stop. Teleport still requires Enter.",nil,"Saved")
row("edit","Edit location","Load a draft. Save updates this record.",nil,"Saved")
row("availability","Disable location","Keep the record. Exclude from use and review.",nil,"Saved")
row("remove","Remove location","Confirm the name before removing this location.",nil,"Saved")
row("restore","Undo removal","Restore the last saved location removed this session.",nil,"Saved")
row("destination","To","Enter opens the list. Left or right cycles.","choice","Travel")
row("custom","Enter XYZ and heading","Type X,Y,ground Z,heading with commas.",nil,"Travel")
row("travelAction","Teleport","Stand still or park. Select again to cancel.",nil,"Travel")

-- Keep setup on the F2 panel. VISE's action opens this same panel.
rows.bookWait={id="bookWait",text="Waiting point",kind="choice",help="Random selects one point per party."}
rows.bookCount={id="bookCount",text="Passengers",kind="choice",help="Vapid Shuttle / 1 to 5 riders."}
local function localRow(id,text,help,kind)
    rows[id]={id=id,text=text,help=help,kind=kind}
end
localRow("saveTest","Save & test","Save to staging and choose a destination.")
localRow("setup","Test booking","Choose an airport and a hotel.")
localRow("browse","Location browser","Search saved and database locations.")
localRow("progress","UAT progress","Inspect pickup points and drop-off results.")
localRow("checklist","Runtime checks","Check the driver, vehicle and route.")
localRow("sendTest","Start test","Request one simulated trip. Hide F2 to drive.")
localRow("pickup","Pickup","Choose where passengers board.")
localRow("drop","Destination","Choose an eligible opposite stop.")
localRow("swap","Swap route","Swap endpoints. Reset pickup to Random.")
localRow("toPickup","Teleport to pickup","Select the target, then confirm teleport.")
localRow("results","Locations","Inspect a location or choose a route stop.")
localRow("search","Search","Type a name. Ctrl+Back clears the search.")
localRow("mine","My locations","Inspect your saved stops.")
for i=2,#filters do
    localRow("cat"..i,filters[i],"Browse "..filters[i].." locations.")
    table.insert(pages.browse,"cat"..i)
end
localRow("nearby","Nearby","Sort by distance from your current position.","choice")
localRow("dbPage","Database page","Open the list and jump to any page.","choice")
localRow("details","Result details","Boarding, unloading and seat timings.")
localRow("repeatTrip","Repeat booking","Restore the route. Review before starting.")
localRow("reverseTrip","Reverse booking","Swap stops. Reset pickup to Random.")
localRow("newTrip","New booking","Choose a new pickup and destination.")
for _,id in {"directLog","savedLog","bookLog"} do
    localRow(id,"Test history","Inspect results and rider timings.")
end
rows.report={text="TEST RESULT"}
rows.inspect={text="LOCATION"}
rows.coverage={text="UAT PROGRESS"}
local function updateBooking()
    rows.pickup.value=if booking.pickup then booking.pickup.record.name else "Select"
    rows.drop.value=if booking.drop then booking.drop.record.name else "Select"
    rows.bookWait.value=booking.ids[booking.index]
    rows.bookCount.value=tostring(booking.count)
    rows.sendTest.value=if booking.active then "Active" elseif booking.count==1 then "1 rider" else booking.count.." riders"
    rows.checklist.value=if booking.pickup and not inRange() then "Out of range" else "Review  >"
    rows.setup.value=if booking.active then "Active" else "Shuttle  >"
    rows.bookLog.value=tostring(#logbook.recent)
    if section=="browse" then
        rows.results.value=tostring(browser.size)
        rows.search.value=if browser.query=="" then "Enter name" else browser.query
        rows.nearby.value=if browser.near then "On" else "Off"
        rows.dbPage.value=if browser.ready then (browser.offset/8+1).." / "..browser.pages elseif browser.retry then "Loading" else "Unavailable"
    end
    if section=="result" then rows.details.value=booking.last.outcome end
end

local function refresh()
    local t,n=survey.tests,survey.count
    local riders=if n==1 then "1 passenger" else n.." passengers"
    rows.enable.on,rows.hud.on,rows.markers.on=enabled,hud,enabled and markers
    rows.name.value=if survey.name=="" then "Enter name" else survey.name
    rows.category.value=categories[category]
    rows.location.value=if survey.name=="" then "Set up" else survey.name
    rows.points.value=((if survey.stop then 1 else 0)+(if survey.wait then 1 else 0)).." / 2"
    for _,key in {"stop","wait","entrance"} do
        rows[key].value=if survey[key] then "Set  >" elseif history[key] then "Undo  >" elseif key=="entrance" then "Optional" else "Capture"
    end
    if survey.wait then rows.wait.value=#survey.waitingPoints.." set  >" end
    rows.anchor.value=if waitChoice==0 then "Random" else survey.waitingPoints[waitChoice].id
    rows.test.value=if t.board=="passed" then n.." / "..n.." seated" else riders
    rows.count.value=if n==5 then "5  Shuttle" else tostring(n)
    rows.spawn.text="Spawn "..riders..(if t.waitId then " / "..t.waitId else "")
    rows.spawn.value=if t.spawned then t.spawned.." / "..n else t.spawn
    rows.spawn.help=if n>3 then "Use RydeVans only and a parked Shuttle." else "Park within 3 m of the saved stop."
    rows.board.text="Board "..riders
    rows.board.value=if t.seated then t.seated.." / "..n else t.board
    rows.clear.value=if t.active then "Keep points" else "None"
    rows.save.text=if editKey then "Update "..editKey else "Save and start new"
    rows.save.value=if confirmation=="save" then "Confirm" else t.board
    rows.finish.value=if editKey then "Editing" elseif survey.stop then "Draft" else nil
    rows.reset.value=if confirmation=="reset" then "Confirm" else nil
    rows.saved.value=tostring(#records)
    rows.record.value=if selected then selected.name else "None"
    rows.bookings.value=if booking.active then "Active" else "Developer  >"
    rows.savedLog.value,rows.directLog.value=">",">"
    rows.availability.text=if selected and selected.disabled then "Enable location" else "Disable location"
    rows.availability.help=if selected and selected.disabled then "Restore this site for testing and review." else "Keep saved but exclude from use and review."
    rows.restore.value=if removed then removed.key else "None"
    rows.remove.value=if confirmation=="remove" then "Confirm" else nil
    rows.destination.value=target.label
    rows.travelAction.text=if Travel.active() then "Cancel loading" else "Teleport"
    rows.travelAction.value=travelStatus
    for id,r in rows do
        if r.kind=="link" or (not r.prefix and id~="enable") then continue end
        local key=if id=="travelAction" then "travel" else id
        local label=if r.prefix then r.prefix.."   "..r.text else r.text
        if r.kind=="toggle" then page:set_toggle(key,r.on) end
        if id=="enable" then label..=" / "..status elseif r.value then label..=" / "..r.value end
        page:set_label(key,label)
    end
    dirty=false
    if bridge:is_dirty() then bridge:sync() end
end
reloadList()
refresh()

-- The kit has a private instance in each VISE script. In this instance only,
-- keep its normal control policy for typing, vehicles and teleport. On foot
-- consume the menu buttons and conflicting actions, leaving locomotion alone.
-- Control IDs from the installed ui_kit_game for build 1.0.2.1.
local normalBlock=UI.input.block_game
local walking=false
local reserved={
    0x4CF871D0,0x0F39B3D4,0x972F8D1E,0xE8342FF2,0x580C4473, -- phone and HUD
    0xAC4BD4F1,0xD9D0E1C0,0x8FFC75D6,0xCEFD9220, -- wheel, jump, sprint, enter
    0x07CE1E61,0xF84FA74F,0xB2F377E8,0xE30CD707,0xDE794E3E, -- combat
    0xDB096B85,0x06052D11,0x7DCA9C75,0xB73BCA77,0xF19BE385, -- actions
    0x9469BE68,0xCEE12B50,0xD0842EDF,0xF78D7337,0x7F8D09B8,0x9959A6F0,
    0xF8982F00,0xF63A17F9,0x26A18F47,0x09A92B8B,0xF6BB7378,0x424BD2D2,
}
function UI.input.block_game()
    walking=false
    if not UI.busy() or editing or Travel.active() then return normalBlock() end
    local ped=H.player_ped()
    if not ped then return normalBlock() end
    local ok,seated=U.call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,false,false,false)
    if not ok or seated~=false then return normalBlock() end
    walking=true
    for _,control in reserved do
        U.call("PAD::DISABLE_CONTROL_ACTION","i32,u32,b->",0,control,false)
    end
end

-- UI Kit treats left-stick deflection as menu navigation. VODKA also maps
-- WASD to that stick, so only accept explicit directions while moving.
local arrows={up="UP",down="DOWN",left="LEFT",right="RIGHT"}
local function pressed(action)
    if not UI.input.pressed(action) then return false end
    if not walking then return true end
    local input=vise.input
    if action=="accept" and input.is_down("SHIFT") and not input.is_down("RETURN") then return false end
    local key=arrows[action]
    if not key or input.is_down(key) or (input.pad_is_down and input.pad_is_down("DPAD_"..key)) then return true end
    if input.is_down("W") or input.is_down("A") or input.is_down("S") or input.is_down("D") then return false end
    if input.pad_axis and (math.abs(input.pad_axis("LX") or 0)>0.3 or math.abs(input.pad_axis("LY") or 0)>0.3) then
        return false
    end
    return true
end

local counts={"1 passenger","2 passengers","3 passengers","4 passengers","5 passengers   /   Shuttle"}
local function openList(id)
    local options,index={},1
    if id=="bookWait" then options,index=booking.labels,booking.index
    elseif id=="bookCount" then options,index=counts,booking.count
    elseif id=="dbPage" then
        if not browser.ready or browser.total==0 then status="No database matches" return end
        index=browser.offset/8+1
        for i=1,browser.pages do
            local last=math.min(i*8,browser.total)
            options[i]=string.format("Page %d     /     Stops %d - %d",i,(i-1)*8+1,last)
        end
    elseif id=="nearby" then
        options,index={"Off   /   Default order","On   /   Nearest first"},if browser.near then 2 else 1
    elseif id=="search" then
        options={"Type a name or ID"}
        if browser.query~="" then table.insert(options,"Clear search") end
        table.insert(options,"Show current results")
    elseif rows[id].kind=="toggle" then
        options=if rows[id].on then {"Off","On   /   Current"} else {"On","Off   /   Current"}
        index=1
    elseif id=="anchor" or id=="wait" then
        local choose=id=="anchor"
        table.insert(options,if choose then "Random per group" else "Add here")
        for _,q in survey.waitingPoints do
            local label=string.format("%s    %.1f, %.1f",q.id,q.x,q.y)
            if survey.stop then label..=string.format("    %.1f m",U.distance(survey.stop,q)) end
            table.insert(options,label)
        end
        if choose then index=waitChoice+1
        elseif history.wait then table.insert(options,"Undo last change") end
    elseif id=="category" then
        options,index=categories,category
    elseif id=="count" then
        options,index=counts,survey.count
    elseif id=="record" then
        index=recordIndex
        for i,k in records do
            local r=readSaved(k)
            options[i]=k:sub(8).."   "..(if r then (if r.disabled then "[Off] " else "")..r.name else "Unavailable")
        end
    elseif id=="destination" then
        local list,current=destinations()
        index=current
        for i,v in list do
            options[i]=(if v.key then v.key:sub(8).."   " else "")..v.label
        end
    else
        table.insert(options,if survey[id] then "Replace with current position" else "Capture current position")
        if survey[id] then table.insert(options,"Remove point") end
        if history[id] then table.insert(options,"Undo last change") end
    end
    if #options==0 then status="No saved locations" return end
    popup={id=id,options=options,index=index,initial=index}
end

local function setBookingChoice(id,index)
    if id=="bookWait" then booking.index=index
    elseif id=="bookCount" then booking.count=index
    end
    status=booking.labels[booking.index]
    dirty=true
end

local function checklist()
    booking.poll()
    local s=bookingCall("bookingReadiness") or booking.state
    local why=routeIssue()
    local options={
        if s and s.developer then "OK   Developer" else "Check Developer profile",
        why or "OK   Enabled and unchanged",
        booking.labels[booking.index],
        if booking.active or Travel.active() or survey.tests.active then "Busy / finish current test" else "OK   No Suite test active",
        if s and s.idle then "OK   Signed out and idle" else "Sign out and clear passengers",
        if s and s.filter then "OK   RydeVans only" else "Enable RydeVans only",
        if s and s.shuttle then "OK   Shuttle / five free seats" else "Park as driver / empty Shuttle",
        if s then s.reason or "Partner connected" else "Booking bridge unavailable",
    }
    popup={id="checklist",options=options,index=1}
    dirty=true
end

local function openHistory(id)
    local key,r,filter
    if id=="savedLog" then key,r=records[recordIndex],selected
    elseif id=="directLog" then
        key,r=logbook.source,table.clone(survey)
        r.category=categories[category]
        if waitChoice~=0 then filter=survey.waitingPoints[waitChoice].id end
    end
    local p={id=id,index=1,options={},items={},site=r}
    local function add(a)
        if filter and a.waitId~=filter then return end
        if key and a.key~=key and a.dropKey~=key then return end
        local drop=a.dropKey==key and key~=nil
        local current=not r or (if drop then matches(a.dropStop,r.stop) else currentGeometry(a,r))
        local mode=if not a.attempt then "Survey" elseif a.reverse or drop then "Drop" else "Pickup"
        local label=if id=="bookLog" then (a.name or a.key or "Draft") else mode
        table.insert(p.options,string.format("%s%s x%d %s / %s",if current then "" else "Old / ",a.waitId,a.count,a.outcome,label))
        table.insert(p.items,a)
    end
    if key or id=="bookLog" then
        for _,a in logbook.recent do add(a) end
    else
        for i=#logbook.draft,1,-1 do add(logbook.draft[i]) end
    end
    if #p.items==0 then status="No results for this selection" return end
    popup=p
end

local function openReport(parent)
    local a=if parent then parent.items[parent.index] else booking.last
    local options={string.format("%s   x%d   %s",a.waitId,a.count,a.outcome)}
    if a.dropKey then
        table.insert(options,a.name.." > "..a.dropName)
        table.insert(options,"Boarded "..(a.boarded or "?").."/"..a.count.."   Exited "..(a.exited or "?").."/"..a.count)
        table.insert(options,if a.cleanup==true then "Cleanup confirmed" else "Cleanup unverified")
        table.insert(options,"Requested "..a.mode.." / used "..a.waitId)
    elseif not a.attempt then
        table.insert(options,string.format("Spawned %d   /   Seated %d",a.spawned or 0,a.seated or 0))
    else
        table.insert(options,a.key.." / DB "..tostring(a.reference))
        table.insert(options,if a.reverse then "Legacy saved drop-off" else "Legacy saved pickup")
    end
    if a.reason then table.insert(options,tostring(a.reason)) end
    for i,v in a.riders or {} do
        local t=if type(v.seconds)=="number" then string.format("%.2fs",v.seconds) else "--"
        table.insert(options,string.format("#%s   Seat %s   Door %s   %s",v.id or i,v.seat or "-",v.door or "-",t))
        if v.failure then table.insert(options,"  #"..(v.id or i).."  "..v.failure) end
    end
    if a.point then table.insert(options,string.format("%s   %.2f, %.2f, %.2f",a.waitId,a.point.x,a.point.y,a.point.z)) end
    if a.attempt and parent then
        table.insert(options,"Set up repeat")
        table.insert(options,"Set up reverse")
    end
    popup={id="report",parent=parent,options=options,index=1,item=a}
end

local function restoreTrip(a,reverse)
    if booking.active or survey.tests.active or Travel.active() then status="Finish current test first" return end
    local x,y=endpoint(a.key),endpoint(a.dropKey or "db_"..tostring(a.reference))
    if not suitable(x) or not suitable(y) or x.record.category==y.record.category
        or not currentGeometry(a,x.record) or a.dropKey and (not matches(y.record.stop,a.dropStop)
        or a.dropCategory~=y.record.category) then status="Route changed / choose stops again" return end
    if a.reverse then x,y=y,x end
    if reverse then x,y=y,x end
    configure(x,y,a.count,if reverse or a.reverse then "Random" elseif a.dropKey then a.mode else a.waitId)
    booking.open()
    if section=="booking" then menu.cursor=5 status="Review route / select Start test" end
end

local function inspect(e,parent)
    local r=e.record
    local options={}
    if suitable(e) then
        if browser.role~="drop" then table.insert(options,"Select as pickup") end
        if browser.role~="pickup" then table.insert(options,"Select as destination") end
    else table.insert(options,"Browse only / no Shuttle route") end
    table.insert(options,"UAT progress")
    if Travel.valid(r.stop) then table.insert(options,"Teleport to stop") end
    table.insert(options,e.key.." / "..r.category)
    table.insert(options,string.format("X %.1f  Y %.1f  Z %.1f",r.stop.x,r.stop.y,r.stop.z))
    for _,q in waiting(r) do
        table.insert(options,q.id..(if nearStop(q,r.stop,true) then "   In range" else "   Out of range"))
    end
    popup={id="inspect",title=r.name,options=options,index=1,entry=e,parent=parent}
end
local function selectSite(p,action)
    local e=p.entry
    if action=="UAT progress" then
        popup={id="coverage",index=1,options=progressLines(e),parent=p}
    elseif action=="Teleport to stop" then visitEndpoint(e)
    elseif action=="Select as pickup" or action=="Select as destination" then
        if not sameSite(e,endpoint(e.key)) then status="Site changed / refresh" return end
        local pick=action=="Select as pickup"
        local other=if pick then booking.drop else booking.pickup
        if other and other.record.category==e.record.category then other=nil end
        if pick then
            local keep=sameSite(e,booking.pickup)
            configure(e,other,booking.count,if keep then booking.ids[booking.index] else "Random")
        else configure(other,e,booking.count,booking.ids[booking.index]) end
        booking.open()
        if section=="booking" then menu.cursor=if not booking.pickup then 1 elseif not booking.drop then 2 else 3 end
    else popup=p.parent end
end

-- The category list is broader than the result list it opens. A previous
-- Hotel or My locations view must not silently restrict a Nearby scan.
local function resetNearbyScope()
    browser.mine=false
    browser.filter=if browser.only then table.find(filters,browser.only) else 1
end

local function applyBrowserChoice(id,index)
    if id=="search" then
        if index==1 then editing={id="search",text=browser.query} return end
        if browser.query=="" or index==3 then browser.showResults() return end
        browser.query=""
    elseif id=="nearby" then
        if index==2 then
            local near=sample()
            if not near then status="Position unavailable" return end
            resetNearbyScope()
            browser.near=near
        else browser.near=nil end
    elseif id=="dbPage" then
        local firstDB=(index-1)*8+1
        local first=dbEntry(firstDB)
        if not first then status="No database matches" return end
        local pos=firstDB
        for _,s in browser.saved do
            if not savedFirst(s,first) then break end
            pos+=1
        end
        browser.cursorIndex=pos
        browser.showResults()
        return
    end
    browser.load()
end

local function browseInput(id,dir)
    browser.showAfterLoad=false
    if id=="results" or id=="mine" or id:match("^cat%d+$") then
        local filter=tonumber(id:sub(4)) or (if browser.only then table.find(filters,browser.only) else 1)
        if filter==browser.filter and browser.mine==(id=="mine") and browser.size>0 then
            browser.showResults()
        else
            browser.mine=id=="mine"
            browser.filter=filter
            browser.showAfterLoad=true
            browser.load()
        end
    elseif not dir then openList(id)
    elseif id=="dbPage" then
        if not browser.ready or browser.pages<=1 then return end
        applyBrowserChoice(id,(browser.offset/8+dir)%browser.pages+1)
    elseif id=="nearby" then applyBrowserChoice(id,if dir==1 then 2 else 1) end
end

local function bookingInput(r,dir)
    if not enabled then status="Enable survey first" return end
    local id=r.id
    if id=="checklist" then checklist() return end
    if id=="bookLog" then openHistory(id) return end
    if id=="details" then openReport() return end
    if booking.active or survey.tests.active or Travel.active() then status="Finish current test first" return end
    if id=="setup" then booking.open()
    elseif id=="browse" or id=="progress" then browser.open() browser.progress=id=="progress"
    elseif id=="pickup" or id=="drop" then browser.open(id)
    elseif id=="toPickup" then visitEndpoint(booking.pickup)
    elseif id=="sendTest" then booking.start()
    elseif id=="swap" then
        configure(booking.drop,booking.pickup,booking.count)
        status=routeIssue() or "Swapped / Random pickup"
    elseif id=="repeatTrip" or id=="reverseTrip" then restoreTrip(booking.last,id=="reverseTrip")
    elseif id=="newTrip" then configure(nil,nil,5) booking.open()
    else
        openList(id)
        if dir then
            setBookingChoice(id,(popup.index-1+dir)%#popup.options+1)
            popup=nil
        end
    end
end

local function askRemoval(index,parent)
    local key=records[index]
    if key and key==editKey then
        popup=nil
        status="Finish the current edit first"
        return
    end
    local r=readSaved(key)
    if not r then popup=nil status="No saved location" return end
    popup={id="remove",index=1,key=key,record=r,parent=parent,options={"Cancel","Confirm removal"}}
end

local function listInput()
    local p=popup
    if pressed("back") or vise.input.just_pressed("ESCAPE") then
        popup=p.parent
        if p.id=="results" and browser.near and (browser.mine or (not browser.only and browser.filter~=1)) then
            resetNearbyScope()
            browser.load()
        end
        return
    end
    if p.id=="record" and (pressed("left") or pressed("right")) then
        p.remove=pressed("right")
        return
    end
    local d=if pressed("up") or pressed("left") then -1 elseif pressed("down") or pressed("right") then 1 else 0
    if d~=0 then
        if p.id=="results" then
            local index=(p.index-1+d)%p.total+1
            if pressed("left") or pressed("right") then
                index=math.clamp(p.index+d*p.rows,1,p.total)
            end
            moveResult(p,index)
            return
        end
        if p.id=="dbPage" and #p.options>10 and (pressed("left") or pressed("right")) then
            p.index=math.clamp(p.index+d*10,1,#p.options)
        else p.index=(p.index-1+d)%#p.options+1 end
        p.remove=false
    elseif pressed("accept") then
        popup=nil
        local action=p.options[p.index]
        if p.id=="checklist" then return
        elseif p.id=="results" then
            local e=p.entries[p.index]
            if not e then status="Catalogue changed / re-open" return end
            if browser.role then
                selectSite({entry=e,parent=p},if browser.role=="pickup" then "Select as pickup" else "Select as destination")
            elseif browser.progress then popup={id="coverage",index=1,options=progressLines(e),parent=p}
            else inspect(e,p) end
        elseif p.id=="inspect" then selectSite(p,action)
        elseif p.id=="coverage" then popup=p.parent
        elseif section=="browse" then applyBrowserChoice(p.id,p.index)
        elseif rows[p.id].kind=="toggle" then
            if p.index==1 then dispatch(p.id,not rows[p.id].on) end
        elseif p.items then openReport(p)
        elseif p.id=="report" then
            if action=="Set up repeat" or action=="Set up reverse" then restoreTrip(p.item,action=="Set up reverse")
            else popup=p.parent end
        elseif section=="booking" then setBookingChoice(p.id,p.index)
        elseif p.id=="remove" then
            if p.index==1 then popup=p.parent else dispatch("remove",p) end
        elseif p.id=="record" and p.remove then
            askRemoval(p.index,p)
        elseif p.id=="wait" then
            if p.parent then
                dispatch(if p.index==1 then "wait" else "deleteWait",p.parent.index-1)
            elseif p.index==1 then dispatch("wait")
            elseif action=="Undo last change" then dispatch("restoreWait")
            else
                local id=survey.waitingPoints[p.index-1].id
                popup={id="wait",parent=p,index=1,options={"Replace "..id.." with current position","Remove "..id}}
            end
        elseif rows[p.id].kind=="choice" then
            if p.initial~=p.index then dispatch(p.id,nil,p.index-p.initial) end
        elseif action=="Remove point" then dispatch("removePoint",p.id)
        elseif action=="Undo last change" then dispatch("undoPoint",p.id)
        else dispatch(p.id) end
    end
end

function menu:_closed()
    editing,confirmation,confirmUntil,popup=nil,nil,nil,nil
    dirty=true
end
function menu:update()
    if editing then typeField() return true end
    if section=="browse" and (not popup or popup.id=="results") and
        (vise.input.just_pressed("SLASH") or (vise.input.is_down("CTRL") and vise.input.just_pressed("F"))) then
        editing={id="search",text="",previous=popup}
        popup=nil
        browser.showAfterLoad=false
        return true
    end
    if popup then listInput() return true end
    local ids=pages[section]
    if pressed("back") or vise.input.just_pressed("ESCAPE") then
        if section=="home" or section=="testing" then return false end
        if confirmation then status="Cancelled" end
        if section=="booking" or section=="result" then go("testing")
        elseif section=="browse" then go(browser.parent,browser.cursor)
        else go("home",homeAt[section]) end
        dirty=true
        return true
    end
    local step=if pressed("down") then 1 elseif pressed("up") then -1 else 0
    if step~=0 then
        browser.showAfterLoad=false
        local n=if section=="browse" and browser.role then (if browser.only then 5 else 7) else #ids-1
        self.cursor=(self.cursor-1+step)%n+1
        if confirmation then confirmation,confirmUntil=nil,nil status="Cancelled" dirty=true end
        return true
    end
    local r=rows[ids[self.cursor+1]]
    local dir=if pressed("left") then -1 elseif pressed("right") then 1 else nil
    if dir and (section=="home" or section=="testing") then
        go(if section=="home" then "testing" else "home")
        dirty=true
        return true
    end
    if not pressed("accept") and (not dir or (r.kind~="choice" and r.kind~="toggle")) then return true end
    if section=="browse" then browseInput(r.id,dir)
    elseif section=="booking" or section=="testing" or section=="result" or r.id=="browse" then bookingInput(r,dir)
    elseif r.id=="directLog" or r.id=="savedLog" then openHistory(r.id)
    elseif r.kind=="link" then
        if not enabled then status="Enable survey first"
        else
            go(r.id)
            if r.id=="saved" and #records>0 and not Travel.active() and not survey.tests.active then
                openList("record")
            end
        end
    elseif r.id=="remove" then
        if survey.tests.active then status="Clear passengers first"
        elseif Travel.active() then status="Cancel teleport first"
        else askRemoval(recordIndex) end
    elseif r.kind=="toggle" and not dir then openList(r.id)
    elseif not dir and (r.kind=="choice" or r.id=="stop" or r.id=="wait" or r.id=="entrance") then
        if not enabled then status="Enable survey first"
        elseif Travel.active() then travelStatus="Cancel teleport first"
        elseif survey.tests.active then status="Clear passengers first"
        else openList(r.id) end
    elseif r.kind=="toggle" then
        dispatch(r.id,if dir then dir>0 else not r.on)
    else
        dispatch(if r.id=="travelAction" then "travel" else r.id,nil,dir)
    end
    dirty=true
    return true
end

local function guide()
    if not enabled then return if section=="testing" then "Left   /   Enable Survey in Tools" else "Survey   /   Choose On to begin" end
    if section=="home" and menu.cursor==1 then return "Left / Right   Switch tabs" end
    if section=="booking" or section=="testing" then return "RydeVans / Simulation / No payout" end
    if section=="result" then
        local a=booking.last
        return string.format("%s   Boarded %s/%d   Exited %s/%d",a.waitId,a.boarded or "?",a.count,a.exited or "?",a.count)
    end
    if section=="browse" then
        return if browser.role=="pickup" then "Choose pickup" elseif browser.role=="drop" then "Choose destination"
            elseif browser.progress then "Choose a location to review" else "Saved surveys / Read-only database"
    end
    if section=="travel" then return travelStatus end
    if section=="saved" then
        if not selected then return "No saved locations" end
        local t=selected.tests or {}
        local state=if selected.disabled then "Disabled" else selected.category or "Other"
        local result=if t.board=="passed" then "seated" else t.board or "untested"
        return string.format("%s   /   %s   /   %d   /   %s",records[recordIndex],state,selected.count or 1,result)
    end
    if confirmation then return "Confirm within 4 seconds" end
    if section=="finish" then
        return string.format("%s   /   %d passengers   /   %s",categories[category],survey.count,survey.tests.board)
    end
    if survey.tests.active then
        if survey.tests.board=="passed" then return "Next   Clear riders, then finish" end
        if survey.tests.board=="running" then return "Stay parked until everyone is seated" end
        return "Next   Board passengers"
    end
    if survey.name=="" then return "Next   01  Name the location" end
    if not survey.stop then return "Next   02  Capture the parked vehicle" end
    if not survey.wait then return "Next   02  Capture the waiting point" end
    if survey.tests.board=="passed" then return "Next   04  Save your results" end
    return "Next   03  Choose riders and spawn"
end

local blue,white,muted,ink={86,177,255,1},{239,244,251,1},{169,185,205,1},{11,19,32,1}
local green,amber={72,229,160,1},{255,190,72,1}
local draw=UI.draw
-- Reuse Partner's Inter atlas, with a suite-owned picture handle. Retain
-- VISE text if the atlas is unavailable or the overlay renderer is in use.
local atlas,picture
local function faceFor(bold)
    if draw.backend()=="overlay" then return nil end
    if picture==nil then
        picture=draw.picture("rydeme/media/rdyeme_glyphs.png","rydeme_survey_inter") or false
        if picture then atlas=require("rydeme/ui/glyphs") end
    end
    if not picture then return nil end
    return if bold then atlas.faces.semibold else atlas.faces.medium
end
local function layout(text,f,scale,x,y,color)
    local pen,last=0,0
    for i=1,#text do
        local c=string.byte(text,i)
        local glyph=f.glyphs[c]
        if not glyph then return nil end
        local digit=c>=48 and c<=57
        local advance=if digit then f.glyphs[48][7] else glyph[7]
        if not digit then pen+=(f.kern[last*65536+c] or 0)*scale end
        if x and glyph[3]>0 then
            local offset=glyph[5]+(advance-glyph[7])*0.5
            draw.image(picture,x+pen+offset*scale,y+glyph[6]*scale,glyph[3]*scale,glyph[4]*scale,color,
                {glyph[1]/atlas.width,glyph[2]/atlas.height,(glyph[1]+glyph[3])/atlas.width,(glyph[2]+glyph[4])/atlas.height})
        end
        pen+=advance*scale
        last=if digit then 0 else c
    end
    return pen
end
local function measure(text,size,bold)
    local f=faceFor(bold)
    return (f and layout(text,f,size/f.px)) or draw.measure(text,size,bold)
end
local function writeText(text,x,y,o)
    local f=faceFor(o.bold)
    local size=o.size
    local w=f and layout(text,f,size/f.px)
    if not w then return draw.text(text,x,y,o) end
    if w>o.max_width then
        local short=text
        repeat
            short=short:sub(1,-2)
            text=short.."..."
            w=layout(text,f,size/f.px)
        until w<=o.max_width or #short==0
        if w>o.max_width then return end
    end
    if o.align=="right" then x-=w end
    if o.capline then y-=size*0.24 end
    layout(text,f,size/f.px,x,y,o.color)
end
local function scrollBar(x,y,h,index,n,shown)
    if n<=shown then return end
    local thumb=math.max(14,h*shown/n)
    draw.rect(x,y,3,h,{36,58,88,1})
    draw.rect(x,y+(h-thumb)*(index-1)/(n-1),3,thumb,blue)
end

local function panelLine(x,y,w,text,top,size,color,bold,right,width,inset)
    writeText(text,if right then x+w-16-(inset or 0) else x+16,y+top,
        {size=size,color=color,bold=bold,align=if right then "right" else "left",max_width=width or w-32,capline=true})
end

-- Each renderer advances its own row origin. Resolve text against the
-- same current y as the row background, including nested sections.
local function drawBrowser(x,y,w)
    local function line(...) panelLine(x,y,w,...) end
    local p=popup
    local results=p and p.id=="results"
    local total=if results then p.total elseif not browser.role then #pages.browse-1 elseif browser.only then 5 else 7
    local index=if results then p.index else menu.cursor
    local pad=UI.input.device()=="pad"
    for i=0,7 do draw.rect(x,y+i*8,w,8,{14+i,42+i*4,84+i*7,1}) end
    draw.rect(x,y+62,w,2,blue)
    line("RydeME",20,30,white,true)
    line("LOCATION BROWSER",25,16,white,true,true)
    y+=64
    draw.rect(x,y,w,36,ink)
    draw.rect(x,y,4,36,blue)
    local crumb=if browser.progress then "PROGRESS" elseif browser.role=="pickup" then "PICKUP"
        elseif browser.role then "DESTINATION" else "BROWSE"
    line(if results and browser.role then "TEST  >  "..p.title else crumb.."  >  "..(if results then p.title else "LOCATIONS"),11,16,blue,true,false,w-151)
    line(index.."  /  "..total,11,16,white,true,true)
    y+=36
    local focus=editing or (not results and index==1)
    draw.rect(x,y,w,34,if focus then white else {17,25,38,1})
    local query=if editing then editing.text.."|" elseif browser.query~="" then browser.query else "Search catalog..."
    line(query,10,17,if focus then ink else muted,false,false,w-146)
    line(if editing then "Enter / Esc" else "/  or  Ctrl+F",11,15,if focus then ink else muted,true,true)
    y+=34
    local function heading(text)
        draw.rect(x,y,w,30,ink)
        line(text,9,14,blue,true)
        local left=math.ceil(measure(text,14,true))+27
        draw.rect(x+left,y+15,w-left-14,1,{46,82,125,1})
        y+=30
    end
    local function item(active,label,value,i)
        draw.rect(x,y,w,37,if active then white elseif i%2==0 then {15,21,31,0.98} else {20,28,39,0.98})
        if active then draw.rect(x,y,4,37,blue) end
        local right=if value then math.max(50,measure(value,16,true)+17) else 0
        line(label,11,18,if active then ink else white,active,false,w-right-36)
        if value then line(value,12,16,if active then ink else muted,true,true) end
        y+=37
    end
    local top=y
    if results then
        for i=p.first,math.min(p.total,p.first+p.rows-1) do
            item(i==index,p.options[i] or "Unavailable",nil,i)
        end
        scrollBar(x+w-5,top,y-top,index,total,p.rows)
    else
        local first=math.clamp(index-3,2,math.max(2,total-listRows+1))
        for i=first,math.min(first+listRows-1,total) do
            if i==first or i==6 then heading(if i<6 then "SEARCH ALL LOCATIONS" else "CATEGORIES") end
            local id=pages.browse[i+1]
            local label,value=rows[id].text,rows[id].value
            if i==2 or i>=6 then
                local n=if i==2 then 1 else i-4
                local saved=if n==1 then browser.savedCount else browser.savedCounts[filters[n]] or 0
                local count=if browser.only then browser.fullTotal elseif browser.totals[n] then browser.totals[n]+saved else nil
                label=if i==2 then browser.only or "All locations" else filters[n]
                value=(if count then tostring(count) else "...").."   >"
            elseif id=="mine" then value=browser.savedCount.."   >"
            elseif id=="dbPage" then label="Jump to DB page" end
            item(i==index,label,value,i)
        end
        scrollBar(x+w-5,top,y-top,math.max(1,index-1),total-1,listRows)
    end
    draw.rect(x,y,w,2,blue)
    draw.rect(x,y+2,w,61,ink)
    local hint=if editing then "Enter  Search     Esc / B  Cancel"
        elseif browser.near then (if pad then "D-pad  Move    A  Select    B  Back" else "Arrows  Move    Enter  Select    Esc  Back")
        elseif results then (if pad then "Left / Right  Jump 8    A  Select    B  Back" else "Left / Right  Jump 8    Enter  Select    Esc  Back")
        elseif pad then "D-pad  Move    A  Select    B  Back" else "Arrows  Move    Enter  Select    Backspace  Back"
    local note=if browser.retry then "Indexing locations..." elseif not browser.ready then "Database unavailable"
        elseif browser.size==0 then "No matches / Ctrl+F to search again"
        elseif browser.near and not markers then "Enable Point markers in Capture points"
        elseif browser.near then (if #browser.preview==0 then "No matches within 200 m of scan point"
            elseif browser.preview[1].key~=browser.focusKey then "Focus outside 200 m"
            else "Yellow focus  /  200 m")
        elseif results then "Up / Down  Scroll all matches"
        elseif index==1 then "Search by name or ID"
        elseif index==4 then "Nearby shows stops on the map and in world"
        elseif index==5 then "Jump within the filtered database"
        else "Choose a list or search with Ctrl+F"
    line(note,11,16,white,false)
    line(hint,36,15,muted,false)
end

local function drawPanel(self)
    updateBooking()
    local ids=pages[section]
    local x,y,w=32,38,444
    if section=="browse" and (not popup or popup.id=="results") then
        drawBrowser(x,y,w)
        return
    end
    local function line(...) panelLine(x,y,w,...) end
    draw.rect(x,y,w,50,{16,48,93,0.98})
    draw.rect(x,y+48,w,2,blue)
    if section=="home" or section=="testing" then
        local tools=section=="home"
        line("<  Coordinate Tools",17,19,if tools then white else muted,tools)
        line("RydeME Testing  >",17,19,if tools then muted else white,not tools,true)
        draw.rect(if tools then x else x+w/2,y+45,w/2,4,blue)
    else
        line("RydeME",16,24,white,true)
        line("Coordinate Suite",17,20,white,false,true)
    end
    y+=50
    if popup then
        local p=popup
        local danger={255,130,130,1}
        if p.id=="remove" then
            draw.rect(x,y,w,95,ink)
            line("Remove saved location?",12,20,danger,true)
            line(p.record.name,43,20,white,true)
            line(p.key,70,16,muted,false)
            y+=95
        end
        local first=firstRow(p.index,#p.options)
        if p.id~="remove" then
            draw.rect(x,y,w,38,ink)
            line(if p.id=="record" then "SAVED LOCATIONS" else p.title or rows[p.id].text,12,20,blue,true,false,w-115)
            line(p.index.."  /  "..#p.options,13,17,muted,true,true)
            y+=38
        end
        local listTop=y
        for i=first,math.min(first+listRows-1,#p.options) do
            local active=p.index==i
            draw.rect(x,y,w,37,if active then white else {18,28,43,0.98})
            draw.rect(x,y,4,37,if active then blue else ink)
            if p.id=="record" then
                local deleting=active and p.remove
                line(p.options[i],11,19,if active then ink else white,active,false,w-130)
                draw.rect(x+w-103,y+4,94,29,if deleting then {164,34,49,1} else ink)
                line("Remove",12,17,if deleting then white else danger,deleting,true,88)
            else
                line(p.options[i],11,20,if active then ink else white,active)
            end
            y+=37
        end
        scrollBar(x+w-5,listTop,y-listTop,p.index,#p.options,listRows)
        draw.rect(x,y,w,39,ink)
        local pad=UI.input.device()=="pad"
        local hint=if pad then "D-pad  Move     A  Apply     B  Cancel" else "Arrows  Move     Enter  Apply     Esc  Cancel"
        if p.id=="record" then
            hint=if p.remove then (if pad then "Left  Select     A  Review removal     B  Back" else "Left  Select     Enter  Review removal     Esc  Back")
                elseif pad then "Up / Down  Browse    A  Select    Right  Remove"
                else "Up / Down  Browse    Enter  Select    Right  Remove"
        end
        if p.id=="dbPage" and #p.options>10 then
            hint=if pad then "Up/Down  1    Left/Right  10    A  Go    B  Back" else "Up/Down  1    Left/Right  10    Enter  Go    Esc  Back"
        elseif p.id=="report" or p.id=="checklist" then
            hint=if pad then "D-pad  Review     A  Select     B  Back" else "Arrows  Review     Enter  Select     Backspace  Back"
        end
        line(hint,13,16,muted,false)
        return
    end
    draw.rect(x,y,w,37,ink)
    line(ids[1],12,18,blue,true)
    line(self.cursor.."  /  "..(#ids-1),12,17,muted,true,true)
    y+=37
    local first=firstRow(self.cursor,#ids-1)+1
    for i=first,math.min(#ids,first+listRows-1) do
        local r=rows[ids[i]]
        local active=i-1==self.cursor
        local bg=if active then white elseif i%2==0 then {16,24,36,0.97} else {21,30,43,0.97}
        draw.rect(x,y,w,39,bg)
        if active then draw.rect(x,y,4,39,blue) end
        local fg=if active then ink else white
        local value=r.value
        local tint=if active then ink else muted
        if r.kind=="link" then value=(if value then value.."   " else "")..">"
        elseif r.kind=="toggle" then
            value=if r.on then "ON" else "OFF"
            if r.on and not active then tint=green end
        elseif value=="Set  >" and not active then tint=green end
        local width=math.min(w-48,measure(r.text,21,active)+12)
        line(r.text,12,21,fg,active,false,width)
        local list=r.kind=="choice" or r.kind=="toggle" or r.id=="results" or r.id=="search"
            or r.id=="pickup" or r.id=="drop" or r.id=="stop" or r.id=="wait" or r.id=="entrance"
            or r.id=="bookLog" or r.id=="savedLog" or r.id=="directLog" or r.id=="checklist"
        local inset=if list then 22 else 0
        if list then
            for i=0,2 do draw.rect(x+w-27+i*2,y+17+i*2,12-i*4,2,if active then ink else blue) end
            if value then
                value=value:gsub("%s*>%s*$","")
                if value=="" then value=nil end
            end
        end
        if value then line(value,13,19,tint,active,true,w-width-32-inset,inset) end
        y+=39
    end
    draw.rect(x,y,w,2,blue)
    draw.rect(x,y+2,w,108,ink)
    local r=rows[ids[self.cursor+1]]
    if editing then
        local text=editing.text
        while #text>0 and measure(text.."|",22)>w-34 do text=text:sub(2) end
        line(if editing.id=="name" then "LOCATION NAME" elseif editing.id=="search" then "SEARCH LOCATIONS" else "X, Y, GROUND Z, HEADING",13,17,blue,true)
        line(text.."|",39,22,white,false)
        line(if editing.invalid then "Invalid / use -1976.6,-916.7,1.9,270" else "Enter   Apply    Esc / B   Cancel    Ctrl+Back   Clear",78,17,muted,false)
    else
        local help=if r.kind=="choice" and r.value and measure(r.value,19)>230 then r.value else r.help
        line(guide(),12,18,blue,true)
        local warning=logbook.warning and vise.time.clock()<logbook.warnUntil and logbook.warning
        line(if section=="travel" then target.label else warning or status,37,18,white,false)
        line(help,62,17,muted,false)
        local pad=UI.input.device()=="pad"
        line(if pad then "Stick   Walk     D-pad   Menu     A   Select     B   Back" else "WASD  Walk    Arrows  Move    Enter  OK    Esc  Back",86,15,muted,false)
    end
end

-- Native waypoint-style pins only. VISE's verified HUD colors for this build.
-- Never set the player's waypoint or start a GPS route.
local colors={stop=0x333FC632,wait=0x96085F9C,entrance=0x41DD2EAF}
local pins={}
local function visiblePoints()
    if not enabled or not markers then return nil end
    if booking.active then return nil end
    if UI.busy() and section=="browse" and browser.near then return {nearby=browser.preview} end
    if UI.busy() and section=="booking" then return booking.pickup and booking.pickup.record end
    if UI.busy() and section=="saved" then
        if selected and not selected.disabled then return selected end
        return nil
    end
    return survey
end
local function removeOwned(pin,generation)
    local handle=pin.handle
    pin.handle=nil
    if not handle or generation~=pin.generation then return end
    local ok,x,y,z=U.call("MAP::GET_BLIP_COORDS","i32->v3",handle)
    local q=pin.point
    if not ok or type(x)~="number" or type(y)~="number" or type(z)~="number"
        or math.abs(x-q.x)>0.25 or math.abs(y-q.y)>0.25 or math.abs(z-q.z)>0.25 then return end
    local b=buffer.create(4)
    buffer.writei32(b,0,handle)
    U.call("MAP::REMOVE_BLIP","buf->",b)
end
local function syncMap(points)
    local generation
    local wanted={}
    if points and points.nearby then
        for i,e in points.nearby do wanted[e.key]=e.record.stop end
    elseif points then
        wanted.stop,wanted.entrance=points.stop,points.entrance
        for _,q in waiting(points) do wanted[q.id]=q end
    end
    for id in wanted do pins[id]=pins[id] or {} end
    for id,pin in pins do
        local q=wanted[id]
        local color=if points and points.nearby then
            (if browser.focusKey==id then colors.wait else colors.entrance)
            else colors[id] or colors.wait
        if q==pin.point then
            if pin.handle and pin.color~=color and q then
                U.call("MAP::_BLIP_OVERRIDE_COLOUR","i32,b,u32->b",pin.handle,true,color)
                pin.color=color
            end
            continue
        end
        if generation==nil then
            local ok,g=pcall(vise.gameui.save_get,"Ober Pro Stats")
            if not ok or type(g)~="number" then return end
            generation=g
        end
        removeOwned(pin,generation)
        pin.point,pin.generation=q,generation
        if not q or not Travel.valid(q) then pins[id]=nil continue end
        pin.color=color
        local ok,id=U.call("MAP::BLIP_ADD_FOR_COORDS","u32,v3->i32",0x85C4987B,q.x,q.y,q.z)
        if not ok or type(id)~="number" or id==0 then continue end
        pin.handle=id
        U.call("MAP::_BLIP_OVERRIDE_COLOUR","i32,b,u32->b",id,true,color)
        U.call("HUD::SET_BLIP_SCALE","i32,f32->b",id,0.75)
    end
end
-- Projection is limited to four browser stops. Draw the menu first so
-- world pins never displace controls under VISE's shared sprite budget.
-- Keep the projected pin in place. Move the nameplate when stops share
-- a screen position (for example, different terminal decks).
local function placeName(pin,w,width,height,occupied)
    local function fits(x,y)
        if y<6 or y+27>height-6 or (x<486 and y<600) then return false end
        for _,b in occupied do
            if x<b.x+b.w+3 and x+w+3>b.x and y<b.y+b.h+3 and y+30>b.y then return false end
        end
        return true
    end
    for step=0,12 do
        for _,y in {pin.y-54-step*31,pin.y+32+step*31} do
            local left=if y<600 then 486 else 6
            if left+w>width-6 then continue end
            local x=math.clamp(pin.x-w*0.5,left,width-w-6)
            if fits(x,y) then
                table.insert(occupied,{x=x,y=y,w=w,h=27})
                return x,y
            end
        end
    end
end

function menu:draw()
    drawPanel(self)
    if section~="browse" or not browser.near or not enabled or not markers or booking.active
        or editing or not UI.hooks.world_to_screen then return end
    local width,height=draw.width(),draw.height()
    local visible,occupied={},{}
    for _,e in browser.preview do
        local q=e.record.stop
        local sx,sy=UI.hooks.world_to_screen(q.x,q.y,(q.groundZ or q.z)+1.2)
        if not sx or not sy or sx<=0 or sy<=0 or sx>=1 or sy>=1 then continue end
        local x,y=sx*width,sy*height
        if x<486 and y<600 then continue end
        table.insert(visible,{x=x,y=y,name=e.record.name,color=if e.key==browser.focusKey then amber else white})
        table.insert(occupied,{x=x-10,y=y-19,w=20,h=47})
    end
    -- Share the remaining glyph budget across all visible names. Draw
    -- leaders first so a line can never run through another stop's text.
    local budget=359-draw.count()-4*#visible
    for i,pin in visible do
        local n=#visible-i+1
        local limit=math.floor(budget/n)
        if limit<4 then break end
        local name=pin.name
        if #name>limit then
            local cut=limit-2
            while cut>1 and math.floor(string.byte(name,cut)/64)==2 do cut-=1 end
            name=name:sub(1,cut-1).."..."
        end
        budget-=#name
        local w=math.min(316,math.ceil(measure(name,16,true))+18)
        local x,y=placeName(pin,w,width,height,occupied)
        if not x then continue end
        local endX=math.clamp(pin.x,x+5,x+w-5)
        local endY=if y<pin.y then y+27 else y
        draw.line(pin.x,pin.y-6,endX,endY,2,pin.color)
        draw.rect(pin.x-5,pin.y-11,10,10,ink)
        draw.rect(pin.x-3,pin.y-9,6,6,pin.color)
        pin.left,pin.top,pin.w,pin.name=x,y,w,name
    end
    for _,pin in visible do
        if pin.left then
            draw.rect(pin.left,pin.top,pin.w,27,ink)
            writeText(pin.name,pin.left+8,pin.top+7,{size=16,color=pin.color,bold=true,max_width=pin.w-16,capline=true})
        end
    end
end
UI.hud(function()
    if not enabled or not hud then return end
    if vise.gameui.phone and vise.gameui.phone.is_open then
        local ok,open=pcall(vise.gameui.phone.is_open)
        if ok and open then return end
    end
    if UI.busy() and (section~="points" or popup) then return end
    local q,cab=sample()
    local x=draw.width()-480
    if UI.busy() then
        draw.rect(x,56,444,40,ink)
        draw.rect(x,56,4,40,blue)
        writeText(if q then string.format("X %.2f   Y %.2f   Z %.2f   H %.1f",q.x,q.y,q.z,q.heading)
            else "Position unavailable",x+16,64,{size=20,max_width=412,color=white})
        return
    end
    draw.rect(x,56,444,78,ink)
    draw.rect(x,56,4,78,blue)
    writeText((if cab then "Vehicle" else "On foot").."   /   "..status,x+16,64,
        {size=20,bold=true,max_width=410,color=blue})
    writeText(if q then string.format("X %.2f   Y %.2f   Z %.2f   H %.1f",q.x,q.y,q.z,q.heading)
        else "Position unavailable",x+16,96,{size=20,max_width=412,color=white})
end)

local down,wasBusy=false,false
local nextMenu,nextTest=0,0
vise.on_tick(function(dt)
    local now=vise.time.clock()
    local key=vise.input.is_down("F2")
    if key and not down then
        if UI.busy() then UI.close_all() else
            if enabled and section=="browse" and browser.near then
                resetNearbyScope()
                browser.near=sample()
                browser.load()
            end
            UI.focus(menu)
        end
    end
    down=key
    if confirmUntil and now>confirmUntil then confirmation,confirmUntil=nil,nil status="Cancelled" dirty=true end
    if now>=nextMenu then
        nextMenu=now+(if enabled then 0.1 else 0.2)
        bridge:poll()
        if bridge:is_dirty() then bridge:sync() end
    end
    if enabled and booking.active and now>=booking.nextPoll then booking.poll() end
    if browser.pendingStop and now>=browser.warnAt then
        if enabled and browser.pendingStop==survey.stop and not survey.tests.active and not booking.active then
            browser.warn(browser.pendingStop)
            dirty=true
        else browser.pendingStop=nil end
    end
    if enabled and section=="browse" and UI.busy() and not popup and not editing then
        if browser.retry and now>=browser.retry then browser.load()
        elseif not browser.retry then browser.countNext() end
    end
    if survey.tests.active and now>=nextTest then
        nextTest=now+0.25
        local previous,t=status,survey.tests
        test("status")
        if status~=previous or not survey.tests.active or t.spawned~=survey.tests.spawned
            or t.seated~=survey.tests.seated then dirty=true end
    end
    if Travel.active() then
        local message=Travel.tick()
        if message then travelStatus,dirty=message,true end
    end
    local busy=UI.busy()
    if busy or wasBusy or hud then UI.tick(dt) end
    if dirty or wasBusy~=UI.busy() or busy~=UI.busy() then syncMap(visiblePoints()) end
    if dirty then refresh() end
    wasBusy=busy
end)
vise.on_unload(function() Travel.cancel() clear() syncMap(nil) end)
