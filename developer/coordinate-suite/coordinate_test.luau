-- Direct previews never dispatch. Saved test offers enter the shared ride
-- lifecycle through a separate, one-shot Developer gate.
local Booking=require("coordinate_booking")
local Locations=require("coordinate_locations")
local startBooking
local H = require("vise_helpers")
local U = require("rydeme/core/util")
local Nav = require("rydeme/locations/nav")
local Spot = require("rydeme/locations/spot")
local Clear = require("rydeme/passengers/clear")
local Pick = require("rydeme/locations/pick")
local Cabs = require("rydeme/vehicles/cabs")
local Party = require("rydeme/rides/party")
local Manager = require("rydeme/passengers/manager")
local Pilot = require("rydeme/passengers/pilot")
local Cleanup = require("rydeme/passengers/cleanup")
local Fare = require("rydeme/passengers/fare")
local Profiles = require("rydeme/career/profiles")
local Stats = require("rydeme/storage/stats")
local Test = {}
local job, result, gate
local serial = 0

local function stop(reason, forget)
    local j = job
    if not j then return end
    job = nil
    result.active = false
    result.reason = reason
    if result.walk == "pending" then result.walk = "incomplete" end
    if result.spawn == "running" then result.spawn = "incomplete" end
    if result.board == "running" then result.board = "incomplete" end
    -- The host forgets the entire old world on a load. Never address its handles.
    if forget or j.ticket.generation ~= Stats.generation() then return end
    Nav.drop(j.spot_ask)
    Clear.release(j.spotOwner)
    Pilot.cancel(j)
    for _, r in j.party.members do
        local ped = r.fare
        local owner = ped and (Cleanup.owner(ped) or Cleanup.guard(ped))
        if owner and owner.ticket == j.ticket and owner.cab == j.cab then
            if not Pilot.dismiss(ped) then
                if Cleanup.matches(ped,j.cab,j.ticket) then Party.release(ped,j.cab)
                else Fare.release(ped,j.cab) end
            end
        end
        -- Party.close still owns preview, navigation and pending spawn requests.
        r.fare = nil
    end
    Party.close(j)
end

local function driver()
    local player = H.player_ped()
    local car = player and H.current_vehicle(player)
    if car and U.exists(car) and U.speed(car) < 0.5 then
        local ok, who = U.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,-1)
        if ok and who == player then return car, player end
    end
end

local function blocked()
    if not vise.native.available() or not gate() then return "Sign out and end active work" end
    if not Profiles.dev() then return "Select the Developer driver" end
    if vise.gameui.mission_flag() ~= false then return "Mission or status unavailable" end
end

local function point(p)
    return type(p) == "table" and type(p.x) == "number" and math.abs(p.x)<100000
        and type(p.y) == "number" and math.abs(p.y)<100000
        and type(p.z) == "number" and math.abs(p.z)<100000
end

local function start(data)
    local why = blocked()
    if why then return why end
    local cab, player = driver()
    if not cab then return "Park in the driver seat" end
    local stopAt, wait, n = data.stop, data.wait, data.count
    if not point(stopAt) or not point(wait) or type(n)~="number" or n%1~=0 or n<1 or n>5 then
        return "Invalid survey"
    end
    if type(wait.groundZ)=="number" and math.abs(wait.groundZ-wait.z)<=1.6 then
        wait=table.clone(wait)
        wait.z=wait.groundZ
    end
    local at = U.position(cab)
    if not at or U.distance(stopAt,at)>3 or math.abs(at.z-stopAt.z)>1.5 then return "Return to the stop" end
    if U.distance(stopAt,wait)>10 or math.abs(wait.z-stopAt.z)>2 then return "Use a wait point within 10 m on this level" end
    if Cabs.refreshLayout then Cabs.refreshLayout(cab) end
    local v = Cabs.inspect(cab)
    if n>3 and not (v.van or v.shuttle) then return "Use a Shuttle with RydeVans only on" end
    if v.reason or v.bike or v.free<n then return "Check vehicle and free seats" end
    local order = if n<=3 then {2,1,0} elseif Cabs.vanOrder then Cabs.vanOrder(n) elseif n==5 then {4,3,2,1,0} else {3,2,1,0}
    local holds = Cabs.free_seats(cab,order,true)
    if #holds<n then return "Not enough accessible seats" end
    while #holds>n do table.remove(holds) end
    serial += 1
    local ticket = {id=-serial,generation=Stats.generation()}
    local info = {kind="Group",rideId="RydeVans",test=true,pax=n,purpose=data.purpose or "Standard"}
    -- Seed the same reserved-seat path for smaller groups and a single rider.
    -- A destination suppresses the manager's normal pickup journal message.
    local function member(i)
        return {cab=cab,ticket=ticket,info=info,pickup=stopAt,ordinal=i,
            placementV2=true,phase="pickup",timer=0,tries=0,waited=0,requests=0,
            spawn_decided=true,nextAt=U.clock+0.05,stage=1}
    end
    local j,p = member(nil),member(2)
    j.dest,j.variant,j.door_done = stopAt,"street",true
    j.party,j.player,j.epoch = p,player,Profiles.epoch
    p.holds,p.lead,p.members = holds,member(1),if n==1 then {j} else {j,p}
    j.record = {arrived=true,arrivedAt=U.clock}
    j.spot_cand,j.spotOwner = wait,"coordinate survey"
    j.deadline,j.pulse = U.clock+10,U.clock
    job = j
    result = {active=true,spawn="running",board="untested",spawned=0,seated=0,walk="pending"}
end

local function advance(dt)
    local j = job
    if j.ticket.generation ~= Stats.generation() then return stop("World changed",true) end
    local why = blocked()
    if why or Profiles.epoch~=j.epoch then return stop(why or "Driver changed") end
    if U.clock-j.pulse>3 then return stop("Suite disconnected") end
    if U.clock>j.deadline then return stop("Test timed out") end
    local car,player = driver()
    local at = car and U.position(car)
    if car~=j.cab or player~=j.player or not at or U.distance(j.pickup,at)>3 or math.abs(j.pickup.z-at.z)>1.5 then
        return stop("Stay parked at the stop")
    end
    local waiting=result.spawn=="passed" and result.board~="running"
    if waiting and U.clock<(j.nextCheck or 0) then return end
    j.nextCheck=U.clock+0.2
    if not Pilot.watch(j) then return stop("Passenger identity lost") end
    local p = j.party
    for _,r in p.members do
        if r.fare and (not Cleanup.matches(r.fare,car,j.ticket) or not Pilot.safe(r.fare)) then
            return stop("Passenger ownership lost")
        end
    end
    if waiting then return end
    if not p.allReady then Nav.priorityPickup() end
    if not j.spot then
        -- Use the Group path check, including its endpoint and obstruction limits.
        local state=Spot.settle(j,U.distance(j.pickup,at),true)
        if state=="busy" then return end
        if state~="done" or not j.spotReached then
            result.walk="failed"
            return stop("No local walk to waiting point")
        end
        result.walk="passed"
        j.deadline=U.clock+35*j.info.pax
    end
    j.timer+=dt
    if j.phase=="pickup" then
        if j.timer<0 then return end
        local state=Party.plan(j,at)
        if state=="blocked" or j.appearanceFailed then return stop("Placement or appearance failed") end
        if state~="done" then return end
        if not Manager.make_fare(j) then return stop("Passenger unavailable") end
        return
    elseif j.phase=="find" then
        Party.prepare(j,at)
        Manager.find_spawn(j)
        if j.appearanceFailed or j.placementFailure then return stop("Passenger recovery failed") end
        return
    end
    -- Keep boarding closed until the explicit test. Charge the placement
    -- clock while stopped even when Party sees the driver as unavailable.
    local board=result.board=="running"
    local last=p.members[#p.members]
    if not board and not last.fare and last.phase~="find" then last.waited+=dt end
    local state=Party.tick(j,at,board,dt,Manager.make_fare,Manager.find_spawn,Manager.keep_seated)
    local spawned,seated=0,0
    for _,r in p.members do
        if r.fare then spawned+=1 end
        if r.confirmed~=nil then seated+=1 end
    end
    Booking.observe(result,j,state)
    result.spawned,result.seated=spawned,seated
    if state=="lost" or state=="blocked" or p.failed or p.issue or p.appearanceFailed then
        return stop(p.failed or p.issue or "Passenger test "..tostring(state))
    end
    if spawned==j.info.pax and result.spawn~="passed" then
        result.spawn="passed"
        result.lead={x=j.spot.x,y=j.spot.y,z=j.spot.z}
        j.deadline=U.clock+120
    end
    if state=="ready" and seated==j.info.pax then result.board="passed" end
end

local function bookingBlock()
    local why=blocked()
    if why then return why end
    if job or Cleanup.hasOwners() or Fare.on_foot()>0 then return "Wait for passengers to clear" end
    if not startBooking or U.paused() then return "Booking unavailable" end
end

-- Only inspect on an explicit checklist request, never during HUD polling.
local function readiness()
    if not Profiles.dev() then return {developer=false,active=false} end
    local why=bookingBlock()
    if Booking.busy() then why="Finish current booking" end
    local cab=if not why then driver() else nil
    local enabled=require("rydeme/vans/control").enabled()
    local v=if cab and enabled then Cabs.inspect(cab) else nil
    return {developer=true,active=Booking.busy(),idle=not why,filter=enabled,
        shuttle=v~=nil and v.van~=nil and not v.reason and (v.free or 0)>=5,
        reason=why or "Road route checked on request"}
end

function Test.tick(dt)
    Locations.tick()
    if Booking.pending() then Booking.tick(startBooking,driver(),bookingBlock()) end
    if not job then return end
    local ok,err=pcall(advance,dt)
    if not ok then
        U.log("Survey error "..tostring(err))
        stop("Test error - see vise.log")
    end
end

function Test.install(available,launch)
    gate,startBooking=available,launch
    vise.exports.provide("rydeme.coordinates.v1",function(command,data)
        if command=="locations" then return Locations.page(data)
        elseif command=="location" then return Locations.get(data and data.key)
        elseif command=="bookingReadiness" then return readiness()
        elseif command=="bookingStatus" then return Booking.status()
        elseif command=="booking" then return Booking.request(data,driver(),bookingBlock())
        elseif command=="travelGate" then
            if Booking.busy() then return nil,"Booking active" end
            local why=blocked()
            if why then return nil,why end
            if job or Cleanup.hasOwners() or Fare.on_foot()>0 then return nil,"Wait for passengers to clear" end
            local generation=Stats.generation()
            if not generation or U.paused() then return nil,"World unavailable" end
            return string.format("%s/%s/%s",Pick.session,generation,Profiles.epoch)
        elseif command=="road" then
            if not point(data) then return nil end
            return Pick.road_node(data)
        elseif command=="spawn" and not job then
            local reason=if Booking.busy() then "Booking active" else start(data)
            if reason then return {active=false,spawn="blocked",board="untested",reason=reason} end
        elseif command=="clear" then
            stop("Cleared")
        elseif command=="board" and job and result.board=="untested" then
            local reason=blocked()
            if reason then stop(reason) else result.board="running" end
        end
        if job then job.pulse=U.clock end
        return result
    end)
end

Test.stop=function(reason,forget)
    Booking.stop(reason)
    stop(reason,forget)
end
return Test
