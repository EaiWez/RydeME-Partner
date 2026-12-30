-- Render the same policy states across the phone and HUD. No gameplay or payments.
local Profiles=require("rydeme/career/profiles")
local Career=require("rydeme/career/career")
local Pref=require("rydeme/storage/preferences")
local Journal=require("rydeme/notifications/journal")
local Cabs=require("rydeme/vehicles/cabs")
local Vans=require("rydeme/vans/control")
local Config=require("rydeme/core/config")
local Text=require("rydeme/ui/text")
local native=vise.native.call
local metric=true
local words,count,peak={},0,0
vise.gameui.picture_load=function(_,name) return name end
vise.native.call=function(name,sig,...)
    if name=="MISC::SHOULD_USE_METRIC_MEASUREMENTS" then return metric end
    if name=="GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV" then
        local _,_,x,y,w,h=...
        assert(x-w/2>=-.001 and x+w/2<=1.001 and y-h/2>=-.001 and y+h/2<=1.001,"off-screen consistency fixture sprite")
        count+=1
        return
    end
    return native(name,sig,...)
end
loaded["rydeme/ui/phone"]=nil
loaded["rydeme/notifications/card"]=nil
local Phone=require("rydeme/ui/phone")
Phone.frame=function(_,paint) paint() return true end
Phone.game_image,Phone.game_ready=noop,noop
local line=Phone.line
Phone.line=function(x,y,text,...)
    words[text]=true
    return line(x,y,text,...)
end
local Ride=require("rydeme/rides/ride")
local active,incoming
Ride.trip=function() return active end
Ride.busy=function() return active~=nil end
Ride.cancelReason=function() return "Wait for boarding" end
Offer.peek=function() return incoming end
Offer.pending=function() return incoming~=nil end
Offer.visible=function() return 23 end
local screen
local function step(key)
    U.clock+=.8
    if key=="select" then screen.select(noop)
    elseif key=="back" then check(screen.back(),"Back consumed")
    elseif key then keys[key]=true end
    table.clear(words)
    count=0
    screen.tick()
    table.clear(keys)
    check(count>10 and count<480,"consistency screen sprite budget: "..count)
    peak=math.max(peak,count)
end
local function see(...)
    for _,text in {...} do check(words[text],"missing UI text: "..text) end
end
local function absent(...)
    for _,text in {...} do check(not words[text],"misleading UI text: "..text) end
end
local function down(n)
    for _=1,n do step("DPAD_DOWN") end
end
local function home()
    active,incoming=nil,nil
    screen=loaders["rydeme/ui/screen"]()
    screen.show(true,false)
    U.clock+=3
    step() step("select") step("select")
    see("Today's Earnings")
end
Stats.tick()
Stats.now.stars,Stats.now.reviews=50,10

-- Persisted specialist selection can be blocked by a later Group opt-out.
-- The UI must expose that blocker and still let an offline driver switch it off.
local inspect=Cabs.inspect
local shuttle={model=Vans.model,class=12,bike=false,doors=6,usable=5,free=5,
    condition=100,shuttleReady=true,van=Vans.vehicle(Vans.model)}
Cabs.inspect=function() return table.clone(shuttle) end
local row=Tiers.classify(shuttle).rows[8]
check(not row.on and not row.why and Tiers.toggle(row),"select verified Shuttle service")
Pref.values.group=false
home() step("RB") down(7)
see("RydeVans","Selected / blocked","Enable Group in Booking preferences")
absent("Turn off for standard rides")
step("select")
check(not Vans.commercial(Vans.model),"blocked RydeVans selection can be switched off offline")
Pref.values.group=true
Cabs.inspect=inspect

-- Pickup grace and membership cancellation protection are independent policies.
home()
Stats.now.rides,Stats.now.stars,Stats.now.reviews=10,40,10
local allowance=require("rydeme/career/allowance")
local balance=assert(allowance.balance(Career.benefits(Stats.now),allowance.empty(),20261128))
check(balance.remaining==1 and Journal.grace(Stats.now.stars,Stats.now.reviews)==0,"Silver protection without rating-based grace")
incoming={info={title="RydeGo request",rideId="Economy",amount="$52",gross=52,pax=1,
    pickup="Avery Pawn",near="1.0 km",destination="Ambrosia",far="2.0 km"}}
step()
see("Dispatch & pickup grace","Low Priority / No pickup grace")
absent("Dispatch & protection","Low Priority / No protection")
Stats.now.stars=50
step()
see("High Priority / +30s grace")

-- Group acquisition remains in wait while boarding is already underway.
incoming=nil
active={phase="wait",fare="A",party={started=1,fare="B",seat=2},
    ticket={name="Economy",gross=52},info={kind="Group",pax=2,rideId="Economy",
        pickup="Avery Pawn",destination="Ambrosia",near="1.0 km",far="2.0 km"},
    record={row={riders=2},arrived=true,late=0,damage=0,comfort=100}}
step()
see("Passengers boarding")
absent("Wait for your rider")
local current=Journal.current
Journal.current=function() return nil end
table.clear(words)
count=0
require("rydeme/notifications/card").events(active)
see("Passengers boarding","Wait for both passengers to enter.")
check(count<=154,"boarding HUD sprite ceiling")
Journal.current=current
active.party.holds,active.party.spawned,active.party.pending={0,1,2},3,2
active.info.pax,active.record.row.riders=3,3
active.tracker="2 approaching / 1 seated"
step() see("2 approaching / 1 seated")
active.party.holds=nil
active.phase,active.party="board",nil
active.info.pax,active.record.row.riders=1,1
step() see("Passenger boarding")
absent("Passengers boarding")

-- Activity, receipt and performance share the game's units; km stays storage data.
local historyCount,read=Journal.count,Journal.read
local receipt={id=1,service="Economy",kind="Solo",riders=1,total=52,rate=1,km=9.75,
    pickup="Avery Pawn",drop="Ambrosia",wait=20,boardSeconds=5,duration=300,
    date="2026-12-28  11:30",car="Vapid Aleutian",stars=5,comfort=100,minimum=100,
    arrival="On time",impacts=0,loss=0,corners=0,fast=0,status="Completed",
    surge=1,bonus=0,tip=0,gross=52,reward=0,incentive=0,late=0,damage=0}
Journal.count,Journal.read=1,function() return receipt end
for _,useMetric in {true,false} do
    metric=useMetric
    home() step("RB") step("RB")
    see("Trip #1, "..(if metric then "9.8 km" else "6.1 mi"),"5 of 5")
    step("select")
    see("1 rider, "..(if metric then "9.75 km" else "6.06 mi"),"5 out of 5")
    for text in words do check(not text:find("/",1,true),"receipt separator: "..text) end
    step("select")
    see("Ride performance","1 rider, "..(if metric then "9.75 km" else "6.06 mi"),"5 out of 5")
    for text in words do check(not text:find("/",1,true),"performance separator: "..text) end
    check(receipt.km==9.75,"display conversion cannot rewrite stored kilometres")
end
metric=true
receipt.gross,receipt.total,receipt.damage,receipt.fuel,receipt.stars=73,59,9,5,4
receipt.surge,receipt.bonus=1.35,19
home() step("RB") step("RB") step("select")
see("Vehicle damage","-$9","Fuel stop","-$5","Total paid","$59","4 out of 5")
for text in words do check(not text:find("/",1,true),"deduction separator: "..text) end
receipt.status="Unconfirmed"
home() step("RB") step("RB") step("select")
see("Payment","Unknown")
absent("Total paid","$59")
Journal.count,Journal.read=historyCount,read

-- Global booking information describes both dispatch modes.
home() step("LB") step("LB") down(3) step("select")
see("Booking preferences")
step("DPAD_UP") step("select")
see("Group bookings","Standard 2-3 / RydeVans 4-5 riders.")
absent("2 or 3 riders, up to 3 destinations.")

-- UI consumes public safety state, independently of storage-failure simulation.
-- Career's own suite verifies malformed/read-failed persistence produces this state.
local safety,status,history=Career.safety,Career.status,Career.history
Career.safety=function() return "unavailable",0 end
Career.status=function() return "Safety records unavailable" end
Career.history=function() return {} end
home()
see("Dispatch blocked","Safety records unavailable")
for text in words do check(not text:find("0:00 remaining",1,true),"unknown safety cannot show a zero countdown") end
local notice=Journal.current
Journal.current=function() return {title="Dispatch suspended",detail="Wanted level",warning=true} end
table.clear(words)
count=0
require("rydeme/notifications/card").events(nil)
see("Dispatch blocked","Safety records unavailable")
absent("Safety cooldown","0:00")
check(count<=154,"unknown-safety HUD sprite ceiling")
Journal.current=notice
step("select")
see("Safety history","Records unavailable","Dispatch blocked","Safety records unavailable")
absent("All clear","Dispatch available","No active suspension","No incidents recorded.","TIME REMAINING")
step("DPAD_DOWN")
see("Records unavailable","Dispatch blocked","Safety records unavailable")
absent("No incidents recorded.","TIME REMAINING")
Career.safety,Career.status,Career.history=safety,status,history

-- Current benefits report storage availability and the minimum hold honestly.
local available=Career.holdReductionAvailable
Career.holdReductionAvailable=function() return false end
Stats.now.rides=150
home() step("LB") step("LB") step("select") down(5)
see("After wanted clearance","Reduction unavailable")
step("select")
see("After wanted clearance","Reduction unavailable","Safety storage could not be verified.")
absent("36 s hold  /  40% reduction")
Career.holdReductionAvailable=function() return true end
step()
see("36 s hold  /  40% reduction")
local cooldown=Config.career.cooldown
Config.career.cooldown=15
step()
see("15 s hold  /  15 s minimum")
absent("15 s hold  /  40% reduction")
Config.career.cooldown=cooldown
Career.holdReductionAvailable=available
print("UI consistency checks",checks,"peak",peak)
