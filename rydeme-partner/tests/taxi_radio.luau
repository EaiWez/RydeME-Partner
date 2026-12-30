-- No audio hardware or pack required. Model the VISE play_at/playing/stop contract.
local id="rydeme/dispatch/taxi_radio"
local radio=require(id)
local root="rydeme/media/dispatch/maria/"
local starts,stops,polls=0,0,0
local active,clip
local api={
    play_at=function(path,x,y,z,opts)
        starts+=1
        assert(not active and x==0 and y==0 and z==0 and opts.volume==0.65)
        assert(string.sub(path,1,#root)==root and string.sub(path,-4)==".wav")
        clip=string.sub(path,#root+1,-5)
        active=starts
        return active
    end,
    stop=function(handle) stops+=1 assert(active==handle) active=nil return true end,
    playing=function(handle) polls+=1 return active==handle end,
}
local function pickup(source,n)
    return radio.say("pickup",{taxiSource=source,pax=n})
end
local function finish()
    active=nil
    radio.tick(true,false,1)
end
check(not radio.say("shift") and radio.status()=="Off","default silent")
radio.tick(true,false,1)
check(not radio.say("shift") and radio.status()=="Text only","missing audio")
vise.audio={play_at=api.play_at}
check(not radio.say("shift") and starts==0,"partial host")
vise.audio=api
local nativeCall=vise.native.call
vise.native.call=function(k,...)
    if k=="AUDIO::_IS_ANY_SCRIPTED_CONVERSATION_ONGOING" then return true end
    return nativeCall(k,...)
end
check(not radio.say("shift") and starts==0,"scripted dialogue takes priority")
vise.native.call=nativeCall
radio.tick(true,true,1)
check(not pickup("App",1) and starts==0 and radio.status()=="Paused","busy, no offer")
radio.tick(true,false,1)
check(starts==0 and radio.status()=="Ready","no stale replay")
check(not radio.say("../file") and not pickup("App",4) and not pickup("Foo",1) and not radio.say("pickup"),"input allowlist")
math.randomseed(880)
local expected=math.random()
math.randomseed(880)
check(radio.say("shift") and clip=="shift_02" and radio.status()=="Speaking","shift")
check(not pickup("App",1) and starts==1,"never interrupt shift for pickup")
finish()
check(radio.say("shift") and clip=="shift_03" and math.random()==expected,"rotate without changing RNG")
radio.tick(true,true,1)
check(not active and stops==1,"pause stops speech")
radio.tick(true,false,1)
for n=1,3 do
    check(pickup("Stand",n) and clip==({"stand_01","stand_03","stand_06"})[n],"stand count")
    finish()
end
for i=1,10 do
    check(pickup("App",2) and clip==string.format("group_%02d",((i-1)%5)*2+1),"pair")
    finish()
    check(pickup("Street",3) and clip==string.format("group_%02d",((i-1)%5)*2+2),"trio")
    finish()
end
check(pickup("Street",1) and clip=="pickup_07","curb")
check(radio.say("accepted") and clip=="accepted_07","nearby acknowledgement")
finish()
check(pickup("App",1) and clip=="pickup_01","app")
check(radio.say("cancel") and clip=="cancel_02","cancel invalidates pickup")
finish()
check(radio.say("weather") and clip=="weather_02","weather")
radio.tick(true,false,2)
check(not active,"epoch change")
check(radio.say("demand") and clip=="demand_01","demand")
check(radio.say("off") and clip=="shift_06","sign out")
check(radio.stop() and not active and not radio.say("shift"),"unload")
do
    local q=loaders[id]()
    local live=true
    local function valid() return live end
    local function queue(source)
        return q.say("pickup",{taxiSource=source,pax=1},valid)
    end
    q.tick(true,true,3)
    check(not queue("App") and not queue("Stand"),"hold latest")
    U.clock+=0.3
    q.tick(true,false,3)
    check(active and clip=="stand_01","latest plays after speech")
    queue("Street")
    active=nil
    U.clock+=0.3
    q.tick(true,false,3)
    check(active and clip=="pickup_07","wait for radio")
    queue("App")
    live=false
    active=nil
    U.clock+=0.3
    q.tick(true,false,3)
    check(not active,"resolved offer discarded")
    live=true
    q.tick(true,true,3)
    queue("App")
    U.clock+=13
    q.tick(true,false,3)
    check(not active,"expired dispatch discarded")
    q.tick(true,true,3)
    queue("App")
    U.clock+=1
    q.tick(true,false,4)
    check(not active,"profile switch clears queue")
    q.stop()
end
local play=api.play_at
do
    local single=loaders[id]()
    local missing=root.."pickup_01.wav"
    local attempted=0
    api.play_at=function(path,...)
        attempted+=1
        if path==missing then return 0 end
        return play(path,...)
    end
    single.tick(true,false,9)
    local info={taxiSource="App",pax=1}
    check(not single.say("pickup",info) and single.status()=="Text only","single missing line")
    U.clock+=6
    single.tick(true,false,9)
    check(not active and attempted==1,"no stale pickup replay")
    check(single.say("pickup",info) and clip=="pickup_02","next valid line recovers")
    vise.native.call=function(k,...)
        if k=="AUDIO::_IS_ANY_SCRIPTED_CONVERSATION_ONGOING" then return true end
        return nativeCall(k,...)
    end
    U.clock+=0.25
    single.tick(true,false,9)
    check(not active,"dialogue starting mid-call preempts Maria")
    vise.native.call=nativeCall
    api.play_at=play
    single.stop()
end
local misses=0
api.play_at=function()
    misses+=1
    if misses==1 then error("missing clip") end
    return if misses==2 then 0 else math.huge
end
radio.tick(true,false,2)
check(not radio.say("shift") and radio.status()=="Text only","missing pack")
for _=1,100 do radio.tick(true,false,2) radio.say("weather") end
check(misses==1,"cooldown")
for _=1,20 do U.clock+=12 radio.tick(true,false,2) radio.say("shift") end
check(misses==3 and not active,"bounded fresh events only")
api.play_at=play
radio.tick(false,false,2)
radio.tick(true,false,2)
check(radio.say("shift") and active,"toggle restores playback")
U.clock+=10
radio.tick(true,false,2)
check(not active,"watchdog")
check(pickup("App",1),"new pickup")
local stop=api.stop
local failedStops=0
api.stop=function() failedStops+=1 error("stop failed") end
radio.tick(false,false,2)
for _=1,100 do radio.tick(true,false,2) end
check(failedStops==3 and active and not radio.say("shift") and radio.status()=="Text only","unconfirmed stop never overlaps")
api.stop=stop
api.stop(active)
radio.tick(false,false,2)
radio.tick(true,false,2)
check(radio.say("shift") and radio.stop(),"re-enable after confirmed natural end")
radio=loaders[id]()
radio.tick(true,false,3)
local voice=require("rydeme/passengers/voice")
local util=require("rydeme/core/util")
local talking=true
local original=vise.native.call
vise.native.call=function(name,...)
    if name=="ENTITY::DOES_ENTITY_EXIST" or name=="AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE" then return true end
    if name=="AUDIO::IS_ANY_SPEECH_PLAYING" then return talking end
    return original(name,...)
end
voice.say("player",voice.DRIVER_THANKS,0.3)
radio.tick(true,voice.busy(),3)
check(radio.status()=="Paused","queued speech blocks dispatch")
util.clock+=0.4
voice.tick()
check(not voice.busy() and not radio.say("shift"),"one shot leaves queue")
util.clock+=0.5
radio.tick(true,voice.busy(),3)
check(radio.status()=="Paused" and not radio.say("shift"),"native speech still playing after queue drained")
talking=false
util.clock+=0.2
radio.tick(true,false,3)
vise.native.call=original
check(radio.say("shift"),"fresh script")
api.playing=function() error("host loss") end
radio.tick(true,false,3)
check(not active,"poll failure stops current audio")
radio.stop()
vise.audio=nil
