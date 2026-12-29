-- Ordinary driver, real shift, renderer, route checks, quote, payment and release.
hour,minute,rain=18,30,0
point={x=-2790,y=-780,z=2}
local origin=point
local history
local original=C.tick
C.tick=function(p,dt)
    check(p.sample and p.history,"runtime demand attached")
    history=p.history
    original(p,dt)
end
local prefs=require("rydeme/storage/preferences").values
check(prefs.demandAlerts and prefs.demandMap,"new profile enables demand features")
prefs.demandAlerts=false
local config=require("rydeme/core/config").demand
local journal=require("rydeme/notifications/journal")
local banners=0
local originalCall=vise.native.call
local originalResolve=vise.native.resolve
vise.native.resolve=function(k)
    if k=="VISE::_PHONE_NOTIFY" then return "hash" end
    return originalResolve(k)
end
vise.native.call=function(k,s,...)
    if k=="VISE::_PHONE_NOTIFY" then
        local title=select(3,...)
        if buffer.readstring(title,0,buffer.len(title)-1):find(" demand ",1,true) then banners+=1 end
        return 1
    end
    return originalCall(k,s,...)
end
open()
local savedScale=config.waitScale
config.waitScale=4
selectRow() close()
config.waitScale=savedScale
check(Ride.on_shift(),"go online")
local localRate=demand.at(demand.current(),point).rate
check(localRate>1.5 and localRate<1.65,"cab on edge")
frame(.15)
local here=Ride.demandHere(cab)
check(here and here.tip and here.tip.zone=="Airport" and here.sample.rate==localRate,"idle Home")
table.clear(lines)
open()
local text=require("rydeme/ui/text")
check(lines["Dispatcher  /  "..text.stopName(here.tip.name,30)] and lines[text.distance(here.tip.distance,2).." away"],"named target and distance")
check(lines[string.format("%s demand  /  Potential %.2fx",here.tip.level,here.tip.rate)],"target level and potential surge")
check(not prefs.demandAlerts and banners==0,"explicit opt-out suppresses alerts")
prefs.demandAlerts=true
frame()
check(banners==0,"no alert over Home")
close()
frame()
check(banners==1 and journal.messages[1].title:find("Very high demand",1,true),"idle native dispatcher")
local o
for n=1,24 do
    for i=1,500 do
        frame()
        o=Offer.peek()
        if o and o.started then break end
    end
    check(o and o.started and history and not Ride.demandHere(cab),"offer preempts advice")
    check(banners==1,"no parallel offer alert")
    local gap=history.gap
    Offer.visible(o) Offer.visible(o)
    check(history.gap==gap and gap~=nil,"display counted once")
    local expected=demand.at(demand.current(),o.pickup)
    check(o.info.surge==expected.rate,"quote at first pickup")
    if expected.zone=="Airport" and expected.rate~=localRate then break end
    Offer.respond(o,"decline") frame()
end
check(o.info.surge>1.5 and o.info.surge~=localRate and credits==0,"distinct pickup quote")
local locked=o.info.gross
pickup,dest=o.pickup,o.dest
hour,rain=4,0
demand.reset()
check(demand.current().rate==1,"changed conditions")
Offer.respond(o,"accept") frame()
local trip=Ride.trip()
check(trip and trip.ticket.gross==locked and trip.ticket.surge==o.info.surge and table.isfrozen(trip.ticket),"ticket locked")
check(locked==Pay.estimate(trip.ticket.meters,trip.ticket.rate*trip.ticket.surge)+o.info.supplement,"extras once")
for i=1,50 do
    point={x=origin.x+(pickup.x-origin.x)*i/50,y=origin.y+(pickup.y-origin.y)*i/50,z=pickup.z}
    frame()
end
point=pickup
for i=1,50 do frame() if Ride.doing()=="ride: ride" then break end end
check(spawned and seated and credits==0,"boarding")
hour,rain=18,1
demand.reset()
for i=1,80 do
    point={x=pickup.x+(dest.x-pickup.x)*i/80,y=pickup.y+(dest.y-pickup.y)*i/80,z=dest.z}
    frame()
    if credits>0 then break end
end
frame()
check(credits==1 and trip.record.row.gross==locked and trip.record.row.surge==o.info.surge,"one locked settlement")
check(banners==1,"no dispatcher interruption")
unload()
check(credits==1 and not next(roads),"one payment and clean unload")
print("Demand flow",checks,localRate,o.info.surge,locked)
