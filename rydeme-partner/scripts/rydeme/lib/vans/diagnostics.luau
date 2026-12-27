--!nonstrict
-- Read-only observations. No dispatch, actor tasks, seat reservations or persistent state.
local U=require("rydeme/core/util")
local Profiles=require("rydeme/career/profiles")
local Vans=require("rydeme/vans/control")
local Cleanup=require("rydeme/passengers/cleanup")
local Context=require("rydeme/dispatch/context")
local Cabs=require("rydeme/vehicles/cabs")
local D={active=false}
local fmt=string.format
local empty=string.rep("\0",16)
local candidates={
    [Vans.model]="shuttle",
    ["0x8FDCF2BD589C7CA0"]="rentalbus", -- vise-validate: model-hash
    ["0xBCAF15C845737BDD"]="vivanite", -- vise-validate: model-hash
    ["0xAFB9906D03F76A66"]="minivan", -- vise-validate: model-hash
    ["0x72B512241F9BB986"]="shifter", -- vise-validate: model-hash
    ["0xCECE28CC3ED61D3E"]="spritz", -- vise-validate: model-hash
    ["0xF1F7FF01F23FE089"]="rumpo", -- vise-validate: model-hash
    ["0xFBE64412FD712CE6"]="speedo", -- vise-validate: model-hash
    ["0x96E180FBD7265F71"]="yougaxl", -- vise-validate: model-hash
    ["0x6D2E53BDC0867BE1"]="burrito", -- vise-validate: model-hash
}
-- Reference points only. A nearby business is never identified as an airport.
local anchors={5585,5609,5617,6185,2809,10177,10881,10889,10897,
    5593,5601,5625,6177,8649,1729,4193,4185,2609}
local state,run=nil,0

local function number(x)
    return type(x)=="number" and math.abs(x)<100000
end
local function integer(x,low,high)
    return type(x)=="number" and x>=low and x<=high and x%1==0
end
local function handle(x)
    return type(x)=="string" and #x==16 and x~=empty
end
local function read(name,sig,...)
    local ok,a,b,c=pcall(vise.native.call,name,sig,...)
    if ok then return a,b,c end
    return nil
end
local function point(x,y,z)
    if number(x) and number(y) and number(z) and (x~=0 or y~=0 or z~=0) then
        return {x=x,y=y,z=z}
    end
end
local function xyz(p)
    if not p or not number(p.x) or not number(p.y) or not number(p.z) then return "?" end
    return fmt("%.2f,%.2f,%.2f",p.x,p.y,p.z)
end
local function pos(cab)
    return point(read("ENTITY::GET_ENTITY_COORDS","h,b->v3",cab,true))
end
local function heading(cab)
    local h=read("ENTITY::GET_ENTITY_HEADING","h->f32",cab)
    return if number(h) then fmt("%.1f",h) else "?"
end
local function occupant(cab,i)
    return read("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",cab,i)
end

-- One short line per tick. Sequence gaps expose host-side losses. Bound our own backlog too.
local function emit(s,text)
    s.seq+=1
    if #s.queue>=48 then s.lost+=1 return end
    table.insert(s.queue,fmt("%d t=%.2f %s",s.seq,U.clock,text))
end
local function drain(s)
    if #s.queue==0 then return end
    U.log(fmt("RV2 s=%s.%d lost=%d seq=%s",tostring(s.session),run,s.lost,table.remove(s.queue,1)))
end
local function label(hash)
    if not integer(hash,1,4294967295) then return "?" end
    local out=buffer.create(256)
    local n=read("VISE::_GET_TEXT_LABEL","u32,buf,i32->i32",hash,out,256)
    if not integer(n,1,255) then return "?" end
    local text=buffer.readstring(out,0,n):gsub("[%c]"," ")
    return if #text<=64 then text else "(long)"
end
local function reference(s,at)
    local best,slot,row=500*500,nil,nil
    for _,id in anchors do
        local r=Context.resolve(id)
        if not r then continue end
        local d=(r[2]/10-at.x)^2+(r[3]/10-at.y)^2
        if d<best then best,slot,row=d,id,r end
    end
    if not row then emit(s,"reference none_within_500m") return end
    emit(s,fmt("reference slot=%d xy_m=%.1f dz_m=%.1f hash=%08X label=%s",
        slot,math.sqrt(best),at.z-row[4]/10,row[10] or 0,label(row[10])))
end

local function stationary(cab,driver)
    local speed=read("ENTITY::GET_ENTITY_SPEED","h->f32",cab)
    return number(speed) and speed>=0 and speed<=0.25
        and occupant(cab,-1)==driver
        and read("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS","h->b",cab)==true
        and read("ENTITY::IS_ENTITY_DEAD","h->b",cab)==false
end
local function counts(s,c)
    local v=c.cab
    local max=read("VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS","h->i32",v)
    local total=read("VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS","u64->i32",c.model)
    local available=read("VEHICLE::_GET_NUM_AVAILABLE_VEHICLE_SEATS","h,b->i32",v,true)
    local doors=read("VEHICLE::GET_NUMBER_OF_VEHICLE_DOORS","h->i32",v)
    local class=read("VEHICLE::GET_VEHICLE_CLASS","h->i32",v)
    local layout=read("VEHICLE::GET_VEHICLE_LAYOUT_HASH","h->u32",v)
    local key=if integer(layout,-2147483648,4294967295) then fmt("%08X",bit32.band(layout,0xFFFFFFFF)) else "?"
    local report=fmt("max=%s modelSeats=%s available=%s doors=%s class=%s layout=%s",
        tostring(max),tostring(total),tostring(available),tostring(doors),tostring(class),key)
    emit(s,fmt("census pass=%d %s",c.pass,report))
    if not integer(max,1,16) or not integer(total,2,17) or not integer(available,1,17)
        or not integer(doors,1,16) or not integer(class,0,255) or key=="?" then return "counts_unknown_or_out_of_bounds" end
    if max~=total-1 then return "count_disagreement" end
    if c.report and c.report~=report then return "counts_changed" end
    c.report=report
    c.ids={}
    if key=="A3F915B9" then
        if max~=3 then return "sparse_layout_uncertain" end
        c.ids={0,6,5}
    else
        for i=0,max-1 do table.insert(c.ids,i) end
    end
    c.next=1
end
local function inspect(s,c,i)
    local v=c.cab
    local warp=read("VEHICLE::IS_SEAT_WARP_ONLY","h,i32->b",v,i)
    local free=read("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",v,i)
    local who=occupant(v,i)
    local occ=if who==empty then "empty" elseif handle(who) then "occupied" else "?"
    local portal="?"
    if warp==false and free==true and occ=="empty" then
        local p=point(read("VEHICLE::_GET_ENTRY_POINT_POSITION","h,h,i32->v3",c.driver,v,i))
        if p then
            local d=(p.x-c.at.x)^2+(p.y-c.at.y)^2
            portal=if d>=0.25 and d<=144 and math.abs(p.z-c.at.z)<=3 then xyz(p) else "implausible"
        end
    end
    local flags=fmt("warp=%s free=%s occupant=%s",tostring(warp),tostring(free),occ)
    emit(s,fmt("seat pass=%d id=%d %s entry=%s",c.pass,i,flags,portal))
    if c.pass==2 and c.flags[i]~=flags then c.changed=true end
    c.flags[i]=flags
    if occ~="empty" or free~=true then c.blocked=true end
    if type(warp)~="boolean" or type(free)~="boolean" or occ=="?" then c.unknown=true end
    if warp==false and free==true and (portal=="?" or portal=="implausible") then c.incomplete=true end
end

-- One bounded scan per off-shift activation. Do not poll for a better result.
local function survey(s,driver,busy)
    local c=s.scan
    if busy then return "preempted" end
    if not handle(driver) or (c.driver and c.driver~=driver) then return "driver_changed_or_missing" end
    local v=read("PED::GET_VEHICLE_PED_IS_USING","h,b->h",driver,false)
    if not handle(v) or (c.cab and c.cab~=v) then return "vehicle_changed_or_missing" end
    if not stationary(v,driver) then return "park_level_as_driver" end
    local model=read("ENTITY::GET_ENTITY_MODEL","h->u64",v)
    if c.model and c.model~=model then return "model_changed" end
    if not candidates[model] then return "model_excluded" end
    if not c.at then
        c.at=pos(v)
        if not c.at then return "position_unknown" end
        c.driver,c.cab,c.model=driver,v,model
        emit(s,fmt("parked model=%s name=%s xyz=%s heading=%s",model,candidates[model],xyz(c.at),heading(v)))
        reference(s,c.at)
        return
    end
    if not c.next then return counts(s,c) end
    local id=c.ids[c.next]
    if id then
        inspect(s,c,id)
        c.next+=1
        return
    end
    local at=pos(v)
    if not at or (at.x-c.at.x)^2+(at.y-c.at.y)^2+(at.z-c.at.z)^2>0.25 then return "position_changed" end
    if c.pass==1 then
        c.pass,c.next,c.resume=2,nil,U.clock+0.25
        return
    end
    return if c.changed then "seat_flags_changed" elseif c.unknown then "unknown_read"
        elseif c.blocked then "occupied_or_reserved" else "stable_flags_only"
end

-- Ticket IDs isolate overlapping paid exits. Only explicit disappearance counts as final.
local function observe(id,n,msg)
    local s=state
    local a=s and s.attempts[id]
    if not a or not integer(n,1,a.pax) then return end
    if msg=="owner detached" then
        a.detached[n]=true
    elseif msg=="tracking exit" then
        a.paid=a.paid or U.clock
        s.paymentTick=U.clock
        a.events[n]="tracking"
    elseif msg=="released to game" then a.events[n]="released"
    elseif msg=="delete requested" then a.events[n]="deleting"
    elseif msg=="gone" then a.events[n]="gone"
    elseif msg=="deletion confirmed" then a.events[n]="deleted"
    elseif msg=="forgotten" or string.find(msg,"lost",1,true) or string.find(msg,"expired",1,true)
        or string.find(msg,"limit",1,true) then a.events[n]="unknown"
    else return end
    a.dirty=true
end
local function summaries(s)
    for id,a in s.attempts do
        if not a.dirty and U.clock<a.due then continue end
        local final,detached=0,0
        for n=1,a.pax do
            if a.events[n]=="gone" or a.events[n]=="deleted" then final+=1 end
            if a.detached[n] then detached+=1 end
        end
        local status=if a.row then a.row.status else "?"
        emit(s,fmt("#%d cleanup final=%d/%d detached=%d state=%s status=%s paid_age=%s",id,final,a.pax,
            detached,table.concat(a.events,","),tostring(status),if a.paid then fmt("%.1f",U.clock-a.paid) else "-"))
        a.dirty=false
        a.due=if a.paid then U.clock+30 elseif a.ended then a.ended+120 else math.huge
        if a.ended and (final==a.pax or U.clock-a.ended>=(if a.paid then 660 else 120)) then
            if final<a.pax then emit(s,fmt("#%d watch_end unconfirmed=%d",id,a.pax-final)) end
            s.attempts[id]=nil
        end
    end
end

local function curb(s,a,j,role,place)
    emit(s,fmt("#%d %s slot=%s cab=%s heading=%s anchor=%s",a.id,role,
        tostring(place and place.slot),xyz(pos(j.cab)),heading(j.cab),xyz(place)))
end
local function snapshot(s,a,j,driver)
    local riders={j.fare,j.first,j.third}
    if j.extras then for i,ped in j.extras do riders[3+i]=ped end end
    local ids=Cabs.indices(j.cab)
    local seen,byPed={},{}
    local ok=handle(driver) and occupant(j.cab,-1)==driver
    for _,index in ids do
        local ped=occupant(j.cab,index)
        if not handle(ped) then continue end
        if byPed[ped] then ok=false end
        byPed[ped]=index
    end
    local map={}
    for n=1,a.pax do
        local ped=riders[n]
        local index=byPed[ped]
        map[n]=if index then tostring(index) else "?"
        if not index or seen[index] or a.assigned[n]~=index or a.riders[n]~=ped
            or read("PED::IS_PED_SITTING_IN_VEHICLE","h,h->b",ped,j.cab)~=true
            or read("PED::IS_PED_IN_VEHICLE","h,h,b,b,b->b",ped,j.cab,false,false,false)~=true then
            ok=false
        end
        if index then seen[index]=true end
    end
    a.samples+=1
    emit(s,fmt("#%d roster sample=%d by_rider=%s exact=%s",a.id,a.samples,table.concat(map,","),tostring(ok)))
    a.nextSample=U.clock+0.25
end

local function ride(s,j,driver)
    local ticket=j and j.ticket
    if not (ticket and ticket.simulated==true and ticket.epoch==s.epoch and j.info and j.info.test==true
        and j.info.rideId=="RydeVans" and integer(j.info.pax,1,16)) then ticket=nil end
    local a=s.current
    if a and (not ticket or a.id~=ticket.id) then
        a.ended,a.dirty=U.clock,true
        a.riders,a.assigned=nil,nil
        s.current=nil
        a=nil
    end
    if not ticket then return end
    if not a then
        if #s.order==16 then
            local old=table.remove(s.order,1)
            if s.attempts[old] then
                emit(s,fmt("#%d observation_evicted",old))
                s.attempts[old]=nil
            end
        end
        local n=j.info.pax
        a={id=ticket.id,pax=n,row=j.record.row,events=table.create(n,"?"),detached={},
            due=math.huge,assigned={},riders={},samples=0,nextSample=0}
        s.current=a
        s.attempts[a.id]=a
        table.insert(s.order,a.id)
        local dest=j.dest or (j.choice and j.choice.result)
        emit(s,fmt("#%d observed pax=%d model=%s from=%s to=%s",a.id,n,
            tostring(read("ENTITY::GET_ENTITY_MODEL","h->u64",j.cab)),tostring(j.pickup.slot),tostring(dest and dest.slot)))
    end
    if not a.arrived and j.record.arrivedAt then
        a.arrived=true
        curb(s,a,j,"pickup",j.pickup)
    end
    local p=j.party
    if p and p.holds then
        if not a.holds then
            a.holds=true
            emit(s,fmt("#%d held=%s",a.id,table.concat(p.holds,",")))
        end
        for n,r in p.members do
            if r.fare and a.riders[n]~=r.fare then
                a.riders[n]=r.fare
                emit(s,fmt("#%d rider=%d wait=%s observed=%s",a.id,n,xyz(r.spot),xyz(pos(r.fare))))
            end
            if r.seat~=nil and r.seat~=a.assigned[n] then
                a.assigned[n]=r.seat
                emit(s,fmt("#%d rider=%d assigned=%d",a.id,n,r.seat))
            end
        end
    end
    if j.phase=="ride" and a.samples<2 and U.clock>=a.nextSample then snapshot(s,a,j,driver) end
    if j.phase=="leave" and not a.drop then
        a.drop=true
        curb(s,a,j,"dropoff",j.dest)
    end
end

function D.reset()
    if not D.active then return end
    if Cleanup.observe then Cleanup.observe(nil) end
    state=nil
    D.active=false
end
function D.unload()
    local s=state
    if not s or s.failed or not Profiles.dev() or s.epoch~=Profiles.epoch then return end
    local pending=0
    for _,a in s.attempts do
        if a.paid then
            for _,event in a.events do
                if event~="gone" and event~="deleted" then pending+=1 end
            end
        end
    end
    U.log(fmt("RV2 s=%s.%d end last_seq=%d queued=%d lost=%d paid_unconfirmed=%d",
        tostring(s.session),run,s.seq,#s.queue,s.lost,pending))
    D.reset()
end
function D.pause()
    if state then state.paused=true end
end
local function step(session,busy,j,dt,driver)
    if not Profiles.dev() or Profiles.value(11)~="Detailed" or not Vans.enabled() then
        D.reset()
        return
    end
    if state and (state.epoch~=Profiles.epoch or state.session~=session) then D.reset() end
    local now=vise.time.clock()
    if not state then
        run+=1
        state={session=session,epoch=Profiles.epoch,queue={},seq=0,lost=0,attempts={},order={},
            scan=if not busy then {pass=1,flags={}} else nil}
        D.active=true
        if Cleanup.observe then Cleanup.observe(observe) end
        emit(state,"start version="..require("rydeme/core/config").version.." epoch="..Profiles.epoch)
    end
    local s=state
    if s.last and now-s.last>=1 then
        emit(s,fmt("gap ticket=%s phase=%s interval_ms=%.1f dt_ms=%.1f pause_seen=%s",
            tostring(s.current and s.current.id),tostring(j and j.phase),1000*(now-s.last),1000*dt,tostring(s.paused==true)))
    end
    s.last,s.paused=now,false
    if s.scan and (busy or not s.scan.resume or U.clock>=s.scan.resume) then
        local result=survey(s,driver,busy)
        if result then
            emit(s,"census_end reason="..result.." access=unverified"..(if s.scan.incomplete then " portal_unknown=1" else ""))
            s.scan=nil
        end
    end
    ride(s,j,driver)
    summaries(s)
    -- The shared settlement already fills the host log budget on some frames.
    if s.paymentTick~=U.clock then drain(s) end
end
function D.tick(session,busy,j,dt,driver)
    if state and state.failed and state.epoch==Profiles.epoch and Vans.enabled() then return end
    local ok=pcall(step,session,busy,j,dt,driver)
    if not ok then
        D.reset()
        state={failed=true,epoch=Profiles.epoch}
        D.active=true
        pcall(U.log,"RV2 observation suspended until filter reset")
    end
end
return D
