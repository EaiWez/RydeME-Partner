local C=require("rydeme/driving/condition")
local J=require("rydeme/notifications/journal")
local N=require("rydeme/notifications/card")
local D=require("rydeme/ui/phone")
local P=require("rydeme/storage/preferences")
local draws=0
D.on_screen=function() draws+=1 return true end
local s={row={service="Comfort"},arrived=true,movingPhase=true}
C.start(s,cab)
local j={record=s}
for i=0,3599 do U.clock=i/60 N.events(j) end
print("60 seconds calm, HUD draws",draws)
check(draws==240,"hide after boarding")
health=0.9845
C.tick(s,cab)
check(s.comfort==90 and s.incidents==1 and s.stage==1,"small impact")
N.events(j)
check(draws==241,"impact draws")
U.clock+=0.3 C.tick(s,cab)
check(s.comfort==90,"same sample")
U.clock+=8 N.events(j)
check(draws==241,"hide after event")
health=0.89 C.tick(s,cab)
check(s.stage==3 and s.damage==15 and s.comfort==60 and s.incidents==2,"stage only")
health=0.69
check(C.tick(s,cab,true) and s.pull,"severe at settlement")
P.values.braking=true
health=1
local b={row={service="Economy"}}
C.start(b,cab)
local function step(v) U.clock+=0.25 C.motion(b,U.clock,v,0) end
step(30) step(27) step(25) step(24)
check(b.feedback==nil,"isolated slowdown")
step(21) step(18)
check(b.feedback==nil and b.comfort==100,"silent slowdown")
local a={row={service="Comfort"}}
C.start(a,cab)
health=0.999 C.tick(a,cab)
check(a.comfort==100,"minor wear")
health=0.996 U.clock+=0.3 C.tick(a,cab)
check(a.comfort==98,"impact threshold")
local z={row={service="Premium"}}
health=1 C.start(z,cab)
P.values.damage=false
health=0.9 C.tick(z,cab)
check(z.comfort==100 and z.stage==0,"disabled penalties")
health=0.65 check(C.tick(z,cab,true),"severe still cancels")
print("Event checks",checks)

for i,id in ipairs({"0x81C17FD1616D25F4","0xB30F87FE30CA5AC0"}) do
 local v=Tiers.classify({model=id,class=i-1,doors=6,usable=6,free=3,bike=false,condition=100})
 check(v.rank=="Economy","unknown class 0/1 cannot qualify XL")
end
health=1
P.values.damage=true; local hit={row={service="Comfort"},arrived=true,movingPhase=true}
C.start(hit,cab)
health=nil U.clock+=0.3 C.tick(hit,cab,true)
health=0.92 U.clock+=0.3 C.tick(hit,cab,true)
check(hit.majors==1 and hit.hitDetail and hit.damage==15,"impact across gap")
health=0.918 U.clock+=0.3 C.tick(hit,cab,true)
check(hit.majors==1 and hit.hitUntil>U.clock,"no repeat")
print("Extra checks passed")
table.clear(J.queue)
J.notify("Vehicle damaged","-15% fare",true)
J.notify("Passenger concerned","Cornering",true)
check(#J.queue==1 and J.queue[1].title=="Vehicle damaged","impact takes priority")
J.notify("Final warning","Pull over",true)
check(J.queue[1].title=="Final warning","critical warning wins")

-- Render taxi and non-taxi notices in sequence, including a delayed receipt.
do
    local lines={}
    local function noop() end
    D.on_screen=function(_,_,draw) draw(1920,1080) return true end
    D.hudArt,D.rect,D.menu=noop,noop,noop
    local badges,panels=0,0
    D.taxiBadge=function(_,_,size)
        if size==24 then badges+=1
        else check(size==28,"taxi status icon size") panels+=1 end
    end
    D.fit=function(_,_,size) return size end
    D.width=function(text) return #text*7 end
    D.line=function(_,_,text,_,_,colour) lines[text]=colour end
    local function yellow(key)
        local c=lines[key]
        return c and c[1]==255 and c[2]==204 and c[3]==35
    end
    local rec={row={service="RydeTaxi"},arrived=true}
    local ride={record=rec,phase="ride",info={meter=62,taxiSource="Street",waitFare=2}}
    table.clear(J.queue)
    P.values.hud=true
    N.events(ride)
    check(panels==1 and badges==0,"meter uses the status icon")
    check(yellow("Metered fare") and yellow("$62") and lines["Waiting fee +$2 of $6"],"taxi meter banner")
    ride.info.fixed=true
    N.events(ride)
    check(yellow("Agreed fare") and lines["No waiting charges"],"fixed fare banner")
    J.jobNotice(rec,"Ride complete","Fare paid",false,"+$62")
    N.events(nil)
    check(yellow("Ride complete") and yellow("+$62"),"taxi completion survives cleanup")
    table.clear(J.queue)
    J.jobNotice({row={service="Economy"}},"Ride complete","Fare paid",false,"+$62")
    N.events(nil)
    check(not yellow("Ride complete") and not yellow("+$62"),"regular payment keeps original theme")
    table.clear(J.queue)
    J.notify("Service stop reached","Stop")
    N.events(ride)
    check(lines["Service stop reached"] and not yellow("Service stop reached"),"unrelated notification independent")
    local info={height=180,heading="RydeTaxi",rideId="RydeTaxi",riders="1 rider",amount="$62",label="Solo",eta="ETA",rows={{y=115,lines={"Hotel"},km=""}}}
    N.draw({info=info,aspect=16/9},18,30)
    check(badges==1,"taxi offer uses the 24px icon")
    check(yellow("RydeTaxi") and yellow("18s"),"taxi offer")
    info.heading,info.rideId="RydeGo","Economy"
    N.draw({info=info,aspect=16/9},18,30)
    check(badges==1 and not yellow("RydeGo") and not yellow("18s"),"ordinary offer")
end
