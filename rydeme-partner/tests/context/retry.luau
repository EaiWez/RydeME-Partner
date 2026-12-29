-- A normal shift must survive a completely unrouteable cycle.
local journal=require("rydeme/notifications/journal")
local prefs=require("rydeme/storage/preferences").values
local title,advice="No reachable pickups nearby","Try moving to a main road."
local notifications={}
local nativeCall,resolve=vise.native.call,vise.native.resolve
vise.native.resolve=function(name)
    if name=="VISE::_PHONE_NOTIFY" then return "hash" end
    return if resolve then resolve(name) else nil
end
vise.native.call=function(name,sig,...)
    if name=="VISE::_PHONE_NOTIFY" then
        local heading,body=select(3,...)
        if buffer.readstring(heading,0,buffer.len(heading)-1)=="No reachable pickups" then
            check(buffer.readstring(body,0,buffer.len(body)-1)==advice,"local advice")
            table.insert(notifications,U.clock)
        end
        return 1
    end
    return nativeCall(name,sig,...)
end
fault="gap"
open() selectRow() close()
local retryAt,wait
for i=1,650 do
    frame()
    for _,msg in logs do
        local delay=string.match(msg,"Context waiting (%d+)s")
        if delay then retryAt,wait=U.clock,tonumber(delay) break end
    end
    if retryAt then break end
    table.clear(logs)
end
check(retryAt and wait>=10 and wait<=20 and Ride.on_shift(),"retry scheduled")
check(not Ride.pickupWarning() and #notifications==0,"one failed search stays quiet")
check(not Offer.peek() and not next(roads) and credits==0,"no invalid offer, handle leak or credit")
local before=issued
fault=nil
while U.clock-retryAt<wait-0.12 do frame() end
check(issued==before and Ride.on_shift(),"no polling during backoff")
for i=1,240 do
    frame()
    if Offer.peek() and Offer.peek().started then break end
end
check(Offer.peek() and Ride.on_shift() and credits==0,"recovered with no sign-in")
Ride.stop_shift(nil)
check(not Ride.on_shift() and not next(roads),"sign out")
-- Repeated failed searches produce one phone update without a persistent HUD line.
fault="gap"
table.clear(logs)
Ride.start_shift()
local cycles,alerts=0,0
for i=1,2400 do
    frame()
    for _,msg in logs do
        if string.find(msg,"Driver updates / No reachable pickups nearby / Try moving to a main road.",1,true) then
            check(cycles==1,"phone update on second failed search only")
            alerts+=1
        end
        if string.find(msg,"Context waiting",1,true) then cycles+=1 end
        if string.find(msg,"Pickup search misses=",1,true) then
            check(string.find(msg,if cycles<2 then "stage=0 " else "stage=3000 ",1,true),"recovery only after second miss")
        end
    end
    table.clear(logs)
    if cycles>=3 then break end
end
check(cycles==3 and alerts==1 and Ride.on_shift(),"one pickup warning across three failed searches")
check(#notifications==1 and Ride.pickupWarning()==title,"first warning survives third failure")
table.clear(lines)
open()
local q=demand.current()
check(lines[title] and lines[advice] and lines["Go offline"],"persistent Home warning and sign-out")
check(lines[string.format("%s demand  %.2fx",q.level,q.rate)],"market demand remains separate")
table.clear(lines)
frame(.2)
check(lines[title] and lines[advice],"still visible next paint")
close()
local active=U.clock
paused=true
for i=1,100 do frame(1) end
paused=false
check(U.clock==active and #notifications==1,"pause is not active time")
local safety=require("rydeme/career/career")
local status=safety.status
safety.status=function() return "Suspended" end
check(not Ride.pickupWarning(),"hidden during suspension")
safety.status=status
local servicePause=services.paused
services.paused=yes
check(not Ride.pickupWarning(),"hidden while requests paused")
services.paused=servicePause
check(not prefs.demandAlerts,"dispatcher alerts opt in")
local capped,repeatedAt=0,nil
local start=notifications[1]
prefs.demandAlerts=true
for i=1,4200 do
    local prior=U.clock-start
    prefs.demandAlerts=prior<89 or prior>=115
    frame()
    local elapsed=U.clock-start
    if prior<115 then check(#notifications==1,"no early or opted-out repeat") end
    for _,msg in logs do
        if msg:find("Pickup search misses=5 stage=5500 ",1,true) then
            capped+=1
            if prior>=115 and not repeatedAt then repeatedAt=U.clock end
        end
        if msg:find("Driver updates / "..title,1,true) then alerts+=1 end
    end
    table.clear(logs)
    if elapsed>240 then break end
end
check(capped>=5 and repeatedAt and notifications[2]==repeatedAt and #notifications==2,
    "one follow-up on a subsequent failed search, despite capped recovery")
local entries=0
for _,row in journal.messages do if row.title==title then entries+=1 end end
check(entries==1 and alerts==1,"no duplicate Driver update")
check(Ride.pickupWarning()==title,"Home persists after final reminder")
-- Drive across the boundary without triggering the unrelated save-load jump guard.
for dx=10,490,10 do point={x=dense.x+dx,y=dense.y,z=dense.z} frame() end
point={x=dense.x+499,y=dense.y,z=dense.z}
for i=1,9 do frame() end
check(Ride.pickupWarning()==title,"inside relocation threshold")
point={x=dense.x+500,y=dense.y,z=dense.z}
for i=1,9 do frame() end
check(not Ride.pickupWarning(),"500 m clears during backoff")
local moved=false
for i=1,1000 do
    frame()
    for _,msg in logs do
        if string.find(msg,"Pickup search misses=",1,true) then
            check(string.find(msg,"misses=1 stage=0 ",1,true),"area reset "..msg)
            moved=true
        end
    end
    table.clear(logs)
    if moved then break end
end
check(moved and not Ride.pickupWarning(),"new area requires two misses")
for i=1,900 do frame() if Ride.pickupWarning() then break end end
check(Ride.pickupWarning()==title and #notifications==3,"first alert rearmed in new area")
fault=nil
for i=1,1200 do frame() if Offer.peek() and Offer.peek().started then break end end
check(Offer.pending() and not Ride.pickupWarning(),"found pickup preempts warning")
Ride.stop_shift(nil)
point=dense
fault="gap"
Ride.start_shift()
for i=1,1100 do frame() if Ride.pickupWarning() then break end end
check(Ride.pickupWarning()==title,"second shift warning")
Ride.stop_shift(nil)
check(not Ride.pickupWarning(),"sign out clears warning")
fault="timeout"
frame()
Ride.start_shift()
check(Ride.on_shift(),"second shift")
for i=1,500 do frame() if next(roads) then break end end
check(next(roads),"unresolved road probe")
Ride.stop_shift(nil)
check(not next(roads) and not Ride.on_shift(),"sign out cancels pending probes")
unload()
check(credits==0,"no settlement on failed search")
print("Retry recovered after",wait,"s")
