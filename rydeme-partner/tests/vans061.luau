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
tabs(-1)
for i=1,6 do move(40) end
selectRow() move(40) move("DPAD_DOWN") selectRow() selectRow()
see("RydeVans only")
-- Use the same checked road planner, placement, dispatcher, boarding,
-- walking, exit, ownership and payment modules as an ordinary Group.
Pick.choose_tick=chooseRoad
Pick.pavement=function(q) return q end
loaded["rydeme/passengers/donor"].get=function() return "donor" end
local function restore(id)
    local actual=loaders["rydeme/"..id]()
    local shared=loaded["rydeme/"..id]
    for k,v in actual do shared[k]=v end
    return shared
end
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
local crowd,roadHits=0,0
local expand,ringSeen
local exhausted,prior,outer,flex
local delayed,delayUntil,placedTime,delayDone
local walkFail,walkRing,walkAttempts,walkFlex,anchors
-- Simulate the deferred provider window between acceptance and submission.
local manager=loaded["rydeme/passengers/manager"]
local make,find=manager.make_fare,manager.find_spawn
local invalidate,pending
manager.make_fare=function(r)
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
        check(make(r),"single deferred manager submission")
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
    return find(r)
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
        if expand and #roster==2 then
            local d=U.distance(expand.spot,{x=px,y=py})
            local ring=if d<=3 then 1 elseif d<=6 then 2 else 3
            check(ring>=ringSeen and ring<=ringSeen+1 and d<=10,"ordered actual candidate distances")
            ringSeen=ring
            if ring<3 then return {size=1,handles={'visitor'}} end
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
    if n=="VEHICLE::_GET_NUM_AVAILABLE_VEHICLE_SEATS" then return 6 end
    if n=="VEHICLE::GET_VEHICLE_LAYOUT_HASH" then return 0xE67690A6 end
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
local atAirport={x=-2303.6,y=-781.2,z=1.9}
local function checkRoute(from)
    return run(C.new(from,10,true,"Group",500,2000,800,"RydeVans"))
end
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
    return card
end
local function accept(n)
    local card=request(n)
    Offer.respond(card,"accept")
    frame(.1)
    local j=Ride.trip()
    check(j and j.phase=="pickup" and j.ticket.simulated and j.ticket.pair and j.record.row.riders==n,"normal ticket")
    check(target==j.pickup and not j.via and not j.chain,"single GPS pickup")
    return j
end
local function cleaned()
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
    check(main.money==money and credits==0,"no real payout")
    for _,t in {roster,positions,requests,entered,seatOf,occupants,releases,exits} do table.clear(t) end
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
local card=request(4)
check(issued>=rejectedAt+2,"new checked pickup and destination after retry")
Offer.respond(card,"decline") frame(.1)
check(not Ride.trip(),"decline stays on shift")
local previousStop
for leg,n in {4,5,4,5} do
    if leg==2 then roadHits=1 elseif leg==3 then crowd=2 elseif leg==4 then invalidate=true end
    local j=accept(n)
    if leg==2 then expand,ringSeen=j,0 end
    check(j.pickup.slot==(if n==4 then 5585 else 6185),"nearest checked endpoint")
    if previousStop then
        check(j.pickup.slot==previousStop and distance(point,j.pickup)<0.01,"automatic return from the same stop")
    end
    if leg==1 then
        waitFor(function() return #roster==n end,"all four spawned on approach")
        check(not next(entered),"no early entry")
    end
    point=j.pickup
    waitFor(function() return j.phase=="ride" end,"Group boarding")
    if leg==2 then check(delayDone,"delayed handoff finished") end
    check(not expand and not invalidate and crowd==0 and roadHits==0,"placement recovery exercised")
    check(#requests==n and Group.together(j) and #Group.roster(j)==n,"full manifest")
    for _,ped in roster do check(entered[ped]==seatOf[ped] and cleanup.matches(ped,cab,j.ticket),"owned seat") end
    check(j.dest.slot==(if n==4 then 6185 else 5585) and target==j.dest,"normal destination GPS")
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
check(missing.record.row.status=="Interrupted" and #requests==3 and not next(entered),"no partial ride")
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
point={x=point.x+90,y=point.y,z=point.z}
local cancel=accept(4)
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
check(not loaded["rydeme/vans/trial"] and not loaded["rydeme/vans/actors"],"no trial backend")
P.select(1)
check(checkRoute(atAirport).reason,"fixed route unavailable outside Developer")
check(not V.enabled() and Group.capacity(cab)==3,"profile switch restores ordinary capacity")
print("RydeVans shared workflow",checks)
