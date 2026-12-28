-- Display units follow the game; route formatting must keep offer precision.
local Text=require("rydeme/ui/text")
local native=vise.native.call
local metric,unavailable=true,false
vise.native.call=function(name,sig,...)
    if name=="MISC::SHOULD_USE_METRIC_MEASUREMENTS" then
        check(sig=="->b","measurement preference ABI")
        if unavailable then error("measurement preference unavailable") end
        return metric
    end
    return native(name,sig,...)
end
local a={x=0,y=0,z=0,surveyName="Pickup"}
local b={x=9750,y=0,z=0,surveyName="Destination"}
for _,useMetric in {true,false} do
    metric=useMetric
    local unit=if metric then "km" else "mi"
    local meters=if metric then 1000 else 1609.344
    check(Text.distance(0)=="0 "..unit,"zero distance")
    check(Text.distance(meters*1.499)=="1 "..unit,"whole units below half")
    check(Text.distance(meters*1.5)=="2 "..unit,"preserve whole-unit half-up rounding")
    check(Text.distance(9750)==(if metric then "10 km" else "6 mi"),"default precision retained")
    check(Text.distance(9750,1)==(if metric then "9.8 km" else "6.1 mi"),"Activity precision")
    check(Text.distance(9750,2)==(if metric then "9.75 km" else "6.06 mi"),"receipt precision")
    local _,offer=Text.offer(a,1000,b,9750)
    check(offer.near==(if metric then "1.0 km" else "0.6 mi"),"pickup uses selected units")
    check(offer.far==(if metric then "9.8 km" else "6.1 mi"),"offer keeps one decimal place")
    local _,unknown=Text.offer(a,nil,b,9750)
    check(unknown.near=="-" and unknown.far==offer.far,"missing pickup distance remains unknown")
    -- Freeze the pre-change one-decimal contract at rounding boundaries.
    for _,length in {0,1,1250,1499,9750,999999} do
        local _,row=Text.offer(a,length,b,length)
        local expected=string.format("%.1f %s",length/meters,unit)
        check(row.near==expected and row.far==expected,"offer rounding unchanged at "..length)
    end
end
unavailable=true
check(Text.distance(9750,2)=="9.75 km","unavailable native retains metric fallback")
local _,fallback=Text.offer(a,1000,b,9750)
check(fallback.near=="1.0 km" and fallback.far=="9.8 km","offer keeps metric fallback")
vise.native.call=native
print("Distance unit checks",checks)
