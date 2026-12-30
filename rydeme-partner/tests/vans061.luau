local V=require("rydeme/vans/control")
local P=require("rydeme/career/profiles")
local function see(word)
    table.clear(lines)
    frame(.35)
    check(lines[word],"missing "..word)
end
open()
vise.input.is_down=function() return false end
vise.input.pad_is_down=vise.input.is_down
local main=Stats.now
local money=main.money
check(not lines["RydeVans only"],"normal profile")
tabs(-2)
for i=1,6 do move(40) end
selectRow() move(40) move("DPAD_DOWN") selectRow() selectRow()
see("RydeVans only")
-- Use the same checked road planner, placement, dispatcher, boarding,
-- walking, exit, ownership and payment modules as an ordinary Group.
Pick.choose_tick=chooseRoad
Pick.pavement=function(q) return q end
loaded["rydeme/passengers/donor"].get=function() return "donor",1 end
local function restore(id)
    local actual=loaders["rydeme/"..id]()
    local shared=loaded["rydeme/"..id]
    for k,v in actual do shared[k]=v end
    return shared
end
restore("locations/doors")
restore("locations/nav")
restore("locations/spot")
restore("passengers/walk")
local board=restore("passengers/boarding")
restore("passengers/exit")
local fare=restore("passengers/fare")
local release=fare.release
fare.release=function(p,...)
    releases[p]=(releases[p] or 0)+1
    return release(p,...)
end
local cleanup=require("rydeme/passengers/cleanup")
local point={x=-2203.6,y=-781.2,z=1.9}
local paths,positions,requests,entered={},{},{},{}
local baseline=vise.native.call
local failedSeat,blockAfter
local stall,detour,walkCalls=false,false,0
local wrongDriver=false
local layout=0xE67690A6
local rescore,initialPlan
local crowd,roadHits=0,0
local leadBlock
local expand,ringSeen
local exhausted,prior,outer,flex
local delayed,delayUntil,placedTime,delayDone
local walkFail,walkRing,walkAttempts,walkFlex,anchors
-- Simulate the deferred provider window between acceptance and submission.
local manager=loaded["rydeme/passengers/manager"]
local make,find=manager.make_fare,manager.find_spawn
local invalidate,pending
manager.make_fare=function(r)
    if not r.ordinal then
        check(r.localLead and #r.party.holds==r.info.pax,"all seats held before first submission")
    end
    if expand and r.ordinal==3 then
        local d=U.distance(expand.spot,r.spot)
        check(ringSeen==3 and d>6 and d<=10 and r.waited>5,"outer recovery after exhausted inner walks")
        expand=nil
        delayed,delayUntil,placedTime=r,U.clock+5.2,r.waited
        r.phase="find"
        return true
    end
    if invalidate and r.ordinal==4 then
        check(r.placementV2 and not pending,"shared reservation")
        pending,r.phase=r,"find"
        return true
    end
    return make(r)
end
manager.find_spawn=function(r)
    if delayed and delayed==r then
        check(placedTime==r.waited and r.requests==1,"Party.tick freezes search during creation")
        if U.clock<delayUntil then return nil end
        check(not r.checkPlacement(r.spot),"late position still valid")
        delayed,delayDone,r.phase=nil,true,"pickup"
        local trip=Ride.trip()
        check(trip.party.members[2].confirmed~=nil and trip.confirmed~=nil and not trip.dest,"boarding during recovery")
        local peds=loaded["rydeme/passengers/peds"]
        local passer=peds.passer_by
        peds.passer_by=function() return "donor",1 end
        r.appearanceDonor,r.recovering=true,true
        r.spawn_at={x=r.spot.x+57,y=r.spot.y,z=r.spot.z}
        check(not make(r) and #requests==2,"reject distant donor placement")
        r.spawn_at=nil
        check(make(r) and r.source=="donor","single deferred donor submission")
        peds.passer_by=passer
        return nil
    end
    if pending and pending==r then
        blockAfter=3
        r.placementFailure=r.checkPlacement(r.spot)
        blockAfter=nil
        check(r.placementFailure=="ped or unknown" and #requests==3,"pre-submit occupancy")
        pending,invalidate,r.phase=nil,false,"pickup"
        return nil
    end
    local result=find(r)
    if rescore and r.ordinal==2 and r.fare then
        initialPlan=table.clone(rescore.party.seats)
        local old=board.groupDoor(cab,initialPlan[2]).goal
        positions[r.fare]={x=point.x+(if old.r<0 then 4 else -4),y=point.y-1,z=point.z}
    end
    if stall and r.ordinal==4 and r.fare then
        positions[r.fare]={x=point.x-4,y=point.y+2,z=point.z}
    end
    return result
end
local lastAsk=-math.huge
local function distance(a,b) return U.distance(a,b) end
loaded.vise_helpers.entity_coords=function(p)
    local q=if seatOf[p] then point else positions[p] or point
    return true,q.x,q.y,q.z
end
loaded["rydeme/locations/doors"].offset=function(_,r,f,z)
    return {x=point.x+r,y=point.y+f,z=point.z+z}
end
loaded["rydeme/passengers/peds"].scan=function(px,py,_,radius,kind)
    if kind==1 then
        if walkFail and #roster==2 then return {size=1,handles={"visitor"}} end
        if expand and #roster==2 then
            local d=U.distance(expand.spot,{x=px,y=py})
            local ring=if d<=3 then 1 elseif d<=6 then 2 else 3
            check(ring>=ringSeen and ring<=ringSeen+1 and d<=10,"ordered actual candidate distances")
            ringSeen=ring
            if ring<3 then return {size=1,handles={'visitor'}} end
        end
        if leadBlock==true and #roster==0 then
            leadBlock={x=px,y=py}
            return {size=1,handles={"visitor"}}
        end
        if crowd>0 and #roster==1 then
            crowd-=1
            return {size=1,handles={'visitor'}}
        end
        if blockAfter and #roster>=blockAfter then
            if exhausted then
                local r=exhausted.party.members[4]
                local d=U.distance(exhausted.spot,{x=px,y=py})
                if r.stage<=2 then
                    if d>6 and d<=10 then outer=true end
                else
                    check(outer,"fallback follows outer ring")
                end
            end
            return {size=1,handles={'visitor'}}
        end
        for _,q in positions do
            if (px-q.x)^2+(py-q.y)^2<radius^2 then return {size=1,handles={'visitor'}} end
        end
    end
    return {size=0,handles={}}
end
local errors={}
-- Native calls are protected by pcall, so retain assertion failures outside them.
local function verify(ok,why)
    if not ok then table.insert(errors,why) end
end
vise.native.call=function(n,s,a,b,c,d,...)
    if wrongDriver and n=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" and b==-1 then return "visitor" end
    if n=="VEHICLE::_GET_NUM_AVAILABLE_VEHICLE_SEATS" then return 6 end
    if n=="VEHICLE::GET_VEHICLE_LAYOUT_HASH" then return layout end
    if n=="ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME" then return 1 end
    if n=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then return 0,1,0 end
    if n=="VEHICLE::_GET_ENTRY_POINT_POSITION" then
        return point.x+(if c%2==1 then -1.7 else 1.7),point.y+(if c==0 then 1 else -1),point.z
    end
    if n=="ENTITY::DOES_ENTITY_EXIST" or n=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then
        if positions[a] then return true end
    end
    if n=="PATH::NAVMESH_REQUEST_PATH" then
        verify(U.clock-lastAsk>=1.1,"navigation rate")
        lastAsk=U.clock
        paths[0]={{b,c,d},{...}}
        if walkFail and #roster==2 and walkFail.party.members[3] and walkFail.party.members[3].stage<=2 then
            local x,y=...
            local dist=distance(walkFail.spot,{x=x,y=y})
            local ring=if dist<=3 then 1 elseif dist<=6 then 2 else 3
            verify(dist<=10 and ring>=walkRing and ring<=walkRing+1,"actual failed walk order")
            walkRing=ring
            walkAttempts+=1
            paths[0].fault=if walkAttempts%2==1 then "timeout" else "none"
        end
        return 0
    end
    if n=="PATH::_NAVMESH_REQUESTED_PATH_QUERY_STATUS" then return if paths[a].fault=="timeout" then 2 else 1 end
    if n=="PATH::_NAVMESH_REQUESTED_PATH_WAYPOINTS_FOUND" then return paths[a].fault~="none" end
    if n=="PATH::_NAVMESH_REQUESTED_PATH_NUM_WAYPOINTS" then return 2 end
    if n=="PATH::_NAVMESH_REQUESTED_PATH_WAYPOINT_BY_INDEX" then return table.unpack(paths[a][b+1]) end
    if n=="PATH::_NAVMESH_CLEAR_REQUESTED_PATH" then paths[a]=nil return end
    if n:find("PATH::") and n:find("SIMULATED_ROUTE") then return road(n,s,a,b,c,d,...) end
    if n=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then buffer.writef32(d,0,c-2.5) return true end
    if n=="PATH::IS_POINT_ON_ROAD" and #roster==4 and roadHits>0 then
        roadHits-=1
        return true
    end
    if n=="VISE::_CREATE_PED" then
        local at={x=b,y=c,z=d,t=U.clock}
        for _,other in requests do
            verify(U.clock-other.t>=1.5 and distance(at,other)>=1.25,"distinct staggered spawns")
        end
        table.insert(requests,at)
        positions[string.char(65+#roster)]=at
    elseif n=="TASK::TASK_FOLLOW_NAV_MESH_TO_COORD" then
        if stall and a=="D" then
            walkCalls+=1
            if buffer.readf32(b,12)>point.y+3 then detour=true end
            if not detour or stall=="permanent" then return end
        end
        positions[a]={x=buffer.readf32(b,8),y=buffer.readf32(b,12),z=buffer.readf32(b,16)}
        return
    elseif n=="TASK::TASK_ENTER_VEHICLE" then
        verify(not entered[a] and not occupants[d] and board.atDoor(cab,a,d),"entry at assigned door")
        entered[a]=d
        if failedSeat==d then return end
    elseif n=="TASK::TASK_LEAVE_VEHICLE" then
        exits[a]=(exits[a] or 0)+1
        vacate(a)
        return
    end
    return baseline(n,s,a,b,c,d,...)
end
model,class,seats=V.model,12,7
check(Group.capacity(cab)==3,"normal capacity unchanged")
for i=1,5 do move(40) end
selectRow()
check(V.enabled(),"van filter")
check(V.size(model)==5 and V.size("other")==0,"highest verified load only")
check(V.party(1,false,.30)=="Business" and V.party(2,false,.30)=="Family"
    and V.party(2,true,.41)=="Tourists" and V.party(2,false,.41)=="Family","direction and time cues")
do
    local old=model
    model="0xBCAF15C845737BDD"
    check(Tiers.check(cab,true).reason and Group.capacity(cab)<=3,"unverified van excluded")
    model=old
    layout=0
    check(Tiers.check(cab,true).reason,"wrong layout rejected")
    layout=0xE67690A6
    doors=5
    check(Tiers.check(cab,true).reason,"wrong body rejected")
    doors=6
    check(not Tiers.check(cab,true).reason and Group.capacity(cab)==5,"control layout restored")
    check(#require("rydeme/vehicles/cabs").vanOrder(6)==0,"no unsupported assignment")
end
do
    local journal=require("rydeme/notifications/journal")
    local pref=require("rydeme/storage/preferences")
    local custom=pref.messages.group
    local info={test=true,kind="Group",pax=5,party="Family",rideId="RydeVans",context={arriving=true}}
    local function text()
        journal.passenger({info=info})
        return journal.messages[1].body
    end
    pref.messages.group=nil
    local arrivals=text()
    check(string.find(arrivals,"terminal") or string.find(arrivals,"arrivals"),"terminal pickup text")
    info.context.arriving=false
    check(string.find(text(),"hotel"),"departure pickup text")
    pref.messages.group={"Meet us by the side door."}
    check(text()==pref.messages.group[1],"custom group message preserved")
    pref.messages.group=custom
    journal.clearMessages()
    local original=P.value
    P.value=function(i) return if i==11 then "Off" else original(i) end
    check(not journal.sampleShift(),"comparison respects Diagnostics Off")
    P.value=original
    local metric=journal.sampleShift()
    local xl={rideId="Economy XL",kind="Group",test=true}
    journal.sampleOffer(metric,xl)
    local r={row={status="Completed",service="Economy XL",total=72,gross=70,riders=3,tip=2,late=0,damage=0,surge=1},start=U.clock}
    local j={info=xl,ticket={id=900,simulated=true,meters=1050},pickup={slot=123},record=r}
    journal.sampleStart(metric,j,point,100,456)
    journal.samplePosition(r,{x=point.x+10,y=point.y,z=point.z})
    r.sample.depart=U.clock
    journal.samplePosition(r,point)
    check(r.sample.loaded==10 and r.sample.empty==10,"sampled XL approach and service distance")
    journal.sampleEnd(metric,j)
    journal.sampleEnd(metric,j)
    check(metric.total==72 and metric.accepted==1 and metric.completed==1 and not r.row.sample,"XL sample once outside receipt")
    check(#logs[#logs-1]<256 and #logs[#logs]<256 and string.find(logs[#logs-1],"1/2 Completed")
        and string.find(logs[#logs],"2/2 party=- route=123/456",1,true),"paired XL outcome")
    journal.sampleStop(metric)
    check(string.find(logs[#logs],"compare shift service=RydeXL") and string.find(logs[#logs],"net=72"),"XL shift ledger")
    journal.sampleOffer(metric,{test=true,kind="Solo",rideId="Economy XL"})
    journal.sampleStop(metric)
    check(string.find(logs[#logs],"net_per_min=-1",1,true),"mixed shifts excluded from rate")
end
local atAirport={x=-2303.6,y=-781.2,z=1.9}
local function checkRoute(from)
    return run(C.new(from,10,true,"Group",500,2000,800,"RydeVans"))
end
-- Independently check every admitted R1 record, including its gate and
-- waiting point. Sample the real planner with synthetic road responses.
local stops={5585,5609,5617,6185,2809,10177,10881,10889,10897}
local places={}
do
    local labels={2399358804,10771277,3708159973,3399453374,4232603721,1891775694,1001873603,1136289922,1025596098}
    local gates={0,0,0,52,119,65,19,45,10}
    local function pair(a,b)
        return places[a.slot] and places[b.slot] and a.tag+b.tag==3
    end
    for i,slot in stops do
        local row,tag=C.resolve(slot)
        local d=Pick.contextPlace(row,false,true)
        check(d and Pick.contextPlace(row,true,true) and d.label==labels[i],"accessible R1 stop")
        check(tag==(if i<=3 then 1 else 2) and (i>3 or d.z==1.9),"terminal level or hotel")
        check(d.wait and distance(d,d.wait)>=2 and distance(d,d.wait)<=10 and math.abs(d.z-d.wait.z)<.5,"local wait")
        check(d.gate_m==gates[i] and (if i<=3 then not d.gate else d.gate and distance(d,d.gate)<=d.gate_m+1),"road access")
        places[slot]=d
    end
    math.randomseed(78061)
    local count=0
    for i,slot in stops do
        local seen={}
        for trial=1,96 do
            local p=checkRoute(places[slot])
            check(not p.reason and p.pick.length==0 and p.pick.result.slot==slot and p.dest.length>=500
                and p.dest.length<=7000 and p.context.accommodation=="Hotel" and not p.chain,"checked single transfer")
            local a,b=p.pick.result,p.dest.result
            check(pair(a,b),"allowlisted opposite tags")
            local expected=distance(a.gate or a,b.gate or b)*1.2+a.gate_m+b.gate_m
            check(math.abs(p.dest.length-expected)<.1,"planner uses both gate legs")
            if not seen[b.slot] then count+=1 seen[b.slot]=true end
        end
        for j,to in stops do
            check((seen[to]==true)==((i<=3)~=(j<=3)),"every legal direction only")
        end
    end
    local nearby={}
    for i=1,64 do
        local p=checkRoute(point)
        check(not p.reason and p.pick.length>0 and pair(p.pick.result,p.dest.result),"checked approach")
        nearby[p.pick.result.slot]=true
    end
    check(nearby[5585] and nearby[5609] and nearby[5617] and nearby[6185],"varied pickups within band")
    check(C.new(point,10,true,"Solo",500,2000,800,"RydeVans").reason,"no solo")
    check(checkRoute({x=20000,y=20000,z=0}).reason,"no unbounded approach")
    for _,bad in {"long","gap","empty"} do
        fault=bad
        check(checkRoute(atAirport).reason,"reject "..bad.." routes")
    end
    fault=nil
    local host=vise.native.call
    vise.native.call=function(name,sig,id,...)
        -- The Central curb has no working route to any hotel. Other
        -- airport bays are still reachable and can dispatch normally.
        if name=="PATH::SIMULATED_ROUTE_GET_ETA" and math.abs(roads[id].x-atAirport.x)<.1
            and (roads[id].u>-2000 or roads[id].u<-3000) then return 9500 end
        return host(name,sig,id,...)
    end
    local retry=checkRoute(atAirport)
    check(not retry.reason and retry.skipped[5585] and retry.pick.result.slot~=5585 and retry.pick.length>0
        and retry.dest.length>=500,"new checked pickup when onward routes fail")
    vise.native.call=host
    -- With alternatives available a reversal used to be last, even after
    -- settlement. Check both outcomes and keep the checked-route requirement.
    local reversals=0
    for i=0,99 do
        local p=C.new(atAirport,8,true,"Group",500,2000,800,"RydeVans",1,6185,5585)
        p.completed={from=6185,to=5585,roll=i/100}
        run(p)
        check(not p.reason and p.period==1 and p.context.arriving and p.dest.length>=500,"validated airport return")
        if p.dest.result.slot==6185 then reversals+=1 end
    end
    check(reversals==30,"return draw gives both reversals and alternatives")
    local p=C.new(atAirport,19,true,"Group",500,2000,800,"RydeVans",1,6185,5585)
    run(p)
    check(p.dest.result.slot~=6185,"no boost from an unaccepted offer")
    print("RydeVans checked directions",count)
end
-- Keep the original two-stop fault cases deterministic by making all
-- other locations unavailable in the decoder, as on a restricted network.
local decode=Pick.contextPlace
local pinnedPickup
local function originalPair(row,drop,...)
    if pinnedPickup and not drop and row[10]~=pinnedPickup then return end
    if row[10]==2399358804 or row[10]==3399453374 then return decode(row,drop,...) end
end
Pick.contextPlace=originalPair
-- Session 72. Keep the actual dispatcher, candidate decoder and route judge.
-- Only the simulated road length and empty planner responses are injected.
do
    local host=vise.native.call
    local approachLength
    local nearHotel={x=-1685.1,y=-515.8,z=2.2}
    local nearAirport={x=-2303.6,y=-481.2,z=1.9}
    local atHotel={x=-1685.1,y=-815.8,z=2.2}
    vise.native.call=function(name,sig,id,...)
        if name=="PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING" then
            local y,z,out=...
            buffer.writef32(out,0,id)
            buffer.writef32(out,4,y)
            buffer.writef32(out,8,z)
            return true
        end
        if approachLength and name=="PATH::SIMULATED_ROUTE_GET_ETA" and roads[id].u>-2000 then
            return approachLength
        end
        return host(name,sig,id,...)
    end
    pinnedPickup=3399453374
    for _,length in {1100,1200} do
        approachLength=length
        local trip=checkRoute(nearHotel)
        check(not trip.reason and trip.pick.result.slot==6185 and trip.dest.result.slot==5585
            and trip.pick.length>=length and trip.pick.length<1800,"Banner widened checked approach")
        local normal=Pick.contextChoice(nearHotel,{{trip.pick.result},{},{},{},{}},"pick",800)
        for i=1,200 do
            Pick.choose_tick(normal,1/60)
            if normal.done then break end
        end
        check(normal.done and not normal.result and not next(roads),"ordinary first round unchanged")
    end
    approachLength=2000
    check(checkRoute(nearHotel).reason,"approach still bounded")
    approachLength=nil
    for _,from in {nearAirport,atHotel} do
        pinnedPickup=if from==nearAirport then 2399358804 else 3399453374
        fault="empty"
        for i=1,3 do
            local trip=checkRoute(from)
            check(trip.reason and trip.probes==2,"empty routes rejected and retried")
        end
        fault=nil
        local trip=checkRoute(from)
        check(not trip.reason and trip.dest.length>0 and trip.dest.result.slot==(if from==atHotel then 5585 else 6185)
            and trip.pick.result.slot==(if from==atHotel then 6185 else 5585),"VCIA recovers in either direction")
    end
    -- Ordinary fixed tests retain their existing exclusion after a retry.
    local restorePlanner=Pick.isolate()
    local hotel=checkRoute(nearHotel).pick.result
    local function ordinary()
        local c=Pick.contextChoice(nearHotel,{{hotel},{},{},{},{}},"pick",800)
        c.singleTest=true
        for i=1,400 do
            Pick.choose_tick(c,1/60)
            if c.done then break end
        end
        check(c.done and not c.result and not next(roads),"ordinary exclusion")
        return c.attempts
    end
    fault="empty"
    check(ordinary()==2,"ordinary retry still checked")
    fault=nil
    check(ordinary()==0,"ordinary exclusion persists")
    restorePlanner()
    vise.native.call=host
end
pinnedPickup=2399358804
fault="gap"
check(checkRoute(atAirport).reason,"at the curb still requires a checked passenger route")
fault=nil
local upstairs=table.clone(atAirport)
upstairs.z+=8
local before=issued
checkRoute(upstairs)
check(issued>before,"wrong level requires a road approach")
local returnTrip=checkRoute(atAirport)
check(returnTrip.pick.length==0 and returnTrip.dest.length>500 and not returnTrip.reason,"verified return journey")
check(not Tiers.check(cab,true).reason,"eligible Shuttle")
warp=true
check(Tiers.check(cab,true).reason,"warp-only seats rejected")
warp=false
selectRow()
see("Sign-in pending")
local issuedAtSignIn=issued
fault="empty"
close()
local function waitFor(predicate,why,limit)
    if predicate() then return end
    for i=1,limit or 600 do
        frame(.1)
        if predicate() then return end
    end
    print(table.concat(logs," | ",math.max(1,#logs-15)))
    error(why.." / "..Ride.doing())
end
local function request(n)
    waitFor(function() return Offer.peek() and Offer.peek().started end,"RydeVans offer")
    local card=Offer.peek()
    check(card.info.rideId=="RydeVans" and card.info.kind=="Group" and card.info.pax==n and card.info.test,"only RydeVans")
    local info=card.info
    check(info.context.shuttleParty==info.party and info.party and info.purpose=="Airport transfer","party locked on offer")
    check(info.displayPurpose==(if info.context.arriving then "Airport arrival" else "Airport departure")
        and string.find(info.note,"No payout",1,true),"direction and simulation disclosure")
    return card
end
local maximum=V.size
local load=4
local function accept(n)
    local card=request(n)
    Offer.respond(card,"accept")
    frame(.1)
    local j=Ride.trip()
    check(j and j.phase=="pickup" and j.ticket.simulated and j.ticket.pair and j.record.row.riders==n,"normal ticket")
    check(target==j.pickup and not j.via and not j.chain,"single GPS pickup")
    load=9-n
    return j
end
local function released()
    check(not next(roads),"booking route queries released")
    -- After exit the host takes over ambient tasks. Run the actual release
    -- queue until all guards have positive outside evidence and hand off.
    local mind=loaded["rydeme/passengers/mind"]
    mind.busy=function() return "ambient task" end
    waitFor(function()
        for _,ped in roster do if cleanup.guard(ped) then return false end end
        return true
    end,"ordinary cleanup handoff",30)
    mind.busy=nil
    check(not next(paths),"pedestrian paths released")
    for _,ped in roster do
        check(releases[ped]==1 and not cleanup.guard(ped),"released once "..ped)
    end
    check(#errors==0,table.concat(errors,", "))
    for _,t in {roster,positions,requests,entered,seatOf,occupants,releases,exits} do table.clear(t) end
end
local function cleaned()
    released()
    check(main.money==money and credits==0,"no real payout")
end
local function travel(a,b)
    for i=1,30 do
        point={x=a.x+(b.x-a.x)*i/30,y=a.y+(b.y-a.y)*i/30,z=a.z+(b.z-a.z)*i/30}
        frame(.2)
    end
end
-- Let the shared online dispatcher reject a transient route. No offer
-- or tight retry loop while the normal search backoff is in effect.
waitFor(function() return issued>issuedAtSignIn and not next(roads) end,"empty pickup returned")
local rejectedAt=issued
fault=nil
for i=1,80 do frame(.1) end
check(not Offer.peek() and issued==rejectedAt,"failed pickup respects normal backoff")
local card=request(5)
-- Reproduce the historical four/five fault matrix with a fixture-only
-- capacity override. The live service has no load override or alternator.
V.size=function() return load end
check(issued>=rejectedAt+2,"new checked pickup and destination after retry")
Offer.respond(card,"decline") frame(.1)
check(not Ride.trip(),"decline stays on shift")
-- Isolate dev.2 return regressions. Only this historical fault matrix and
-- location replay inject the old policy. Restore the shipping policy below.
local afterDrop=C.afterDrop
C.afterDrop=function(p,slot)
    p.completed={from=p.previousPickup,to=slot,roll=math.random()}
end
local previousStop
for leg,n in {4,5,4,5} do
    if leg==2 then roadHits=1 elseif leg==3 then crowd,leadBlock=2,true elseif leg==4 then invalidate=true end
    local j=accept(n)
    pinnedPickup=nil
    local acceptedAt=U.clock
    if leg==2 then expand,ringSeen=j,0 end
    check(j.pickup.slot==(if n==4 then 5585 else 6185),"controlled pickup")
    if previousStop then
        check(j.pickup.slot==previousStop and distance(point,j.pickup)<0.01,"automatic return from the same stop")
    end
    if leg==1 then
        waitFor(function() return #roster==n end,"all four spawned on approach")
        check(not next(entered),"no early entry")
    end
    point=j.pickup
    if leg==1 then
        waitFor(function() return seatOf.A and seatOf.B and seatOf.C and seatOf.D end,"all in cab")
        local speed=U.speed
        U.speed=function(p) return if p==cab then 2 else speed(p) end
        for _=1,5 do frame(.1) end
        check(j.phase=="ride" and j.dest and target==j.dest,"all seated while rolling routes immediately")
        print("S77 rolling",j.phase)
        U.speed=speed
    elseif leg==3 then
        stall=true
        waitFor(function() return j.fare end,"relocated lead")
        check(j.spotReached and j.spotWalk and distance(j.spotWalk[#j.spotWalk],j.spot)<.05,"relocated lead walk retained")
        print("S77 walk retained",j.spotWalk~=nil)
        waitFor(function() return not Ride.trip() or j.phase=="ride" end,"bounded recovery")
        check(detour and entered.D==0 and j.phase=="ride" and walkCalls<=5,"stalled walk recovers once")
        print("S77 walking",j.phase,walkCalls,detour,entered.D)
        stall=false
    elseif leg==4 then
        local speed=U.speed
        U.speed=function(p) return if p==cab then 1.2 else speed(p) end
        waitFor(function() return j.party and j.party.allReady end,"all acquired in motion")
        local p=j.party
        check(not next(entered) and p.spawned<=5,"moving gate")
        local old=positions[j.fare]
        check(distance(old,point)<15,"return lead near pickup")
        positions[j.fare]={x=point.x+57,y=point.y,z=point.z}
        U.speed=speed
        waitFor(function() return j.tracker=="0 approaching / 4 seated" end,"companions independent of distant lead")
        check(not entered[j.fare] and not j.dest and p.spawned==5,"no partial departure")
        for i=2,5 do check(p.members[i].confirmed==p.seats[i],"held seat") end
        U.speed=function(ped) return if ped==cab then 1.2 else speed(ped) end
        for _=1,5 do frame(.1) end
        positions[j.fare]=old
        for _=1,10 do frame(.1) end
        check(not entered[j.fare] and not j.dest,"no boarding on roll")
        U.speed=speed
    end
    waitFor(function() return j.phase=="ride" end,"Group boarding")
    print("UAT simulated pickup",leg,n,math.round((U.clock-acceptedAt)*10)/10)
    if leg==3 then
        check(type(leadBlock)=="table" and distance(requests[1],leadBlock)>1 and distance(requests[1],j.pickup)<=10,"crowded lead stays local")
    end
    if leg==2 then check(delayDone,"delayed handoff finished") end
    check(not expand and not invalidate and crowd==0 and roadHits==0,"placement recovery exercised")
    check(#requests==n and Group.together(j) and #Group.roster(j)==n,"full manifest")
    for _,ped in roster do check(entered[ped]==seatOf[ped] and cleanup.matches(ped,cab,j.ticket),"owned seat") end
    check(places[j.dest.slot] and j.dest.tag+j.pickup.tag==3 and target==j.dest,"normal destination GPS")
    check(j.dest.slot==(if n==4 then 6185 else 5585),"reverse still available as sole route")
    travel(j.pickup,j.dest)
    waitFor(function() return not Ride.trip() end,"normal drop-off")
    for _,ped in roster do check(exits[ped]==1,"normal exit "..ped) end
    check(j.record.closed and j.record.row.status=="Completed" and j.record.row.riders==n and not Pay.finish(j.ticket,cab,0,j.record,true),"single settlement")
    cleaned()
    previousStop=j.dest.slot -- Stay at the drop-off for the next offer.
end
-- Occupancy at acceptance invalidates a stale offer. No silent substitution.
local stale=request(4)
occupants[4]="visitor"
Offer.respond(stale,"accept") frame(.1)
check(not Ride.trip() and not next(requests),"lost fifth seat")
occupants[4]=nil
local changed=request(4)
layout=0
Offer.respond(changed,"accept") frame(.1)
check(not Ride.trip() and not next(requests),"stale geometry rejected on acceptance")
layout=0xE67690A6
local interrupted=accept(4)
waitFor(function() return interrupted.spot_ask~=nil end,"lead navigation in progress")
check(Ride.driverCancel(interrupted) and not Ride.trip(),"normal cancellation before first handle")
cleaned()
blockAfter=3
local missing=accept(5)
point=missing.pickup
waitFor(function() return #roster==3 and missing.party.members[4] end,"three reservations committed")
exhausted=missing
prior={}
for i=1,3 do prior[i]=missing.party.members[i].spot end
waitFor(function()
    if not Ride.trip() then return true end
    for i=1,3 do check(prior[i]==missing.party.members[i].spot,"preserve placed riders") end
    local r=missing.party.members[4]
    if r and r.stage>2 then
        check(outer,"no early flexible fallback")
        flex=true
    end
    return false
end,"bounded fourth rider search")
check(outer and flex,"exhaustion exercises full hierarchy")
exhausted=nil
check(missing.record.row.status=="Interrupted" and #requests==3 and next(entered) and not missing.dest,"no partial ride")
blockAfter=nil
cleaned()
-- Session 71 #4-6. Starve the third walk only, mixing timeouts and
-- failed queries. Both earlier reservations must survive up to fallback.
for _,size in {4,5} do
    local trip=accept(size)
    point=trip.pickup
    walkFail,walkRing,walkAttempts,walkFlex=trip,0,0,false
    anchors=nil
    waitFor(function()
        if not Ride.trip() then return true end
        if not trip.party or not trip.party.members[3] then return false end
        local m=trip.party.members
        anchors=anchors or {m[1].spot,m[2].spot,m[1].fare,m[2].fare}
        check(m[1].spot==anchors[1] and m[2].spot==anchors[2] and m[1].fare==anchors[3]
            and m[2].fare==anchors[4],"failed walks preserve previous riders")
        if m[3].stage>2 then
            check(walkRing==3 and #requests==2,"only missing rider reaches fallback after 10m")
            walkFlex=true
            return true
        end
        return false
    end,"third rider reaches fallback")
    check(walkAttempts>=6 and walkFlex and not next(paths),"failed queries cleared before fallback")
    walkFail=nil
    check(Ride.driverCancel(trip),"cancel at fallback")
    cleaned()
end
local cancel=accept(4)
-- Measure the approach from the actual offer, independent of the previous curb.
point={x=cancel.pickup.x+90,y=cancel.pickup.y,z=cancel.pickup.z}
waitFor(function() return #roster==4 and cancel.party.members[4].fare end,"four handles acquired")
check(Ride.driverCancel(cancel) and not Ride.trip(),"normal cancellation with a full party")
cleaned()
failedSeat=0
local stuck=accept(5)
point=stuck.pickup
waitFor(function() return not Ride.trip() end,"bounded seat timeout")
check(stuck.record.row.status=="Interrupted" and #requests==5 and not stuck.dest,"no partial settlement")
cleaned()
failedSeat=nil
-- Inject a final provider refusal before any new submission. The normal
-- ride controller must end the ticket without charging a driver cancel.
local driverCancel=Pay.driverCancel
local penalized=false
Pay.driverCancel=function(...) penalized=true return driverCancel(...) end
local savedMake=manager.make_fare
for _,n in {4,5} do
    local trip=accept(n)
    point=trip.pickup
    manager.make_fare=function(r)
        if (n==4 and not r.ordinal) or (n==5 and r.ordinal==3) then
            r.appearanceFailed=true
            r.phase="find"
            return true
        end
        return savedMake(r)
    end
    waitFor(function() return not Ride.trip() end,"technical recovery cancellation")
    check(not penalized and not trip.dest and trip.record.row.status=="Interrupted"
        and #requests==(if n==4 then 0 else 2),"no rating penalty or partial ride")
    cleaned()
end
manager.make_fare=savedMake
local conflict=accept(4)
point=conflict.pickup
waitFor(function() return conflict.confirmed~=nil end,"first seated")
local stolen=conflict.party.seats[4]
occupants[stolen]="visitor"
waitFor(function() return not Ride.trip() end,"reserved seat lost")
check(not penalized and not conflict.dest and occupants[stolen]=="visitor" and not releases.visitor,"foreign occupant protected")
occupants[stolen]=nil
cleaned()
local invalid=accept(5)
point=invalid.pickup
waitFor(function() return seatOf.A and seatOf.B and seatOf.C and seatOf.D and seatOf.E end,"seated before driver change")
wrongDriver=true
waitFor(function() return not Ride.trip() end,"driver changed at departure")
wrongDriver=false
check(not penalized and not invalid.dest,"no routing with wrong driver")
cleaned()
local blocked=accept(4)
point=blocked.pickup
stall,walkCalls,detour="permanent",0,false
waitFor(function() return blocked.party and blocked.party.members[4] and blocked.party.members[4].seat~=nil end,"fourth assigned")
local started=U.clock
waitFor(function() return not Ride.trip() end,"permanent walking obstruction")
check(detour and walkCalls<=4 and U.clock-started<26 and not entered.D and not blocked.dest and not penalized,"bounded walk exhaustion")
print("S77 blocked",walkCalls,U.clock-started)
stall=false
cleaned()
rescore=accept(5)
point=rescore.pickup
waitFor(function() return rescore.party and rescore.party.seat~=nil end,"late seat allocation")
local revised=rescore.party.seats
check(initialPlan[1]==revised[1] and initialPlan[2]~=revised[2] and
    board.groupDoor(cab,revised[2]).goal.r*board.groupDoor(cab,initialPlan[2]).goal.r<0,"unbound seat reassigned across bus")
print("S77 reassignment",table.concat(initialPlan,","),table.concat(revised,","))
check(Ride.driverCancel(rescore),"cancel after allocation")
rescore=nil
cleaned()
Pay.driverCancel=driverCancel
do
    local nav=loaded["rydeme/locations/nav"]
    U.clock+=2
    local pending=nav.ask(point,point,nil,true)
    nav.priorityPickup()
    check(pending~=nil and nav.read(pending)=="found" and not next(paths),"existing cleanup request drains")
    U.clock+=2
    nav.priorityPickup()
    check(not nav.ask(point,point,nil,true) and not next(paths),"background defers")
    local active=nav.ask(point,point)
    check(active~=nil and nav.read(active)=="found","pickup takes available slot")
    U.clock+=2
    local resumed=nav.ask(point,point,nil,true)
    check(resumed~=nil and nav.read(resumed)=="found" and not next(paths),"cleanup resumes safely")
end
-- Session 76 #2. Four reservations cover both sides and diagonals.
-- Simulate a busy nav slot for the three timeouts, then the recorded
-- road / no walk / road / no walk / road results. Count actual API calls.
do
    local spawn=require("rydeme/passengers/spawn")
    local nav=loaded["rydeme/locations/nav"]
    local host,ask=vise.native.call,nav.ask
    local function q(x,y) return {x=x,y=y,z=1.9} end
    local function replay(blockPath,missing)
        local j={spot=q(0,6),pickup=q(0,0),spotReached=true,fare="A",party={},info={pax=5},ticket={id=76}}
        j.spotWalk=if missing then nil else {j.pickup,j.spot}
        local prior={j}
        for i,spot in {j.spot,q(1.5,6),q(-1.5,6.75),q(1.5,7.5)} do
            local ped=string.char(64+i)
            positions[ped]=spot
            if i>1 then table.insert(prior,{spot=spot,fare=ped,ordinal=i}) end
        end
        local r={ordinal=5,placementV2=true,stage=1,band=1,prior=prior,sibling="D",siblingSpot=prior[4].spot,
            phase="pickup",waited=0,nextAt=0,createAt=0,requests=0,ticket=j.ticket}
        local calls,searches,seen=0,0,nil
        U.clock+=2
        nav.ask=function(a,b,...)
            if seen~=b then searches+=1 seen=b end
            if distance(b,j.spot)>3 and searches<=3 then return nil end
            return ask(a,b,...)
        end
        vise.native.call=function(n,...)
            if n=="PATH::NAVMESH_REQUEST_PATH" then
                calls+=1
                local id=host(n,...)
                if searches==5 or searches==7 then paths[id].fault="none" end
                return id
            end
            if n=="PATH::IS_POINT_ON_ROAD" and searches>=4 and r.stage<=2 then return true end
            return host(n,...)
        end
        if blockPath then positions.visitor=q(0,4.5) positions.other=q(0,3) end
        local accepted
        for _=1,480 do
            U.clock+=.05
            r.waited+=.05
            spawn.tick(j,r,.05,function(member)
                accepted=member.spot
                member.phase="find"
                return true
            end,nil,j.pickup,true)
            if accepted or r.failed then break end
        end
        print("VCIA replay",if missing then "missing" elseif blockPath then "occupied" else "clear",
            math.round(r.waited*100)/100,searches,calls,r.method)
        check(accepted and not next(paths) and #errors==0,"safe VCIA placement")
        if blockPath or missing then
            check(r.method=="pavement walk" and calls==1 and distance(j.spot,accepted)<=3,"compact before wide")
        else
            check(r.method=="previous walk" and calls==0 and r.waited<.5,"verified path first")
        end
        check(r.metrics.requests==calls,"native call counter")
        check(not r.checkPlacement(accepted),"valid at handoff")
        if not blockPath and not missing then
            j.spotReached=false
            check(r.checkPlacement(accepted)=="lead path changed","stale walk refused")
            j.spotReached=true
        end
        positions.late=accepted
        check(r.checkPlacement(accepted)=="ped or unknown","late occupancy still blocks")
        spawn.close(r)
        table.clear(positions)
        vise.native.call,nav.ask=host,ask
    end
    replay(false)
    replay(true)
    replay(false,true)
end
-- Run consecutive randomized transfers from the previous drop-off.
-- Repeat all stops at each load, including the real maximum on pass two.
Pick.contextPlace=decode
math.randomseed(61078)
local function locationJourneys()
    -- Exercise the actual GPS controller with slot 1 already in use.
    -- Check that routing targets the curb, including the level, not its gate.
    loaded.game_ui.map={style=noop}
    local marks=restore("locations/marks")
    local host,show=vise.native.call,marks.target
    local gps
    marks.target=function(style,where,...)
        target=where
        show(style,where,...)
    end
    vise.native.call=function(name,sig,id,...)
        if name=="PATH::_HAS_ROUTE_IN_GPS_SLOT" then return id==1 or gps~=nil end
        if name=="VISE::_START_GPS_ROUTE" then
            local _,_,x,y,z=...
            verify(id==2 and not gps,"free job GPS slot")
            gps={x=x,y=y,z=z}
            return 1
        end
        if name=="PATH::_STOP_ROUTE_IN_GPS_SLOT" then
            verify(id==2,"preserve occupied GPS slot")
            gps=nil
            return
        end
        return host(name,sig,id,...)
    end
    local function routed(stop)
        return gps and distance(gps,stop)<.01 and gps.z==stop.z
    end
    local visited,rides={},0
    local lastOrigin,lastDest
    for pass=1,2 do
        V.size=if pass==1 then function() return 4 end else maximum
        local seen,total={},0
        for trip=1,80 do
            local n=V.size(model)
            local j=accept(n)
            local slot=j.pickup.slot
            check(routed(j.pickup) and places[slot] and (not lastDest or lastDest==slot),"same-level pickup")
            point=j.pickup
            waitFor(function() return j.phase=="ride" or not Ride.trip() end,"boarding at "..slot)
            check(j.phase=="ride" and routed(j.dest) and target==j.dest and places[j.dest.slot] and j.pickup.tag+j.dest.tag==3,
                "destination GPS at "..slot)
            if lastOrigin then
                check(j.info.returnKind==(if j.dest.slot==lastOrigin then "reverse" else "curb"),"completed return classification")
            end
            check(#requests==n and Group.together(j) and distance(j.spot,j.pickup)<=10,"local placement at "..slot)
            for _,ped in roster do check(entered[ped]==seatOf[ped],"confirmed boarding at "..slot) end
            travel(j.pickup,j.dest)
            waitFor(function() return not Ride.trip() end,"arrival from "..slot)
            check(j.record.closed and j.record.row.status=="Completed" and j.record.row.riders==n,"settlement from "..slot)
            check(n==pass+3 and j.ticket.gross==j.info.gross and j.ticket.rate==1,"verified load and original quote")
            check(not Pay.finish(j.ticket,cab,0,j.record,true),"no duplicate settlement")
            for _,ped in roster do check(exits[ped]==1,"exit from "..slot) end
            cleaned()
            check(not gps,"release GPS after exit")
            lastOrigin,lastDest=slot,j.dest.slot
            rides+=1
            visited[slot*10+n]=true
            if not seen[slot] then seen[slot]=true total+=1 end
            if total==#stops and trip>=30 then break end
        end
        check(total==#stops,"all active stops")
        if pass==1 then
            local change=accept(V.size(model))
            check(Ride.driverCancel(change),"cancel between location passes")
            cleaned()
            check(not gps,"release GPS after exit")
            lastOrigin=nil
        end
    end
    for _,slot in stops do check(visited[slot*10+4] and visited[slot*10+5],"both party sizes at "..slot) end
    vise.native.call=host
    print("RydeVans full location journeys",rides)
end
locationJourneys()
C.afterDrop=afterDrop
V.size=maximum
-- Actual release policy, without an alternator, pinned pickup or return draw.
local function releaseRecovery()
    local a=accept(5)
    point=a.pickup
    waitFor(function() return a.phase=="ride" end,"release boarding")
    travel(a.pickup,a.dest)
    waitFor(function() return not Ride.trip() end,"release settlement")
    local settled=U.clock
    check(a.record.row.status=="Completed" and a.record.row.total>0,"release receipt")
    local issuedBefore=issued
    local held={ped="pending",ticket=a.ticket}
    check(cleanup.attach(held),"hold an exit pending after cooldown")
    cleaned()
    while U.clock-settled<5.8 do frame(.1) end
    check(not Offer.pending() and issued==issuedBefore,"no back-to-back search")
    for _=1,20 do frame(.1) end
    check(not Offer.pending() and issued==issuedBefore and cleanup.detach(held),"wait for ownership handoff")
    fault="empty"
    waitFor(function() return issued>issuedBefore and not next(roads) end,"failed approach after settlement")
    check(not Offer.pending(),"no unverified follow-up")
    fault=nil
    local nextCard=request(5)
    check(nextCard.pickup.slot~=a.dest.slot and nextCard.info.returnKind=="other"
        and issued>=issuedBefore+2,"fresh checked approach after settlement")
    Offer.respond(nextCard,"decline") frame(.1)
    local b=accept(5)
    check(b.pickup.slot~=a.dest.slot,"decline cannot restore the prior curb")
    check(Ride.driverCancel(b),"release cancellation")
    cleaned()
    local c=accept(5)
    point=c.pickup
    waitFor(function() return c.confirmed~=nil end,"first reservation after cancellation")
    local reserved=c.party.seats[5]
    occupants[reserved]="visitor"
    waitFor(function() return not Ride.trip() end,"interrupted boarding")
    check(c.record.row.status=="Interrupted" and c.record.row.total==0,"failure unpaid")
    check(occupants[reserved]=="visitor" and not releases.visitor,"keep foreign occupant")
    occupants[reserved]=nil
    cleaned()
    local d=accept(5)
    check(Ride.driverCancel(d),"dispatch recovered after failure")
    cleaned()
    print("Release dispatcher recovered after settlement, decline, cancellation and interruption")
end
releaseRecovery()
local function verifyComparisons()
    local accepted,summaries,completed,cancelled={},{},0,0
    local function joined(a,b)
        local key=string.match(a,"compare (#%d+ %S+ session=%d+) 1/2 .+ end$")
        if key and key==string.match(b or "","timing (#%d+ %S+ session=%d+) 2/2 .+ end$") then
            return a.." "..b
        end
    end
    for i,raw in logs do
        local ticket=string.match(raw,"accepted #(%d+) RydeVans ")
        if ticket then accepted[ticket]=true end
        local id=string.match(raw,"compare #(%d+) RydeVans")
        if id then
            local timing=logs[i+1]
            local line=joined(raw,timing)
            check(line and #raw<256 and #timing<256,"complete bounded records including prefix")
            check(not joined(raw,nil) and not joined(raw,string.sub(timing,1,-2))
                and not joined(string.sub(raw,1,-2),timing) and not joined(raw,timing:gsub("#%d+","#999999")),
                "missing, truncated and mispaired samples excluded")
            check(accepted[id],"no comparison without an accepted ticket")
            check(not summaries[id],"single comparison per ticket")
            summaries[id]=true
            if string.find(line," Completed ") then
                completed+=1
                check(not string.find(line,"board_s=-1",1,true) and not string.find(line,"ride_s=-1",1,true)
                    and string.find(line,"exit_s=") and string.find(line,"net=%d+"),"journey sample "..line)
            else
                cancelled+=1
                check(string.find(line,"net=0"),"unpaid interruption")
            end
        end
    end
    for ticket in accepted do
        check(summaries[ticket],"missing entire comparison for ticket "..ticket)
    end
    check(completed>=22 and cancelled>=4,"comparison covers completed and cancelled trips")
    print("RydeVans comparison summaries",completed,cancelled)
end
verifyComparisons()
check(not loaded["rydeme/vans/trial"] and not loaded["rydeme/vans/actors"],"no trial backend")
P.select(1)
check(not require("rydeme/notifications/journal").sampleShift(),"no comparison on ordinary profile")
check(checkRoute(atAirport).reason,"van routes unavailable outside Developer")
check(not V.enabled() and Group.capacity(cab)==3,"profile switch restores ordinary capacity")
;(function()
-- Commercial opt-in uses the same checked locations and real payment path.
-- Keep the previous Developer tests and their no-credit assertion independent.
Ride.stop_shift(nil)
P.select(3)
local journal=require("rydeme/notifications/journal")
local pref=require("rydeme/storage/preferences")
local progression=require("rydeme/career/career")
local function driver(id)
    local old=P.id
    check(Stats.activate(id),"activate normal profile")
    progression.switch(old,false)
    pref.switch(old,false)
    Tiers.switch(old,false)
    journal.switch(old,false)
end
local function vanRow()
    local profile=Tiers.check(cab,true)
    local row=profile.rows[8]
    check(row and row.name=="RydeVans","commercial Ride Types entry")
    return row
end
local sizes,directions={},{}
local function commercial(id)
    driver(id)
    check(not V.enabled() and not vanRow().on and not V.commercial(model),"commercial opt-in is per profile")
    local driverStats=Stats.now
    local rides,reviews,stars=driverStats.rides,driverStats.reviews,driverStats.stars
    driverStats.rides,driverStats.reviews,driverStats.stars=10,10,19
    check(vanRow().why and not Tiers.toggle(vanRow()),"normal base rating lock")
    driverStats.rides,driverStats.reviews,driverStats.stars=rides,reviews,stars
    pref.values.group=false
    check(vanRow().why and not Tiers.toggle(vanRow()),"Group preference required")
    pref.values.group=true
    occupants[4]="occupied"
    check(vanRow().why and not Tiers.toggle(vanRow()),"fifth seat required before opt-in")
    occupants[4]=nil
    local ordinary=Tiers.check(cab,true)
    check(#ordinary.rows==8 and #ordinary.enabled>0 and Group.capacity(cab)==3,"standard services until opt-in")
    if id==1 then
        open() tabs(1)
        for i=1,7 do table.clear(lines) move(40) end
        check(lines["RydeVans"] and lines["Available"] and lines["End   /   8 of 8"],"Shuttle ready on last page")
        table.clear(lines)
        selectRow() frame(.2)
        check(lines["Go offline to change RydeVans"] and not vanRow().on,"online selection blocked")
        tabs(-1) selectRow() frame(.3)
        tabs(1)
        for i=1,7 do move(40) end
        table.clear(lines)
        selectRow() frame(.2)
        check(lines["Selected"] and lines["1 enabled"] and lines["1 ride type available with your vehicle"],"selected Shuttle only")
        selectRow() frame(.2)
        local restored=Tiers.check(cab,true)
        check(#restored.enabled==#ordinary.enabled,"restore standard choices")
        for i,r in ordinary.enabled do check(restored.enabled[i].name==r.name,"restore standard choice "..i) end
        close()
    end
    check(Tiers.toggle(vanRow()) and V.commercial(model) and Group.capacity(cab)==5,"commercial seat access")
    local saved=model
    model="0xBCAF15C845737BDD"
    check(not V.commercial(model) and Group.capacity(cab)<=3 and #Tiers.check(cab,true).rows==8 and vanRow().why and not vanRow().on and not Tiers.toggle(vanRow()),"no other van")
    model=saved
    layout=0
    check(Tiers.check(cab,true).reason,"no unverified layout")
    layout=0xE67690A6
    require("rydeme/vehicles/cabs").refreshLayout(cab)
    if id==1 then
        -- Remote, connected approaches now qualify. Force invalid GPS
        -- endpoints to exercise the warning on genuinely unreachable roads.
        point={x=50000,y=50000,z=0}
        fault="gap"
        local start=#logs
        Ride.start_shift()
        waitFor(function()
            for i=start+1,#logs do
                if logs[i]:find("Pickup search misses=3 stage=0",1,true) then return true end
            end
            return false
        end,"three remote Shuttle misses",1400)
        local notices=0
        for i=start+1,#logs do
            if logs[i]:find("No reachable pickups nearby / Try the airport or a hotel.",1,true) then notices+=1 end
        end
        check(notices==1 and not Offer.peek(),"one Shuttle warning without an invalid offer")
        Ride.stop_shift(nil)
        fault=nil
        local city=C.new(point,10,true,"Group",500,2000,800,"RydeVans")
        city.citywide=true
        city.maxRide=7000
        run(city)
        local shortest=math.huge
        for _,d in places do shortest=math.min(shortest,distance(point,d.gate or d)*1.2+d.gate_m) end
        check(not city.reason and city.pick.length>7500 and math.abs(city.pick.length-shortest)<.1,"nearest checked citywide GPS approach")
        check(city.dest.length<=7000 and not next(roads),"paid limit and GPS cleanup")
        local closest=city.pick.result.gate or city.pick.result
        local host=vise.native.call
        vise.native.call=function(name,sig,key,...)
            -- An empty route must withhold coordinate samples as well as ETA.
            if (name=="PATH::SIMULATED_ROUTE_GET_ETA" or name=="PATH::_SIMULATED_ROUTE_GET_COORD_AND_DIRECTION")
                and math.abs(roads[key].u-closest.x)<.1 and math.abs(roads[key].v-closest.y)<.1 then
                if name=="PATH::SIMULATED_ROUTE_GET_ETA" then return 0 end
                return
            end
            return host(name,sig,key,...)
        end
        local alternate=C.new(point,10,true,"Group",500,2000,800,"RydeVans")
        alternate.citywide=true
        alternate.maxRide=7000
        run(alternate)
        vise.native.call=host
        check(not alternate.reason and alternate.pick.result.slot~=city.pick.result.slot
            and alternate.pick.length>shortest and not next(roads),"unreachable nearest stop skipped")
    end
    if id==1 then
        local origins,distinct={},0
        for trial=1,32 do
            local plan=C.new(places[5617],10,true,"Group",500,2000,800,"RydeVans",nil,6185,5617)
            plan.citywide=true
            plan.maxRide=7000
            C.afterDrop(plan,5617)
            run(plan)
            check(not plan.reason and plan.probes<=36 and not next(roads),"checked rotation with bounded probes")
            local a,b=plan.pick.result,plan.dest.result
            check(a.slot~=6185 and a.tag~=1 and a.slot~=b.slot,"avoid Banner and all VCIA curbs when alternatives exist")
            if not origins[a.slot] then origins[a.slot]=true distinct+=1 end
        end
        check(distinct>=2,"randomized eligible near pickups")
        print("Fresh Shuttle origins after Banner to VCIA",distinct)
        local transfers=0
        for trial=1,32 do
            local plan=C.new(places[5617],10,true,"Group",500,2000,800,"RydeVans",nil,6185,5617)
            plan.citywide=true
            plan.maxRide=3000
            C.afterDrop(plan,5617)
            run(plan)
            check(not plan.reason and plan.probes<=36 and not next(roads),"rated rotation")
            local a,b=plan.pick.result,plan.dest.result
            check(a.slot~=5617 and a.slot~=b.slot and plan.dest.length<=3000,"rated trip and curb exclusion")
            if a.tag==2 and b.tag==2 then transfers+=1 end
        end
        check(transfers>0,"hotel option at 3 km")
        print("Hotel transfers after Banner to VCIA at 3km",transfers,32)
    end
    if id==1 then
        -- Matched offline cohort. Each seed starts at a known curb, and
        -- every completed transfer excludes that exact curb on the next draw.
        local airportTotal=0
        for _,limit in {3000,5000,7000} do
            local airports,repeats,third,metres=0,0,0,0
            for seed=1,36 do
                math.randomseed(seed+555)
                local from=places[stops[(seed-1)%9+1]]
                local prevA,prevB,streak=nil,nil,0
                for trip=1,10 do
                    local plan=C.new(from,10,true,"Group",500,2000,800,"RydeVans",nil,prevA,prevB)
                    plan.citywide=true
                    plan.maxRide=limit
                    if prevB then C.afterDrop(plan,prevB) end
                    run(plan)
                    check(not plan.reason and plan.dest.length<=limit,"balanced checked trip within rating")
                    local a,b=plan.pick.result,plan.dest.result
                    check(a.slot~=prevB and a.slot~=b.slot and not (a.tag==1 and b.tag==1),"no immediate return or terminal loop")
                    if a.tag==1 or b.tag==1 then airports+=1 streak=0 else streak+=1 end
                    if streak>=3 then third+=1 end
                    if prevB==b.slot then repeats+=1 end
                    metres+=plan.pick.length
                    prevA,prevB,from=a.slot,b.slot,b
                end
            end
            print("Shuttle mix / limit, airport, hotel, third+, repeated drop, mean pickup m",limit,airports,360-airports,third,repeats,math.round(metres/360))
            check(airports>=162 and airports<=234 and third==0 and repeats<36,"balanced fixture, both services and destination variety")
            airportTotal+=airports
        end
        check(airportTotal>=540 and airportTotal<=648,"approximately 55 percent airport in matched cohort")
    end
    -- Start at opposite approved curbs so both directions are exercised
    -- independently of random draws consumed by dashboard navigation.
    math.randomseed(6105+id)
    point=if id==1 then atAirport else places[6185]
    Ride.start_shift()
    check(Ride.on_shift(),"commercial online")
    local previous
    for trial=1,4 do
        waitFor(function() return Offer.peek() and Offer.peek().started end,"commercial offer",1100)
        local card=Offer.peek()
        local n=card.info.pax
        check((n==4 or n==5) and card.info.rideId=="RydeVans" and not card.info.test
            and card.info.kind=="Group" and card.pickup.slot~=previous,"fresh commercial Group")
        local Wallet=require("rydeme/economy/wallet")
        local before,paid,oldCount,walletBefore=credits,driverStats.money,journal.count,Wallet.balance()
        local bank=vise.native.call("VISE::_ADD_CASH","u32,i64->i64",0x545AA73A,0)
        Offer.respond(card,"accept")
        frame(.1)
        local j=Ride.trip()
        check(j and not j.ticket.simulated and j.ticket.rate==1 and j.ticket.gross==card.info.gross,"locked commercial quote")
        point=j.pickup
        waitFor(function() return j.party or not Ride.trip() end,"commercial party")
        check(j.party and j.party.placementV2,"commercial placement")
        waitFor(function() return j.phase=="ride" or not Ride.trip() end,"commercial boarding")
        check(j.phase=="ride" and Group.together(j) and #roster==n,"progressive paid boarding")
        check(places[j.pickup.slot] and places[j.dest.slot] and j.pickup.slot~=j.dest.slot,"distinct approved stops")
        if j.pickup.tag==2 and j.dest.tag==2 then
            check(j.info.displayPurpose=="Hotel transfer" and j.info.purpose=="Hotel Transfer"
                and j.info.heading:find("Hotel transfer",1,true) and distance(j.pickup,j.dest)>400,"hotel transfer")
            directions.hotel=true
        else
            check(j.pickup.tag+j.dest.tag==3,"approved airport transfer")
            directions[j.pickup.tag]=true
        end
        previous=j.dest.slot
        sizes[n]=true
        travel(j.pickup,j.dest)
        waitFor(function() return not Ride.trip() end,"commercial exit")
        local row=j.record.row
        check(j.record.closed and row.status=="Completed" and row.service=="RydeVans" and row.riders==n and row.total>0
            and journal.count==oldCount+1 and driverStats.money==paid+row.total,"profile receipt")
        check(driverStats.rides==rides+trial and driverStats.reviews==reviews+trial,"membership and review progress")
        check(not Pay.finish(j.ticket,cab,0,j.record,true) and credits==before+1
            and Wallet.balance()==walletBefore+row.total,"one wallet credit")
        local claim=kv["rdyeme_settlement_v1_"..id]
        local saved=loaders["rydeme/notifications/journal"]().read(row.id)
        check(claim and claim.owner==id and claim.phase=="done" and claim.receipt==row.id
            and claim.due==row.total and claim.accepted==row.total,"Shuttle terminal payment marker")
        check(saved and saved.total==row.total and saved.gross==card.info.gross
            and Wallet.balance()==walletBefore+row.total
            and vise.native.call("VISE::_ADD_CASH","u32,i64->i64",0x545AA73A,0)==bank,
            "Shuttle quote, durable receipt and wallet credit agree")
        for _,ped in roster do check(exits[ped]==1,"commercial unload") end
        released()
    end
    if id==2 then
        -- A real progressive Group may have seated the lead while the remaining
        -- passengers are still approaching. Inject only the danger observation.
        local serial=kv.rdyeme_settlement_v1_2.serial
        waitFor(function() return Offer.peek() and Offer.peek().started end,"next Shuttle offer",1100)
        Offer.respond(Offer.peek(),"accept")
        frame(.1)
        local j=Ride.trip()
        point=j.pickup
        waitFor(function()
            if not j.confirmed then return false end
            for _,r in j.party.members do
                if r.fare and not seatOf[r.fare] then return true end
            end
            return false
        end,"lead aboard and companion on foot")
        local original=fare.danger
        local seen=false
        fare.danger=function(at,driver,trip)
            check(trip==j and seatOf[j.fare]~=nil,"scan while lead is seated")
            seen=true
            return "NPC melee 8.0m",true
        end
        j.danger_t=fare.DANGER_EVERY
        waitFor(function() return not Ride.trip() end,"unsafe Shuttle pickup",30)
        fare.danger=original
        check(seen and j.record.row.status=="Pickup cancelled" and j.record.row.total==0,"unpaid partial Shuttle")
        check(driverStats.rides==rides+4 and driverStats.reviews==reviews+4 and credits==8,"no new payout or review")
        check(kv.rdyeme_settlement_v1_2.serial==serial and not Pay.finish(j.ticket,cab,0,j.record,true),
            "interrupted Shuttle cannot consume another claim or settle later")
        released()
        waitFor(function() return Offer.peek() and Offer.peek().started end,"new offer after unsafe pickup",1100)
    end
    Ride.stop_shift(nil)
end
commercial(1)
local lucia=main.money
commercial(2)
check(main.money==lucia,"isolated normal payouts")
check(sizes[4] and sizes[5],"both commercial party sizes")
check(directions[1] and directions[2],"both commercial directions")
check(directions.hotel,"commercial hotel settlement")
driver(1)
check(vanRow().on and Tiers.toggle(vanRow()) and Group.capacity(cab)==3,"restore ordinary Ride Types")
driver(2)
check(vanRow().on,"Jason retains his own choice")
print("Paid Shuttle offline journeys",credits)
end)()
print("RydeVans shared workflow",checks)
