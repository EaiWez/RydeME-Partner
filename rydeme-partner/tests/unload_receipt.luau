-- Control uses HUD acceptance and writable storage. The transition replay uses
-- the phone and the departing script's rejected writes after ownership transfer.
if not replaced then
    frame() buttons[1]=true frame() buttons[1]=false
end
check(Ride.doing()=="ride: pickup" and credits==0,"unsettled before pickup")
local initial=kv.pro_trip_29
check(kv.pro_history_count.n==29 and initial.status=="Interrupted" and initial.reason=="No final receipt"
    and initial.gross==70 and initial.total==0,"accepted quote indexed before unload")
local write,attempts=vise.storage.set,0
vise.storage.set=function(k,v)
    if k=="pro_trip_29" then attempts+=1 end
    if replaced then return false end
    return write(k,v)
end
unload("reload")
vise.storage.set=write
local warnings=0
for _,s in logs do
    if string.find(s,"History storage unavailable",1,true) then warnings+=1 end
end
check(not Ride.on_ride() and attempts==1 and warnings==(if replaced then 1 else 0),"cleanup and one final write, warning only on rejection")
check(credits==0 and money==0 and kv.pro_history_count.n==29,"interruption cannot pay or append")
local function restart()
    for _,id in {"storage/stats","notifications/journal","economy/pay","career/career"} do loaded["rydeme/"..id]=nil end
    local stats=require("rydeme/storage/stats")
    stats.tick()
    return stats,require("rydeme/notifications/journal"),require("rydeme/economy/pay")
end
local stats,archive,pay=restart()
local row=archive.read(29)
check(row.status=="Interrupted" and row.total==0 and row.gross==70 and row.reason==
    (if replaced then "No final receipt" else "Shift interrupted"),"persisted reason after restart")
check(archive.indexed() and not stats.blocked(),"valid placeholder permits the next booking")
local previousMoney,previousRides=stats.now.money,stats.now.rides
pay.tip=function() return 0 end
local ticket=assert(pay.accept(cab,{name="Economy",rate=1},2000,1,false,0,78))
local record=archive.begin(ticket,{pickup="Cafe",destination="Hotel"},1000,5,1)
pay.start(ticket)
pay.tick(100,15)
local result=assert(pay.finish(ticket,cab,1,record))
check(archive.finish(record,"Completed","OK",result)~=false,"new terminal receipt")
local final,saved=restart()
local paid=saved.read(30)
check(saved.count==30 and paid.status=="Completed" and paid.gross==78 and paid.total==78
    and credits==1 and money==78 and not final.blocked(),"one credit reconciles with the next saved receipt")
check(final.now.money==previousMoney+78 and final.now.rides==previousRides+1,"exactly one completed fare in stats")
check(saved.read(29)==row and saved.read(28).total==40,"prior rows preserved")
print("Interrupted booking",if replaced then "replaced" else "writable",checks)
