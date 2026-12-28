-- Run through the generated Partner hook, offer, road, Party and exit controllers.
local saved={schema=2,name="Test Gate",category="Airport",
    stop={x=point.x,y=point.y,z=point.z,heading=90},
    waitingPoints={{id="W2",heading=0,x=point.x+17,y=point.y,z=point.z},
        {id="W3",heading=0,x=point.x+4,y=point.y,z=point.z+1,groundZ=point.z}}}
local key="survey_0002"
local data={key=key,record=saved,waitId="W3",reverse=false,reference=6185,count=5}
local partnerTick=tick
local second
local get=vise.storage.get
vise.storage.get=function(k) if k==key then return saved elseif k=="survey_0007" then return second end return get(k) end
vise.storage.keys=function() return {key} end
vise.menu={poll_cmd=function() end,sync=function() return true end}
loaders.rydeme_coordinates()
tick=partnerTick
check(api["rydeme.survey.read.v1"](key)==saved,"live Suite export")
local function book() return command("booking",data) end
local function status() return command("bookingStatus") end
local function finished()
    waitFor(function() return not status().active and not Ride.busy() end,"one shot")
    check(not Offer.pending(),"no substitute offer")
    return status()
end
for i=1,10 do frame(.1) end
local ready=command("bookingReadiness")
check(ready.developer and ready.idle and ready.filter and ready.shuttle,"live readiness")
local dev=P.dev
P.dev=function() return false end
check(not book().developer,"normal profile")
P.dev=dev
for _,id in {"W1","W2"} do data.waitId=id check(not book().active,"missing or distant wait") end
data.waitId="W3"
local w=saved.waitingPoints[2]
local z=w.groundZ
w.groundZ=w.z+4
check(not book().active,"bad ground")
w.groundZ=z
w.z+=8 w.groundZ+=8
check(not book().active,"wrong deck")
w.z-=8 w.groundZ=z
data.count=6
check(not book().active,"out of range count")
data.count=5
wrongDriver=true
check(not book().active,"driver changed")
wrongDriver=false
saved.disabled=true
check(not book().active,"disabled")
saved.disabled=nil
data.reference=5585
check(not book().active,"incompatible reference")
data.reference=6185
local a=book()
check(a.active,a.reason)
saved.stop.x+=1
check(finished().outcome=="Failed","stale record")
saved.stop.x-=1
local function launch()
    local r=book()
    check(r.active,r.reason)
    check(not command("travelGate"),"travel interlock")
    check(command("spawn",input(1)).spawn=="blocked","preview interlock")
    waitFor(function() return (Offer.peek() and Offer.peek().started) or not status().active end,"offer timeout")
    check(status().active,status().reason)
    return request(data.count)
end
-- Session 90: the protected driver action is not a routing failure.
data.reverse=true
Stats.now.rides=150
launch()
local protected=accept(5)
check(Ride.cancelPreview(protected).covered and Ride.driverCancel(protected),"protected cancellation")
local cancelled=finished()
check(cancelled.outcome=="Cancelled" and cancelled.reason=="Protected cancellation"
    and protected.record.row.total==0 and protected.record.row.status=="Protected cancellation","protected survey outcome")
cleaned()
data.reverse=false
local o=launch()
Offer.respond(o,"decline")
check(finished().outcome=="Cancelled","decline ends shift")
o=launch()
saved.disabled=true
Offer.respond(o,"accept")
check(finished().outcome=="Failed","disabled during offer")
saved.disabled=nil
fault="empty"
check(book().active,"route failure")
check(finished().outcome=="Failed" and not next(roads),"failed route closed")
fault=nil
for _,n in {5,1,2,3,4,5} do
    data.reverse=not data.reverse
    data.count=n
    data.waitId="Random"
    launch()
    local j=accept(n)
    check(j.pickup.slot==(if data.reverse then 6185 else -1),"requested pickup")
    point=j.pickup
    waitFor(function() return j.phase=="ride" or not Ride.trip() end,"boarding")
    if j.phase~="ride" then print(table.concat(logs," | ",math.max(1,#logs-12))) end
    check(j.phase=="ride" and #requests==n,"exact boarding "..n.." "..status().reason)
    check(j.dest.slot==(if data.reverse then -2 else 6185),"requested drop")
    travel(j.pickup,j.dest)
    local r=finished()
    check(r.outcome=="Completed" and r.waitId=="W3" and #r.riders==n,"terminal details "..r.reason)
    for _,row in r.riders do check(row.seconds and row.seat and row.door,"rider summary") end
    check(j.record.closed and not j.record.sample and j.record.row.riders==n,"isolated receipt")
    cleaned()
end
-- A failed pre-spawn walk may switch anchors once. Fixed mode never moves.
local spot=loaded["rydeme/locations/spot"]
local settle=spot.settle
local rejects=0
spot.settle=function(j,...)
    if j.info and j.info.survey and rejects>0 then
        rejects-=1
        return "no walk"
    end
    return settle(j,...)
end
saved.waitingPoints[3]={id="W6",heading=0,x=saved.stop.x-4,y=saved.stop.y,z=saved.stop.z}
data.reverse=false
rejects=1
launch()
local initial=status().waitId
local fallback=accept(5)
point=fallback.pickup
waitFor(function() return fallback.phase=="ride" or not Ride.trip() end,"fallback boarding")
check(fallback.phase=="ride" and status().waitId~=initial and #requests==5,"fallback before spawn")
travel(fallback.pickup,fallback.dest)
check(finished().outcome=="Completed","fallback completed")
cleaned()
data.waitId="W3"
rejects=1
launch()
local fixed=accept(5)
point=fixed.pickup
check(finished().outcome=="Failed" and not next(requests),"fixed wait never moved")
cleaned()
spot.settle=settle
failedSeat=4
launch()
local timeout=accept(5)
point=timeout.pickup
local failed=finished()
check(failed.outcome=="Failed" and timeout.record.row.status=="Interrupted","no partial settlement")
local found=false
for _,row in failed.riders do
    if row.seat==4 then found=row.door and row.failure and not row.seconds end
end
check(found,"failed seat and intended door")
cleaned()
failedSeat=nil
-- The saved point can change after acceptance but before anyone is created.
launch()
local stale=accept(5)
saved.waitingPoints[2].x+=1
point=stale.pickup
check(finished().outcome=="Failed" and #requests==0,"stale before spawn")
cleaned()
-- Legacy hotel records use W1 and select an airport reference.
local banner=C.resolve(6185)
local hotel=Pick.contextPlace(banner,false,true)
saved={schema=1,name="Legacy hotel",category="Hotel",stop={x=hotel.x,y=hotel.y,z=hotel.z,heading=0},wait={x=hotel.wait.x,y=hotel.wait.y,z=hotel.wait.z,heading=0}}
data.record,data.waitId,data.reference,data.reverse=saved,"W1",5585,false
point=hotel
launch()
local legacy=accept(5)
check(legacy.pickup.name==saved.name and legacy.choice.result.slot==5585,"legacy hotel to Central")
waitFor(function() return legacy.phase=="ride" or not Ride.trip() end,"legacy boarding")
check(legacy.phase=="ride","legacy trip ready")
travel(legacy.pickup,legacy.dest)
check(finished().outcome=="Completed","legacy complete")
cleaned()
local function independentRoutes()
-- Independent route workspace: actual R1 projection and both saved exports.
local function page(q) return command("locations",q) end
check(not page({}).ready,"deferred catalogue")
waitFor(function() return page({}).ready end,"catalogue warmup",100)
local first=page({})
check(first.total==1372 and #first.items==8,"all DB records")
check(first.items[1].key~=page({offset=8}).items[1].key,"paged")
local all=page({eligible=true})
check(all.total==9,"qualified stops only "..all.total)
check(page({eligible=true,category="Airport"}).total==3,"three terminals")
check(page({eligible=true,category="Hotel"}).total==6,"six hotels")
check(page({query="banner",eligible=true}).total==1,"case insensitive")
local function db(slot)
    local k="db_"..slot
    return {key=k,record=command("location",{key=k})}
end
local central,banner=db(5585),db(6185)
check(page({near=central.record.stop}).items[1].distance==0,"nearest")
check(not db(5593).record.eligible and not db(5586).record,"upper terminal and slot alignment")
check(central.record.wait.id=="W1" and central.record.eligible,"DB wait")
local stagedHotel={key=key,record=saved}
second={schema=2,category="Airport",name="Another saved gate",stop=table.clone(central.record.stop),
    waitingPoints={table.clone(central.record.wait)}}
second.waitingPoints[1].id="W8"
second.wait=second.waitingPoints[1]
local gate={key="survey_0007",record=second}
data={pickup=gate,drop=central,count=5,waitId="Random"}
check(not book().active,"same role")
data.drop=stagedHotel
data.waitId="W1"
check(not book().active,"wrong pickup wait")
data.waitId="W8"
-- Session 88 upper deck. A fresh road node must never replace the curb.
local function nodeTests()
    local original=vise.native.call
    local stop=second.stop
    -- Developer and ordinary bookings use the same origin search.
    vise.native.call=function(name,sig,x,...)
        if name=="PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING" then
            local y,z,out=...
            buffer.writef32(out,0,x)
            buffer.writef32(out,4,y)
            buffer.writef32(out,8,z-7)
            return true
        end
        return original(name,sig,x,...)
    end
    local upper=Pick.contextChoice(stop,{},"pick",0,0,0,nil,true,true)
    local ordinary=Pick.contextChoice(stop,{},"pick",0,0,0,nil,true)
    check(#upper.starts==#ordinary.starts and upper.start.z==ordinary.start.z,"restore original origin search")
    check(#ordinary.starts>1 and ordinary.start.z<stop.z-6,"ordinary search unchanged")
    local dx,dz,endZ,empty=5,0.1,0,false
    local direct,retries,start=0,0,nil
    local recover=false
    local function near(x,y,q) return math.abs(x-q.x)<0.2 and math.abs(y-q.y)<0.2 end
    vise.native.call=function(name,sig,h,...)
        if name=="PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING" then
            local y,z,out=...
            if recover and math.abs(h-point.x)<45 and math.abs(y-point.y)<45 then
                local alt=not near(h,y,point)
                buffer.writef32(out,0,point.x+(if alt then 18 else 0))
                buffer.writef32(out,4,point.y)
                buffer.writef32(out,8,point.z-(if alt then 6.4 else 0))
                return true
            end
            if near(h,y,stop) then
                buffer.writef32(out,0,h+dx)
                buffer.writef32(out,4,y)
                buffer.writef32(out,8,z+dz)
                return true
            end
        elseif name=="PATH::_SIMULATED_ROUTE_CREATE" then
            local y,z,u,v=...
            if near(u,v,stop) then
                direct+=1
                start={x=h,y=y,z=z}
            elseif near(u-dx,v,stop) then
                retries+=1
                check(start and near(h,y,start) and z==start.z,"same origin on retry")
            end
        end
        local r=roads[h]
        if r and (near(r.u,r.v,stop) or ((empty or (recover and r.z>point.z-1)) and near(r.u-dx,r.v,stop))) then
            if name=="PATH::SIMULATED_ROUTE_GET_ETA" then return 0 end
            if name=="PATH::_SIMULATED_ROUTE_GET_COORD_AND_DIRECTION" then return end
        elseif r and near(r.u-dx,r.v,stop) and name=="PATH::_SIMULATED_ROUTE_GET_COORD_AND_DIRECTION" then
            local t,out=...
            original(name,sig,h,...)
            if t==1 then buffer.writef32(out,8,r.w+endZ) end
            return
        end
        return original(name,sig,h,...)
    end
    for _,reverse in {false,true} do
        data.pickup=if reverse then stagedHotel else gate
        data.drop=if reverse then gate else stagedHotel
        data.waitId=if reverse then "W1" else "W8"
        point=if reverse then saved.stop else {x=stop.x+500,y=stop.y,z=stop.z}
        direct,retries=0,0
        launch()
        check(direct==1 and retries==1,"one checked retry")
        local j=accept(5)
        point=j.pickup
        check(Pick.distance(if reverse then j.choice.result else j.pickup,stop)<0.01,"curb preserved")
        waitFor(function() return j.phase=="ride" or not Ride.trip() end,"node boarding")
        check(j.phase=="ride","node journey")
        travel(j.pickup,j.dest)
        check(finished().outcome=="Completed","node settlement")
        cleaned()
    end
    -- Session 89: upper origin fails twice, lower alternate reaches only the same-level target node.
    data.pickup,data.drop,data.waitId=gate,stagedHotel,"W8"
    point={x=stop.x+500,y=stop.y,z=8.9}
    recover,direct,retries=true,0,0
    Offer.respond(launch(),"decline")
    check(finished().outcome=="Cancelled" and direct==2 and retries==2 and start.z<3,"lower start plus target retry")
    recover=false
    data.pickup,data.drop,data.waitId=stagedHotel,gate,"W1"
    for _,case in {{5,-7,0,false},{26,0,0,false},{5,0,-7,false},{5,0,0,true}} do
        dx,dz,endZ,empty=case[1],case[2],case[3],case[4]
        direct,retries=0,0
        point=saved.stop
        check(book().active,"node negative")
        local result=finished()
        check(result.outcome=="Failed" and direct>0 and direct<=2,"unsafe node rejected")
        check(retries==(if dz~=0 or dx>25 then 0 else direct),"bounded node probes")
        check(next(roads)==nil,"node handles released")
    end
    vise.native.call=original
    data.pickup,data.drop,data.waitId=gate,stagedHotel,"W8"
end
nodeTests()
-- Session 85 airport loop. Override only the approach probe.
local function detour()
    local stop=second.stop
    point={x=stop.x+500,y=stop.y,z=stop.z}
    local ordinary=Pick.contextChoice(point,{},"pick",0,0,0,nil,true)
    check(ordinary.o.hi_of(1)==1800,"ordinary Shuttle cap")
    local capped=Pick.contextChoice(point,{},"pick",0,0,0,1600,true,true)
    check(capped.o.hi_of(1)==1600,"explicit approach limit")
    local original=vise.native.call
    local length,gap,hits=1900,8,0
    vise.native.call=function(name,sig,h,...)
        local r=roads[h]
        if r and math.abs(r.u-stop.x)<1 and math.abs(r.v-stop.y)<1 then
            if name=="PATH::SIMULATED_ROUTE_GET_ETA" then hits+=1 return length end
            if name=="PATH::_SIMULATED_ROUTE_GET_COORD_AND_DIRECTION" then
                if length==0 then return end
                local t,out=...
                original(name,sig,h,...)
                buffer.writef32(out,0,r.x+(r.u+gap-r.x)*t)
                return
            end
        end
        return original(name,sig,h,...)
    end
    Offer.respond(launch(),"decline")
    check(hits>0 and finished().outcome=="Cancelled","checked airport detour")
    for _,bad in {{2401,8,"2401 m"},{1900,300,"300 m"},{0,8,"empty"}} do
        length,gap=bad[1],bad[2]
        check(book().active,"start negative probe")
        local result=finished()
        check(result.outcome=="Failed" and string.find(result.reason,bad[3],1,true),result.reason)
    end
    -- Exercise both sides of the commercial spacing boundary and the boundary itself.
    local prevStop,prevWait=saved.stop,saved.wait
    local function testSpacing(metres)
        local origin=second.stop
        saved.stop={x=origin.x+metres,y=origin.y,z=origin.z,heading=0}
        saved.wait={x=origin.x+metres,y=origin.y+4,z=origin.z,heading=0}
        for _,reverse in {false,true} do
            data.pickup=if reverse then stagedHotel else gate
            data.drop=if reverse then gate else stagedHotel
            data.waitId=if reverse then "W1" else "W8"
            point=data.pickup.record.stop
            stop=data.drop.record.stop
            if metres==0 then
                local result=book()
                check(not result.active and result.reason=="Choose two different stops","same coordinates under different keys")
                continue
            end
            for _,probe in {{1900,8},{470,33},{3100,8},{470,51,"51 m"},{0,0,"empty"},{99000,8,"99000 m"}} do
                length,gap,hits=probe[1],probe[2],0
                if probe[3] then
                    check(book().active,"probe destination")
                    local result=finished()
                    check(result.outcome=="Failed" and string.find(result.reason,probe[3],1,true),result.reason)
                else
                    Offer.respond(launch(),"decline")
                    check(finished().outcome=="Cancelled","checked survey journey")
                end
                check(hits>0,"destination measured")
            end
        end
    end
    for _,metres in {120,400,485,0} do testSpacing(metres) end
    data.pickup,data.drop,data.waitId=gate,{key=gate.key,record=saved},"W8"
    saved.stop.x+=20 saved.wait.x+=20
    local duplicate=book()
    check(not duplicate.active and duplicate.reason=="Choose two different stops","same key with differing snapshots")
    local commercial=Pick.contextChoice(point,{},"dest",1000,500,7000,nil,true)
    check(commercial.o.lo==500 and commercial.o.ratio_max==2.2,"ordinary destination rules")
    -- Ordinary Shuttle dispatch must still discard a hotel at or within 400 m.
    for _,gap in {120,400,401} do
        local pickup={slot=5585,tag=1,x=hotel.x+gap,y=hotel.y,z=hotel.z}
        local p=C.new(pickup,10,true,"Group",500,2000,800,"RydeVans")
        p.leg,p.pick,p.pool,p.offset,p.n="dest",{result=pickup},{6185},0,1
        p.floor,p.limit=500,7000
        C.tick(p,0.05)
        check((p.dest~=nil)==(gap>400),"ordinary Shuttle spacing "..gap)
    end
    saved.stop,saved.wait=prevStop,prevWait
    data.pickup,data.drop,data.waitId=gate,stagedHotel,"W8"
    vise.native.call=original
    point=second.stop
end
detour()
launch()
saved.stop.y+=2
Offer.respond(Offer.peek(),"accept")
check(finished().outcome=="Failed","destination edited before acceptance")
saved.stop.y-=2
data.pickup=central
data.waitId="W1"
central.record.stop.x+=1
check(not book().active,"stale DB geometry")
central=db(5585)
data.pickup=db(5593)
data.pickup.record.eligible=true
check(not book().active,"forged eligibility")
for _,route in {{central,banner},{banner,gate},{gate,stagedHotel},{stagedHotel,central}} do
    data.pickup,data.drop=route[1],route[2]
    point=data.pickup.record.stop
    data.waitId=if data.pickup==gate then "W8" else "Random"
    launch()
    local j=accept(5)
    check(j.pickup.slot~=j.choice.result.slot,"distinct slots")
    check(Pick.distance(j.pickup,point)<0.01 and Pick.distance(j.choice.result,data.drop.record.stop)<0.01,"both curbs")
    waitFor(function() return j.phase=="ride" or not Ride.trip() end,"independent boarding")
    check(j.phase=="ride","independent trip")
    travel(j.pickup,j.dest)
    local report=finished()
    check(report.pickupKey==data.pickup.key and report.dropKey==data.drop.key and report.outcome=="Completed","pair identity")
    check(report.waitId==(if data.pickup==gate then "W8" else "W1"),"effective waiting point")
    check(report.boarded==5 and report.exited==5,"boarding and exit evidence")
    cleaned()
end
print("Developer survey booking tests passed: 1372 records, 9 eligible, all four pairings")
end
independentRoutes()
