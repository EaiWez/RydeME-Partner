-- Real catalog, planner and dispatcher. All times are game hours or active seconds.
local D=require("rydeme/dispatch/demand")
local cfg=require("rydeme/core/config").demand
local index=require("rydeme/locations/index")
local airport={x=-2303.6,y=-781.2,z=1.9}
local club={x=-6331.1,y=-6549.5,z=3}
local q=D.quote(18,30,0)
-- Every map point must be a real high pickup cluster, never a destination
-- or a declaration that a citywide rate alone implies local pressure.
local tags={"airport_transfer","hospitality","nightlife","business","shopping","residential","transport_connection","leisure"}
local names={"Airport","Hotel","Nightlife","Business","Shopping","Residential","Transport","Leisure"}
local observed,inventory={},{}
local function zonesAt(h,wet,m)
    local sample=D.quote(h,m or 30,wet)
    local zones=D.mapZones(sample)
    check(#zones<=12 and zones==D.mapZones(sample),"bounded and cached")
    local seen={}
    for n,p in zones do
        local actual=D.at(sample,p)
        check(p.rate==actual.rate and p.rate>=1.25 and p.level==actual.level,"actual quote threshold")
        check(p.colour==(if p.rate>=1.50 then 0xE85540 else 0xEBA937),"threshold colours")
        check(D.activity(p.tag,h,p.tag~=6)>1,"active pickup direction")
        check(p.zone==names[p.tag] or p.zone=="General","category matches")
        check(p.slots[1]==p.slot and (p.tag==1 or p.tag==3 or #p.slots>=2),"representative pickup")
        for j=1,n-1 do
            local other=zones[j]
            check((p.x-other.x)^2+(p.y-other.y)^2>750^2,"no overlapping centres")
        end
        if not inventory[p.slot] then
            for _,slot in p.slots do
                local row,tag=C.resolve(slot)
                check(row and tag==p.tag and table.find(index[tags[tag]],slot) and row[18]~=1,"indexed reachable pickup")
                check((row[2]/10-p.x)^2+(row[3]/10-p.y)^2<=750^2,"member in radius")
            end
            check(require("rydeme/locations/drops").area_label(C.resolve(p.slot)[9])~=0,"real district available")
            inventory[p.slot]=true
        end
        seen[p.zone],observed[p.zone]=p,true
    end
    return seen
end
for h=0,23 do
    for _,rainLevel in {0,.05,.25,.55,.8,.95} do
        local z=zonesAt(h,rainLevel)
        check(not z.Residential or (h>=6 and h<10),"outbound only")
        check(not z.Business or (h>=16 and h<20),"evening returns")
        check(not z.Hotel or (h>=7 and h<12),"checkout only")
        check(not z.Shopping or (h>=11 and h<18),"shopping window")
        check(not z.Leisure or (h>=10 and h<18),"leisure window")
        check(not z.Transport or (h>=6 and h<10 or h>=16 and h<21),"commute windows")
    end
end
for _,name in names do check(observed[name],"real cluster for "..name) end
check(not next(zonesAt(4,1)) and not next(zonesAt(12,0)),"no citywide-only or below High markers")
check(zonesAt(16,.55).General.slot==7121 and not zonesAt(17,.55).General,"mixed then decisive evening return")
check(zonesAt(17,0,2).Airport.rate==1.25 and not zonesAt(17,0,1).Airport,"exact local threshold")
check(not D.recommend(D.quote(15,30,0),{x=-2575,y=-780},true),"no Increased recommendations")
for _,test in {{8,0,"Residential"},{8,0,"Hotel"},{18,0,"Transport"},{18,0,"Business"},
    {11,.55,"Shopping"},{10,.55,"Leisure"},{16,.55,"General"}} do
    local world=D.quote(test[1],30,test[2])
    local hit=false
    for _,p in D.mapZones(world) do
        if p.zone~=test[3] then continue end
        for _,dx in {300,-300,500,-500} do
            local tip=D.recommend(world,{x=p.x+dx,y=p.y},true)
            if tip and tip.mapSlot==p.slot and tip.zone==p.zone then
                check(tip.distance<=750 and tip.rate>=1.25 and tip.rate==D.at(world,tip.point).rate,"nearby shared quote")
                hit=true break
            end
        end
        if hit then break end
    end
    check(hit,"Home recommendation for "..test[3])
end
-- Cover every hour and both directions, including the end of each wave.
for h=0,23 do
    check(D.activity(1,h,false)==(if h>=5 and h<11 then 1.70 else 1),"to airport")
    check(D.activity(1,h,true)==(if h>=15 and h<23 then 1.85 else 1),"from airport")
    local base=if h>=5 and h<15 then .65 else 1
    check(D.activity(3,h,false)==(if h>=18 and h<23 then 1.75 else base),"to nightlife")
    check(D.activity(3,h,true)==(if h>=22 or h<3 then 2.15 else base),"from nightlife")
end
check(#index.airport_transfer==7 and #index.nightlife==16,"curb inventory")
for _,zone in {"airport_transfer","nightlife"} do
    local air=zone=="airport_transfer"
    local active=D.quote(if air then 15 else 23,30,0)
    for _,i in index[zone] do
        local p={x=index.data[i+4]/10,y=index.data[i+5]/10}
        check(D.at(active,p).zone==(if air then "Airport" else "Nightlife"),"active pickup")
        check(not D.at(D.quote(4,30,0),p).zone,"quiet pickup")
        if not air then
            local overnight=D.at(D.quote(1,30,0),p)
            check(overnight.reason=="Nightlife / Dry" and overnight.zone=="Nightlife" and overnight.rate==1.45,"nightlife receipt uses one label")
            check(D.at(active,p).reason=="Nightlife / Night / Dry","keep distinct zone and time labels")
        end
    end
end
local previousWet=0
for _,row in {{.05,.15},{.25,.25},{.55,.40},{.80,.60},{.95,.70}} do
    local dry=D.quote(11,30,row[1]-.001)
    local wet=D.quote(11,30,row[1])
    check(dry.wet==previousWet and wet.wet==row[2],"rain boundary")
    check(wet.low<=dry.low and wet.high<=dry.high and wet.rate>=dry.rate,"wet frequency")
    previousWet=row[2]
end
for _,invalid in {-1,1.01,0/0,false} do check(D.quote(11,30,invalid).rate==1,"unknown rain") end
local access={dist=400,count=1,total=1}
for id=1,8 do
    local function weight(r) return D.weight(D.quote(11,30,r),id,true,1,1,1,access) end
    check(weight(1)>0 and (weight(1)>weight(0))==(id~=8),"rain affinity")
    check(D.weight(q,id,true,1,1,0,access)==0,"weather cannot open unavailable rides")
end
check(D.activity(1,5,false)>1 and D.activity(1,11,false)==1 and D.activity(1,14,true)==1,"departures")
check(D.activity(1,15,true)>1 and D.activity(1,23,true)==1,"arrivals")
check(D.activity(3,22,true)>1 and D.activity(3,0,true)>1 and D.activity(3,3,true)==1,"midnight")
check(D.activity(3,18,false)>1 and D.activity(3,9,true)>0,"toward and off-peak")
check(D.quote(4,0,0).low==25 and D.quote(4,0,0).high==45,"quiet supply")
check(D.quote(17,5,nil).rate==1.25 and D.quote(17,10,0.55).rate==1.9,"ramp and rain")
check(D.at(D.quote(nil,nil,1),airport).rate==1.7 and D.at(q,{x=0/0,y=1})==q,"bad samples")
local hot=D.at(q,airport)
check(hot.zone=="Airport" and hot.rate==1.65 and hot.wet==q.wet and table.isfrozen(hot),"local peak")
check(q.rate==1.5 and D.at(q,club)==q and not D.at(D.quote(8,30,0),airport).zone,"origin only")
check(D.at(D.quote(18,30,1),airport).rate==2 and D.at(D.quote(18,30,0.55),airport).rate==2,"cap")
local night=D.quote(0,30,0)
for _,row in {{0,1.45},{300,1.45},{525,1.38},{750,1.3},{1000,1.3}} do
    local localQ=D.at(night,{x=club.x+row[1],y=club.y})
    check(localQ.rate==row[2],"taper "..row[1])
end
local wave=D.at(D.quote(15,30,0),airport)
check(wave.low==8 and wave.high==15 and wave.rate==1.15,"local frequency")
for _,scale in {.25,4} do
    cfg.waitScale=scale
    local wait=D.delay(wave)
    check(wait>=math.floor(8*scale) and wait<=math.ceil(15*scale),"wait scale")
end
cfg.waitScale=1
local from={x=-2575,y=-780,z=2}
check(not D.recommend(q,from,false) and not D.recommend(q,sparse,true),"no donor or far")
local tip=D.recommend(q,from,true)
check(tip and tip.zone=="Airport" and table.isfrozen(tip.point) and tip.rate==hot.rate,"real supply")
check(tip.name=="VCIA Central" and tip.distance>=200 and tip.distance<=750 and tip.score>0,"named practical curb")
check(tip.bonus==.15 and tip.level==hot.level and table.isfrozen(tip),"local pricing")
local capped=D.recommend(D.quote(18,30,1),from,true)
check(capped.rate==2 and capped.bonus==0,"no phantom surge")
check(not D.recommend(q,from,true,nil,{approach=250}),"approach respected")
local options=table.freeze({history=table.freeze({gap=4}),ratingRange=3000})
check(not D.recommend(q,from,true,nil,options),"restricted guard")
check(not D.recommend(q,from,true,nil,{history={gap=5}}),"ordinary guard")
check(D.recommend(q,from,true,nil,{history={gap=4}}),"before guard")
local ctx=require("rydeme/dispatch/context")
local supply=D.supply(from,5000,true)
local view={cab=from,sample=q,donor=true}
local shares=ctx.recommendWeights(view,supply)
check(math.abs(tip.score*(1+(tip.distance/cfg.edgeRadius)^2)-shares[1])<1e-8,"dispatch share")
view.last=1
check(ctx.recommendWeights(view,supply)[1]<shares[1],"repeat penalty")
view.last=nil
view.priority,view.preferred=true,"Airport transfer"
check(ctx.recommendWeights(view,supply)[1]>shares[1],"priority preference")
supply.airport_transfer.total=0
check(ctx.recommendWeights(view,supply)[1]==0,"no eligible airport")
local fresh={}
local _,changed=D.advice(fresh,tip,0)
local _,repeatTip=D.advice(fresh,tip,1)
check(changed and not repeatTip,"stable advice")
local other=D.recommend(night,{x=club.x+400,y=club.y},true)
local state={}
check(D.advice(state,tip,10)==tip and not D.advice(state,other,69),"quiet changes")
check(other and D.advice(state,other,70)==other and not D.advice(state,nil,71),"cooldown and stale")
check(not D.recommend(night,{x=club.x+400,y=club.y},true,other.slot),"recent curb")
Pick.mark(club)
check(not D.recommend(night,{x=club.x+400,y=club.y},true),"cooling curb")
Pick.forget_marks()
local restore=Pick.isolate()
Pick.skip(club)
check(not D.recommend(night,{x=club.x+400,y=club.y},true),"failed route")
restore()
math.randomseed(174)
local control=math.random()
math.randomseed(174)
for _=1,100 do D.recommend(q,from,true) end
check(math.random()==control and issued==0 and writes==0,"guidance side effects")
for n=0,8 do
    local w=table.create(8,0)
    for id=1,n do w[id]=if id==1 then 1e6 else id end
    check(D.normalize(w)==(n>0),"no invented choices")
    local total=0
    for id,val in w do
        check((val>0)==(id<=n) and (n==0 or val<=math.max(1/n,.32)+1e-8),"cap")
        total+=val
    end
    check(math.abs(total-math.min(n,1))<1e-8,"normalized")
end
-- Compare each indexed direction to the full decoder, including the 200/1200 m edges.
for _,donor in {true,false} do
    for _,origin in {dense,sparse,from,{x=club.x+200,y=club.y},{x=club.x+1200,y=club.y}} do
        for _,limit in {1500,3000,5000} do
            local data=D.supply(origin,limit,donor)
            for key,access in data do
                local count,total,nearest=0,0,math.huge
                for _,slot in index[key] do
                    local row=C.resolve(slot)
                    local d=Pick.contextPlace(row,false,true)
                    if not d or (d.home and not donor) then continue end
                    local r=Pick.distance(d,origin)
                    if r<200 or r>limit then continue end
                    nearest=math.min(nearest,r)
                    total+=1
                    if r<=1200 then count+=1 end
                end
                check(count==access.count and total==access.total and nearest==access.dist,"supply "..key)
            end
        end
    end
end
local history={gap=4}
local _,due=D.standard(history,false,false)
local _,early=D.standard(history,false,true)
check(not due and early,"rating limited")
D.record(history,"Hotel Transfer")
local p=C.new(dense,18,true,"Solo",500,3500,1900)
p.sample,p.history=q,history
fault="gap"
repeat C.tick(p,1/60) until p.done or p.attempt==2
check(p.first==9 and history.gap==5 and p.id~=9,"failed guard allows checked work")
fault=nil
run(p)
check(history.gap==5,"hidden results do not consume protection")
local seen=0
Offer.start("hidden",{}, {},nil,function() seen+=1 end)
Offer.stop()
Offer.start("shown",{}, {},{title="Offer"},function() seen+=1 D.record(history,"Standard") end)
Offer.tick(.1,true,cab)
Line.tick(.1)
Offer.tick(.1,true,cab)
local offered=Offer.peek()
check(offered~=nil,"ready")
Offer.visible(offered) Offer.visible(offered)
Offer.stop()
check(seen==1 and history.gap==0,"one display across surfaces")
cfg.dynamic=false
check(D.at(q,airport)==q and not D.recommend(q,from,true),"control fallback")
print("Demand components",checks)
