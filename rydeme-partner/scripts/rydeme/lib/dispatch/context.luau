--!nonstrict
-- Contextual bookings. Standard uses the same checked planner as every other purpose.
local Pick = require("rydeme/locations/pick")
local Demand = require("rydeme/dispatch/demand")
local G = require("rydeme/core/config").groups
local pools = require("rydeme/locations/index")
local cells = require("rydeme/locations/drops_all").cells
local M = {}
local Stops=require("rydeme/core/config").dropoffs
local cap, chunk = 160, 16
-- One primary purpose, two category pools, relative weight by time,
-- probability of travelling towards the anchor by time. The second pool is the anchor.
local rules = {
    {"Airport transfer", "airport_links", "airport_transfer", {14,9,10,7}, {70,50,45,30}},
    {"Hospitality", "hotel_links", "hospitality", {12,14,15,7}, {18,58,80,65}},
    {"Nightlife", "night_links", "nightlife", {2,4,22,36}, {20,50,85,20}},
    {"Business", "office_links", "business", {24,20,8,4}, {85,55,20,35}},
    {"Shopping", "shop_links", "shopping", {8,24,14,5}, {65,55,35,25}},
    {"Residential commute", "residential", "business", {28,8,22,7}, {90,50,10,30}},
    {"Transport connection", "transport_links", "transport_connection", {14,12,10,8}, {75,50,30,35}},
    {"Leisure", "leisure_links", "leisure", {8,18,15,7}, {65,70,55,30}},
    {"Standard", "standard", "standard"},
}
-- Look up a tile once. Exact distance, recency and road access are checked later.
local function availability(p,category,kind)
    if not p.tile then return 0 end
    local offset=if p.donor then 1 else 9
    local near,total=0,0
    for _,tag in pools.members[category] do
        total+=p.tile[tag+offset]
        near+=p.tile[tag+offset+16]
    end
    if total < (if kind=="Shared" then 2 else 1) then return 0 end
    return if near>0 then 1+math.min(near,8)/8 else 0.4
end

-- Calibrate against completed offers, retaining the period and tile effects.
local balance={1.75,1.05,0.75,1,0.94,1.1,0.8,1.05}
function M.purposeWeight(p,id)
    if not p.priority or id<1 or id>8 then return 1 end
    if p.preferred==rules[id][1] then return 2 end
    return if id==1 or id==2 or id==4 then 1.4 else 1
end
local function distribution(p)
    local weights,outward=table.create(8,0),table.create(8,0)
    for id=1,8 do
        if p.used[id] then continue end
        local rule=rules[id]
        local base=rule[4][p.period]*balance[id]
        if id==p.last then base*=0.45 end
        local priority=M.purposeWeight(p,id)
        local forward=rule[5][p.period]/100
        if p.reverse then forward=1-forward end
        -- p.party reuses the service, available seats and single party roll.
        local kind=if p.sample and p.party then p.party(id) else p.kind
        for side=2,3 do
            local back=side==3
            if p.direction=="Outbound" and back or p.direction=="Return" and not back then continue end
            local direction=if back then 1-forward else forward
            local a=availability(p,rule[side],kind)
            local w=base*a*direction
            if p.sample then
                local access=p.access[rule[side]]
                if kind=="Shared" and access.total<2 then continue end
                w=Demand.weight(p.sample,id,back,base,direction,a,access)
            end
            -- Preserve the exact non-stacking membership factor before the cap.
            w*=priority
            weights[id]+=w
            if not back then outward[id]=w end
        end
        if weights[id]>0 then outward[id]/=weights[id] end
    end
    if p.sample then Demand.normalize(weights) end
    return weights,outward
end

local function draw(p)
    if p.forced then return p.forced,p.direction=="Return" end
    if p.specials>=3 then return (if not p.used[9] then 9 else nil),false end
    if p.attempt==0 then
        if p.sample then
            local ordinary,due=Demand.standard(p.history,p.standardRate==14,p.ratingRange==3000)
            p.guard=due
            if ordinary then return 9,false end
        elseif math.random(100)<=p.standardRate then return 9,false end
    end
    if p.sample and (not p.access or p.accessDonor~=p.donor) then
        p.access=Demand.supply(p.cab,p.maxPickup,p.donor,p.previousPickup)
        p.accessDonor=p.donor
    end
    local weights,outward=distribution(p)
    local total,last=0,nil
    for id,w in weights do
        if w>0 then total+=w last=id end
    end
    if not last then return (if p.used[9] then nil else 9),false end
    local roll=math.random()*total
    for id,w in weights do
        if w>0 and (roll<w or id==last) then return id,roll>=w*outward[id] end
        roll-=w
    end
end

function M.resolve(i)
    local a = pools.data
    local shard, cell, row = a[i],a[i+1],a[i+2]
    local block = cells[shard] and cells[shard][cell]
    local r = block and block[row]
    if not r or r[1]~=a[i+3] or r[2]~=a[i+4] or r[3]~=a[i+5] or r[4]~=a[i+6] then return nil end
    return r, a[i+7]
end

local function same(a,b,gap)
    if not b then return false end
    if a.slot==b.slot or Pick.distance(a,b)<=gap or (a.tag==1 and b.tag==1) then return true end
    for _,v in {a.label,a.long} do
        if v and v~=0 and (v==b.label or v==b.long) then return true end
    end
    return false
end

local function begin(p,leg,from,pool)
    p.reserve,p.reserveRank=nil,nil
    p.leg, p.from, p.pool = leg,from,pool
    p.offset, p.n, p.cursor = math.random(#pool)-1,math.min(cap,#pool),0
    p.lists = {{},{},{},{},{}}
    p.count, p.blocked = 0,0
end

local function attempt(p)
    local id,back=draw(p)
    if not id then return false end
    local rule=rules[id]
    if p.forced and id~=9 and p.direction=="Auto" then
        back=(math.random(100)>rule[5][p.period])~=p.reverse
    end
    if p.party then p.kind=p.party(id) end
    p.used[id]=true
    p.attempt+=1
    if id~=9 then p.specials+=1 end
    p.first=p.first or id
    p.id,p.purpose=id,rule[1]
    p.returning=p.reverse and id~=9 and p.direction=="Auto"
    p.origin,p.target=rule[2],rule[3]
    if back then p.origin,p.target=p.target,p.origin end
    p.pick,p.via,p.via3,p.dest=nil,nil,nil,nil
    p.limit,p.floor,p.wish=nil,nil,p.initialWish
    begin(p,"pick",p.cab,pools[p.origin])
    return true
end

-- Fixed road-survey fixtures, only exposed by the Developer profile.
-- R1 slot 8841 is Nauticus Condos, each terminal slot is a lower approach.
local lower = {Central=5585,North=5609,South=5617}
local function area(from)
    local x,y=math.floor(from.x/1000),math.floor(from.y/1000)
    local tile=if math.abs(y)<15 then pools.tiles[x*100+y] else nil
    return tile,not tile or tile[1]<80
end

-- Use the same origin density as Standard dispatch. Freeze both limits per search.
function M.limits(from,ratingRange)
    if ratingRange~=3000 then return ratingRange,nil end
    local _,sparse=area(from)
    if sparse then return 5000,3000 end
    return 3000,1500
end

local stages={3000,4000,5500}
-- Only ordinary first pickups can borrow a wider approach. Never extend the
-- paid trip, another pickup, fixed test routes or the total search budget.
function M.recovery(p,misses)
    if p.airport or misses<2 then return end
    p.recovery=stages[math.min(misses-1,#stages)]
    if p.maxPickup then p.maxPickup=math.max(p.maxPickup,p.recovery) end
end

-- Explicit slots exclude upper terminals, alternate bays and residential links.
local terminals = {lower.Central,lower.North,lower.South}
local BANNER_HOTEL = 6185
local AIRPORT_EXTRA_METRES = 3000
local hotels = {BANNER_HOTEL,2809,10177,10881,10889,10897}
local vanStops = table.clone(terminals)
for _,slot in hotels do table.insert(vanStops,slot) end

-- Treat all three VCIA curbs as one location for repeat suppression only.
local function sameStop(a,b)
    return a~=nil and b~=nil and (a==b or (table.find(terminals,a) and table.find(terminals,b))~=nil)
end

local function atCurb(from,d)
    return Pick.distance(from,d)<require("rydeme/core/config").arriveRange and math.abs(from.z-d.z)<2
end

local function vanStop(slot,tag,d)
    if d.pickup_only or not d.wait or Pick.distance(d.wait,d)>10 or math.abs(d.wait.z-d.z)>=2 then return false end
    if table.find(terminals,slot) then return tag==1 and d.z==1.9 and not d.gate end
    return tag==2 and table.find(hotels,slot) and pools.stays[slot]=="Hotel" and d.gate and d.gate_m>0
end

-- The browser and planner share the same Shuttle allowlist and role guards.
function M.surveyStop(slot)
    if not table.find(vanStops,slot) then return end
    local row,tag=M.resolve(slot)
    if not row then return end
    local d=Pick.contextPlace(row,true,true)
    if d and vanStop(slot,tag,d) then return d,tag end
end

local function period(hour)
    return if hour>=6 and hour<11 then 1 elseif hour>=11 and hour<17 then 2
        elseif hour>=17 and hour<22 then 3 else 4
end

-- Map ranking only. Compare active pickup sides at a common distance using
-- the same period, direction lottery, density and weather as dispatch.
-- Residential commuters return *from business*, never from homes at night.
function M.clusterWeight(q,tag,count)
    local t=period(q.hour)
    local access={dist=0,count=count,total=count}
    local function side(id,back)
        if Demand.activity(id,q.hour,back)<=1 then return 0 end
        local rule=rules[id]
        local f=rule[5][t]/100
        local chance=(11*f+(1-f))/12
        return Demand.weight(q,id,back,rule[4][t]*balance[id],if back then 1-chance else chance,
            1+math.min(count,8)/8,access)
    end
    return side(tag,tag~=6)+(if tag==4 then side(6,true) else 0)
end

-- Marginal first-draw pickup shares before a service/party roll. Average the
-- two direction draws after normalization, preserving the planner's RNG.
function M.recommendWeights(p,supply)
    local tile,sparse=area(p.cab)
    local chance,due=Demand.standardChance(p.history or {},sparse,p.ratingRange==3000)
    local shares=table.create(8,0)
    if due or not tile then return shares end
    local view={tile=tile,period=period(p.sample.hour),sample=p.sample,access=supply,
        last=p.last,priority=p.priority,preferred=p.preferred,donor=p.donor,
        kind=p.kind or "Solo",direction="Auto",used={}}
    for _,reverse in {false,true} do
        view.reverse=reverse
        local weights,outward=distribution(view)
        local mass=(1-chance)*(if reverse then 1/12 else 11/12)
        for id,w in weights do
            if id==6 then
                shares[6]+=mass*w*outward[id]
                shares[4]+=mass*w*(1-outward[id])
            else
                shares[id]+=mass*w*(1-outward[id])
            end
        end
    end
    return shares
end

function M.new(from,hour,donor,kind,lo,hi,wish,airport,last,previousPickup,previousDrop)
    local t=period(hour)
    if airport and airport~="Off" then
        local p={id=1,purpose=rules[1][1],airport=airport,
            returning=false,donor=donor,kind=kind,lo=lo,hi=hi,wish=wish,
            seconds=0,ticks=0,tried=0,probes=0,routes=0,done=false}
        if airport=="RydeVans" then
            local vans=require("rydeme/vans/control")
            if kind~="Group" or not vans.active(vans.model) then
                M.cancel(p,"invalid RydeVans session")
                return p
            end
            p.period=t
            p.previousPickup,p.previousDrop=previousPickup,previousDrop
            -- History is the previous offer in this shift, including declines.
            p.afterHotel=previousPickup~=nil and previousDrop~=nil
                and table.find(hotels,previousPickup)~=nil and table.find(hotels,previousDrop)~=nil
            -- A cab parked near its own gate needs a real approach probe
            -- unless it is already within the same-level arrival radius.
            local start=if from.gate then {x=from.x,y=from.y,z=from.z} else from
            p.cab,p.skipped=start,{}
            begin(p,"pick",start,vanStops)
            return p
        end
        local terminal=lower[string.match(airport,"%S+$")]
        local inbound=string.sub(airport,1,2)=="To"
        p.origin=if inbound then "residential" else "airport_transfer"
        p.target=if inbound then "airport_transfer" else "residential"
        p.testTarget=if inbound then terminal else 8841
        if not terminal or not require("rydeme/career/profiles").dev() or kind=="Shared" then
            M.cancel(p,"invalid airport fixture")
            p.help="Airport test / Choose Solo or Group"
        else
            begin(p,"pick",from,{if inbound then 8841 else terminal})
        end
        return p
    end
    local profiles=require("rydeme/career/profiles")
    local purpose=profiles.value(8)
    local forced=nil
    if purpose and purpose~="Auto" then
        for i,r in rules do if r[1]==purpose then forced=i break end end
    end
    local tile,sparse=area(from)
    return {period=t, donor=donor, kind=kind, lo=lo, hi=hi, wish=wish, initialWish=wish, cab=from,
        seconds=0,ticks=0,tried=0,probes=0,done=false,routes=0,leg="select",
        previousPickup=previousPickup,previousDrop=previousDrop,
        tile=tile,standardRate=if sparse then 14 else 6,forced=forced,last=last,
        reverse=math.random(12)==1,direction=profiles.value(9) or "Auto",
        attempt=0,specials=0,used={},failed={},misses={}}
end

-- The catalogue is sorted by 500 m cell. Seek only the cells within
-- the approach radius, then decode the closest eligible road stop.
local function firstCell(key)
    local a=pools.data
    local lo,hi=0,#a/8
    while lo<hi do
        local mid=math.floor((lo+hi)/2)
        if a[mid*8+2]<key then lo=mid+1 else hi=mid end
    end
    return lo*8+1
end

local function finite(v)
    return type(v)=="number" and math.abs(v)<math.huge
end
local function point(q)
    return type(q)=="table" and finite(q.x) and finite(q.y) and finite(q.z)
end

-- Caller owns driver speed, stopping distance, traffic and offer deadlines.
-- A stand uses its exact catalogue slot and requires the cab at the bay.
-- A passing cab needs a same-level curb ahead on the passenger side.
-- Taxi-only VCIA arrivals bays. Preserve the shared van survey.
-- Negative IDs are taxi-only and never index the shared stop pool.
M.taxiReturn=table.freeze({x=-1902.644,y=-596.530,z=2.961})
M.taxiLot=table.freeze({x=-1903.721,y=-594.272,z=2.02})
M.taxiHub=table.freeze({slot=-1,x=-1897.556,y=-591.647,z=3.093,
    zone="Hub",colour=0xFFCC23,label="VCIA Main Taxi Hub"})
M.gellhornHub=table.freeze({slot=-4,x=-6262.980,y=4223.140,z=23.679,
    zone="Hub",colour=0xFFCC23,label="Gellhorn Taxi",spawnOnly=true})
M.gellhornBay=table.freeze({x=-6261.883,y=4205.987,z=23.788,heading=2.734243,name="Gellhorn Taxi"})
M.gellhornWorker=table.freeze({x=-6275.628,y=4210.652,z=23.852,heading=4.306523})
M.rentalOffice=table.freeze({slot=-5,x=-1702.256,y=-97.907,z=3.391,heading=1.849106,
    zone="Office",colour=0x9700D6,label="RydeME Rental Office",spawnOnly=true})
M.officeBay=table.freeze({x=-1694.497,y=-99.191,z=3.538,heading=0.010638,name="RydeME Rental Office"})
M.officeWorker=table.freeze({x=-1701.507,y=-130.771,z=3.540,heading=4.357951})
function M.nearestTaxiHub(at)
    local hub,bay=M.taxiHub,M.taxiReturn
    if at and Pick.distance(at,M.gellhornHub)<Pick.distance(at,hub) then
        hub,bay=M.gellhornHub,M.gellhornBay
    end
    if at and Pick.distance(at,M.rentalOffice)<Pick.distance(at,hub) then
        return M.rentalOffice,M.officeBay
    end
    return hub,bay
end
-- These lane/lot bays are taxi-only. Check both purpose and label to
-- avoid silently moving a stand if a catalogue update reorders rows.
local extraBays={
    [9473]={7,0xD20435D5,"Central Transit"},
    [6529]={5,0x419548DE,"Southwest Shopping"},
    [7129]={4,0xB79D6657,"Northwest Business"},
    [8929]={3,0xFEDE7F1D,"North Nightlife"},
}
function M.taxiStand(slot)
    if slot==-3 then
        -- Private yard, separate from the rental desk and van routes.
        local airport,tag=M.surveyStop(5609)
        if not airport then return end
        local wait={x=-1932.476,y=-585.895,z=2.175}
        return {x=-1933.259,y=-588.966,z=2.088,wait=wait,front=wait,
            name="VCIA Taxi Yard",area=airport.area,label=0,home=false,mailbox=false,slot=slot,tag=tag},tag,"VCIA Taxi Yard"
    end
    local bay=extraBays[slot]
    if bay then
        local row,tag=M.resolve(slot)
        if not row or tag~=bay[1] or row[10]~=bay[2] then return end
        local d=Pick.contextPlace(row,false,true)
        if not d or d.pickup_only or not d.gate or d.gate_m<=0 or not d.wait
            or Pick.distance(d.wait,d)>10 or math.abs(d.wait.z-d.z)>=2 then return end
        return d,tag,bay[3]
    end
    local d,tag=M.surveyStop(slot)
    if d and slot==5585 then
        d=table.clone(d)
        d.x,d.y,d.z=-2307.015,-782.151,1.88
        d.wait={x=-2311.015,y=-782.151,z=2}
        d.front,d.home,d.mailbox=d.wait,false,false
    elseif d and slot==5617 then
        d=table.clone(d)
        d.x,d.y,d.z=-2222.362,-902.497,1.98
        d.wait={x=-2222.362,y=-904.497,z=2.13}
        d.front,d.home,d.mailbox=d.wait,false,false
    elseif d and slot==5609 then
        d=table.clone(d)
        d.x,d.y,d.z=-2156.15,-621.37,1.92
        d.wait={x=-2156.15,y=-617.37,z=2}
        d.front,d.home,d.mailbox=d.wait,false,false
    end
    return d,tag
end

-- Query the road at the cab and at candidate sites, never depend on speed alone.
local callNative=require("rydeme/core/util").call
function M.highway(at)
    local density,flags=buffer.create(8),buffer.create(8)
    local ok,found=callNative("PATH::GET_VEHICLE_NODE_PROPERTIES","v3,buf,buf->b",at.x,at.y,at.z,density,flags)
    return ok and found==true and bit32.band(buffer.readu32(flags,0),64)~=0
end

local function checkedCurb(from,forward,stand,d)
    local wait=if stand==-3 then d.wait else Pick.pavement(d.wait or d)
    -- The native search often misses recorded sidewalks under canopies and
    -- on wide streets. Only reuse the same site's checked waiting point.
    if not point(wait) or Pick.distance(wait,d)>10 or math.abs(wait.z-d.z)>=2 then
        if not stand and (d.name=="street" or d.home or d.gate or not d.wait or Pick.distance(d.wait,d)>5) then return nil end
        local w=d.wait
        if not point(w) or Pick.distance(w,d)>10 or math.abs(w.z-d.z)>=2 then return nil end
        local call=require("rydeme/core/util").call
        local loaded,ready=call("PATH::IS_NAVMESH_LOADED_IN_AREA","v3,v3->b",w.x-3,w.y-3,w.z-2,w.x+3,w.y+3,w.z+2)
        if not loaded or ready~=true then return nil end
        local z,n=buffer.create(4),buffer.create(24)
        local ok,hit=call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",w.x,w.y,w.z+1.5,z,n)
        local ground=buffer.readf32(z,0)
        if not ok or not hit or not (buffer.readf32(n,8)>=0.90 and math.abs(ground-w.z)<0.5) then return nil end
        wait={x=w.x,y=w.y,z=ground}
    end
    if not point(wait) or Pick.distance(wait,d)>10 or math.abs(wait.z-d.z)>=2 then return nil end
    if not stand then
        -- Ped navigation can report actor-centre Z. Spawn.lead verifies feet
        -- against collision Z, so snap only a nearby walkable surface.
        local z,n=buffer.create(4),buffer.create(24)
        local ok,hit=callNative("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",
            wait.x,wait.y,wait.z+2.5,z,n)
        local floorZ=buffer.readf32(z,0)
        if not ok or hit~=true or not (buffer.readf32(n,8)>=0.90
            and math.abs(floorZ-wait.z)<=1.4 and math.abs(floorZ-d.z)<2
            and math.abs(floorZ-from.z)<2) then return nil end
        wait={x=wait.x,y=wait.y,z=floorZ}
        local side=(wait.x-from.x)*forward.y-(wait.y-from.y)*forward.x
        if side<=0 then return nil end
    end
    local ok,road=require("rydeme/core/util").call("PATH::IS_POINT_ON_ROAD","v3->b",wait.x,wait.y,wait.z)
    if not ok or road~=false then return nil end
    d.wait,d.front=wait,wait
    return d
end

-- A real sidewalk beside the current lane can be usable even when
-- no stop in the catalogue lies at exactly that bearing. Keep a nearby
-- district anchor for routing but never use its doorway or passenger.
local function laneCurb(from,forward,fx,fy,aim,anchor)
    if not anchor then return nil end
    local x,y=from.x+fx*aim,from.y+fy*aim
    local ok,road=callNative("PATH::IS_POINT_ON_ROAD","v3->b",x,y,from.z)
    if not ok or road~=true then return nil end
    for _,offset in {4,8} do
        local d={x=x,y=y,z=from.z,area=anchor.area,label=anchor.label,slot=anchor.slot,
            tag=anchor.tag,name="street",home=false,residential=anchor.home,
            wait={x=x+fy*offset,y=y-fx*offset,z=from.z}}
        local checked=checkedCurb(from,forward,nil,d)
        if checked then
            checked.z=checked.wait.z
            if math.abs(from.z-checked.z)<2 then return checked end
        end
    end
    return nil
end

function M.curb(from,forward,stand)
    if not point(from) then return nil end
    if stand~=nil then
        if stand~=-3 and (not finite(stand) or stand%8~=1 or stand<1 or stand>#pools.data) then return nil end
        local d,tag=M.taxiStand(stand)
        if not d or not d.wait or Pick.distance(from,d)>12 or math.abs(d.z-from.z)>=2 then return nil end
        d.slot,d.tag=stand,tag
        return checkedCurb(from,nil,stand,d)
    end
    if type(forward)~="table" or not finite(forward.x) or not finite(forward.y) then return nil end
    local norm=math.sqrt(forward.x^2+forward.y^2)
    if norm<0.1 then return nil end
    local fx,fy=forward.x/norm,forward.y/norm
    local aim=math.max(65,(forward.braking or 0)+12)
    local reach=if forward.braking then math.min(145,aim+40) else 100
    local a,candidates=pools.data,{}
    local nearest,anchor=125^2,nil
    local cx,cy=from.x+fx*aim,from.y+fy*aim
    for x=math.floor((cx-125)/500),math.floor((cx+125)/500) do
        for y=math.floor((cy-125)/500),math.floor((cy+125)/500) do
            local cell=x*100000+y
            for slot=firstCell(cell),#a,8 do
                if a[slot+1]~=cell then break end
                local dx,dy=a[slot+4]/10-from.x,a[slot+5]/10-from.y
                local ahead,side=dx*fx+dy*fy,dx*fy-dy*fx
                if math.abs(a[slot+6]/10-from.z)>=2 then continue end
                local gap=(ahead-aim)^2+side^2
                if gap<nearest then nearest,anchor=gap,slot end
                if ahead<math.max(25,forward.braking or 0) or ahead>reach or side< -3 or side>10 then continue end
                table.insert(candidates,{slot=slot,score=math.abs(ahead-aim)+math.abs(side-3)})
            end
        end
    end
    table.sort(candidates,function(l,r) return l.score<r.score end)
    for i=1,math.min(3,#candidates) do
        local slot=candidates[i].slot
        local row,tag=M.resolve(slot)
        if not row or type(row[11])=="table" then continue end
        local stop=Pick.contextPlace(row,false)
        if not stop or (stop.home and stop.label==0) then continue end
        stop.slot,stop.tag=slot,tag
        local checked=checkedCurb(from,forward,nil,stop)
        if checked then
            checked.residential,checked.home,checked.door=checked.home,false,nil
            return checked
        end
    end
    if forward.braking and anchor then
        local row,tag=M.resolve(anchor)
        local nearby=row and Pick.contextPlace(row,false,true)
        if nearby then
            nearby.slot,nearby.tag=anchor,tag
            return laneCurb(from,forward,fx,fy,aim,nearby)
        end
    end
    return nil
end

-- Local fares pin a real curb, never relax ordinary app pickup bands or
-- substitute a different origin after an unsuccessful destination search.
function M.taxi(from,quote,origin,kind,count,drawWish)
    if not quote or quote.name~="RydeTaxi" or quote.rate~=1 or not point(from)
        or not point(origin) or not point(origin.wait) or not origin.slot
        or Pick.distance(from,origin)>110 or math.abs(from.z-origin.z)>=2
        or not ((kind=="Solo" and count==1) or (kind=="Group" and (count==2 or count==3))) then return nil end
    local Group=require("rydeme/dispatch/group")
    local stats=require("rydeme/storage/stats").now
    local donor=require("rydeme/passengers/donor").get()~=nil
    if (origin.home and not donor) or not Group.allowed(kind,stats) then return nil end
    local rating=Group.range(stats)
    local limit=M.limits(origin,rating)
    local sample=Demand.current()
    local band,wish
    if drawWish then band,wish=drawWish(limit)
    else band={lo=Pick.RIDE_MIN,hi=limit} wish=Pick.RIDE_MIN+math.random()*(limit-Pick.RIDE_MIN) end
    local p=M.new(from,sample.hour or 12,donor,kind,band.lo,band.hi,wish)
    p.bookingRevision=require("rydeme/storage/preferences").bookingRevision
    p.bookingTier=require("rydeme/career/career").benefits(stats).index
    p.quote,p.partySize,p.ratingRange,p.maxRide=quote,count,rating,limit
    -- A local fare starts at the curb. Only app offers have a paid approach.
    p.curbDistance=Pick.distance(from,origin)
    p.pick={done=true,result=origin,length=0,attempts=0}
    p.sample,p.forced,p.id,p.attempt=sample,9,9,1
    p.purpose,p.origin,p.target=rules[9][1],"standard","standard"
    p.floor,p.limit=Pick.RIDE_MIN,limit
    begin(p,"dest",origin,pools.standard)
    return p
end

function M.cancel(p,why)
    Pick.cancel(p.pick)
    Pick.cancel(p.via)
    Pick.cancel(p.via3)
    Pick.cancel(p.dest)
    Pick.cancel(p.extension)
    p.done,p.reason,p.lists,p.pool = true,why,nil,nil
    if p.airport then
        p.help=if p.blocked and p.blocked>0 then "Drive near pedestrians and retry"
            elseif p.leg=="pick" and p.gap then
                string.format("%dm / %s",math.floor(p.gap),if not p.citywide and p.gap>5000 then "Too far from pickup" else "No pickup route")
            else "Airport route unavailable"
    end
end

-- Never offer a fresh party at the just-settled curb, even on a retry.
function M.afterDrop(p,slot)
    p.skipped[slot]=true
end

-- A survey owns just two endpoints. Never register a saved point in the
-- index or substitute a random dispatch candidate after a failed probe.
function M.survey(p,request)
    if p.done or p.airport~="RydeVans" or not require("rydeme/vans/control").enabled() then
        M.cancel(p,"Developer Shuttle required")
        return
    end
    p.survey=request
    begin(p,"pick",p.cab,{request.pickup.slot})
end

local function miss(p,why)
    if p.survey then M.cancel(p,why) return end
    -- A reachable curb may have no checked onward route. Move on without
    -- resetting the shared search deadline or probe budget.
    if p.airport=="RydeVans" and p.leg=="dest" and p.probes<36 then
        -- A checked approach remains valid for this search only. Reuse it
        -- after a failed onward leg instead of probing the same nine roads.
        if p.remaining then
            local nextStop=table.remove(p.remaining,1)
            if not nextStop then M.cancel(p,why) return end
            p.pick={done=true,result=nextStop.result,length=nextStop.length,attempts=0}
            p.leg,p.dest,p.floor,p.limit="pick",nil,nil,nil
            return
        end
        p.skipped[p.pick.result.slot]=true
        p.pick,p.dest,p.floor,p.limit=nil,nil,nil,nil
        begin(p,"pick",p.cab,vanStops)
        return
    end
    if not p.airport and not p.forced then
        table.insert(p.misses,p.purpose.." "..why)
        -- Do not probe the same rejected pickup/destination combination twice.
        if p.pick and p.pick.result and p.leg=="dest" then
            local key=p.pick.result.slot
            p.failed[key]=p.failed[key] or {}
            if p.dest then
                for slot in p.dest.probed do p.failed[key][slot]=true end
            end
        end
        if p.probes<36 and attempt(p) then return end
    end
    M.cancel(p,why)
end

function M.donorOK(p,donor)
    return donor or not (p.pick.result.home or (p.via and p.via.result.home) or (p.via3 and p.via3.result.home))
end

local function pickupMeters(p)
    return (if p.via then p.via.length else 0)+(if p.via3 then p.via3.length else 0)
end

local function viaLimit(p)
    return (p.maxRide or Pick.RIDE_MAX)-Pick.RIDE_MIN-pickupMeters(p)
end

local function add(p,slot)
    if p.leg=="pick" and p.skipped and p.skipped[slot] then return end
    local staged
    if p.survey then
        local endpoint=if p.leg=="pick" then p.survey.pickup else p.survey.drop
        if endpoint.slot~=slot then M.cancel(p,"survey endpoint changed") return end
        if slot<0 then staged=endpoint.place end
    end
    local row,tag,x,y
    if staged then
        tag,x,y=staged.tag,staged.x,staged.y
    else
        row,tag=M.resolve(slot)
        if not row then M.cancel(p,"index mismatch") return end
        -- A protected Standard pass must survive final transfer classification.
        if p.guard and p.id==9 and (tag==1 or pools.stays[slot]) then return end
        x,y=row[2]/10,row[3]/10
    end
    local vans=p.airport=="RydeVans"
    if p.airport and not vans and (if slot==8841 then tag~=6 else tag~=1) then
        M.cancel(p,"airport index mismatch")
        return
    end
    local drop = p.leg=="dest" or p.leg=="extension"
    -- Cull distant stops before allocating yards or checking recent visits.
    local dx,dy = x-p.from.x,y-p.from.y
    if p.airport and not drop then p.gap=math.min(p.gap or math.huge,math.sqrt(dx*dx+dy*dy)) end
    local r = if drop then p.limit elseif p.leg~="pick" then math.min(G.maxRoute,viaLimit(p)) else (p.maxPickup or 5000)
    local cityPickup=vans and p.citywide and p.leg=="pick"
    if not cityPickup and dx*dx+dy*dy>r*r then return end
    if not p.airport then
        if p.leg=="pick" and slot==p.previousPickup then return end
        if drop and slot==p.previousDrop then return end
    end
    local d,heat
    if staged then d=table.clone(staged) else d,heat=Pick.contextPlace(row,drop,p.airport~=nil) end
    -- In sparse tiles allow old stops at low priority on the Standard pass.
    -- The decoder still rejects inaccessible, dead and pickup-only destinations.
    if not d and p.id==9 and p.standardRate==14 then
        d=Pick.contextPlace(row,drop,true)
        heat=0.05
    end
    if not d or (vans and not staged and not vanStop(slot,tag,d)) then return end
    if not drop and d.home and not p.donor then p.blocked+=1 return end
    d.slot,d.tag = slot,tag
    local dist = Pick.distance(p.from,d)
    local round = 1
    if drop then
        if p.leg=="extension" then
            for _,leg in p.chain do
                if same(d,leg.result,150) then return end
            end
            -- OberDriver 0.7.0 ober_stops: keep moving away from the pickup.
            local origin=p.pick.result
            if Pick.distance(origin,d)<Pick.distance(origin,p.from)+dist/3 then return end
        end
        local failed=p.failed and p.failed[p.pick.result.slot]
        if failed and failed[slot] then return end
        -- Explicit survey pairs still reject the same curb and require a checked road route.
        local pickupGap=if p.survey and p.leg=="dest" then 0 else 400
        if dist>p.limit or same(d,p.pick.result,pickupGap) or same(d,p.via and p.via.result,400)
            or same(d,p.via3 and p.via3.result,400) then return end
    elseif not cityPickup then
        -- Only Developer airport tests may request a nearby approach.
        round = if p.airport and dist<200 then 1 else Pick.contextRound(dist)
        if not round or (p.leg~="pick" and (dist>G.maxRoute or same(d,p.pick.result,G.minGap)
            or same(d,p.via and p.via.result,G.minGap))) then return end
    end
    local list = p.lists[round]
    if drop and (p.taxiSource=="Street" or p.taxiSource=="Stand") and not d.home and dist<=2400
        and dist*1.25+(d.gate_m or 0)<=p.limit then
        p.publicDrops=p.publicDrops or {}
        if #p.publicDrops<12 then table.insert(p.publicDrops,d) end
    end
    if vans then
        -- Only the archived dev.2 regression fixture supplies a return draw.
        -- Ordinary RydeVans planning excludes that pickup before ranking.
        local prior=p.completed
        d.rank=if cityPickup then dist else math.random()
        if not drop and atCurb(p.from,d) then
            d.rank=-1
        elseif not drop and prior and prior.roll<0.65 and slot==prior.to then
            d.rank=-0.5
        elseif drop and prior and prior.roll<0.30 and p.pick.result.slot==prior.to and slot==prior.from then
            d.rank=-1
        elseif drop and p.citywide and ((sameStop(p.pick.result.slot,p.previousDrop) and sameStop(slot,p.previousPickup))
            or (sameStop(p.pick.result.slot,p.previousPickup) and sameStop(slot,p.previousDrop))) then
            d.rank+=1
        elseif drop and ((p.pick.result.slot==p.previousDrop and slot==p.previousPickup)
            or (p.pick.result.slot==p.previousPickup and slot==p.previousDrop)) then
            d.rank+=1
        end
    else
        -- Prefer the requested length with a little jitter.
        local delta = if drop then math.abs(1.25*dist-p.wish) elseif p.recovery and p.leg=="pick" then dist else 0
        local jitter=50+math.random()*350
        d.rank = (delta+jitter)/heat
        if p.sample and p.leg=="pick" then
            d.rank*=1+(dist/750)^2
        elseif p.guard and p.id==9 and p.leg=="dest" then
            -- Leave room for road detours. No additional samples or probes.
            local metres=1.25*Pick.distance(p.from.gate or p.from,d.gate or d)
                +(p.from.gate_m or 0)+(d.gate_m or 0)
            local rank=(math.abs(metres-(p.floor+p.limit)/2)+jitter)/heat
            if not p.reserveRank or rank<p.reserveRank then p.reserve,p.reserveRank=d,rank end
        end
    end
    if vans and p.citywide and drop then
        -- Soft priorities only. Keep all valid alternatives in the queue.
        if sameStop(slot,p.previousDrop) then d.rank+=2 end
        if p.pick.result.tag==1 and slot==BANNER_HOTEL then d.rank+=1 end
        if p.afterHotel and tag==1 then d.rank-=1 end
    end
    local i = #list+1
    while i>1 and list[i-1].rank>d.rank do i-=1 end
    local max = if drop or vans then 12 else 4
    if i<=max then
        table.insert(list,i,d)
        if #list>max then table.remove(list) end
    end
    p.count+=1
end

-- Keep the sampled rule ID for repeat suppression and party selection.
-- Resolve the customer-facing purpose once, after every leg passes.
local function classify(p)
    local a,b=p.pick.result,p.dest.result
    local via=p.via and p.via.result
    local third=p.via3 and p.via3.result
    local stay=(third and pools.stays[third.slot]) or pools.stays[a.slot] or (via and pools.stays[via.slot]) or pools.stays[b.slot]
    if p.survey then stay="Hotel" end
    if not stay then return end
    local airport=a.tag==1 or b.tag==1 or (via and via.tag==1) or (third and third.tag==1)
    p.purpose=if airport then rules[1][1] else stay.." Transfer"
    p.context={accommodation=stay, pickup=a.tag, via=via and via.tag, via3=third and third.tag, dropoff=b.tag,
        arriving=b.tag==2, period=p.period, rule=p.id}
end

-- Display only. Keep the original purpose for dispatch and saved records.
function M.displayPurpose(p)
    local stay=p.context and p.context.accommodation
    if stay and p.purpose==stay.." Transfer" then return stay.." transfer" end
    if p.purpose=="Hospitality" then return "Hotels and lodging" end
    return p.purpose
end

-- Each extension is optional. Keep the longest checked prefix on a miss.
-- One live batch at most, inside the original 36 probe / 18 second budget.
local function complete(p)
    if p.extension then Pick.cancel(p.extension) end
    p.extension=nil
    if p.chain and #p.chain<2 then p.chain=nil end
    p.done,p.lists,p.pool=true,nil,nil
end

local function extend(p,c)
    if p.quote and p.quote.name=="RydeTaxi" then complete(p) return end
    if not p.chain then
        if not p.stopSeats or p.kind=="Solo" or p.airport or p.stopSeats<2
            or (not p.dropRange and math.random()>=Stops.chance) then complete(p) return end
        p.chain={}
        p.service=pickupMeters(p)
        local riders=if p.kind=="Shared" and not p.via3 then 2 else p.stopSeats
        -- A natural three-rider split can share the final stop even when
        -- there is room for a longer route. Exact Developer filters win.
        local target=if p.dropRange then p.dropRange[2] elseif p.via3 then math.random(2,3) else 3
        p.stopLimit=math.min(target,riders)
    end
    table.insert(p.chain,c)
    p.service+=c.length
    p.extension=nil
    local ceiling=p.maxRide or Pick.RIDE_MAX
    local left=(if p.dropRange then ceiling else math.min(p.hi or Pick.RIDE_MAX,ceiling))-p.service
    if #p.chain>=p.stopLimit or left<Stops.minLeg or p.probes>=36 or p.seconds>=16 then
        complete(p) return
    end
    p.floor,p.limit=Stops.minLeg,math.min(left,Stops.maxLeg)
    if p.dropRange and #p.chain+1<p.dropRange[1] then
        p.limit=math.min(p.limit,left-Stops.minLeg)
        if p.limit<p.floor then complete(p) return end
    end
    p.wish=math.clamp(p.initialWish-p.service,p.floor,p.limit)
    begin(p,"extension",c.result,pools.residential)
end

-- Directed routes only. North seeds are recorded GTA stand offers (session
-- 194, 12033 and 12133), rounded to the displayed 100 m. Never cache prices.
local standRoads={[5609]={
    {5969,2300,-1666,-2362.6,-2156.15,-621.37,1.92},
    {7937,2000,-805.3,-278.4,-2156.15,-621.37,1.92},
}}
local function standRoad(p,c)
    local a=p.pick.result
    local stand=p.taxiSource=="Stand"
    local roads=if stand then standRoads[a.slot] or {} else {}
    if c.done and c.result and c.length then
        if not stand then return end
        local b=c.result
        for i,r in roads do if r[1]==b.slot then table.remove(roads,i) break end end
        table.insert(roads,{b.slot,c.length,b.x,b.y,a.x,a.y,a.z})
        if #roads>8 then table.remove(roads,1) end
        standRoads[a.slot]=roads
        return
    end
    -- Only allocation failures, never override a measured rejection or a pending route.
    if #c.probes>0 or (c.attempts or 0)~=(c.allocationFailures or 0)
        or (not c.allocationCooldown and (c.allocationFailures or 0)<2) then return end
    for i,r in roads do
        if r[2]<p.floor or r[2]>p.limit or r[1]==p.previousDrop
            or math.abs(a.x-r[5])+math.abs(a.y-r[6])+math.abs(a.z-r[7])>0.2 then continue end
        local row,tag=M.resolve(r[1])
        local b=if row then Pick.contextPlace(row,true) else nil
        if not b or math.abs(b.x-r[3])+math.abs(b.y-r[4])>0.2 or Pick.distance(a,b)<400 then continue end
        b.slot,b.tag=r[1],tag
        c.done,c.result,c.length=true,b,r[2]
        table.remove(roads,i)
        table.insert(roads,r)
        require("rydeme/core/util").log(string.format("Stand route backup %d to %d / %.0f m",a.slot,b.slot,c.length))
        p.distanceEstimated=true
        return
    end
    -- No handle was granted. Use only a shortlisted public drop with a
    -- nearby road, never a house, private lane or an unchecked long trip.
    if p.distanceTried then return end
    p.distanceTried=true
    local start=c.start
    local origin=a.gate or a
    -- start_nodes returns the original table when no road node was found.
    if not start or start==origin or Pick.distance(origin,start)>45 or math.abs(origin.z-start.z)>=2 then return end
    local checked=0
    for _,b in p.publicDrops or c.list do
        if b.home or b.pickup_only or b.no_way_in or b.slot==p.previousDrop then continue end
        local target=b.gate or b
        local dist=Pick.distance(origin,target)
        local metres=math.floor(dist*1.25+(a.gate_m or 0)+(b.gate_m or 0)+0.5)
        if dist<400 or dist>2400 or metres<p.floor or metres>p.limit then continue end
        checked+=1
        local node=Pick.road_node(target)
        if node and Pick.distance(node,target)<=25 and math.abs(node.z-target.z)<2 then
            c.done,c.result,c.length=true,b,metres
            p.distanceEstimated=true
            require("rydeme/core/util").log(string.format("%s GPS unavailable / estimated %d to %d / %d m",p.taxiSource,a.slot,b.slot,metres))
            return
        end
        if checked>=4 then break end
    end
end

function M.tick(p,dt)
    if p.done then return end
    p.ticks+=1
    p.seconds+=dt
    if p.leg=="extension" and (p.seconds>18 or p.ticks>1200) then complete(p) return end
    if p.seconds>18 or p.ticks>1200 then M.cancel(p,"deadline "..p.leg) return end
    if p.leg=="select" then attempt(p) end
    local leg = p.leg
    local c = p[leg]
    if not c then
        -- Systematic sample without replacement, with a uniformly random circular offset.
        for _=1,math.min(chunk,p.n-p.cursor) do
            local index = (p.offset + math.floor(p.cursor*#p.pool/p.n))%#p.pool+1
            p.cursor+=1
            p.tried+=1
            add(p,p.pool[index])
            if p.done then return end
        end
        if p.cursor<p.n then return end
        if p.reserve and #p.lists[1]==12 and not table.find(p.lists[1],p.reserve) then
            p.lists[1][12]=p.reserve
        end
        if leg=="extension" then
            if p.count==0 or p.probes>=36 then complete(p) return end
            local nextLeg=Pick.contextChoice(p.from,p.lists,"dest",p.wish,p.floor,p.limit)
            nextLeg.budget=math.min(Stops.probes,36-p.probes)
            nextLeg.probed={}
            p.extension=nextLeg
            return
        end
        if p.count==0 then
            miss(p,leg..(if p.blocked>0 then ": empty, donor exclusions" else ": no candidate"))
            return
        end
        if p.probes>=36 then M.cancel(p,"route budget") return end
        -- A return booking can start exactly where the last ride ended.
        -- No approach leg is needed inside the arrival radius on this level.
        -- The passenger journey still requires a checked road route.
        local here=leg=="pick" and p.airport=="RydeVans" and p.lists[1][1]
        if here and atCurb(p.from,here) then
            p.pick={done=true,result=here,length=Pick.distance(p.from,here),attempts=0}
            return
        end
        local mode=if leg=="via3" then "via" else leg
        local approach=if mode=="via" then viaLimit(p) else p.maxPickup
        p[leg] = Pick.contextChoice(p.from,p.lists,mode,p.wish,p.floor,p.limit,approach,p.airport=="RydeVans",p.survey~=nil,if leg=="pick" then p.recovery else nil,p.citywide)
        p[leg].probed={}
        p[leg].budget=math.min(36-p.probes,if p.airport or p.forced or p.id==9 then 12 elseif p.kind=="Shared" then 3 else 4)
        p[leg].singleTest=(p.airport~=nil and p.count==1) or (leg=="pick" and p.recovery~=nil)
        return
    end
    local before=c.attempts
    Pick.choose_tick(c,dt,if p.survey then nil else p)
    p.probes+=c.attempts-before
    if leg=="dest" and (p.taxiSource=="Stand" or p.taxiSource=="Street") then standRoad(p,c) end
    if leg=="pick" then
        p.empty=(p.empty or 0)+(c.emptyCount or 0)
        p.over=(p.over or 0)+(c.overCount or 0)
        c.emptyCount,c.overCount=0,0
    end
    if not c.done then return end
    if leg=="extension" and (not c.result or not c.length) then complete(p) return end
    if not c.result or not c.length then
        local why=if p.survey then (c.rejection or "GPS unavailable. Retry on road") else "no checked route"
        miss(p,leg..": "..why)
        return
    end
    if leg=="pick" and c.checkedStops and #c.checkedStops>0 then
        local options=c.checkedStops
        for _,option in options do
            local slot=option.result.slot
            -- First offer uses shortest road distance. On later draws, prefer
            -- a different origin and keep recent locations as fallbacks.
            option.recent=sameStop(slot,p.previousPickup) or sameStop(slot,p.previousDrop)
        end
        table.sort(options,function(a,b)
            if a.recent~=b.recent then return not a.recent end
            return a.length<b.length
        end)
        -- First draw stays nearest. Then rotate the nearest three fresh
        -- origins with descending weights, retaining the rest as backups.
        local pool=1
        if p.previousPickup then
            while pool<3 and pool<#options and not options[pool+1].recent do pool+=1 end
        end
        local roll=if pool>1 then math.random(1,pool*(pool+1)/2) else 1
        local index=1
        while roll>pool do roll-=pool pool-=1 index+=1 end
        -- After a hotel transfer, favor the closest fresh VCIA curb if its
        -- checked approach adds at most 3 km over the first fresh choice.
        if p.citywide and p.afterHotel then
            for i,option in options do
                if option.recent or option.length>options[1].length+AIRPORT_EXTRA_METRES then break end
                if option.result.tag==1 then index=i break end
            end
        end
        local selected=table.remove(options,index)
        c.result,c.length=selected.result,selected.length
        p.remaining=options
    end
    p.routes+=1
    if leg=="extension" then extend(p,c)
    elseif leg=="dest" then
        if p.citywide and c.result.tag==2 then p.target="hospitality" end
        classify(p)
        p.displayPurpose=M.displayPurpose(p)
        extend(p,c)
    elseif leg=="pick" and p.kind=="Shared" then
        begin(p,"via",c.result,pools[p.origin])
    elseif leg=="via" and (p.stopSeats or 0)>=3 and viaLimit(p)>=G.minGap
        and (if p.dropRange then p.dropRange.pickups==3 else math.random(3)==1) then
        begin(p,"via3",c.result,pools[p.origin])
    else
        local via = pickupMeters(p)
        p.limit = (p.maxRide or Pick.RIDE_MAX)-via
        if p.limit<Pick.RIDE_MIN then miss(p,"via: too long") return end
        p.floor = if p.airport=="RydeVans" then Pick.RIDE_MIN else math.max(Pick.RIDE_MIN,math.min(p.pick.length,(p.maxRide or Pick.RIDE_MAX)*0.8)-via)
        if p.dropRange and p.kind~="Solo" then
            -- Leave space for the requested onward legs within the rating cap.
            p.limit-=(p.dropRange[1]-1)*Stops.minLeg
            if p.limit<p.floor then miss(p,"no room for drops") return end
        end
        p.wish = math.clamp(p.wish-via,p.floor,p.limit)
        if p.airport=="RydeVans" then
            local outbound=c.result.tag==1
            p.origin=if outbound then "airport_transfer" else "hospitality"
            p.target=if outbound then "hospitality" else "airport_transfer"
            begin(p,"dest",c.result,if p.survey then {p.survey.drop.slot} elseif outbound then hotels elseif p.citywide then vanStops else terminals)
        else
            begin(p,"dest",c.result,if p.testTarget then {p.testTarget} else pools[p.target])
        end
    end
end

function M.describe(p)
    local function slot(c) return if c and c.result then c.result.slot else 0 end
    return string.format("C %s %s>%s reverse=%s %s slots=%d/%d/%d/%d sampled=%d probes=%d legs=%d ticks=%d elapsed=%.3f status=%s",
        p.purpose or "Unselected",p.origin or "-",p.target or "-",tostring(p.returning),p.kind,slot(p.pick),slot(p.via),slot(p.via3),slot(p.dest),
        p.tried,p.probes,p.routes,p.ticks,p.seconds,(p.reason or "paired")..(if p.airport then " test="..p.airport else " attempts="..p.attempt.." standard_weight="..p.standardRate))
end

return M
