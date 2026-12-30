--!nonstrict
local Profiles=require("rydeme/career/profiles")
-- Sampling is shared by the phone and dispatch. An offer holds its own price.
local U=require("rydeme/core/util")
local C=require("rydeme/core/config").demand
local index=require("rydeme/locations/index")
local Drops=require("rydeme/locations/drops")
local M={}
local cached,expires=nil,0

local function bandFor(h,rate)
    if h and h>=3 and h<6 and rate==1 then return C.quiet end
    local band=C.waits[1]
    for _,b in ipairs(C.waits) do if rate>=b[1] then band=b end end
    return band
end

function M.quote(h,m,rain)
    local valid=type(h)=="number" and h>=0 and h<24 and h%1==0
        and type(m)=="number" and m>=0 and m<60 and m%1==0
    local phase,bonus,weather="Clock unavailable",0,"Dry"
    if valid then
        local i=1
        for k,v in ipairs(C.periods) do if h>=v[1] then i=k end end
        local period=C.periods[i]
        local previous=C.periods[i==1 and #C.periods or i-1]
        local elapsed=(h-period[1])*60+m
        local t=C.rampMinutes>0 and math.min(1,elapsed/C.rampMinutes) or 1
        phase=period[3]
        bonus=previous[2]+(period[2]-previous[2])*t
    end
    local wet=0
    if type(rain)=="number" and rain>=0 and rain<=1 then
        for _,v in ipairs(C.rain) do
            if rain>=v[1] then wet,weather=v[2],v[3] end
        end
    else
        weather="Rain unknown"
    end
    local rate=math.clamp(math.floor((1+bonus+wet)*100+0.5)/100,1,C.cap)
    local band=bandFor(if valid then h else nil,rate)
    return table.freeze({hour=if valid then h else nil,rate=rate,wet=wet,peak=valid and ((h>=6 and h<10) or (h>=17 and h<21)),reason=phase.." / "..weather,level=band[4],low=band[2],high=band[3]})
end

function M.reset() cached=nil end
local function read(name,sig)
    local ok,v=U.call(name,sig)
    return ok and v or nil
end
function M.current()
    if cached and U.clock<expires then return cached end
    if not cached and C.dynamic then U.log("Dynamic demand / Home guidance") end
    local q=M.quote(read("CLOCK::GET_CLOCK_HOURS","->i32"),read("CLOCK::GET_CLOCK_MINUTES","->i32"),
        read("MISC::GET_RAIN_LEVEL","->f32"))
    local mode=Profiles.value(6)
    if mode=="Normal" then q=M.quote(11,30,0)
    elseif mode=="Peak" then q=M.quote(18,30,0)
    elseif mode=="Surge" then q=M.quote(18,30,0.99) end
    if not cached or cached.rate~=q.rate or cached.reason~=q.reason then
        U.log(string.format("demand %s %.2fx %s / %d-%ds",q.level,q.rate,q.reason,q.low,q.high))
    end
    cached,expires=q,U.clock+C.refresh
    return q
end
-- Rule IDs follow dispatch/context. Back means a pickup at the anchor.
-- Keep the airport departure and arrival waves distinct across both surfaces.
function M.activity(id,h,back)
    if not h then return 1 end
    if id==1 then
        if back and h>=15 and h<23 then return 1.85 end
        if not back and h>=5 and h<11 then return 1.70 end
    elseif id==2 then
        if back and h>=7 and h<12 then return 1.8 end
        if not back and h>=14 and h<21 then return 1.65 end
    elseif id==3 then
        if back and (h>=22 or h<3) then return 2.15 end
        if not back and h>=18 and h<23 then return 1.75 end
        if h>=5 and h<15 then return 0.65 end
    elseif id==4 or id==6 then
        if (not back and h>=6 and h<10) or (back and h>=16 and h<20) then return 1.7 end
    elseif id==5 and h>=11 and h<18 then return 1.4
    elseif id==7 and ((h>=6 and h<10) or (h>=16 and h<21)) then return 1.45
    elseif id==8 and h>=10 and h<18 then return 1.4 end
    return 1
end

local anchors={"airport_transfer","hospitality","nightlife","business","shopping",
    "residential","transport_connection","leisure"}
local zones={{1,"Airport","Stay near the airport"},{3,"Nightlife","Stay near nightlife"}}
local function point(p)
    return p and type(p.x)=="number" and type(p.y)=="number"
        and math.abs(p.x)<math.huge and math.abs(p.y)<math.huge
end

-- Geography is independent of the party, service, destination and driver.
-- Only the strongest nearby surge applies. Supplement and base stay separate.
function M.at(q,where)
    if not C.dynamic or not q.hour or not point(where) then return q end
    local a=index.data
    local best,zone= C.edgeRadius^2,nil
    for _,z in zones do
        if M.activity(z[1],q.hour,true)<=1 then continue end
        for _,slot in index[anchors[z[1]]] do
            local dx,dy=a[slot+4]/10-where.x,a[slot+5]/10-where.y
            local d=dx*dx+dy*dy
            if d<best then best,zone=d,z end
        end
    end
    if not zone then return q end
    local strength=math.min(1,(C.edgeRadius-math.sqrt(best))/(C.edgeRadius-C.coreRadius))
    local rate=math.min(C.cap,math.floor((q.rate+C.localBonus*strength)*100+0.5)/100)
    local band=bandFor(q.hour,rate)
    local out=table.clone(q)
    out.rate,out.level,out.low,out.high=rate,band[4],band[2],band[3]
    local prefix=zone[2].." / "
    out.zone=zone[2]
    out.reason=if string.sub(q.reason,1,#prefix)==prefix then q.reason else prefix..q.reason
    return table.freeze(out)
end

function M.delay(q)
    q=q or M.current()
    return math.max(1,math.floor(math.random(q.low,q.high)*C.waitScale+0.5))
end

-- These compact, disjoint pickup lists already exclude inaccessible rows.
-- Query them once per plan, never scan Standard or decode yards in the lottery.
local function origins(tag,from,limit,donor,previous,skip,fresh)
    local a=index.data
    local ox,oy,limit2=from.x,from.y,limit*limit
    local nearest,slot,count,total=math.huge,nil,0,0
    for _,i in index[anchors[tag]] do
        local x,y=a[i+4]/10,a[i+5]/10
        local dx,dy=x-ox,y-oy
        local d=dx*dx+dy*dy
        if i==previous or d<200^2 or d>limit2 or (not donor and Drops.isHome(a[i+3])) then continue end
        if skip and skip(x,y) then continue end
        if fresh and not fresh({x=x,y=y}) then continue end
        if d<nearest then nearest,slot=d,i end
        if d<=1200^2 then count+=1 end
        total+=1
    end
    return math.sqrt(nearest),count,total,slot
end

function M.supply(from,approach,donor,previous)
    local nearest,near,total={},{},{}
    local skip=require("rydeme/locations/pick").skipFilter()
    local limit=math.min(5000,approach or 5000)
    for tag=1,8 do
        nearest[tag],near[tag],total[tag]=origins(tag,from,limit,donor,previous,skip)
    end
    local access={}
    for key,tags in index.members do
        local dist,count,n=math.huge,0,0
        for _,tag in tags do
            dist=math.min(dist,nearest[tag])
            count+=near[tag]
            n+=total[tag]
        end
        access[key]={dist=dist,count=count,total=n}
    end
    return access
end

local affinity={0.10,0.15,0.30,0.08,0.25,0.15,0.25,-0.30}
function M.weight(q,id,back,base,direction,availability,access)
    if availability<=0 or access.total==0 then return 0 end
    local reach=0.12+0.88/(1+(access.dist/1250)^2)
    local density=1+0.60*math.min(1,access.count/4)
    local trend=M.activity(id,q.hour,back)*density*(1+affinity[id]*q.wet)
    return direction*reach*base^0.82*availability^0.65*trend^0.55
end

-- Cap each purpose's combined directional share. Redistribute only to
-- eligible purposes, keeping each purpose's own outward/return split.
function M.normalize(weights)
    local n=0
    for id=1,8 do if weights[id]>0 then n+=1 end end
    if n==0 then return false end
    local cap=math.max(C.shareCap,1/n)
    local fixed,remaining={},1
    for _=1,n do
        local sum=0
        for id=1,8 do if not fixed[id] then sum+=weights[id] end end
        local scale,cut=remaining/sum,false
        for id=1,8 do
            if not fixed[id] and weights[id]*scale>cap+1e-10 then
                weights[id],fixed[id],cut=cap,true,true
                remaining-=cap
            end
        end
        if not cut then
            for id=1,8 do if not fixed[id] then weights[id]*=scale end end
            break
        end
    end
    return true
end

function M.record(history,purpose)
    history.gap=if purpose=="Standard" then 0 else (history.gap or 0)+1
end

function M.standardChance(history,sparse,restricted)
    local due=(history.gap or 0)>=(if restricted then C.restrictedAfter else C.guardAfter)
    local chance=if sparse then C.standardSparse else C.standardDense
    if history.gap==0 then chance*=C.repeatStandard end
    return chance,due
end

function M.standard(history,sparse,restricted)
    local chance,due=M.standardChance(history,sparse,restricted)
    return due or math.random()<chance,due
end

-- Disjoint pickup slots from locations/index. Preserve the original airport
-- and nightlife representatives. For the other tags take the densest remaining
-- curb and its neighbours within 750 m, in index order, until too sparse.
-- No search through the world catalog or path requests on the map tick.
local groups={
    {1,{5585,5593,5601,5609,5617,5625,6177}},
    {3,{41,49,377}},
    {3,{1041}},
    {3,{2209}},
    {3,{3769}},
    {3,{4033}},
    {3,{6809,8721}},
    {3,{7537}},
    {3,{8313,8921,8929}},
    {3,{9497}},
    {3,{9913}},
    {3,{10169}},
    {6,{5177,3921,3929,3945,3977,3985,4009,4017,4113,5113,5129,5137,5145,5185,5337,5361,5377,5385,5393,5425,5857,5881,5889}},
    {6,{3473,3481,3489,3497,3529,3545,3625,3633,3641,3649,3657,3665,3673,3689,3697,4849,4857,4873,4897,4905}},
    {6,{985,745,769,801,833,865,897,929,945,953,961,1457,1473,1481,1513,1521,1617,1633,1713}},
    {6,{6833,6201,6753,6761,6841,6849,6881,6905,6913,6953,6977,7009,7017,7113,7217,7881,8065}},
    {6,{9273,9169,9177,9233,9241,9249,9257,9265,9353,9617,9625,9633,9673,9681,9689,9697,9705}},
    {6,{8257,7161,7233,8217,8225,8233,8329,8337,8345,8353,8361,8385,8841,8905,8913}},
    {6,{97,73,105,137,145,153,233,257,449,457,505,513,529,657}},
    {6,{9865,9545,9553,9561,9833,9841,9849,9857,9881,9889,9897,10033,10073}},
    {6,{2073,2097,2113,2385,2393,2425,2433,2441,2497,2513}},
    {6,{6489,5977,6129,6473,6481,6553,6561,6713,7681,7705}},
    {6,{4385,4329,4353,4409,4425,4441,4553,5529}},
    {6,{9329,8513,9313,9321,9337,9345,9769,9777}},
    {6,{4617,4625,4633,4641,4657,4673,4681}},
    {6,{6345,6353,7401,7433,7441,7473}},
    {6,{9921,9577,9585,9593,10105,10113}},
    {6,{3841,3849,3857,3881,3953}},
    {6,{5833,6417,6425,6433,6441}},
    {6,{10281,10385,10393,10449,10545}},
    {6,{705,1297,1313,1321}},
    {6,{2153,2161,2169,2177}},
    {6,{6737,6729,7785,7793}},
    {6,{1881,1913,1921}},
    {6,{3193,2929,3817}},
    {4,{6505,6049,6513,6657,6665,7689}},
    {4,{7817,7825,8001,8713}},
    {4,{9993,10217,10225,10233}},
    {4,{7121,7129,7265}},
    {2,{10881,10889,10897}},
    {7,{9473,9481,9489,9817}},
    {7,{6209,7809}},
    {5,{7257,7137,7193,7273,7281,7329,8105,8113,8281,8321,8409,8417,8897,9001,9033}},
    {5,{10489,10065,10297,10305,10337,10601,10609,10713,10737,10769,10785,10809,10817,10825,10961}},
    {5,{7913,6801,6889,7081,7105,7777,7937,7953,7961,8761,8793,8825}},
    {5,{1537,1033,1417,1433,1553,1561,1569}},
    {5,{4257,4273,4297,4497,4505,5513}},
    {5,{9281,9193,9201,9209,9289,9385}},
    {5,{3753,3761,4833,4929,4937}},
    {5,{4041,3281,4049,4057,5257}},
    {5,{6065,6073,6081,6097,6529}},
    {5,{7353,5737,7361,8473}},
    {5,{425,585,617}},
    {5,{2129,2457,2481}},
    {8,{1985,1993,2001,2009,2017,2025,2033,2041,2329,2337}},
    {8,{2865,3137,3145,3153}},
    {8,{2977,2705,2969,3377}},
    {8,{8625,8633,8641,9433}},
    {8,{8785,8081,8705}},
    {8,{9161,9217,9225}},
}
local categories={"Airport","Hotel","Nightlife","Business","Shopping","Residential","Transport","Leisure"}
local function high(q)
    return q.level=="High" or q.level=="Very high"
end

local function curb(slot)
    local a=index.data
    return {slot=slot,x=a[slot+4]/10,y=a[slot+5]/10,z=a[slot+6]/10}
end

local function close(a,b)
    return (a.x-b.x)^2+(a.y-b.y)^2<=C.edgeRadius^2
end

local function candidate(q,group,skip,context)
    local tag,slots=group[1],group[2]
    if M.activity(tag,q.hour,tag~=6)<=1 then return end
    local p=curb(slots[1])
    if skip and skip(p.x,p.y) then return end
    local sample=M.at(q,p)
    if not high(sample) then return end
    if (tag==1 or tag==3) and sample.zone~=categories[tag] then return end
    local a,count=index.data,#slots
    if skip then
        for _,slot in slots do
            if skip(a[slot+4]/10,a[slot+5]/10) then count-=1 end
        end
    end
    local minimum=if tag==1 or tag==3 then 1 elseif tag==2 or tag==7 then 2 else 3
    if count<minimum then return end
    p.tag,p.slots,p.zone=tag,slots,categories[tag]
    p.score=context.clusterWeight(q,tag,count)
    p.rate,p.level,p.radius=sample.rate,sample.level,C.edgeRadius
    p.colour=if sample.level=="Very high" then 0xE85540 else 0xEBA937
    return p
end

-- Keep at most the original 12 radii. Rank overlapping pickup groups before
-- limiting the rest, reserving a place for each distinct active category.
local function consolidate(candidates)
    table.sort(candidates,function(a,b)
        if a.score==b.score then return a.slot<b.slot end
        return a.score>b.score
    end)
    local accepted,seen,out,rest={},{},{},{}
    for _,p in candidates do
        local winner=nil
        for _,other in accepted do
            if close(p,other) then winner=other break end
        end
        if not winner then
            table.insert(accepted,p)
        elseif winner.tag~=p.tag and p.score>=winner.score*.85 then
            -- Comparable pickup pressure within one radius. The car avoids
            -- claiming one purpose dominates when the runner-up is within 15%.
            winner.zone="General"
        end
    end
    for _,p in accepted do
        table.insert(if seen[p.zone] then rest else out,table.freeze(p))
        seen[p.zone]=true
    end
    for _,p in rest do
        if #out>=12 then break end
        table.insert(out,p)
    end
    return table.freeze(out)
end

local lastSample,lastZones=nil,nil
function M.mapZones(q)
    if not C.dynamic or not q.hour then return {} end
    local skip=require("rydeme/locations/pick").skipFilter()
    if not skip and q==lastSample then return lastZones end
    local context=require("rydeme/dispatch/context")
    local candidates={}
    for _,group in groups do
        local p=candidate(q,group,skip,context)
        if p then table.insert(candidates,p) end
    end
    local out=consolidate(candidates)
    if not skip then lastSample,lastZones=q,out end
    return out
end

-- Quiet periods still show four ranked pickup clusters. These pins are
-- guidance only. Dispatch, alerts, quotes and street hails use mapZones.
function M.displayZones(q)
    local waves=M.mapZones(q)
    if #waves>0 or not C.dynamic or not q.hour then return waves end
    local skip=require("rydeme/locations/pick").skipFilter()
    local context=require("rydeme/dispatch/context")
    local options={}
    for _,group in groups do
        local tag,slots=group[1],group[2]
        local p=curb(slots[1])
        if skip and skip(p.x,p.y) then continue end
        p.score=context.clusterWeight(q,tag,#slots)
        p.zone,p.tag,p.slots=categories[tag],tag,slots
        p.level,p.colour,p.radius="Pickup",0x478BC9,C.edgeRadius
        table.insert(options,p)
    end
    local ranked=consolidate(options)
    local out={}
    for i=1,math.min(4,#ranked) do table.insert(out,ranked[i]) end
    return out
end

local terminals={[2399358804]="VCIA Central",[10771277]="VCIA North",[3708159973]="VCIA South"}
local function location(row,zone)
    if not row then return zone end
    local label=row[10] or 0
    local words=require("rydeme/ui/text").words_of
    local name=terminals[label] or (label~=0 and words(label))
    if name and name~="" then return name end
    local area=Drops.area_label(row[9] or 0)
    local district=if area~=0 then words(area) else nil
    return if district and district~="" then district else zone
end

-- No random draw, route probe or shift mutation. Only score reachable,
-- fresh anchor pickups during a wave. The score is not a booking guarantee.
function M.recommend(q,from,donor,previous,options)
    if not C.dynamic or not q.hour or not point(from) then return nil end
    local Pick=require("rydeme/locations/pick")
    local Context=require("rydeme/dispatch/context")
    local p=table.clone(options or {})
    p.sample,p.cab,p.donor,p.previousPickup=q,from,donor,previous
    local limit=p.maxPickup or p.approach or 5000
    if limit<200 then return nil end
    local weights,winner,best=nil,nil,0
    local skip=Pick.skipFilter()
    for _,zone in M.mapZones(q) do
        local tag=zone.tag
        for _,slot in zone.slots do
            local a=index.data
            if slot==previous or (not donor and Drops.isHome(a[slot+3])) then continue end
            local x,y=a[slot+4]/10,a[slot+5]/10
            local d=math.sqrt((x-from.x)^2+(y-from.y)^2)
            if d<200 or d>math.min(limit,C.edgeRadius) or (skip and skip(x,y)) then continue end
            local place=curb(slot)
            if not Pick.freshPickup(place) then continue end
            local quote=M.at(q,place)
            if not high(quote) then continue end
            weights=weights or Context.recommendWeights(p,M.supply(from,limit,donor,previous))
            local score=weights[tag]/(1+(d/C.edgeRadius)^2)
            if score<=best then continue end
            local text=if tag==1 then zones[1][3] elseif tag==3 then zones[2][3] else "Nearby high demand"
            winner={zone=zone.zone,text=text,point=table.freeze(place),slot=slot,mapSlot=zone.slot,
                rate=quote.rate,level=quote.level,distance=d,score=score,wet=q.wet,
                bonus=math.round((quote.rate-q.rate)*100)/100}
            best=score
        end
    end
    if not winner then return nil end
    winner.name=location(Context.resolve(winner.slot),winner.zone)
    return table.freeze(winner)
end

function M.advice(state,tip,now)
    if not tip then state.tip=nil return nil,false end
    if state.zone~=tip.zone then
        if now<(state.nextChange or 0) then state.tip=nil return nil,false end
        state.zone,state.nextChange=tip.zone,now+C.adviceCooldown
    end
    local changed=not state.tip or state.tip.slot~=tip.slot or state.tip.level~=tip.level
    state.tip=tip
    return tip,changed
end
return M
