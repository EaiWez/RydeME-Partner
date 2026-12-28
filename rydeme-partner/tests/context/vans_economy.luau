-- Matched single-drop price sensitivity. Road lengths use the same proxy
-- checked in vans061. No real clocks, live demand samples or credits.
local cfg=require("rydeme/core/config")
local Demand=require("rydeme/dispatch/demand")
local Journey=require("rydeme/driving/journey")
local Journal=require("rydeme/notifications/journal")
local xl
for _,service in cfg.services do if service.name=="Economy XL" then xl=service.rate end end
check(xl==1.3,"current Group comparator")
local function stop(slot)
    local row=C.resolve(slot)
    return assert(Pick.contextPlace(row,false,true))
end
local pairs={}
for _,link in {{5585,6185},{5609,10897},{5617,2809}} do
    for _,reverse in {false,true} do
        local a,b=stop(link[if reverse then 2 else 1]),stop(link[if reverse then 1 else 2])
        local m=Pick.distance(a.gate or a,b.gate or b)*1.2+a.gate_m+b.gate_m
        check(m>=Pick.RIDE_MIN and m<=Pick.RIDE_MAX,"common passenger range")
        table.insert(pairs,m)
        print("Proxy metres",link[1],link[2],reverse,math.round(m))
    end
end
for _,sample in {{0,0},{500,0},{1500,6},{3500,18},{3501,18},{5000,36},{8200,74},{10000,96},{12000,120},{18000,120}} do
    local m,reward=sample[1],sample[2]
    check(Pay.extra(m,"Group","RydeVans")==reward+6,"Shuttle pickup and Group")
    check(Pay.extra(m,"Group","Economy XL")==Pay.extra(m,"Group"),"ordinary fare invariant")
end
local function simulate(label,rate,riders,overdue)
    local n,gross,costs,net,seconds=0,0,0,0,0
    for _,meters in pairs do
        for _,approach in {500,1500} do
            for _,hour in {11,18} do
                local d=Demand.quote(hour,30,0)
                local quote=Pay.estimate(meters,rate*d.rate)+Pay.extra(approach,"Group",if riders==5 then "RydeVans" else "Economy XL")
                local target=Journey.estimate(meters,d)
                -- In the fee stress case assume 95 seconds stopped with a
                -- 90-second allowance. Conservatively exclude all bonuses.
                local s={late=0,damage=0,fuelFee=if overdue then cfg.fuel.fee else 0,
                    journey={base=target,elapsed=target,traffic=0},minComfort=90}
                local fare,_,stars,late,damage,fuel=Journal.net(s,quote,0,5)
                local reward=if overdue then 0 else Journey.reward(s,fare)
                check(fare+late+damage+fuel==quote,"receipt reconciliation")
                local wait=(d.low+d.high)/2
                if riders==5 then wait=math.max(6,wait) end
                local duration=wait+approach/10+8*riders+target+(if overdue then 95 else 0)
                -- Stratify tip chance and amount separately.
                for roll=0,99 do
                    for _,pct in {.1,.3,.5,.7,.9} do
                        local tip=Pay.tip(quote,stars,roll,pct)
                        n+=1
                        gross+=quote
                        costs+=late+damage+fuel
                        net+=fare+reward+tip+Pay.distanceBonus(meters,rate,fare/quote)
                        seconds+=duration
                    end
                end
            end
        end
    end
    check(n==12000 and seconds>0 and (overdue==(costs>0)),"complete matched arm")
    print(string.format("Matched %s fee=%s n=%d gross=%.2f costs=%.2f net=%.2f seconds=%.2f net/min=%.2f",
        label,tostring(overdue),n,gross/n,costs/n,net/n,seconds/n,net*60/seconds))
end
for _,fee in {false,true} do
    simulate("RydeVans",1,5,fee) -- verified simulated rate in vans061
    simulate("RydeXL",xl,3,fee)
    simulate("Vans-1.15-proposal",1.15,5,fee)
    simulate("Vans-at-XL",xl,5,fee)
end
check(credits==0,"no payments")
