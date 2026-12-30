-- Simulate a cab at a hotel, then a second cab passing a curb.
local U=require("rydeme/core/util")
local C=require("rydeme/dispatch/context")
C.taxiHub=C.taxiHub or {x=-1903.721,y=-594.272,z=2.02}
local M=require("rydeme/locations/marks")
local Line=require("rydeme/ui/line")
local Passenger=require("rydeme/passengers/manager")
local started,cancelled=0,0
local preview
Passenger.streetStart=function(cab,origin)
    assert(cab=="cab" and not preview,"only one active preview")
    started+=1
    preview={origin=origin,ped=string.rep("H",16),ticks=0}
    return preview
end
Passenger.streetTick=function(token,at)
    assert(token==preview and at,"poll the reserved lead")
    token.ticks+=1
    if token.ticks==1 then return "busy" end
    return "ready",token.ped
end
Passenger.streetValid=function(token) return token==preview and token.ticks>=2 end
Passenger.streetCancel=function(token)
    if not token then return end
    assert(token==preview,"release active preview exactly once")
    cancelled+=1
    preview=nil
end
local Curb=require("rydeme/dispatch/curb")
local here={x=0,y=0,z=1}
local hornDown=true
local speed=0
local marker
local posing={}
local waves=0
local oldAnim=vise.anim
vise.anim={pose={
    set=function(ped,bone,options)
        assert(preview and ped==preview.ped and preview.ticks>=2)
        assert(bone=="SKEL_R_UpperArm" or bone=="SKEL_R_Forearm")
        local rot=options.rot
        assert(math.abs(rot[2]^2+rot[4]^2-1)<1e-6)
        posing[bone]=ped
        waves+=1
        return true
    end,
    clear=function(ped,bone)
        assert(posing[bone]==ped)
        posing[bone]=nil
        return true
    end
}}
U.position=function() return here end
U.call=function(name)
    if name=="PAD::IS_CONTROL_PRESSED" then return true,hornDown end
    if name=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then return true,0,1 end
    if speed==nil then return false end
    return true,speed
end
local bay={x=1,y=0,z=1,slot=6185}
local street={x=2,y=60,z=1,slot=1,wait={x=4,y=60,z=1}}
C.taxiStand=function(slot) return if slot==6185 then bay else nil end
C.highway=function() return false end
Passenger.streetWindow=function(t) assert(t==preview and not next(posing)) return true end
C.resolve=function(slot) return if slot==6185 then {1,10,0,10} else nil end
C.curb=function(_,_,slot) return if slot then bay else street end
M.second=function(at) marker=at end
Line.leg=function() end
Line.off=function() end
-- At Banner Hotel a missed App offer can leave the stopped driver waiting
-- through repeated App searches. Dispatch starts one on the first free tick.
do
    local saved=U.clock
    for _,hz in {30,60,144} do
        local dt=1/hz
        U.clock=100
        local shift={cab="cab",offer_at=103}
        for i=1,3*hz-1 do
            U.clock=100+i*dt
            assert(not Curb.tick(shift,dt) and not shift.curb,"stand waits for cooldown")
        end
        U.clock=103
        assert(Curb.tick(shift,dt) and shift.curb.source=="Stand","stand must precede the next App search")
        here.y=20
        U.clock+=dt
        assert(not Curb.tick(shift,dt) and not shift.curb,"leaving still releases the stand")
        here.y=0
    end
    U.clock=saved
end
local sh={cab="cab"}
local function tick()
    U.clock+=0.25
    return Curb.tick(sh,0.25)
end
for i=1,15 do local busy,place=tick() assert(busy and not place) end
local busy,place,source=tick()
assert(busy and place==bay and source=="Stand" and not marker and not sh.curb)
assert(not tick(),"immediate re-entry")
assert(Curb.valid(sh.cab,bay))
speed=nil
assert(not Curb.valid(sh.cab,bay))
speed=0
here.z=6
assert(not Curb.valid(sh.cab,bay))
here.z=1
U.clock+=20
assert(tick())
here.y=15
assert(not tick() and not marker,"depart")
assert(started==0 and cancelled==0,"stands never create street leads")
C.taxiStand=function() return nil end
math.randomseed(45)
speed=10
for i=1,80 do U.clock+=3 if tick() then break end end
assert(preview and not marker,"no visible cue until preview is ready")
for i=1,3 do if marker then break end assert(tick()) end
assert(marker==street and waves==0 and not next(posing))
local endAt=sh.curb.deadline
assert(tick() and not sh.curb.answered and sh.curb.deadline==endAt,"held horn ignored")
hornDown=false
assert(tick())
hornDown=true
local waiting,booked=tick()
assert(waiting and not booked and sh.curb.answered and sh.curb.deadline==endAt+5,"honk extends only")
hornDown=false tick() hornDown=true tick()
assert(sh.curb.deadline==endAt+5,"no stacking")
assert(started==1 and preview.origin==street,"reserve one lead on approach")
here.y=58
speed=0
for i=1,3 do busy,place=tick() assert(not place and busy) end
local handed
busy,place,source,handed=tick()
assert(place==street and source=="Street" and not marker and handed==preview)
assert(preview and preview.ticks>=2 and cancelled==0,"ready street lead survives the curb handoff")
assert(not next(posing),"pose removed before transfer")
preview=nil -- the dispatch plan now owns this lead
here.y=0 speed=16
for i=1,35 do U.clock+=3 assert(not tick(),"insufficient stopping distance") end
speed=7
for i=1,80 do U.clock+=3 if tick() then break end end
for i=1,3 do if marker then break end assert(tick()) end
assert(marker)
U.clock+=20
assert(not tick() and not marker)
assert(not next(posing),"pose removed on timeout")
vise.anim=oldAnim
assert(started==2 and cancelled==1 and not preview,"timed-out hail relinquishes the lead")
Curb.clear(sh)
assert(cancelled==1,"clearing twice does not cancel twice")
local demand=require("rydeme/dispatch/demand")
local sample,areas={},{}
local builds,searches=0,0
demand.current=function() return sample end
demand.mapZones=function(q) assert(q==sample) builds+=1 return areas end
C.curb=function(_,forward)
    assert(forward.braking==speed*1.5+speed^2/6+7)
    searches+=1
    return nil
end
local function trials(zones,residential,lo,hi)
    sample,areas,searches={},zones,0
    local old=builds
    local s={cab="cab"}
    for i=1,12 do
        U.clock+=1
        assert(not Curb.tick(s,.25) and not s.hailAt,"no cooldown on failed search")
    end
    assert(searches==12)
    C.curb=function() return street end
    street.residential=residential
    for i=1,20 do
        U.clock+=1
        assert(Curb.tick(s,.25) and preview and not marker)
        assert(Curb.tick(s,.25) and marker)
        local delay=s.hailAt-U.clock
        assert(delay>=lo and delay<=hi,"zone timing")
        Curb.clear(s)
        U.clock=s.hailAt-1
        assert(not Curb.tick(s,.25) and not preview,"cooldown respected")
    end
    assert(builds==old+1,"reuse one zone list per sample")
end
local failed=C.curb
local high={x=750,y=0,radius=750,level="High"}
local peak={x=0,y=0,radius=750,level="Very high"}
trials({},false,30,45)
C.curb=failed
trials({},true,45,90)
C.curb=failed
trials({high},true,20,35)
C.curb=failed
trials({high,peak},false,10,20)
print("taxi stop, timed hail zones, cooldown, braking and withdrawal passed")
