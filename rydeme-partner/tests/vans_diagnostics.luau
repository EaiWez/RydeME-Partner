local function run(n,busy,j)
    for _=1,n do
        U.clock+=0.05
        now+=0.05
        local count=#logs
        D.tick(79,busy,j,0.05,driver)
        assert(#logs-count<=1,"diagnostic line budget")
        if #logs>count then
            assert(not string.find(logs[#logs],"suspended"),logs[#logs])
            assert(#logs[#logs]<256,logs[#logs])
        end
    end
end
local function hits(text)
    local count=0
    for _,line in logs do if string.find(line,text,1,true) then count+=1 end end
    return count
end
local function expect(text,n)
    assert(hits(text)==n,text.." found "..hits(text).." expected "..n)
end
local function reset()
    D.reset()
    table.clear(logs)
    table.clear(occupied)
    reads=0
end

flags.dev=false
run(5)
flags.dev=true flags.enabled=false
run(5)
flags.enabled=true flags.detail="Basic"
run(5)
flags.detail="Off"
run(5)
assert(reads==0 and #logs==0 and not D.active)
flags.detail="Detailed"
run(50)
expect("reference slot=1729",1)
expect("label=Test airport",1)
expect("max=7 modelSeats=8 available=8 doors=6 class=12 layout=E67690A6",2)
expect("seat pass=",14)
expect("id=6 warp=true",2)
expect("reason=stable_flags_only access=unverified",1)
local done=reads
run(100)
assert(reads==done,"completed census polled again")
for _,key in {"0xBCAF15C845737BDD","0xAFB9906D03F76A66","0x72B512241F9BB986","0xCECE28CC3ED61D3E",
    "0xF1F7FF01F23FE089","0xFBE64412FD712CE6","0x96E180FBD7265F71","0x6D2E53BDC0867BE1"} do
    reset()
    model=key
    run(50)
    expect("model="..key,1)
    expect("access=unverified",1)
end
reset()
model="0x8FDCF2BD589C7CA0"
run(50)
expect("name=rentalbus",1)
expect("seat pass=",14)
expect("reason=stable_flags_only access=unverified",1)
reset()
model="0x1111111111111111"
run(8)
expect("model_excluded",1)
expect("seat pass",0)
model=V.model
reset()
max,total,available,layout=3,4,4,0xA3F915B9
run(36)
expect("seat pass=",6)
expect(" id=6 ",2)
expect(" id=5 ",2)
expect(" id=1 ",0)
reset()
max,total,available,layout=16,17,17,1
run(70)
expect("seat pass=",32)
expect(" id=15 ",2)
reset()
max,total=17,18
run(10)
expect("out_of_bounds",1)
expect("seat pass=",0)
reset()
max,total,available=6,8,8
run(10)
expect("count_disagreement",1)
expect("seat pass=",0)
reset()
max=7 unknown=true
run(45)
expect("reason=unknown_read",1)
reset()
unknown=false occupied[2]=people[1]
run(45)
expect("reason=occupied_or_reserved",1)
reset()
run(10)
altered=true
run(35)
expect("reason=seat_flags_changed",1)
reset()
altered=false
run(3)
abort=true
run(15)
expect("reason=park_level_as_driver",1)
expect("seat pass=2",0)
reset()
abort=false velocity=1
run(8)
expect("reason=park_level_as_driver",1)
reset()
velocity=0
run(3)
run(6,true)
expect("reason=preempted",1)
reset()
run(4)
P.epoch+=1
run(45)
expect("start version=",2)
expect("census_end",1)
reset()

local function trip(id)
    return {cab=car,info={rideId="RydeVans",pax=4,test=true},ticket={id=id,epoch=P.epoch,simulated=true},
        pickup={slot=6185,x=1,y=2,z=3},dest={slot=5617,x=4,y=5,z=6},
        record={arrivedAt=U.clock,row={status="Interrupted"}},phase="wait",party={holds={3,2,1,0},members={}}}
end
local j=trip(10)
j.ticket.simulated=false
run(2,true,j)
expect("#10 observed",0)
assert(reads==0,"non-simulated ticket sampled")
j.ticket.simulated=true
for i,h in people do
    exists[h]=true
    j.party.members[i]={fare=h,seat=i-1,spot={x=i,y=0,z=2}}
    occupied[i-1]=h
end
run(18,true,j)
j.fare,j.first,j.third,j.extras=people[1],people[2],people[3],{people[4]}
j.party=nil j.phase="ride"
run(2,true,j)
occupied[1],occupied[2]=people[3],people[2]
run(10,true,j)
expect("by_rider=0,1,2,3 exact=true",1)
expect("by_rider=0,2,1,3 exact=false",1)
expect("assigned=",4)
expect("wait=",4)
expect("pickup slot=6185",1)
D.pause()
now+=6
run(2,true,j)
expect("pause_seen=true",1)
j.phase="leave"
j.record.row.status="Completed"
for i,h in people do
    local owner={ped=h,ordinal=i,ticket=j.ticket,look={model="rider"}}
    assert(C.attach(owner))
    C.paid(h,10,i)
    assert(C.detach(owner))
    assert(C.handoff(h,i==4))
end
run(6,true,j)
expect("dropoff slot=5617",1)
expect("final=0/4 detached=4",1)
local nextJob=trip(11)
run(5,true,nextJob)
for _,h in people do exists[h]=false end
C.tick()
run(8,true,nextJob)
expect("#10 cleanup final=4/4",1)
expect("state=gone,gone,gone,deleted",1)
expect("#11 cleanup final=4/4",0)
nextJob.record.row.status="Driver cancelled"
run(8,false)
expect("status=Driver cancelled",1)
expect("#11 cleanup final=0/4",1)
expect("lost=0",hits("RV2 "))
flags.dev=false
local before=#logs
run(6,false)
assert(not D.active and #logs==before)
reset()
flags.dev=true
local outstanding=trip(12)
run(3,true,outstanding)
exists[people[1]]=true
C.paid(people[1],12,1)
-- As in a real payment tick, observe the event before the diagnostics tail.
local prior=#logs
D.tick(79,true,outstanding,0.05,driver)
assert(#logs==prior,"settlement log contention")
D.unload()
expect("paid_unconfirmed=4",1)
assert(not D.active)
reset()
-- Artificial bursts must have a bounded queue and visible losses.
for id=20,55 do run(1,true,trip(id)) end
run(75,false)
assert(hits("lost=0")<hits("RV2 "),"bounded queue loss should be reported")
reset()
C.observe(function() error("observer cannot break cleanup") end)
exists[people[1]]=true
C.paid(people[1],12,1)
assert(C.tracked(people[1]) and C.handoff(people[1],false))
assert(#forbidden==0,table.concat(forbidden,","))
print("RV2 isolation, ten vehicles, sparse and 16-seat reads, invalid data, motion, identity, timing, cancellation and overlapping cleanup passed")
