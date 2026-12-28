local index=require("rydeme/locations/index")
check(table.isfrozen(index) and table.isfrozen(index.data) and #index.data==1372*8,"immutable")
local homes,excluded,gates=0,0,0
for i=1,#index.data,8 do
    local r,tag=C.resolve(i)
    local d=require("rydeme/locations/drops").decode(r)
    if d.home then homes+=1 end
    if (d.gate_m or 0)>=150 then gates+=1 end
    if d.no_way_in then
        excluded+=1
        check(not Pick.contextPlace(r,false) and not table.find(index.standard,i),"no way in")
    end
    if d.pickup_only then check(not Pick.contextPlace(r,true),"pickup only") end
    if tag==1 then check(d.home,"airport home") end
end
check(homes==915 and excluded==15 and gates==173 and #index.airport_transfer==7,"source")
local row=C.resolve(1)
local x0=row[2]
row[2]+=1
check(not C.resolve(1),"stale index")
row[2]=x0
local function plan(seed,donor,kind,where)
    math.randomseed(seed)
    return C.new(where or dense,8,donor,kind or "Solo",500,2000,1800)
end
local none=run(plan(3,true,"Solo",{x=50000,y=50000,z=2}))
check(none.reason and none.probes==0 and not none.dest,"empty pool")
local a=Pick.contextPlace(C.resolve(index.airport_transfer[1]),false)
a.tag,a.slot=1,index.airport_transfer[1]
local function forced(b)
    local p=plan(10,true)
    p.forced,p.cursor,p.count,p.blocked,p.lists=1,0,0,0,{{}}
    p.pick={done=true,result=a,length=500}
    p.leg,p.from,p.limit,p.floor="dest",a,7000,500
    p.pool,p.n,p.offset={b},1,0
    check(run(p).reason and p.probes==0,"same terminal or adjacent")
end
for _,slot in index.airport_transfer do forced(slot) end
for _,case in {"missing","empty","timeout","long","gap"} do
    local reset=Pick.isolate()
    fault=case
    local p=run(plan(123,true))
    check(p.reason and p.probes>0 and not p.dest,"closed "..case)
    reset()
end
fault="timeout"
local p=plan(312,true)
for i=1,100 do C.tick(p,.01) if next(roads) then break end end
check(next(roads),"pending route")
C.cancel(p,"sign out")
check(not next(roads) and p.done and not p.dest,"cancel")
Pick.release_routes()
fault=nil
Stats.tick()
local quote=Tiers.choose(Tiers.check(cab))
for _,kind in {"Solo","Group","Shared"} do
    for _,donor in {true,false} do
        local ok,blocked,paid=0,0,0
        local reasons={}
        for seed=1,300 do
            local q=run(plan(seed+5000,donor,kind))
            if not q.reason then
                ok+=1
                local a,b=q.pick.result,q.dest.result
                check(C.donorOK(q,donor) and (not a.home or not C.donorOK(q,false)),"donor")
                local length=q.dest.length
                if kind=="Shared" then
                    local v=q.via.result
                    check(q.via.length>=150 and q.via.length<=3000 and Pick.distance(v,a)>=150 and Pick.distance(v,b)>400,"shared")
                    check(not v.home or not C.donorOK(q,false),"via donor")
                    length+=q.via.length
                end
                check(length<=7000 and length>=500,"combined")
                if paid<5 then
                    local t=Pay.accept(cab,quote,length,1,kind~="Solo")
                    local old=credits
                    check(t and not Pay.finish(t,cab,1,nil,true),"unboarded")
                    Pay.start(t)
                    Pay.tick(100,18)
                    if t.pair then check(not Pay.finish(t,cab,1,nil,false),"missing rider") end
                    check(Pay.finish(t,cab,1,nil,true) and not Pay.finish(t,cab,1,nil,true) and credits==old+1,"once")
                    paid+=1
                end
            else
                if string.find(q.reason,"donor") then blocked+=1 end
                reasons[q.reason]=(reasons[q.reason] or 0)+1
            end
            table.clear(logs)
        end
        print("stress",kind,donor,ok,blocked,paid)
        check(paid==5 and ok>=290,"availability")
    end
end
x=-886
local survey=require("rydeme/locations/survey")
for i=1,5000 do
    survey.tick(1/60,false,false)
    if survey.finished then break end
end
check(survey.finished and not next(roads),"survey")
for _,v in logs do check(not v:find("survey error"),v) end
-- One nearby address behind a long road detour. Leave the road judge intact.
do
    local Group=require("rydeme/dispatch/group")
    check(Group.range({rides=9,reviews=9,stars=33})==7000,"ten-ride grace")
    check(Group.range({rides=10,reviews=10,stars=41})==3000,"rating at ten")
    check(Group.range({rides=10,reviews=10,stars=42})==7000,"4.20 boundary")
    local metres,blockedOrigin=4900,nil
    vise.native.call=function(n,...)
        if n=="PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING" then
            local a,b,c,z,out=...
            buffer.writef32(out,0,b)
            buffer.writef32(out,4,c)
            buffer.writef32(out,8,z)
            return true
        end
        if blockedOrigin and (n=="PATH::SIMULATED_ROUTE_GET_ETA" or n=="PATH::_SIMULATED_ROUTE_GET_COORD_AND_DIRECTION") then
            local sig,id=...
            local r=roads[id]
            if math.abs(r.x-blockedOrigin.x)<1 and math.abs(r.y-blockedOrigin.y)<1 then
                if n=="PATH::SIMULATED_ROUTE_GET_ETA" then return 0 end
                return
            end
        end
        if n=="PATH::SIMULATED_ROUTE_GET_ETA" then return metres end
        return road(n,...)
    end
    local function detour(where,misses,length,problem)
        local reset=Pick.isolate()
        local trip,approach=C.limits(where,3000)
        local q={maxRide=trip,maxPickup=approach}
        C.recovery(q,misses)
        check(q.maxRide==trip and q.maxPickup==({approach,approach,3000,4000,5500,5500})[misses+1],"only approach widens")
        local d={name="Detour",x=where.x+600,y=where.y,z=where.z}
        fault,metres=problem,length
        local before=issued
        local c=Pick.contextChoice(where,{{d},{},{},{},{}},"pick",2000,500,trip,q.maxPickup,false,false,q.recovery)
        c.singleTest=q.recovery~=nil
        local frames=0
        while not c.done and frames<1080 do Pick.choose_tick(c,1/60) frames+=1 end
        check(c.done and not next(roads) and issued-before<=2 and issued>before,"bounded, no leaks")
        print("detour",trip,misses,q.maxPickup,issued-before,frames/60,c.length or 0,c.overCount or 0,c.emptyCount or 0)
        if blockedOrigin then check(issued-before==2 and c.emptyCount==1,"fresh start after empty") end
        reset()
        fault=nil
        return c.result~=nil
    end
    for _,where in {dense,sparse} do
        for misses=0,5 do check(detour(where,misses,4900)==(misses>=4),"verified detour") end
        blockedOrigin=where
        check(detour(where,4,4900),"second origin rescues checked pickup")
        blockedOrigin=nil
        check(detour(where,2,2850) and detour(where,3,3850),"stage boundaries")
        check(not detour(where,5,5600) and not detour(where,5,0,"empty") and not detour(where,5,4000,"gap"),"invalid routes")
    end
    local fixed={airport="RydeVans",maxPickup=1500}
    C.recovery(fixed,5)
    check(not fixed.recovery and fixed.maxPickup==1500,"no change to specialist routes")
    vise.native.call=road
end
print("edge checks",checks)
