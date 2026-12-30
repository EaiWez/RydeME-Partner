--!nonstrict
local Profiles=require("rydeme/career/profiles")
-- Group jobs use only the seats the existing door/path planner can reach.
local Cabs=require("rydeme/vehicles/cabs")
local U=require("rydeme/core/util")
local config=require("rydeme/core/config").groups
local M={}

-- Dispatch and the last pre-creation check must agree on the pickup boundary.
function M.pickupRange(kind)
    return if kind=="Group" then config.approach else 150
end

local Pref=require("rydeme/storage/preferences")
local Career=require("rydeme/career/career")
function M.sharedAllowed(s)
    return Pref.poolMode(s)~="Off"
end

function M.allowed(kind,s)
    if kind=="Group" then return Pref.values.group end
    if kind=="Shared" then return M.sharedAllowed(s) end
    return true
end

function M.length(s)
    local override=Profiles.value(5)
    if override and override~="Auto" then return override end
    return if Profiles.dev() or Career.benefits(s).lengthChoice then Pref.values.length else "Any"
end

function M.range(s)
    if s.rides<10 or s.reviews<1 then return 7000 end
    local avg=tonumber(string.format("%.2f",s.stars/s.reviews)) or 0
    if avg<4.2 then return 3000 end
    if avg>=4.8 then return 10000 end
    return if avg>=4.5 then 8000 else 7000
end

function M.draw(name,s,roll,purpose)
    local w=config.weights[name]
    if not config.enabled or not w then return "Solo" end
    local forced=Profiles.booking()
    if forced=="Solo" then return "Solo" end
    if forced=="Group" and w[2]>0 and Pref.values.group then return "Group" end
    if forced=="Shared" and w[3]>0 and M.sharedAllowed(s) then return "Shared" end
    local shared=if M.sharedAllowed(s) and (name=="Saver" or name=="Economy" or name=="Economy XL") then w[3] else 0
    -- Move reduced shared demand to groups, or solo when groups are off.
    if Pref.poolMode(s)=="Reduced" then shared*=0.5 end
    local group=if Pref.values.group then w[2]+w[3]-shared else 0
    local solo=w[1]+(if Pref.values.group then 0 else w[2]+w[3]-shared)
    if purpose==1 or purpose==3 or purpose==5 or purpose==8 then group*=1.25
    elseif purpose==4 or purpose==6 then solo*=1.25 end
    local total=solo+group+shared
    if total<=0 or name=="Moto" then return "Solo" end
    local n=roll*total
    if n<solo then return "Solo" end
    if n<solo+group then return "Group" end
    return if shared>0 then "Shared" else "Solo"
end

-- Decide once after purpose selection. The offer keeps its quoted party
-- even if more seats open up while the driver considers the request.
function M.taxiSize(kind,capacity,roll)
    if kind=="Solo" then return 1 end
    if kind~="Group" or not config.enabled or not Pref.values.group or capacity<2 then return nil end
    return if capacity>=3 and roll>=0.5 then 3 else 2
end

function M.capacity(cab)
    if not config.enabled then return 0 end
    local v=Cabs.inspect(cab,true)
    if v.reason or v.bike or v.free<2 or (v.class==12 and v.seats<=3) then return 0 end
    local order=if v.van then Cabs.vanOrder(#v.van.ids) else {2,1,0}
    return math.min(v.free,#Cabs.free_seats(cab,order,true))
end

function M.eligible(cab)
    return M.capacity(cab)>=2
end

-- Only Pilot.watch supplies observations. Skip an earlier occupied slot
-- known to hold someone else. Always read the reserved slot and any
-- potential match fresh. Unreadable and empty seats give no evidence.
local empty=string.rep("\0",16)
function M.seat(cab,ped,observed,reserved)
    if not ped then return nil end
    for _,i in Cabs.indices(cab) do
        if observed and i~=reserved and observed[i] and observed[i]~=ped then continue end
        local ok,who=U.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",cab,i)
        if observed then
            observed[i]=if ok and type(who)=="string" and #who==16 and who~=empty then who else nil
        end
        if ok and who==ped then return i end
    end
    return nil
end

function M.available(cab,index,firstSeat)
    if index==nil or not table.find(Cabs.indices(cab),index) or index==firstSeat then return false end
    local ok,free=U.call("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",cab,index)
    return ok and free==true
end

local function seated(cab,ped)
    local ok,inSeat=U.call("PED::IS_PED_SITTING_IN_VEHICLE","h,h->b",ped,cab)
    return ok and inSeat==true
end

function M.confirmed(cab,ped,observed,reserved)
    if not ped or not U.exists(ped) then return nil,"missing" end
    local ok,dead=U.call("PED::IS_PED_DEAD_OR_DYING","h,b->b",ped,true)
    if not ok or dead~=false then return nil,if dead==true then "dead" else "health unreadable" end
    if not seated(cab,ped) then return nil,"sitting unconfirmed" end
    return M.seat(cab,ped,observed,reserved)
end

-- A single drop can carry two additional Group companions. Pool keeps
-- its existing first/third stop assignments.
function M.roster(j)
    local list={j.fare,j.first,j.third}
    if j.extras then for _,ped in j.extras do table.insert(list,ped) end end
    return list
end

function M.contains(j,ped)
    return ped==j.fare or ped==j.first or ped==j.third or (j.extras and table.find(j.extras,ped)~=nil)
end

-- Check real handles again at settlement, independently of the periodic checks.
function M.together(j)
    if j.info and (j.info.pax or 0)>3 then
        local seen={}
        local riders=M.roster(j)
        if #riders~=j.info.pax then return false end
        for _,ped in riders do
            local seat=M.confirmed(j.cab,ped)
            if seat==nil or seen[seat] then return false end
            seen[seat]=true
        end
        return true
    end
    local a,b=j.first,j.fare
    if a==b or not U.exists(a) or not U.exists(b) then return false end
    for _,ped in {a,b} do
        local ok,dead=U.call("PED::IS_PED_DEAD_OR_DYING","h,b->b",ped,true)
        if not ok or dead~=false or not seated(j.cab,ped) then return false end
    end
    local x,y=M.seat(j.cab,a),M.seat(j.cab,b)
    if x==nil or y==nil or x==y then return false end
    if j.third then
        local z=M.confirmed(j.cab,j.third)
        return z~=nil and z~=x and z~=y
    end
    return true
end

function M.watch(j,keep)
    if U.clock<(j.probe or 0) then return nil end
    j.probe=U.clock+0.25
    local missing=false
    for i=1,if j.extras then 2+#j.extras elseif j.third then 2 else 1 do
        local a=if i==1 then j.first elseif i==2 then j.third else j.extras[i-2]
        local rider=if j.info and j.info.kind=="Shared" then "RydePool passenger" elseif i==1 then "First rider" elseif i==2 then "Third rider" else "Rider "..(i+1)
        if not U.exists(a) then return rider.." missing" end
        local ok,dead=U.call("PED::IS_PED_DEAD_OR_DYING","h,b->b",a,true)
        if ok and dead then return rider.." lost" end
        if seated(j.cab,a) then keep(a) else missing=true end
    end
    if missing then
        j.missing=j.missing or U.clock
        if U.clock-j.missing>=2 then return if j.third then "Passenger left" else "First rider left" end
    else j.missing=nil end
    return nil
end
return M
