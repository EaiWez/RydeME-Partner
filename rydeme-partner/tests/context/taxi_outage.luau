-- Exercise a second dispatch after the planner has loaded real (mocked) roads.
local now=1000
vise.time={clock=function() return now end}
local function dispatch(hz)
    local p=C.new(dense,12,true,"Group",500,3500,1800)
    p.quote={name="RydeTaxi",model="0xBF0A70C52349C98F",rate=1}
    p.stopSeats,p.maxRide,p.dropRange=3,7000,{1,3}
    p.sample,p.history=require("rydeme/dispatch/demand").current(),{}
    for _=1,1250 do
        if p.done then break end
        now+=1/hz
        C.tick(p,1/hz)
    end
    check(p.done and not next(roads),"all probes drained")
    return p
end

for _,hz in {30,60,120,144,240} do
    local restore=Pick.isolate()
    now+=200
    fault=nil
    check(not dispatch(hz).reason,"warm planner")
    fault="missing"
    local failed=dispatch(hz)
    check(failed.reason and Pick.routingAdvice(failed),"warn after successful app route at "..hz.." Hz")
    check(failed.probes==6,"six consecutive misses trigger backoff")
    local before=issued
    local paused=dispatch(hz)
    check(issued==before and paused.reason and not Pick.routingAdvice(paused),"cooldown issues no requests or advice")
    now+=6
    fault=nil
    local resumed=dispatch(hz)
    check(not resumed.reason and resumed.probes>0 and not Pick.routingAdvice(resumed),"same shift recovers")
    fault="missing"
    local repeatFailure=dispatch(hz)
    check(repeatFailure.probes==6 and not Pick.routingAdvice(repeatFailure),"independent outage, advice rate limited")
    restore()
end

-- The tick cap can expire before the miss threshold. Only fresh, distinct
-- refusals on the failed leg qualify, never a cancellation or a stale plan.
now+=200
local function advice(reason,count,age)
    return Pick.routingAdvice({leg="pick",done=true,reason=reason,gpsFailures={count=count,since=now-age}})
end
check(not advice("cancelled",6,0) and not advice("deadline pick",2,0),"quiet on cancellation and short bursts")
check(not advice("deadline pick",6,16) and advice("deadline pick",4,1),"deadline uses fresh evidence only")
print("taxi route outage",checks,"checks")
