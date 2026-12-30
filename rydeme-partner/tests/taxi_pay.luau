-- Real offer, charge, receipt and reservation paths against the in-memory host.
Stats.tick()
local Taxi=require("rydeme/economy/taxi")
local J=require("rydeme/notifications/journal")
math.randomseed(808)
local function quote(deal)
    return {name="RydeTaxi",rate=1,deal=deal}
end
local function find(want,amount)
    for i=1,250 do
        local d=Taxi.offer()
        if Taxi.counter(d,amount)==want then return d end
    end
    error("missing seeded customer type")
end
for _,n in {5,10,15} do
    local good=find(true,n)
    check(Taxi.adjustment(good)==n and not Taxi.counter(good,5) and good.extra==n,"one counter only")
    local bad=find(false,n)
    check(bad.refused and not Taxi.counter(bad,5) and not Pay.accept(cab,quote(bad),2000,1,false,0,52,0),"refusal final")
end
local forged={extra=15,asked=true}
check(not Pay.accept(cab,quote(forged),2000,1,false,0,67,0),"forged adjustment")
local street=Taxi.offer()
check(not Taxi.counter(street,7) and not street.asked,"unknown choice")
street.extra=15
check(not Pay.accept(cab,quote(street),2000,1,false,0,67,0),"display mutation")
check(not Pay.accept(cab,quote(),2000,1,true,12,64,0),"no duplicate Group charge")
check(not Pay.accept(cab,quote(),2000,1,false,7,59,950),"app approach mismatch")
local deal=find(true,10)
check(not Pay.accept(cab,quote(deal),2000,1.5,true,9,97,950),"no street approach charge")
check(not Pay.accept(cab,quote(deal),2000,1.5,true,6,84,0),"stale price")
local t=Pay.accept(cab,quote(deal),2000,1.5,true,6,94,0)
check(t and t.gross==94 and table.isfrozen(t),"one $6 Group and one $10 counter after surge")
local rec=J.begin(t,{pickup="Street",destination="Station",kind="Group",pax=3},0)
Pay.start(t)
local function stop(ticket,left)
    for _=1,6 do
        left-=10
        Pay.meter(ticket,1,10,left,true)
    end
    for _=1,25 do Pay.meter(ticket,1,0,left,true) end
    return left
end
Pay.meter(t,1,10,1800,true)
local left=stop(t,1800)
local fixed,fee=Pay.meter(t,1,10,left-10,true)
check(fixed==94 and fee==0,"no waiting on fixed price")
check(not Pay.finish(t,cab,1,rec,false),"Group identity gate")
local paid=Pay.finish(t,cab,1,rec,true)
check(paid and paid.fare==94 and paid.counter==10 and credits==1,"fixed fare once")
J.finish(rec,"Completed","",paid)
check(J.read(rec.row.id).counter==10 and rec.row.gross==94,"fixed receipt")
check(not Pay.accept(cab,quote(deal),2000,1.5,true,6,94,0),"no replay")
local app=Pay.accept(cab,quote(),2000,1,false,3,55,950)
check(app and not Pay.readMeter(app),"meter hidden before start")
rec=J.begin(app,{pickup="App",destination="Station"},950)
Pay.start(app)
local initial=Pay.meter(app,1,10,1800,true)
check(initial==43,"minimum plus ordinary pickup")
left=stop(app,1800)
local _,pending=Pay.readMeter(app)
check(pending==0,"stopped time requires onward progress")
local moved,wait=Pay.meter(app,1,10,left-10,true)
check(moved>initial and wait==1,"progress and bounded stop")
left-=10
for _=1,8 do
    left=stop(app,left)
    left-=10
    Pay.meter(app,1,10,left,true)
end
local running,limit=Pay.readMeter(app)
check(limit==6 and running<=61,"trip cap")
local before=money
rec.late=10
paid=Pay.finish(app,cab,1,rec)
check(paid and paid.gross==61 and paid.waiting==6 and paid.fare==55 and paid.late==6,"waiting before deductions")
check(not Pay.finish(app,cab,1,rec) and credits==2 and not Pay.readMeter(app),"one bank movement")
J.finish(rec,"Completed","",paid)
local saved=J.read(rec.row.id)
check(saved.quoted==55 and saved.gross==61 and saved.waiting==6 and saved.total==money-before,"receipt reconciles")
local base=Pay.accept(cab,quote(Taxi.offer()),2000,1,false,0,52,0)
Pay.start(base)
Pay.meter(base,1,10,1800,true)
left=stop(base,1800)
Pay.meter(base,1,0,left,false)
Pay.meter(base,1,10,left-10,true)
for i=1,4 do
    Pay.meter(base,1,10,left,true)
    Pay.meter(base,1,10,left-10,true)
end
for _=1,20 do Pay.meter(base,1,0,left-10,true) end
Pay.meter(base,1,10,left-20,true)
local previous,noFee=Pay.readMeter(base)
check(noFee==0,"no driver absence or repeated progress charge")
Pay.meter(base,1,10,120,true)
Pay.meter(base,100,0,120,true)
Pay.meter(base,1,math.huge,120,true)
local final,unchanged=Pay.readMeter(base)
check(previous==final and unchanged==0,"jumps, gaps and invalid samples")
Pay.cancel(base)
check(not Pay.finish(base,cab,1) and credits==2,"cancelled meter never payable")
