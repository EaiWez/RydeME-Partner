local data=require("rydeme/vehicles/vehicle_db")
local count,extra=0,0
for hash in data.eligibility do count+=1 check(data.names[hash]==nil,"duplicate name") end
for hash,name in data.names do extra+=1 check(#hash==18 and #name>0,"invalid metadata") end
check(count==57 and extra==272,"eligibility versus name counts")
local labels={}
local reads={}
local raw=vise.native.call
vise.native.call=function(n,sig,k,b,size)
    if n=="VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL" then
        check(sig=="u64->u32" and not reads[k],"once per normalized model")
        reads[k]=true
        if k==low then error("native unavailable") end
        return labels[k]
    elseif n=="VISE::_GET_TEXT_LABEL" then
        check(sig=="u32,buf,i32->i32" and size==256,"verified label ABI")
        local text=labels[k]
        if not text then return 0 end
        buffer.writestring(b,0,text)
        return #text
    end
    return raw(n,sig,k,b,size)
end
local tiers=require("rydeme/dispatch/tiers")
local function car(key,number,moto,reason,usable,doorCount,free)
    return tiers.classify({model=key,class=number,bike=moto or false,doors=doorCount or 6,
        free=if free~=nil then free else 3,usable=usable or 3,condition=100,reason=reason})
end
local arcturus="0x6CA96923A869BA29"
local akane="0x81C17FD1616D25F4"
labels[arcturus]=35 labels[35]="  Local model  "
check(car(arcturus,1).name=="Local model","prefer translated name")
check(car(low,1).name==data.eligibility[low].name,"ranked fallback")
check(car(akane,1).name=="Declasse Akane","display-only fallback")
for _=1,300 do check(car(arcturus:lower(),1).name=="Local model","switch cache") end
for i,label in {"NULL","PROG_VEHICLES_X","0xBBBB","  ","Class 1","~r~text","\n","123","Unknown",string.char(0xC3),string.rep("x",120)} do
    local k=string.format("0x%016X",i)
    labels[k]=100+i labels[100+i]=label
    check(car(k,1).name=="Sedan","invalid native value "..i)
end
local missing="0x1111111111111111"
labels[missing]=0xFFFFFFFF
check(car(missing,29).name=="Pickup truck" and car(missing,99).name=="Unknown vehicle","class fallback")
check(car(missing,8,true).name=="Motorcycle","bike fallback")
check(car(akane,18,false,"Restricted vehicle").reason=="Restricted vehicle","restricted")
check(car(akane,99).reason=="Unsupported vehicle","name cannot unlock class")
local a,b=car(akane,1),car(missing,1)
for i,r in a.rows do
    check(r.why==b.rows[i].why and r.on==b.rows[i].on,"unchanged permissions")
    if r.name=="Economy XL" then check(r.why=="Model not XL","no new XL") end
end
check(car(nil,nil).name=="No vehicle" and car(nil,nil,false,"Vehicle data unavailable").name=="Unknown vehicle","no data")
local function service(profile,name)
    for _,row in profile.rows do if row.name==name then return row end end
    error("missing service "..name)
end
local largeSUVs={"0x96CED66C211414ED","0xE10EC77986103679"}
for _,key in largeSUVs do
    check(data.eligibility[key].rank=="Premium","larger SUV retains Premium classification")
    for _,name in {"Economy XL","Premium XL"} do
        check(service(car(key,2),name).on,"larger SUV qualifies with three passenger positions")
        check(service(car(key,2,false,nil,2),name).why~=nil,"two passenger positions cannot qualify for XL")
        check(service(car(key,2,false,nil,3,4),name).why=="Rear passenger doors required","XL retains rear-door access")
        check(service(car(key,2,false,nil,3,6,0),name).why~=nil,"XL requires a free passenger seat")
    end
    check(service(car(key,2),"Premium").on,"ordinary Premium choice retained")
    check(not service(car(key,2),"RydeVans").on,"larger SUVs cannot select RydeVans")
end
for _,usable in {3,5} do
    for _,name in {"Economy XL","Premium XL"} do
        check(service(car(high,1,false,nil,usable),name).why=="Model not XL","seat count cannot approve a sedan for XL")
        check(service(car("0x5003005B5D442414",29,false,nil,usable),name).why=="Model not XL","XL in a model name cannot approve a vehicle")
    end
end
local guide=tiers.guide()
check(#guide==8 and guide[8].name=="RydeVans" and #guide[8].models==1,"specialist list")
local shuttle=guide[8].models[1]
check(shuttle.name=="Vapid Shuttle" and shuttle.capacity==5,"verified Shuttle capacity")
local C=require("rydeme/core/config")
local seen,byService={},{}
for _,g in guide do
    check(#g.models>0,"empty class "..g.name)
    byService[g.name]={}
    local last=""
    for _,item in g.models do
        check(item.name>last and table.find(item.types,C.rideName(g.name)),"ordered, reciprocal list")
        last=item.name
        seen[last]=true
        byService[g.name][last]=true
        check(item==shuttle or item.capacity==0,"no estimated capacities")
    end
end
for _,record in data.eligibility do
    if record.rank~="Blocked" then check(seen[record.name],"missing "..record.name) end
end
check(not seen["Declasse Akane"] and seen["Albany Cavalcade XL"],"no display-only entries")
for _,key in largeSUVs do
    local name=data.eligibility[key].name
    check(byService["Economy XL"][name] and byService["Premium XL"][name],"larger SUV guide matches both XL services")
    check(not byService.RydeVans[name],"larger SUV guide stays separate from specialist service")
end
local help=require("rydeme/ui/help")
for _,entry in C.services do
    local example=help.exampleModels[entry.name]
    local record=example and data.eligibility[example.model]
    check(record and #example.label>0 and record.name:sub(-#example.label)==example.label,"example uses a known model name")
    check(byService[entry.name][record.name],"example is listed for its advertised service")
    check(help.vehicleExamples[entry.name]=="e.g. "..example.label,"visible example follows the model record")
end
local expectedRates={"0.75x fare","0.85x fare","1.0x fare","1.3x fare","1.65x fare","2.0x fare","2.4x fare"}
for i,entry in C.services do
    check(help.fareLabel(entry.rate)==expectedRates[i],"fare label preserves configured multiplier "..entry.name)
end
print("Vehicle identification checks",checks)
