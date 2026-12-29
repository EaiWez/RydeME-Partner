-- Synthetic saved history, one solo $48 request, real entry point and phone queue.
local journal=require("rydeme/notifications/journal")
kv.pro_history_count={n=28}
kv.pro_trip_28={id=28,status="Completed",total=40}
journal.count=28
require("rydeme/core/config").groups.enabled=false
Pick.destination_choice=function() return {done=true,result=dest,length=1700,starts={pickup}} end
x=-90 -- Outside the passenger spawn range, as in the existing flow fixture.
open() selectRow() close() frame()
check(Ride.on_shift(),"online before request")
if replaced then
    open()
    check(lines["You're Online"],"sign-out action available")
end
for _=1,400 do
    frame()
    if Offer.peek() then break end
end
local request=assert(Offer.peek(),"expected new request")
