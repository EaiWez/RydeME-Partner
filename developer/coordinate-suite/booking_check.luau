-- Run through the generated Partner hook, offer, road, Party and exit controllers.
local saved={schema=2,name="Test Gate",category="Airport",
    stop={x=point.x,y=point.y,z=point.z,heading=90},
    waitingPoints={{id="W2",heading=0,x=point.x+17,y=point.y,z=point.z},
        {id="W3",heading=0,x=point.x+4,y=point.y,z=point.z+1,groundZ=point.z}}}
local key="survey_0002"
local data={key=key,record=saved,waitId="W3",reverse=false,reference=6185,count=5}
local partnerTick=tick
local get=vise.storage.get
vise.storage.get=function(k) if k==key then return saved end return get(k) end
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
    check(j.dest.slot==(if data.reverse then -1 else 6185),"requested drop")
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
print("Developer survey booking tests passed")
