-- Matched synthetic shifts. RYDE_GRID=full expands the weather/profile matrix.
-- Gate distances are a proxy, not observations of GTA traffic.
local D=require("rydeme/dispatch/demand")
local Group=require("rydeme/dispatch/group")
local Pref=require("rydeme/storage/preferences")
local cfg=require("rydeme/core/config")
local sites={{5585,-365,105},{10889,-300,-200},{8929,-365,-115},{7121,-375,-90},
    {6529,280,-145},{8065,-100,340},{9473,125,-340},{8705,415,120},{5841,320,0},
    {2137,-806,677},{377,345,-210},{8649,-330,150}}
local rainLevels={0,.10,.35,.60,.85,.97}
local profiles={{0,0,"Any"},{20,3.6,"Long"},{40,4.6,"Short"},{100,4.9,"Long"},
    {20,4.3,"Any"},{100,4.9,"Any"},{40,4.5,"Any"},{40,4.7,"Any"}}
local function measure(dynamic)
    local ticks,steps={},{}
    local stepPlan=C.tick
    if gridTiming then
        C.tick=function(p,dt)
            local clock=os.clock()
            stepPlan(p,dt)
            table.insert(ticks,(os.clock()-clock)*1000)
            if p.done then table.insert(steps,p.ticks) end
        end
    end
    local counts,distances,times={}, {}, {}
    local attempts,ok,total,probes,base,gross,extra=0,0,0,0,0,0,0
    local standard,gaps,windows,longest,over,quiet,restricted,restrictedOk=0,0,0,0,0,0,0,0
    for band,period in cfg.demand.periods do
        for wet=1,math.max(1,gridSize) do
            for id,profile in profiles do
                if gridSize==0 and id~=1 and id~=2 and id~=5 then continue end
                local s=Stats.now
                s.rides,s.reviews,s.stars=profile[1],profile[1],math.round(profile[1]*profile[2])
                Pref.values.group,Pref.values.length=id~=3 and id~=5,profile[3]
                local rating=Group.range(s)
                local seed=739391+10007*((band-1)*48+(wet-1)*8+id-1)
                for _,site in sites do
                    math.randomseed(seed)
                    local h=math.random(period[1],(cfg.demand.periods[band+1] or {24})[1]-1)
                    local q=D.quote(h,math.random(0,59),rainLevels[wet])
                    local row=C.resolve(site[1])
                    local from={x=row[2]/10+site[2]+math.random(-110,110),
                        y=row[3]/10+site[3]+math.random(-110,110),z=row[4]/10}
                    local limit,approach=C.limits(from,rating)
                    local history,seen={},0
                    local restore=Pick.isolate()
                    Pick.forget_marks()
                    for step=1,24 do
                        attempts+=1
                        if approach then restricted+=1 end
                        U.game_minutes+=3
                        math.randomseed(seed+step*131)
                        local service=if id==7 then "Moto" elseif id==6 then "Premium" elseif id==4 then "Economy XL" else "Economy"
                        local roll=math.random()
                        local short=if profile[3]=="Short" then 21 else 7
                        local long=if profile[3]=="Long" then 15 else 5
                        local v=math.random(short+8+long)
                        local edges=if limit==3000 then {500,1400,2300,3000} else {500,2000,4000,limit}
                        local k=if v<=short then 1 elseif v<=short+8 then 2 else 3
                        local lo,hi=edges[k],edges[k+1]
                        local kind=Group.draw(service,s,roll)
                        local p=C.new(from,h,id~=5,kind,lo,hi,lo+math.random()*(hi-lo),nil,
                            history.last,history.pickup,history.drop)
                        p.ratingRange,p.maxRide,p.maxPickup=rating,limit,approach
                        p.priority,p.preferred=Pref.purposeWeights(s,limit)
                        p.party=function(rule) return Group.draw(service,s,roll,rule) end
                        if dynamic then p.sample,p.history=q,history end
                        local start=os.clock()
                        C.tick(p,1/60)
                        table.insert(times,(os.clock()-start)*1000)
                        run(p)
                        probes+=p.probes
                        if p.reason then continue end
                        ok+=1
                        if approach then restrictedOk+=1 end
                        if h>=3 and h<6 then quiet+=1 end
                        seen+=1
                        local a,b=p.pick.result,p.dest.result
                        local metres=p.pick.length
                        local paid=p.dest.length+(if p.via then p.via.length else 0)
                        check(metres<=(approach or 7500) and paid<=limit and C.donorOK(p,id~=5),"limits")
                        check(Group.allowed(p.kind,s) and (id~=7 or p.kind=="Solo"),"eligibility")
                        local localQ=if dynamic then D.at(q,a) else q
                        local bonus=Pay.extra(metres,p.kind,service)
                        local price=Pay.estimate(paid,q.rate)+bonus
                        local fare=Pay.estimate(paid,localQ.rate)+bonus
                        check(fare>=price and localQ.rate<=2 and localQ.rate-q.rate<=.150001,"price bounds")
                        base+=price gross+=fare
                        if fare>price then extra+=1 end
                        counts[p.id]=(counts[p.id] or 0)+1
                        if p.purpose=="Standard" then standard+=1 end
                        D.record(history,p.purpose)
                        if seen>=6 then windows+=1 end
                        if history.gap>=6 then gaps+=1 end
                        longest=math.max(longest,history.gap)
                        total+=metres
                        if metres>2000 then over+=1 end
                        table.insert(distances,metres)
                        history.last,history.pickup,history.drop=p.id,a.slot,b.slot
                        Pick.mark(a) Pick.mark(b)
                        if p.via then Pick.mark(p.via.result) end
                        table.clear(logs)
                    end
                    restore()
                end
            end
        end
    end
    C.tick=stepPlan
    if gridTiming then
        table.sort(ticks) table.sort(steps)
        print(string.format("active ticks=%d p95=%.4f p99=%.4f plan ticks p95=%d",#ticks,
            ticks[math.ceil(#ticks*.95)],ticks[math.ceil(#ticks*.99)],steps[math.ceil(#steps*.95)]))
    end
    table.sort(distances) table.sort(times)
    local p90=distances[math.ceil(ok*.90)]
    print(string.format("grid %s n=%d filled=%d limited=%d/%d Standard=%.3f%% gaps=%d/%d longest=%d quiet=%d mean=%.1fm p90=%.1fm >2km=%.2f%% probes=%.2f fare=%.2f withoutLocal=%.2f uplifted=%d selection_ms=%.4f/%.4f",
        if dynamic then "dynamic" else "control",attempts,ok,restrictedOk,restricted,standard*100/ok,gaps,windows,longest,quiet,
        total/ok,p90,over*100/ok,probes/attempts,gross/ok,base/ok,extra,times[math.ceil(.95*attempts)],times[math.ceil(.99*attempts)]))
    print("rule counts",table.concat(counts,","))
    for i=1,9 do check((counts[i] or 0)>0,"missing purpose") end
    check(quiet>0 and peakLive<=4 and not next(roads) and credits==0,"quiet and resource bounds")
    return {fill=ok/attempts,mean=total/ok,p90=p90,standard=standard/ok,gaps=gaps/windows,price=gross/ok,localPrice=gross/base}
end
local control=measure(false)
local trial=measure(true)
check(trial.mean<control.mean and trial.p90<=control.p90,"approach")
check(trial.standard>control.standard and trial.gaps<control.gaps,"visible variety")
check(trial.fill>=control.fill-.002 and trial.localPrice>1 and trial.localPrice<1.03,"coverage and local cost")
