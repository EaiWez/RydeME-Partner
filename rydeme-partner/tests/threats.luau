-- The live pickup classifier and ride lifecycle in a simulated two-stop cab.
local fare=loaded["rydeme/passengers/fare"]
local real=loaders["rydeme/passengers/fare"]()
fare.danger, fare.flee=real.danger, fare.release
local people=loaded["rydeme/passengers/peds"]
local scene,metres,opponent="melee",15,"other"
local source="fighter"
local raw=vise.native.call
local coords=loaded.vise_helpers.entity_coords
local radius,origin
loaded.vise_helpers.entity_coords=function(ped)
    if ped==source then
        if scene=="lost" then return false end
        return true,origin+metres,0,0
    end
    return coords(ped)
end
people.ordinary=function(ped) return ped==source or ped=="other" or ped=="second" end
people.scan=function(px,py,pz,r)
    origin,radius=px,r
    local list=if scene=="quiet" then {} elseif scene=="mixed" then {source,"other","second"} else {source,"other"}
    return {handles=list,size=#list,count=#list}
end
local nobody=string.rep("\0",16)
vise.native.call=function(n,s,a,b,c,d,...)
    if n=="FIRE::IS_EXPLOSION_IN_SPHERE" then
        local r=...
        check(r==40,"unchanged blast radius")
        return scene=="explosion" and metres<=r
    elseif n=="PED::IS_PED_SHOOTING" then
        return (a==source and scene=="gun") or (a=="player" and scene=="player gun")
    elseif n=="PED::IS_PED_IN_COMBAT" then
        if scene=="unreadable" and b=="player" then return nil end
        if a=="second" then return b==nobody or b=="player" end
        if a=="player" and scene=="retaliation" then return b==source end
        return a==source and (b==nobody or b==opponent)
    elseif n=="PED::IS_PED_IN_MELEE_COMBAT" then
        return (a=="player" and scene=="player") or (a==source and scene~="generic" and scene~="gun")
    elseif n=="PED::GET_MELEE_TARGET_FOR_PED" then
        return if scene=="unknown" then nobody else opponent
    elseif n=="WEAPON::IS_PED_ARMED" then
        check(b==7,"weapon check")
        if scene=="weapon unknown" then return nil end
        return scene=="armed"
    end
    return raw(n,s,a,b,c,d,...)
end
local sample={fare="A",first="B",third="C",extras={"D"},party={members={{fare="E"}}}}
local function probe(mode,m,target,why,protected)
    scene,metres,opponent=mode,m,target
    local reason,safe=fare.danger({x=0,y=0,z=0},"player",sample)
    check((if why then reason and reason:find(why,1,true) else reason==nil) and safe==protected,
        mode.." "..target.." "..m.." returned "..tostring(reason).."/"..tostring(safe))
end
probe("melee",14.99,"other","NPC melee",true)
probe("melee",15,"other","NPC melee",true)
probe("melee",15.01,"other",nil,false)
probe("melee",35,"other",nil,false)
check(radius==40,"wide scan retained")
probe("gun",35,"other","NPC gunfire",true)
probe("explosion",39,"other","explosion",false)
probe("generic",26,"unknown","combat unknown",false)
probe("gun",35,"unknown","gunfire unknown",false)
probe("generic",26,"other","NPC combat",true)
probe("armed",25,"other","armed NPC combat",true)
probe("player",35,"other","player fighting",false)
probe("player gun",28,"other","player shooting",false)
probe("unknown",24,"other","unconfirmed",false)
probe("unreadable",24,"other","unknown",false)
probe("weapon unknown",24,"other","unknown",false)
probe("lost",24,"other","unknown",false)
probe("retaliation",25,"other","driver",false)
probe("mixed",12,"other","driver",false)
for _,ped in {"player","A","B","C","D","E"} do probe("melee",32,ped,"involving",false) end
probe("quiet",32,"other",nil,false)

require("rydeme/core/config").groups.weights.Economy={0,0,100}
local function logged(text)
    local n=0
    for _,line in logs do if string.find(line,text,1,true) then n+=1 end end
    return n
end
local function pool()
    ready() take()
    x=100
    runUntil(function() return Ride.trip() and Ride.trip().first end,"first aboard")
    for i=200,600,100 do x=i frame() end
    return Ride.trip()
end
local function settle()
    local j=pool()
    runUntil(function() return j.phase=="ride" end,"Pool boarding")
    for i=700,2100,100 do x=i frame() end
    runUntil(function() return not Ride.trip() end,"exit")
    check(j.record.row.status=="Completed","paid once")
end
settle()
local reviews,rides,paid=Stats.now.reviews,Stats.now.rides,credits
local function interrupt(mode)
    local j=pool()
    check(j.phase=="wait" and not seatOf.B,"second rider on foot")
    -- Due safety tick before the synthetic instant entry task runs.
    j.danger_t=fare.DANGER_EVERY
    scene,metres=mode,14
    runUntil(function() return not Ride.trip() end,"second pickup interrupted",32)
    scene="quiet"
    local row=Journal.read(Journal.count)
    check(row.status=="Pickup cancelled" and row.reason:find("Unsafe area / ",1,true) and row.total==0,"specific receipt")
    check(releases.A==1 and releases.B==1 and not next(occupants),"partial Pool cleanup")
    check(not Pay.finish(j.ticket,cab,0,j.record,true) and j.record.closed,"no duplicate")
    check(Ride.on_shift(),"ordinary dispatch retained")
    return row
end
local row=interrupt("melee")
check(row.reason:find("NPC melee",1,true) and row.stars==0 and reviews==Stats.now.reviews,"unrelated NPC")
check(Stats.now.rides==rides and credits==paid and Journal.count==2,"no manufactured ride or credit")
check(logged("notice Pickup cancelled / Unsafe area")==1 and logged("Pickup cancelled — Unsafe area")==1,"one HUD outcome")
check(logged("streak=preserved")==1 and logged("Ride interrupted")==0,"cause and protection")
settle()
check(logged("rides in a row: 2")==1 and credits==paid+1,"streak and fresh next dispatch")
local driver=interrupt("player")
check(logged("streak=reset")==1 and logged("the run of 2 rides in a row ends")==1,"driver fault")
check(driver.stars==1 and credits==paid+1,"original boarded penalty")
print("Pickup safety checks",checks)
