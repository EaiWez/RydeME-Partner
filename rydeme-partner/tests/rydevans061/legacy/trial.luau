local P=require("rydeme/vans/plan")
local N=require("rydeme/vans/vehicle")
local A=require("rydeme/vans/actors")
local call=N.call
local T={}
local fmt=string.format
local function phase(c,t,name)
    c.phase=name
    c.since=t
    c.log("phase","name="..name)
end
-- Only the manifest and seat checks are van-specific. The normal pickup
-- manager owns creation, lookup, outfits and dismissal for every passenger.
local function groupStep(c,o,t,pos)
    local Passenger=require("rydeme/passengers/manager")
    local Party=require("rydeme/rides/party")
    local Spot=require("rydeme/locations/spot")
    local origin=P.routes[o.route][1]
    local range=P.distance(pos,origin)
    assert(range<=260 and t-c.started<600,"pickup_abandoned")
    if not c.job then
        c.plan=P.check(o,c.base)
        c.job={cab=c.base.v,pickup=origin,ticket={id=c.id,meters=P.distance(origin,P.routes[o.route][2])},
            info={kind="Group",pax=3,purpose="Airport transfer"},ordinal=1,phase="pickup",tries=0,timer=0}
        c.log("group_spawn",fmt("range=%.1f count=%d",range,o.load))
    end
    local j=c.job
    local dt=t-(c.lastGroup or t)
    c.lastGroup=t
    if not j.fare then
        j.timer+=dt
        if j.phase=="find" then
            Party.prepare(j,pos)
            Passenger.find_spawn(j)
            assert(j.fare or j.phase=="find","lead_unavailable")
        elseif j.timer>=0 then
            if not j.spot or not j.door_done then
                local state=Spot.settle(j,range)
                assert(state~="failed","pickup_spot_unavailable")
                Party.prepare(j,pos)
                if state~="done" then return end
                j.variant="street"
                return
            end
            assert(Passenger.make_fare(j),"lead_refused")
        end
    else
        Party.acquireOnly(j,pos,c.stopped~=nil,dt,Passenger.make_fare,Passenger.find_spawn,o.load)
    end
    local members=if j.party then j.party.members else {j}
    for i,m in members do
        assert(not m.failed,m.failed or "group_failed")
        if not m.fare then break end
        if not c.riders[i] then
            for _,other in c.riders do assert(other.p~=m.fare,"duplicate_rider") end
            local seat=c.plan[i]
            c.riders[i]={id=i,p=m.fare,seat=seat,original=seat,point=m.spot,look={model=m.model},
                ready=true,stage="group",job=m}
            c.waiting=i
            c.log("ready",fmt("r=%d seat=%d provider=group",i,seat))
        end
    end
end
function T.approach(c,o,t,pos)
    if c.waiting~=o.load then groupStep(c,o,t,pos) end
    for _,r in c.riders do
        A.alive(r)
        assert(A.outside(r.p),"early_entry")
    end
end
local function release(r)
    require("rydeme/rides/party").release(r.p,r.job.cab)
    r.done,r.deleted=true,true
end
function T.begin(c,o,t)
    assert(o.bayClear==true,"bay_clearance_required")
    local v=N.vehicle(c.base)
    assert(N.parked(v),"stationary_required")
    N.census(c.base,c.log)
    c.options=table.clone(o)
    c.seats=P.check(o,c.base)
    c.trip=o.mode==1
    c.origin,c.goal=table.unpack(P.routes[o.route])
    c.anchor=N.pos(v)
    if c.trip then assert(P.near(c.anchor,c.origin),"wrong_origin_or_level") end
    c.log("manifest",fmt("model=%s mode=%s seats=%s side=%s schedule=%s reverseExit=%s from=%s to=%s fixture=%d at=%s",
        c.base.model,P.modes[o.mode],table.concat(c.seats,","),P.sides[o.side],P.pacing[o.schedule],tostring(o.reverseExit),
        if c.trip then c.origin.id else "bay",if c.trip then c.goal.id else "bay",o.fixture,N.xyz(c.anchor)))
    if c.job then assert(c.waiting==o.load,"incomplete_group") else c.points=N.staging(c.base,o,#c.seats) end
    c.doorState={}
    c.last=t
    c.nextCommand=t
    c.maxGap=0
    c.boarded=0
    c.walked=0
    c.metres=0
    c.peak=0
    c.overlap=0
    c.receipts=0
    c.active=true
    phase(c,t,"Stage")
end

local function stationary(c,pos)
    assert(N.parked(c.base.v) and P.distance(c.anchor,pos)<0.85 and math.abs(c.anchor.z-pos.z)<1,
        "vehicle_moved")
end
local function observe(c)
    local at={}
    for s=0,c.base.limit-1 do
        local h=N.occupant(c.base.v,s)
        if h then
            assert(not at[h],"duplicate_occupant")
            at[h]=s
            local known=false
            for _,r in c.riders do
                if r.p==h and r.issued and not r.deleted then
                    assert(r.seat==s,"wrong_seat_"..r.id.."_"..s)
                    known=true
                    break
                end
            end
            assert(known,"unexpected_occupant_"..s)
        end
    end
    return at
end
local function exact(r,v,actual)
    return actual==r.seat and A.inside(r.p,v)
        and call("PED::IS_PED_SITTING_IN_VEHICLE","h,h->b",r.p,v)==true
        and call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",r.p,false)==v
end
local function trace(c,r,t,actual)
    local intent=call("PED::GET_SEAT_PED_IS_TRYING_TO_ENTER","h->i32",r.p)
    local at=N.pos(r.p)
    local v=c.base.v
    local state=fmt("intent=%d actual=%s inside=%s sitting=%s free=%s",intent,tostring(actual),
        tostring(A.inside(r.p,v)),tostring(call("PED::IS_PED_SITTING_IN_VEHICLE","h,h->b",r.p,v)),
        tostring(N.free(v,r.seat)))
    if state~=r.trace or t>=r.report then
        c.log("path",fmt("r=%d seat=%d at=%s moved=%.2f dist=%.2f %s",r.id,r.seat,N.xyz(at),
            P.distance(at,r.start),P.distance(at,N.pos(v)),state))
        r.trace=state
        r.report=t+1
    end
end
local function issue(c,r,t)
    local v=c.base.v
    A.alive(r)
    assert(A.outside(r.p) and N.free(v,r.seat) and not N.occupant(v,r.seat),"target_unavailable")
    assert(call("VEHICLE::IS_SEAT_WARP_ONLY","h,i32->b",v,r.seat)==false,"warp_only")
    if r.job and not require("rydeme/passengers/fare").unwait(r.p) then return end
    r.start=N.pos(r.p)
    c.log("enter",fmt("r=%d seat=%d original=%d at=%s entry=%s",r.id,r.seat,r.original,N.xyz(r.start),
        N.portal(r.p,v,r.seat)))
    call("TASK::TASK_ENTER_VEHICLE","h,h,i32,i32,f32,i32->",r.p,v,30000,r.seat,1.0,0)
    r.issued=t
    r.trace=nil
    r.confirm=nil
    c.firstCommand=c.firstCommand or t
end
local function attempt(c,r,t,actual)
    local v=c.base.v
    trace(c,r,t,actual)
    if exact(r,v,actual) then
        r.confirm=r.confirm or t
        if t-r.confirm>=0.2 then
            r.seated=t
            c.log("seated",fmt("r=%d seat=%d original=%d seconds=%.2f %s",r.id,r.seat,r.original,
                t-r.issued,N.counts(v,c.base.model)))
            return
        end
    else
        r.confirm=nil
        if not A.outside(r.p) then
            assert(call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",r.p,false)==v,"entered_other_vehicle")
        end
    end
    if t-r.issued>=31 then
        c.log("timeout","r="..r.id.." seat="..r.seat)
        error("entry_timeout_"..r.seat)
    end
end

-- Recheck previously confirmed seats on every sample, including during later entries
-- and while other occupants are leaving. A missing sample cannot mature into a pass.
local function monitor(c,t,at)
    local aboard,inFlight=0,0
    local v=c.base.v
    for _,r in c.riders do
        if r.ready and not r.deleted then
            A.alive(r)
            if not r.issued then
                assert(A.outside(r.p) and P.distance(N.pos(r.p),r.point)<(if r.job then 15 else 1.5),"staging_drift_"..r.id)
            elseif not r.leave then
                if r.seated then
                    assert(exact(r,v,at[r.p]),"seat_lost_"..r.id)
                else
                    attempt(c,r,t,at[r.p])
                end
                if r.seated then aboard+=1 else inFlight+=1 end
            end
        end
    end
    c.peak=math.max(c.peak,aboard)
    c.boarded=aboard
    return inFlight
end
local function schedule(c,t,inFlight)
    local o=c.options
    if t<c.nextCommand then return end
    for _,r in c.riders do
        if not r.issued then
            if o.schedule==1 and inFlight>0 then break end
            issue(c,r,t)
            inFlight+=1
            c.overlap=math.max(c.overlap,inFlight)
            if o.schedule==2 then c.nextCommand=t+3.75 break end
        end
    end
end
local function leave(c,r,t,actual)
    local v=c.base.v
    if r.deleted then
        assert(t-r.deleteAt<4,"removal_timeout_"..r.id)
        if not r.done and A.remove(r) then c.log("clean","r="..r.id) end
        return
    end
    assert(t-r.leave<32,"exit_timeout_"..r.id)
    local outside=not actual and not A.inside(r.p,v) and A.outside(r.p)
        and call("PED::IS_PED_SITTING_IN_VEHICLE","h,h->b",r.p,v)==false
    if r.out then
        assert(outside,"reentered_"..r.id)
        local pos=N.pos(r.p)
        if P.distance(pos,r.out)>=1.6 and P.distance(pos,c.anchor)>2.7 then
            c.walked+=1
            c.log("clear","r="..r.id.." at="..N.xyz(pos))
            r.deleteAt=t
            if r.job then release(r) else A.remove(r) end
        end
    elseif outside then
        r.outSince=r.outSince or t
        if t-r.outSince>=0.6 then
            r.out=N.pos(r.p)
            c.log("outside",fmt("r=%d seat=%d seconds=%.2f at=%s %s",r.id,r.seat,t-r.leave,N.xyz(r.out),
                N.counts(v,c.base.model)))
            call("TASK::TASK_WANDER_STANDARD","h,f32,i32->",r.p,40000,0)
        end
    else
        r.outSince=nil
        trace(c,r,t,actual)
        if t-r.leave>=15 and not r.retried and actual==r.seat and A.inside(r.p,v) then
            c.log("retry_leave","r="..r.id)
            A.leave(r,v)
            r.retried=true
            c.retried=true
        end
    end
end
local function exits(c,t,at)
    local all=true
    local o=c.options
    local busy=false
    for j=1,#c.riders do
        local r=c.riders[if o.reverseExit then #c.riders-j+1 else j]
        if not r.done then
            if r.leave then
                leave(c,r,t,at[r.p])
            elseif t>=c.nextCommand and not (o.schedule==1 and busy) then
                A.leave(r,c.base.v)
                r.leave=t
                r.start=N.pos(r.p)
                r.trace=nil
                c.log("leave","r="..r.id.." seat="..r.seat)
                if o.schedule==2 then c.nextCommand=t+2.5 end
            end
            if not r.deleted then busy=true end
            if not r.done then all=false end
        end
    end
    if all then
        assert(c.walked==#c.seats,"clearance_missing")
        phase(c,t,"Empty")
    end
end

local function drive(c,t,pos,dt,confirm)
    local v=c.base.v
    local dist=P.distance(pos,c.prev)
    local speed=N.speed(v)
    assert(dist<=2+math.max(speed,c.speed)*dt*1.6 and math.abs(pos.z-c.prev.z)<8,"position_jump")
    if speed>0.75 or c.speed>0.75 then c.metres+=dist end
    c.speed=speed
    c.prev=pos
    c.remaining=P.distance(pos,c.goal)
    c.alt=pos.z-c.goal.z
    if t>=c.nextTrace then
        c.log("drive",fmt("at=%s m=%.1f speed=%.1f remaining=%.1f aboard=%d",
            N.xyz(pos),c.metres,speed,c.remaining,c.boarded))
        c.nextTrace=t+3
    end
    if P.near(pos,c.goal) and N.parked(v) and c.metres>=0.90*P.distance(c.origin,c.goal) and t-c.since>=12 then
        c.arrived=c.arrived or t
    else c.arrived=nil end
    c.canUnload=c.arrived and t-c.arrived>=3
    if confirm==true and c.canUnload then
        c.anchor=pos
        c.verifyIndex=1
        phase(c,t,"Arrival")
    end
end
function T.step(c,t,confirm)
    local dt=t-c.last
    assert(dt>0 and dt<1.5,"sample_gap")
    c.last=t
    c.maxGap=math.max(c.maxGap,dt)
    assert(t-c.started<2400,"run_timeout")
    local v=N.vehicle(c.base)
    local pos=N.pos(v)
    if c.phase~="Drive" then stationary(c,pos) end
    local at=observe(c)
    local flying=monitor(c,t,at)
    if c.phase=="Board" or c.phase=="Exit" or c.phase=="Hold" then N.doors(c,t,c.log) end
    if c.phase=="Stage" then
        local i=#c.riders
        if i==0 or c.riders[i].ready then
            if i==#c.seats then
                phase(c,t,"Board")
                return
            end
            i+=1
            c.riders[i]=A.new(i,c.seats[i],c.options.fixture,c.points[i],t)
        end
        A.prepare(c.riders[i],v,t,c.log)
    elseif c.phase=="Board" then
        if c.boarded==#c.seats then
            c.log("loaded",fmt("n=%d boarding_s=%.2f stage_and_board_s=%.2f overlap=%d",c.boarded,
                t-c.firstCommand,t-c.started,c.overlap))
            c.verifyIndex=1
            phase(c,t,"Hold")
        else schedule(c,t,flying) end
    elseif c.phase=="Hold" or c.phase=="Arrival" then
        local r=c.riders[c.verifyIndex]
        if r then
            if r.job then A.alive(r) else A.verify(r) end
            c.verifyIndex+=1
            return
        end
        if c.phase=="Hold" and t-c.since<5 then return end
        if c.trip and c.phase=="Hold" then
            c.prev=pos
            c.speed=0
            c.nextTrace=t
            phase(c,t,"Drive")
        else
            if c.trip then
                assert(P.near(pos,c.goal) and c.receipts==0,"invalid_arrival")
                c.receipts=1
                c.log("simulated_receipt",fmt("n=%d metres=%.1f at=%s",c.boarded,c.metres,N.xyz(pos)))
            end
            c.nextCommand=t
            c.exitAt=t
            phase(c,t,"Exit")
        end
    elseif c.phase=="Drive" then
        assert(t-c.since<1200,"drive_timeout")
        assert(c.boarded==#c.seats,"incomplete_manifest")
        drive(c,t,pos,dt,confirm)
    elseif c.phase=="Exit" then
        exits(c,t,at)
    elseif c.phase=="Empty" then
        assert(not next(at),"not_empty")
        if t-c.since>=2 then
            N.census(c.base,c.log)
            assert(c.receipts==(if c.trip then 1 else 0),"receipt_count")
            c.log("recheck",fmt("empty=true exit_cleanup_s=%.2f",t-c.exitAt))
            if c.retried then return "FAIL","exit_retry_required" end
            return "PASS",P.modes[c.options.mode]
        end
    end
end
function T.clean(c,t,final)
    if c.job then
        local j=c.job
        local Nav=require("rydeme/locations/nav")
        Nav.drop(j.spot_ask)
        Nav.drop(j.door_ask)
        require("rydeme/locations/spot").release()
        require("rydeme/passengers/pilot").cancel(j)
        local members=if j.party then j.party.members else {j}
        for i,m in members do
            if c.riders[i] and c.riders[i].done then m.fare=nil end
        end
        require("rydeme/rides/party").close(j)
        if j.fare then require("rydeme/rides/party").release(j.fare,j.cab) j.fare=nil end
        c.log("handoff","cleanup=group")
        return 0
    end
    local pending=0
    for _,r in c.riders do
        if not r.done then
            local ok,released=pcall(A.abort,r,c.base,t,final)
            if ok and released then c.log("aborted_clean","r="..r.id)
            else
                pending+=1
                if final then c.log("unresolved","r="..r.id.." stage="..r.stage.." queued="..tostring(r.queued)) end
            end
        end
    end
    return pending
end
return T
