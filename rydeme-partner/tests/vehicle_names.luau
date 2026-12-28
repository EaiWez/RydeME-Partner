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
local function car(key,number,moto,reason)
    return tiers.classify({model=key,class=number,bike=moto or false,doors=6,free=5,usable=5,condition=100,reason=reason})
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
local guide=tiers.guide()
check(#guide==8 and guide[8].name=="RydeVans" and #guide[8].models==1,"specialist list")
local shuttle=guide[8].models[1]
check(shuttle.name=="Vapid Shuttle" and shuttle.capacity==5,"verified Shuttle capacity")
local C=require("rydeme/core/config")
local seen={}
for _,g in guide do
    check(#g.models>0,"empty class "..g.name)
    local last=""
    for _,item in g.models do
        check(item.name>last and table.find(item.types,C.rideName(g.name)),"ordered, reciprocal list")
        last=item.name
        seen[last]=true
        check(item==shuttle or item.capacity==0,"no estimated capacities")
        if last=="Albany Cavalcade XL" then check(not string.find(g.name,"XL"),"Cavalcade stays non-XL") end
    end
end
for _,record in data.eligibility do
    if record.rank~="Blocked" then check(seen[record.name],"missing "..record.name) end
end
check(not seen["Declasse Akane"] and seen["Albany Cavalcade XL"],"no display-only entries")
print("Vehicle identification checks",checks)
