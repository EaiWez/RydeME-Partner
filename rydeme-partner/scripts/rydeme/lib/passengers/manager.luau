--!strict
-- Passenger acquisition, seat tasks and release. The ride owns the job and its deadlines.
-- Street requests use exact tracked handles. Ordinary creation retains its model scan.
local Group = require("rydeme/dispatch/group")
local Pilot = require("rydeme/passengers/pilot")
local H = require("vise_helpers")
local Passers = require("rydeme/passengers/passers")
local Peds = require("rydeme/passengers/peds")
local Cabs = require("rydeme/vehicles/cabs")
local Board = require("rydeme/passengers/boarding")
local Fare = require("rydeme/passengers/fare")
local Cleanup = require("rydeme/passengers/cleanup")
local Walk = require("rydeme/passengers/walk")
local Doors = require("rydeme/locations/doors")
local Nav = require("rydeme/locations/nav")
local Donor = require("rydeme/passengers/donor")
local Journal = require("rydeme/notifications/journal")
local Mind = require("rydeme/passengers/mind")
local Spot = require("rydeme/locations/spot")
local Exit = require("rydeme/passengers/exit")
local U = require("rydeme/core/util")
local Behaviour = require("rydeme/passengers/behaviour")
local Conversation = require("rydeme/passengers/speech")
local Spawn = require("rydeme/passengers/spawn")
local M = {}
type Job = Behaviour.Job
type Point = { x: number, y: number, z: number }
local call, log, handle_buffer = U.call, U.log, U.handle_buffer
local distance, position, speed, exists, model_of = U.distance, U.position, U.speed, U.exists, U.model_of
local PASSENGER_DOORS = Fare.PASSENGER_DOORS
M.SPAWN_RANGE = Group.pickupRange("Solo")
M.RETRY_EVERY = 2
local FIND_LIMIT = 5
local SPAWN_TRIES = 3
local SOURCE_RANGE = 120
-- The rear seat on the fare's own side: sent across, they climb over and leave the door open.
local SEAT_LEFT, SEAT_RIGHT = { 1, 2, 0 }, { 2, 1, 0 }
-- SET_PED_CONFIG_FLAG ids: ePedScriptConfigFlags indices of 1.0.2.1.
local PCF_DISABLE_PANIC_IN_VEHICLE = 69
local PCF_DONT_CLOSE_VEHICLE_DOOR = 546

local function candidate(j: Job, ped: string, born: Point): boolean
    return ped~=j.source and ped~=j.first and ped~=j.third and ped~=j.sibling and not Donor.holds(ped)
        and not Cleanup.owner(ped) and not Cleanup.guard(ped) and Peds.ours(ped,j.model :: string,born)
end

-- nil means ownership became uncertain, so even failed dressing cannot authorize deletion.
local function apply(j: Job, fare: string, born: Point, coll: number): boolean?
    if not candidate(j,fare,born) then return nil end
    local ok, done = call("MISC::_FORCE_APPLY_OUTFIT_AND_OVERRIDES_FROM_COLLECTION_TO_PED",
        "u32,u64,h,u64,u64,u32->b", coll, 0, fare, 0, 0, 0)
    if ok and done==true then return true end
    if not candidate(j,fare,born) then return nil end
    local fallback, applied = call("MISC::_FORCE_APPLY_OUTFIT_FROM_COLLECTION_TO_PED", "u32,u64,h,u32->b", coll, 0, fare, 0)
    return fallback and applied==true
end

local function dress(j: Job, fare: string, born: Point, near: Point): boolean?
    local src,model = j.source,j.model
    if src == nil or not exists(src) or model_of(src) ~= model then
        src = nil
        for _, p in Peds.walkers(near.x, near.y, near.z, M.SPAWN_RANGE) do
            if p ~= fare and model_of(p) == model then
                src = p
                break
            end
        end
    end
    if src == nil then
        log("no ped of model " .. tostring(model) .. " to copy an outfit from")
        return false
    end
    local okr, coll = call("MISC::_REQUEST_OUTFIT_COLLECTION", "->u32")
    if not okr or type(coll)~="number" or bit32.band(coll :: number, 0xFFFF) == 0xFFFF then
        log("no outfit collection")
        return false
    end
    local okc, copied = call("MISC::_COPY_APPEARANCE_OF_PED_TO_OUTFIT_COLLECTION", "h,u32->b", src, coll)
    if not okc or not copied then
        okc, copied = call("MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,u32->b", src, coll)
    end
    local applied = if okc and copied then apply(j,fare,born,coll) else false
    call("MISC::_RELEASE_OUTFIT_COLLECTION", "u32->", coll)
    log(string.format("outfit copied=%s applied=%s", tostring(copied), tostring(applied)))
    return applied
end

-- In the player's relationship group: let go otherwise, fares attack.
local function befriend(ped: string)
    local player = H.player_ped()
    if player == nil then
        return
    end
    local okp, group = call("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", player)
    local okf, was = call("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", ped)
    if not okp then
        return
    end
    call("PED::SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH", "h,u32->", ped, group)
    call("PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", ped, group)
    Mind.remember(ped, if okf then was :: number else nil)
    log(string.format("fare relationship group %08X -> %08X (the player's)", if okf then was :: number else 0,
        group :: number))
end

local function take_fare(j: Job, ped: string, how: string)
    Peds.served(ped,j.model)
    j.fare = ped
    if how~="stand walker" then
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", ped, true, true)
    end
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, true)
    -- A panicking passenger leaves a moving car.
    if how~="stand walker" then
        call("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", ped, PCF_DISABLE_PANIC_IN_VEHICLE, true)
        call("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", ped, PCF_DONT_CLOSE_VEHICLE_DOOR, false)
        call("PED::SET_PED_CAN_PLAY_GESTURE_ANIMS", "h,b,i32->", ped, true, 2)
    end
    Behaviour.choose(j)
    befriend(ped)
    -- A spawned ped without a task hangs a little above the ground until it gets one.
    if how~="stand walker" then call("ENTITY::PLACE_ENTITY_ON_GROUND_PROPERLY", "h,b->b", ped, false) end
    local spot = j.spot
    local how_wait = Behaviour.start(j, ped, how)
    if j.info and j.info.rideId=="RydeVans" then
        j.readyAt=U.clock
        if j.walking then j.walkAt=U.clock end
    end
    j.phase = "wait"
    j.timer = 0
    if not j.dest and not j.ordinal then
        Journal.passenger(j)
    end
    local model = model_of(ped)
    Cleanup.claim(ped,j.cab,model,j.ticket)
    local fp = position(ped)
    log(string.format("fare %s (model %s, %s, %.0f m from the spot), waits: %s", how, tostring(model),
        Peds.describe(ped), if fp ~= nil and spot ~= nil then distance(fp, spot) else -1, how_wait))
end

-- Turned toward the kerb stop: with heading 0 many face a wall.
local function street_heading(j: Job, at: Point): number
    local p = j.pickup
    local from = at
    if distance(at, p) < 1.5 and p.front ~= nil then
        from = p.front :: Point
    end
    local dx, dy = p.x - from.x, p.y - from.y
    if dx * dx + dy * dy < 0.01 then
        return 0
    end
    return math.deg(math.atan2(-dx, dy)) % 360
end

local function prepare_spawn(j: Job): Point
    local spot = j.spot :: Point
    local cab_at = position(j.cab)
    if not j.spawn_decided then
        j.spawn_decided = true
        if (j.variant == "door" or j.variant == "porch") and j.door_at ~= nil then
            if Nav.visible(j.door_at :: Point, 1.5) then
                log("the door is in view: the fare waits at the street instead")
                j.variant = "street"
            else
                j.spawn_at = j.door_at
                j.porch = j.variant == "porch"
            end
        end
    end
    if not j.localLead and not j.ordinal and j.spawn_at == nil and cab_at ~= nil and distance(cab_at, spot) < Spot.SPAWN_GAP then
        j.spawn_at = Spot.away_spawn(spot, cab_at, j.door_at)
    end
    return j.spawn_at or spot
end

-- The invitation owns exactly one request. A late result is disposal-only.
-- Never hand a queued request to the ordinary model/proximity search.
local street:any=nil
-- One cancelled, fully identified actor may wait for deletion independently
-- of the next invitation. Never queue a pending spawn or unverified handle.
local retiredStreet:any=nil
local streetSerial=0
local HAIL_DONOR_RANGE=100
local emptyHandle=string.rep("\0",16)
local function uncertain(t:any,why:string)
    if not t.uncertain then
        log("Street hail suspended / "..why)
        -- The other providers use model/proximity scans. They must not
        -- accidentally bind an unidentified late arrival to a future job.
        if t.model then Pilot.quarantine(t.model) end
        t.uncertain=true
    end
    t.cancelled=true
end

local function streetPoll(t:any)
    if not t.request or t.uncertain then return end
    if not t.terminal then
        local ok,state,ped=pcall(H.create_result,t.request)
        if not ok or state==1 then return end
        if state==2 then
            if type(ped)~="string" or #ped~=16 or ped==emptyHandle then
                uncertain(t,"invalid tracked handle")
            else
                t.ped=ped
            end
        elseif state==3 then
            t.cancelled=true
        else
            uncertain(t,"unknown tracked result "..tostring(state))
            return
        end
        t.terminal=true
    end
    local ok,released=pcall(H.create_release,t.request)
    if ok and released==true then t.request=nil end
end

local function ownsStreetGuard(t:any,ped:string):boolean
    return t.guard~=nil and Cleanup.guard(ped)==t.guard and t.guard.ticket==t.ticket
end

local function streetClaim(t:any):boolean
    local ped=t.ped
    if not ped then return false end
    if not t.claimed then
        if not exists(ped) or not candidate(t,ped,t.spot) then
            uncertain(t,"arrival identity not confirmed")
            return false
        end
        Cleanup.claim(ped,t.cab,t.model,t.ticket)
        t.guard=Cleanup.guard(ped)
        t.claimed=true
    end
    return ownsStreetGuard(t,ped) and Cleanup.matches(ped,t.cab,t.ticket)
        and Cleanup.location(ped,t.cab)=="outside"
end

-- Safe even when the app is closed or the cab has gone offline. An invalid
-- result or uncertain identity blocks new invitations for this world.
local function drainStreet(t:any,unloading:boolean?)
    if unloading and not t.cancelled then
        t.cancelled=true
        Spawn.close(t.lead)
    end
    if not t.cancelled then return end
    if t.window and t.ped then Walk.forget(t.ped) t.window=nil end
    local waiting=U.clock<(t.retryAt or 0)
    if not unloading and waiting then return end
    t.retryAt=U.clock+(if t.deleteDelay or U.clock-t.started>10 then 1 else 0.1)
    streetPoll(t)
    local ped=t.ped
    if ped and not t.uncertain then
        local read,alive=call("ENTITY::DOES_ENTITY_EXIST","h->b",ped)
        if read and alive==false then
            if ownsStreetGuard(t,ped) then Cleanup.handoff(ped,true) end
            t.ped=nil
        elseif t.claimed and not ownsStreetGuard(t,ped) then
            -- No longer our record, even if the host reused the same handle.
            t.ped=nil
        elseif streetClaim(t) then
            if t.visible then
                Fare.release(ped,t.cab,nil,nil,nil,nil,true)
                t.ped=nil
            else
                -- Hidden tracked arrivals never joined the fare controller.
                -- Only the exact, still owned, unoccupied actor may be removed.
                local hidden,shown=call("ENTITY::IS_ENTITY_VISIBLE","h->b",ped)
                -- Unload may poll a pending request immediately, but must not
                -- resend a delete already in flight on the same tick.
                if hidden and shown==false and not (waiting and t.deleteDelay) then
                    -- DELETE_ENTITY is void. Give asynchronous removal time,
                    -- then repeat every ownership and seat check before retry.
                    t.deleteDelay=math.min(8,(t.deleteDelay or 0.5)*2)
                    t.retryAt=U.clock+t.deleteDelay
                    call("ENTITY::DELETE_ENTITY","buf->",handle_buffer(ped))
                    local checked,present=call("ENTITY::DOES_ENTITY_EXIST","h->b",ped)
                    if checked and present==false then
                        if ownsStreetGuard(t,ped) then Cleanup.handoff(ped,true) end
                        t.ped=nil
                    end
                end
            end
        elseif ownsStreetGuard(t,ped) and t.guard.lost then
            -- Mission ownership or identity changed. Drop only our record.
            Cleanup.handoff(ped,false)
            t.ped=nil
            log("Street hail ownership lost / actor left untouched")
        end
    end
    if not t.request and not t.ped and not t.uncertain then
        if t==retiredStreet then retiredStreet=nil elseif t==street then street=nil end
    elseif unloading then
        log("Street hail cleanup unresolved on unload")
    elseif t==street and not retiredStreet and t.deleteDelay and not t.request and t.ped and ownsStreetGuard(t,t.ped) then
        -- Its guard excludes it from future fares even if it becomes visible
        -- or gets into a vehicle before the next disposal attempt.
        retiredStreet,street=t,nil
    end
end

function M.streetDrain(unloading:boolean?)
    if retiredStreet then drainStreet(retiredStreet,unloading) end
    if street then drainStreet(street,unloading) end
end

function M.streetCancel(t:any)
    if not t or t~=street or t.cancelled then return end
    t.cancelled=true
    Spawn.close(t.lead)
    M.streetDrain(false)
end

-- Save replacement invalidates all old-world handles and path requests.
function M.streetForget()
    if street and street.request then log("Street hail pending at world replacement") end
    street,retiredStreet=nil,nil
end

function M.streetStart(cab:string,origin:any):any
    if street or not cab or not origin or not origin.wait or Cleanup.full()
        or type(H.create_ped_tracked)~="function" or type(H.create_result)~="function"
        or type(H.create_release)~="function" then return nil end
    local driver=H.player_ped()
    if not driver or H.current_vehicle(driver)~=cab then return nil end
    streetSerial+=1
    local ticket={id=-streetSerial,street=true}
    local lead={ticket=ticket,ordinal=1,stage=1,placementV2=true,nextAt=U.clock,requests=0}
    street={cab=cab,player=driver,pickup=origin,spot=origin.wait,spotReached=true,ticket=ticket,
        info={rideId="RydeTaxi",purpose="Standard",kind="Solo",taxiSource="Street"},
        lead=lead,started=U.clock}
    return street
end

function M.streetValid(t:any):boolean
    if not t or t~=street or t.cancelled or not t.visible or not t.ped or not t.claimed
        or H.player_ped()~=t.player or H.current_vehicle(t.player)~=t.cab
        or not Cleanup.matches(t.ped,t.cab,t.ticket)
        or Cleanup.location(t.ped,t.cab)~="outside" then return false end
    local fp=position(t.ped)
    if not fp or math.abs(fp.z-t.spot.z)>1.5 then return false end
    if t.window then
        if distance(fp,t.spot)>t.window.range then return false end
    elseif distance(fp,t.spot)>3 then return false end
    local ok,dead=call("PED::IS_PED_DEAD_OR_DYING","h,b->b",t.ped,true)
    local read,visible=call("ENTITY::IS_ENTITY_VISIBLE","h->b",t.ped)
    return ok and dead==false and read and visible==true
end

-- Walk only the reserved, still-owned rider to the nearer front window.
-- Let the driver negotiate from the curb if the route is blocked.
function M.streetWindow(t:any,at:Point):boolean
    if not M.streetValid(t) then return false end
    local fp=position(t.ped)
    if not fp then return false end
    local w=t.window
    if not w then
        local left=Doors.offset(t.cab,-1.55,0.55,0)
        local right=Doors.offset(t.cab,1.55,0.55,0)
        if not left or not right then return true end
        local goal=if distance(fp,left)<distance(fp,right) then left else right
        local gap=distance(fp,goal)
        if gap<0.9 or gap>12 or distance(goal,at)>3 then return true end
        goal.z=t.spot.z
        if not Walk.start(t.ped,goal,0.55,false,1.5,1.35) then return true end
        t.window={last=U.clock,untilAt=U.clock+math.min(6,1.5+gap/1.3),range=distance(t.spot,goal)+3}
        return false
    end
    local state=Walk.tick(t.ped,math.max(0,U.clock-w.last),0.35)
    w.last=U.clock
    if state=="walking" and U.clock<w.untilAt then return false end
    Walk.forget(t.ped)
    t.spot=position(t.ped) or fp
    t.window=nil
    call("TASK::TASK_TURN_PED_TO_FACE_ENTITY","h,h,i32,f32,f32,f32->",t.ped,t.cab,60000,-1.0,-1.0,-1.0)
    return true
end

local function approach(t:any,q:Point):number
    local dx,dy=t.at.x-q.x,t.at.y-q.y
    return if dx*dx+dy*dy>=0.01 then math.deg(math.atan2(-dx,dy))%360 else street_heading(t,q)
end

local function submitStreet(t:any,model:string):boolean
    local q=t.spot
    t.model,t.submitted=model,U.clock
    local ok,id=pcall(H.create_ped_tracked,model,q.x,q.y,q.z,approach(t,q))
    if not ok or type(id)~="number" or not (id>0 and id<=0xFFFFFFFF and id%1==0) then
        uncertain(t,"submission not confirmed")
        return false
    end
    t.request=id
    return true
end

function M.streetTick(t:any,at:Point?):(string,string?)
    if not t or t~=street or t.cancelled then return "blocked",nil end
    if t.visible then
        if M.streetValid(t) then return "ready",t.ped end
        M.streetCancel(t)
        return "blocked",nil
    end
    if not at or distance(at,t.pickup)>150 or math.abs(at.z-t.pickup.z)>=2 or U.clock-t.started>6
        or H.player_ped()~=t.player or H.current_vehicle(t.player)~=t.cab then
        M.streetCancel(t)
        return "blocked",nil
    end
    t.at=at
    if not t.submitted then
        local state=Spawn.lead(t,t.lead,at)
        if state=="busy" then return "busy",nil end
        if state~="done" then M.streetCancel(t) return "blocked",nil end
        Spawn.close(t.lead)
        local q=t.spot
        if t.checkPlacement(q) then M.streetCancel(t) return "blocked",nil end
        -- Donors supply appearance only. The tracked spawn is always ours.
        local source=Peds.passer_by(q.x,q.y,q.z,HAIL_DONOR_RANGE,nil,nil,t.info)
        if not source then
            local held=Donor.get()
            local near=if held then position(held) else nil
            if near and distance(near,q)<=HAIL_DONOR_RANGE then source=held end
        end
        local model=if source and exists(source) then model_of(source) else nil
        if not model or Pilot.blocked(model) or Cleanup.guard(source) or Cleanup.owner(source) then
            log("Street hail / No eligible donor within 100 m")
            M.streetCancel(t)
            return "blocked",nil
        end
        t.source=source
        if not submitStreet(t,model) then return "blocked",nil end
        return "busy",nil
    end
    streetPoll(t)
    if t.cancelled then M.streetDrain(false) return "blocked",nil end
    if t.request or not t.ped then return "busy",nil end
    local ped=t.ped
    local ok,human=call("PED::IS_PED_HUMAN","h->b",ped)
    local read,dead=call("PED::IS_PED_DEAD_OR_DYING","h,b->b",ped,true)
    if not ok or human~=true or not read or dead~=false or not candidate(t,ped,t.spot)
        or not dress(t,ped,t.spot,t.spot) or not streetClaim(t) then
        M.streetCancel(t)
        return "blocked",nil
    end
    call("ENTITY::PLACE_ENTITY_ON_GROUND_PROPERLY","h,b->b",ped,false)
    call("ENTITY::RESET_ENTITY_ALPHA","h->",ped)
    if not call("ENTITY::SET_ENTITY_VISIBLE","h,b->",ped,true) then M.streetCancel(t) return "blocked",nil end
    t.visible=true
    if not M.streetValid(t) then M.streetCancel(t) return "blocked",nil end
    return "ready",ped
end

function M.streetAdopt(t:any,j:any):boolean
    if not j or j.fare or not j.info or j.info.taxiSource~="Street" or not j.ticket
        or not M.streetValid(t) or j.cab~=t.cab or j.pickup~=t.pickup
        or not Cleanup.adoptStreet(t.ped,j.cab,t.ticket,j.ticket) then return false end
    street=nil
    j.spot,j.spotReached,j.spotWalk=t.spot,t.spotReached,t.spotWalk
    j.localLead,j.spawn_decided,j.spawnPrepared,j.door_done=true,true,true,true
    j.model,j.variant,j.groupQueuedAt=t.model,"street",t.submitted
    j.noticed,j.hailed=true,true
    take_fare(j,t.ped,"street")
    t.ped=nil
    return true
end

function M.make_fare(j: Job): boolean
    -- Street's first passenger must be the one who hailed the cab. Only
    -- companions may enter the normal creation pipeline on that booking.
    if j.info and j.info.taxiSource=="Street" and not j.ordinal then return false end
    if street and street.submitted and j.spot and distance(street.spot,j.spot)<12 then return false end
    if Cleanup.full() then log("Passenger exits pending / acquisition deferred") return false end
    local donor=j.appearanceDonor
    if j.appearanceFailed then return false end
    -- Try each seat independently, before the donor-copy and wardrobe fallbacks.
    local streetParty=j.info~=nil and j.info.taxiSource=="Street"
    local stand=not donor and j.info~=nil and j.info.taxiSource=="Stand"
    local localSource,localRank=nil,nil
    if stand then
        local q=j.spot :: Point
        local walker,model=Peds.standWalker(q,j.info,j.excludeModel,j.otherModel)
        if walker and model and not Donor.holds(walker) and Peds.ordinary(walker)
            and call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",walker,true,false) then
            local ok,owned=call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",walker)
            if ok and owned==true and model_of(walker)==model then
                Cleanup.claim(walker,j.cab,model,j.ticket)
                local guard=Cleanup.guard(walker)
                if guard and guard.ticket==j.ticket then
                    guard.ambient=true
                    j.model=model
                    take_fare(j,walker,"stand walker")
                    return true
                end
            end
        end
        log("Taxi stand / No eligible walker, using passenger fallback")
        localSource,localRank=Peds.passer_by(q.x,q.y,q.z,30,nil,j.excludeModel,j.info,j.otherModel)
        local m=if localSource then model_of(localSource) else nil
        if not m or Pilot.blocked(m) or Cleanup.guard(localSource) or Cleanup.owner(localSource)
            or j.tries>=SPAWN_TRIES then localSource=nil end
    end
    if not streetParty and not localSource and not donor and Pilot.begin(j, prepare_spawn, street_heading,j.info~=nil and j.info.kind~=nil) then return true end
    -- Only allow a direct or related local match after verified recovery fails.
    if not streetParty and not localSource and (stand or (not donor and Pilot.strict())) then
        log("Strict passenger unavailable / "..tostring(j.info.purpose))
        return false
    end
    local began=vise.time.clock()
    local spot = j.spot :: Point
    local source,rank = localSource,localRank
    if not stand then
        source,rank = Peds.passer_by(spot.x, spot.y, spot.z, SOURCE_RANGE,nil,j.excludeModel,j.info,j.otherModel)
        if not source or (rank and rank>1) then
            local ped = H.player_ped()
            local here = if ped ~= nil then position(ped) else nil
            if here ~= nil and distance(here,spot)>5 then
                local nearby,otherRank = Peds.passer_by(here.x, here.y, here.z, SOURCE_RANGE,nil,j.excludeModel,j.info,j.otherModel)
                if nearby and (not source or otherRank<rank) then source,rank=nearby,otherRank end
            end
        end
        if not source or (rank and rank>1) then
            local held,heldRank=Donor.get(j.excludeModel,j.otherModel,j.info)
            if held and (not source or heldRank<rank) then
                source,rank=held,heldRank
                log("outfit from the donor held on the way")
            end
        end
    end
    if donor then
        if not source or not rank or rank>=3 or Cleanup.guard(source) or Cleanup.owner(source) then return false end

    elseif not source and j.ordinal and exists(j.first) then source=j.first end
    local model = if source ~= nil then model_of(source) else nil
    if source ~= nil and model ~= nil and not Pilot.blocked(model) and j.tries < SPAWN_TRIES then
        j.source = source
        local born = prepare_spawn(j)
        -- The donor supplies appearance only. Validate the actual creation
        -- point, including on recovery after an earlier queued request.
        if j.checkPlacement and j.checkPlacement(born) then return false end
        local before: { [string]: boolean } = {}
        local initial=Peds.of_model(born.x,born.y,born.z,8,model)
        if not initial then return false end
        for _, p in initial do
            before[p] = true
        end
        j.before = before
        local heading=street_heading(j,born)
        local submitted=vise.time.clock()
        local okc, queued = call("VISE::_CREATE_PED", "u64,v3,f32->i32", model, born.x, born.y, born.z,heading)
        local returned=vise.time.clock()
        if U.perf then
            U.perf("donor_prep",began,submitted)
            U.perf("donor_create",submitted,returned)
        end
        log(string.format("spawn #%d %s rider=%d attempt=%d prep=%.2fms create_ped=%.2fms queued=%s",
            j.ticket.id, (j.info and j.info.kind) or "Solo", j.ordinal or (if j.third then 3 elseif j.first then 2 else 1), j.tries+1,
            (submitted-began)*1000, (returned-submitted)*1000, tostring(queued)))
        if okc and queued == 1 then
            log(string.format("passenger selection #%d purpose=%s style=%s match=%s",j.ticket.id,
                (j.info and j.info.purpose) or "Standard",Passers[model] or "unknown",
                if not rank then "unknown" elseif rank<2 then "direct" elseif rank<3 then "related" elseif rank<4 then "generic" else "reuse"))
            if donor and j.info.kind=="Group" then j.groupQueuedAt=U.clock end
            j.spawnQueuedAt = returned
            j.model = model
            j.phase = "find"
            j.nextLookup,j.spawnChecks,j.firstCheckMs=nil,0,nil
            j.timer = 0
            j.tries += 1
            log(string.format("fare asked for at %.1f %.1f %.1f, model %s (try %d)", born.x, born.y, born.z, model,
                j.tries))
            return true
        end
        if not okc or queued~=0 then Pilot.quarantine(model) end
        log("spawn refused, model " .. model)
    end
    if not j.nobody_said then
        j.nobody_said = true
        log(if source == nil then string.format("no fare yet: nobody within %d m of the spot or the player", SOURCE_RANGE)
            else string.format("no fare yet: %d spawns failed", j.tries))
    end
    j.tries = 0
    return false
end

local function unresolved(j: Job)
    Pilot.quarantine(j.model)
    j.before,j.phase,j.timer=nil,"pickup",-M.RETRY_EVERY
end

local function find(j: Job): boolean?
    local handled, rider, fallback = Pilot.poll(j)
    if handled then
        if j.appearanceDonor then
            if not M.make_fare(j) then j.phase="pickup" end
            return nil
        end
        if rider then take_fare(j,rider,"spawned") end
        return fallback
    end
    if j.phase == "find" then
        -- A queued Pool rider can miss the first frame. Allow one extra
        -- check on the following tick, then resume the 100 ms backoff.
        if U.clock<(j.nextLookup or 0) then return nil end
        local checks=(j.spawnChecks or 0)+1
        j.spawnChecks=checks
        j.nextLookup=if checks==1 and j.info and j.info.kind=="Shared" then U.clock else U.clock+0.1
        local lookup=vise.time.clock()
        if checks==1 then j.firstCheckMs=(lookup-(j.spawnQueuedAt or lookup))*1000 end
        local spot = j.spot :: Point
        local born = j.spawn_at or spot
        local ped_found: string? = nil
        if j.timer>FIND_LIMIT then unresolved(j) return nil end
        local arrivals=Peds.of_model(born.x,born.y,born.z,8,j.model :: string)
        if not arrivals then unresolved(j) return nil end
        for _, p in arrivals do
            if (j.before :: { [string]: boolean })[p] then continue end
            if ped_found then unresolved(j) return nil end
            ped_found=p
        end
        if ped_found ~= nil then
            if not candidate(j,ped_found,born) then unresolved(j) return nil end
            local found=vise.time.clock()
            log("spawn found: " .. Peds.describe(ped_found))
            local beforeDress=vise.time.clock()
            local dressed=dress(j,ped_found,born,spot)
            local afterDress=vise.time.clock()
            if U.perf then
                U.perf("donor_lookup",lookup,found)
                U.perf("donor_dress",beforeDress,afterDress)
            end
            -- The gap includes intervening frames. Only lookup and outfit
            -- are synchronous samples, separate from the submission above.
            log(string.format("spawn ready #%d rider=%d gap=%.2fms lookup=%.2fms outfit=%.2fms dressed=%s checks=%d first_check=%.2fms",
                j.ticket.id, j.ordinal or (if j.third then 3 elseif j.first then 2 else 1), (lookup-(j.spawnQueuedAt or lookup))*1000,
                (found-lookup)*1000, (afterDress-beforeDress)*1000, tostring(dressed),checks,j.firstCheckMs or 0))
            if dressed==nil or not candidate(j,ped_found,born) then unresolved(j) return nil end
            j.before=nil
            if dressed then
                call("ENTITY::RESET_ENTITY_ALPHA", "h->", ped_found)
                call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", ped_found, true)
                Donor.release(j.source)
                take_fare(j, ped_found :: string, "spawned")
                return nil
            end
            if not call("ENTITY::DELETE_ENTITY", "buf->", handle_buffer(ped_found :: string)) then
                Pilot.quarantine(j.model)
            end
            j.phase = "pickup"
            j.timer = -M.RETRY_EVERY
            return nil
        end
    end
    return nil
end

function M.find_spawn(j: Job): boolean?
    local fallback=find(j)
    if j.appearanceDonor and (j.fare or j.phase~="find") then
        j.appearanceDonor,j.recovering=nil,nil
        j.appearanceFailed=not j.fare
        log(string.format("recovery #%d rider=%d donor %s",j.ticket.id,j.ordinal or 1,
            if j.fare then "success" else "exhausted"))
    end
    if j.fare and j.recoveryAt and j.record and j.record.arrivedAt then
        j.recoverySeconds=math.max(0,U.clock-math.max(j.recoveryAt,j.record.arrivedAt))
    end
    return fallback
end

-- Right of the forward vector: seat 2.
function M.rear_seats(cab: string, fare: string, strict: boolean?): ({ number }, string)
    local side = Board.side_of(cab, fare)
    return Cabs.free_seats(cab, if side == "left" then SEAT_LEFT else SEAT_RIGHT,strict), side or "unknown side"
end

local ROUND_RANGE, ROUND_TRIES = 8, 2

function M.walk_round(j: Job, fare: string, cab: string, seat: number, side: string): boolean
    local at, fp = position(cab), position(fare)
    j.seat = seat
    if (j.round or 0) > ROUND_TRIES then
        return false
    end
    if at ~= nil and fp ~= nil and distance(at, fp) > ROUND_RANGE then
        local near = Board.near(cab, fare)
        if near ~= nil and Walk.start(fare, near :: Point, 0.5) then
            j.approach = true
            log(string.format("fare walks up to the cab first, %.0f m, then to seat %d", distance(at, fp), seat))
            return true
        end
    end
    if Board.around(fare, cab, side, seat) then
        j.around = seat
        log(string.format("fare walks around the cab to seat %d", seat))
        return true
    end
    j.round = (j.round or 0) + 1
    local door = Board.beside(cab, side, seat)
    if (j.round :: number) <= ROUND_TRIES and door ~= nil and Walk.start(fare, door :: Point, 0.3) then
        j.approach = true
        log(string.format("no end of the cab is free: the game's own walk to its %s side", side))
        return true
    end
    return false
end

function M.enter(j: Job, fare: string, cab: string, seat: number?)
    local seats = j.seats :: { number }
    if seat==nil and #seats==0 then j.no_way=true return end
    seat = seat or table.remove(seats, 1)
    local s = seat :: number
    j.around = nil
    j.closest = math.huge
    j.stuck = 0
    j.beside = 0
    j.on_seat = 0
    j.timer = 0
    -- A bike has no doors: the fare mounts from their own side.
    if not Group.available(cab,s,j.firstSeat) or not Pilot.reserve(fare,cab,s) then
        j.no_way=true
        log("reserved seat became unavailable")
        return
    end
    local bike = Cabs.is_bike(cab)
    if bike and s==0 and not j.ticket.pair then
        local v=Cabs.inspect(cab)
        j.pillion=if v.pillion and v.free==1 then v.model else nil
        if v.reason or v.free<1 then
            j.no_way=true
            log("[RydeBike D2] seat lost before mount")
            return
        end
        log("[RydeBike D2] normal mount seat=0 model="..tostring(v.model))
    end
    local wants = if bike then nil else Cabs.side_of_seat(cab, s)
    local side, clear = Board.side_of(cab, fare)
    if wants ~= nil and side ~= nil and (side ~= wants or not clear) then
        if not M.walk_round(j, fare, cab, s, wants :: string) then
            j.no_way = true
            log(string.format("no way to the cab's %s side for seat %d: waits for it to move", wants :: string, s))
        end
        return
    end
    j.side = side
    j.seat = seat
    if not j.phone_kept then
        Fare.unwait(fare)
    end
    call("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", fare, cab, 30000, seat, 1.0, 0)
    Cabs.entering(cab, s)
    log(string.format("enter task, seat %d (%d more to try)", s, #seats))
end

function M.fare_state(fare: string, cab: string): string
    local function b(name: string, sig: string, ...: any): string
        local ok, v = call(name, sig, ...)
        return if ok then tostring(v) else "?"
    end
    local seats, doors = {}, {}
    for _,s in Cabs.indices(cab) do
        local okp, who = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", cab, s)
        if okp and who == fare then
            table.insert(seats, tostring(s))
        end
    end
    for _, d in PASSENGER_DOORS do
        local okd, r = call("VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO", "h,i32->f32", cab, d)
        table.insert(doors, if okd and type(r) == "number" then string.format("%.2f", r) else "?")
    end
    local at, fp = position(cab), position(fare)
    local okh, heading = call("ENTITY::GET_ENTITY_HEADING", "h->f32", cab)
    return string.format("pulled=%s ragdoll=%s jumping_out=%s fleeing=%s in_car=%s in_any=%s seat=%s doors=%s water=%s "
        .. "cab_speed=%.1f cab=%.1f,%.1f,%.1f heading=%.2f fare=%.1f,%.1f,%.1f",
        b("PED::IS_PED_BEING_JACKED", "h->b", fare), b("PED::IS_PED_RAGDOLL", "h->b", fare),
        b("PED::IS_PED_JUMPING_OUT_OF_VEHICLE", "h->b", fare),
        b("PED::IS_PED_FLEEING", "h->b", fare), b("PED::IS_PED_IN_VEHICLE", "h,h,b,b,b->b", fare, cab, false, false, false),
        b("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", fare, false, false, false),
        if #seats > 0 then table.concat(seats, ",") else "none", table.concat(doors, "/"),
        b("ENTITY::IS_ENTITY_IN_WATER", "h->b", cab), speed(cab), if at then at.x else 0, if at then at.y else 0,
        if at then at.z else 0, if okh and type(heading) == "number" then heading else -1, if fp then fp.x else 0,
        if fp then fp.y else 0, if fp then fp.z else 0)
end

-- Garage doors give every passenger of the player's car this task (53): a riding fare cancels it.
local TASK_LEAVE_ANY_VEHICLE = 53
function M.keep_seated(fare: string)
    local ok, st = call("TASK::GET_SCRIPT_TASK_STATUS", "h,i32->i32", fare, TASK_LEAVE_ANY_VEHICLE)
    if ok and (st == 0 or st == 1) then
        call("TASK::CLEAR_PED_TASKS", "h,b->", fare, false)
        log(string.format("fare told to leave the cab by the game (task status %d): cancelled", st))
    end
end

function M.release(j: Job, failed: boolean?, fled: boolean?, dragged: boolean?, angry: boolean?, own: boolean?)
    Pilot.cancel(j)
    -- First rider stays owned by this job until the shared exit or any interruption.
    local function releaseCompanion(first: string)
        if Pilot.dismiss(first,j) then return end
        Board.forget(first)
        Walk.forget(first)
        Exit.forget(first)
        if Cleanup.guard(first) or exists(first) then
            Fare.release(first,if exists(j.cab) then j.cab else nil,j.door_after,j.yard_after,j.home_after,j.no_way_after,j.phase~="leave")
        else
            Fare.lost(first)
        end
    end
    if j.first then releaseCompanion(j.first) j.first=nil end
    if j.third then releaseCompanion(j.third) j.third=nil end
    if j.extras then
        for _,ped in j.extras do releaseCompanion(ped) end
        j.extras=nil
    end
    if j.fare and Pilot.dismiss(j.fare,j) then return end
    if failed and not fled and j.fare ~= nil and Cleanup.matches(j.fare,j.cab,j.ticket) then
        Conversation.cancel(j.fare, angry)
    end
    if j.fare ~= nil then
        Board.forget(j.fare :: string)
        Walk.forget(j.fare :: string)
        Exit.forget(j.fare :: string)
        if dragged then
            Fare.dragged(j.fare :: string, j.cab)
        elseif own then
            Fare.own(j.fare :: string)
        elseif fled then
            Fare.flee(j.fare :: string)
        else
            -- The last argument: not at the stop, the ride broke off on the way.
            Fare.release(j.fare :: string, j.cab, j.door_after, j.yard_after, j.home_after, j.no_way_after, j.phase ~= "leave")
        end
    end
end

return M
