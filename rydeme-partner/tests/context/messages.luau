local J=require("rydeme/notifications/journal")
local P=require("rydeme/career/profiles")
local calls,lookups={},0
local old=vise.native.call
local broken=false
local loads=0
-- Old name and path are already held by the running game's picture cache.
local oldKey,freshKey="0xD1F11D7D08443327","0xABCDEF0123456789"
local oldPath="rydeme/media/icons/rdyeme_icon.png"
local newPath="rydeme/media/icons/rdyeme_partnerlogo.png"
local registered=nil
local add=vise.gameui.phone.app_add
vise.gameui.phone.app_add=function(id,title,icon,...)
    registered=icon
    return add(id,title,icon,...)
end
vise.gameui.picture_load=function(path,name)
    if name=="rdyeme_icon" or path==oldPath then
        return if name=="rdyeme_icon" and path==oldPath then oldKey else nil
    end
    if name=="rdyeme_partnerlogo" then
        loads+=1
        check(path==newPath,"fresh launcher asset")
        return freshKey
    end
    return name
end
vise.native.resolve=function(name)
    lookups+=1
    return if name=="VISE::_PHONE_NOTIFY" then "hash" else nil
end
vise.native.call=function(name,sig,id,sender,title,body,...)
    if name=="VISE::_PHONE_NOTIFY" then
        local cue,icon,ms=...
        check(sig=="u32,buf,buf,buf,u32,u64,u32->u32" and cue==0 and icon==freshKey and icon==registered and ms==4000,"fresh shared banner picture")
        if broken then error("missing phone hook") end
        table.insert(calls,{title=buffer.readstring(title,0,buffer.len(title)-1),body=buffer.readstring(body,0,buffer.len(body)-1)})
        return 1
    end
    return old(name,sig,id,sender,title,body,...)
end
open()
check(registered==freshKey and loads==1,"launcher bypasses old cached path and name")
J.message("Passenger","Waiting by the entrance")
move(38) table.clear(lines) selectRow() frame()
check(lines["Driver updates"] and lines["Passenger"] and lines["Waiting by the entrance"],"app inbox")
check(#calls==0,"phone open suppresses native request")
back() close()
check(#calls==0,"close transition")
for i=1,8 do frame() end
check(#calls==1 and calls[1].body==J.messages[1].body,"matching banner")
open() selectRow() close()
for i=1,500 do frame() if Offer.peek() and Offer.peek().started then break end end
local o=assert(Offer.peek())
check(#calls==1 and J.messages[1].title=="New booking" and J.messages[1].body==o.info.title,"UI-only booking")
local t=o.t
Offer.visible(o) Offer.visible(o)
check(#calls==1 and o.t==t and not o.phoneAnswer,"no redisplay or auto response")
pickup,dest=o.pickup,o.dest
frame() buttons[1]=true frame() buttons[1]=false
point=pickup
for i=1,80 do frame() if seated then break end end
check(seated and calls[2] and calls[2].title=="Passenger" and calls[2].body==J.messages[1].body,"pickup")
check(not string.find(calls[2].body," / ",1,true),"no location prefix")
check(lookups==1,"native lookup cached")
unload()
P.select(3) J.switch(1,false)
check(#J.messages==0,"switch clears feed")
J.message("Passenger","At the door")
J.tickBanner(false,nil)
check(calls[3].title=="Passenger","Developer label")
J.booking("Another offer")
J.tickBanner(false,nil)
check(#calls==3 and J.messages[1].title=="New booking","no Developer offer banner")
local rider={phase="wait"}
J.message("Passenger","Waiting",rider)
J.tickBanner(true,rider)
rider.phase="board"
J.tickBanner(false,rider)
require("rydeme/core/util").clock+=1
J.tickBanner(false,rider)
check(#calls==3,"stale booking and passenger dropped")
local sample={info={kind="Solo"},phase="wait",pickup={name="Home"}}
for _,mode in {"waiting","door","walking","group"} do
    sample.porch=mode=="door"
    sample.walking=mode=="walking"
    sample.info.kind=if mode=="group" then "Group" else "Solo"
    local seen={}
    for i=1,3 do
        J.passenger(sample)
        J.tickBanner(false,sample)
        local body=J.messages[1].body
        check(body==calls[#calls].body and not seen[body] and not string.find(body,"Home"),mode)
        seen[body]=true
    end
end
local Pref=require("rydeme/storage/preferences")
Pref.messages.waiting={"Hello {driver}!"}
sample.info.kind="Solo"
J.passenger(sample)
J.tickBanner(false,sample)
check(calls[#calls].body=="Hello Developer!" and J.messages[1].body==calls[#calls].body,"same expanded text")
Pref.messages.booking_title={"Offer for {driver}"}
Pref.messages.booking={"New: {offer}"}
local n=#calls
J.booking("RydeGo $22")
J.tickBanner(false,nil)
check(#calls==n and J.messages[1].title=="Offer for Developer" and J.messages[1].body=="New: RydeGo $22","custom offer stays in app")
Pref.messages.second_passenger_title={"Next rider"}
sample.first=true
J.passenger(sample)
J.tickBanner(false,sample)
check(calls[#calls].title=="Next rider","second sender")
for _,case in {
    {"Dispatch suspended","dispatch_suspended_title","wanted","Lose stars"},
    {"Dispatch suspended","dispatch_suspended_title","cooldown","Wait {time}","01:02"},
    {"Suspension ended","suspension_ended_title","suspension_ended","Ready"},
    {"Second pickup","second_pickup_title","second_pickup","Next {pickup}","100% Mall"},
    {"Rider waiting","rider_waiting_title","rider_waiting","Go in {seconds}","20"},
    {"Ride complete","ride_complete_title","payment_bonus","My bonus / {bonus}","$4","+$60"},
} do
    Pref.messages[case[2]]={"Update"}
    Pref.messages[case[3]]={case[4]}
    J.notify(case[1],case[3],false,case[6],case[3],case[5])
    J.tickBanner(false,nil)
    local expected=case[4]:gsub("{%w+}",function() return case[5] end)
    if case[6] then expected="You earned $60. "..expected end
    check(calls[#calls].title=="Update" and calls[#calls].body==expected and J.messages[1].body==expected,case[3])
end
check(loads==1,"one launcher registration")
-- Original examples, current templates and built-in fallbacks agree.
for _,case in {
    {"payment","Payment confirmed","Payment confirmed.",nil,"You earned $59."},
    {"payment_deductions","After {fees} in deductions","Deductions totaled {fees}.","$14","You earned $59 after $14 in deductions."},
    {"payment_bonus","Includes {bonus} bonus","Your bonus was {bonus}.","$5","You earned $59, including your $5 bonus."},
    {"payment_incentive","Includes {incentive} incentive","Your incentive was {incentive}.","$5","You earned $59, including your $5 incentive."},
    {"test_fare","Test fare {fare} / No payout","Test fare {fare}. No payout.","$42","Test fare $42. No payout."},
} do
    local key,field=case[1],case[4]
    for _,line in {case[2],case[3],false} do
        Pref.messages[key]=if line then {line} else nil
        local detail=case[3]:gsub("{%w+}",function() return field end)
        J.notify("Ride complete",detail,false,if key=="test_fare" then nil else "+$59",key,field)
        J.tickBanner(false,nil)
        check(calls[#calls].body==case[5] and J.messages[1].body==case[5],"banner matches Driver updates: "..key)
        check(not line or Pref.messages[key][1]==line,"template unchanged")
    end
end
Pref.messages.test_fare={"Paid {fare}"}
J.notify("Ride complete","Test fare $42. No payout.",false,nil,"test_fare","$42")
J.tickBanner(false,nil)
check(calls[#calls].body=="Test fare $42. No payout.","simulation disclosure survives custom text")
local beforeUnconfirmed=#calls
J.notify("Unconfirmed","Check your payment records.",true)
J.tickBanner(false,nil)
check(#calls==beforeUnconfirmed and J.queue[#J.queue].value==nil,"unconfirmed outcome cannot announce earnings")
sample.info.kind,sample.info.pax,sample.first="Group",3,nil
Pref.messages.group={"Hey, we're both here!"}
J.passenger(sample)
check(J.messages[1].body=="Hey, we're all here!" and Pref.messages.group[1]=="Hey, we're both here!","legacy group wording without mutation")
Pref.messages.group={"Welcome {driver}!"}
J.passenger(sample)
check(J.messages[1].body=="Welcome Developer!","preserve custom group wording")
-- Dispatcher shares the icon, transport and three-message feed. It may
-- never displace a pending passenger banner or replay after a booking.
do
    local before=#calls
    local clock=require("rydeme/core/util")
    local tracker={}
    local tip={zone="Airport",name="VCIA Terminal",distance=410,level="High",rate=1.35}
    table.clear(J.queue)
    Pref.values.demandAlerts=false
    J.dispatcher(tracker,tip) J.tickBanner(false,nil)
    check(not tracker.nextAlert and #calls==before,"opt out")
    Pref.values.demandAlerts=true
    J.message("Passenger","Priority")
    J.dispatcher(tracker,tip)
    J.tickBanner(false,nil)
    check(#calls==before+1 and calls[#calls].body=="Priority" and not tracker.nextAlert,"native priority")
    J.dispatcher(tracker,tip)
    J.tickBanner(false,nil)
    local sent=calls[#calls]
    check(#calls==before+2 and sent.title=="High demand nearby" and sent.body==J.messages[1].body
        and sent.body=="VCIA Terminal, 410 m away. Fares could reach 1.35x.","native demand advisory")
    local due=tracker.nextAlert
    check(due==clock.clock+60,"alert interval")
    clock.clock=due-0.01
    tip.level="Very high" tip.rate=1.65
    J.dispatcher(tracker,tip) J.tickBanner(false,nil)
    check(#calls==before+2,"new level waits")
    clock.clock=due
    J.dispatcher(tracker,tip) J.tickBanner(false,nil)
    check(#calls==before+3 and calls[#calls].body:find("1.65x",1,true),"new level once")
    clock.clock+=65
    tip.distance=320 tip.rate=1.63
    J.dispatcher(tracker,tip) J.tickBanner(false,nil)
    check(#calls==before+3,"no duplicate on movement or small rate change")
    tip.zone="Nightlife"
    J.dispatcher(tracker,tip) J.tickBanner(false,nil)
    check(#calls==before+4,"different area after cooldown")
    J.dispatcher({},tip) J.tickBanner(true,nil)
    J.tickBanner(false,nil) clock.clock+=1 J.tickBanner(false,nil)
    J.dispatcher({},tip) J.tickBanner(false,{phase="pickup"})
    check(#calls==before+4,"no delayed demand banner or booking interruption")
    local D=require("rydeme/dispatch/demand")
    local rain={}
    local function weather(h,r)
        J.dispatcher(rain,nil,D.quote(h,30,r))
        J.tickBanner(false,nil)
    end
    weather(18,0) weather(4,.05)
    J.dispatcher({},{zone="Airport",name="Terminal",level="Increased",rate=1.15})
    J.tickBanner(false,nil)
    check(#calls==before+4,"dry global peak, Increased and light rain below threshold suppressed")
    weather(4,.25)
    check(#calls==before+5 and calls[#calls].title=="High demand citywide"
        and calls[#calls].body=="It's raining. Fares could reach 1.25x.","exact wet threshold")
    weather(4,.55)
    clock.clock+=60 weather(4,.25)
    check(#calls==before+5,"weather cooldown and duplicate")
    weather(4,.55)
    check(#calls==before+6 and calls[#calls].body:find("Heavy rain",1,true),"stronger rain in same band")
    local initial=#calls
    local phone=vise.gameui.phone
    local real=phone.is_open
    local closing,idle=true,true
    phone.is_open=function() return closing end
    local function defer()
        closing=true
        J.dispatcher({},tip,nil,function() return idle end)
        J.tickBanner(false,nil)
        closing=false
        J.tickBanner(false,nil)
    end
    defer()
    clock.clock+=.4 J.tickBanner(false,nil)
    check(#calls==initial,"wait for confirmed close")
    clock.clock+=.2 J.tickBanner(false,nil) J.tickBanner(false,nil)
    check(#calls==initial+1,"one native advisory after closing")
    defer()
    idle=false clock.clock+=1 J.tickBanner(false,nil)
    idle=true J.tickBanner(false,nil)
    defer()
    Pref.values.demandAlerts=false clock.clock+=1 J.tickBanner(false,nil)
    Pref.values.demandAlerts=true J.tickBanner(false,nil)
    defer()
    clock.clock+=3.1 J.tickBanner(false,nil)
    defer()
    clock.clock+=1 J.tickBanner(false,{phase="pickup"})
    check(#calls==initial+1,"offer, opt-out, stale and job discard")
    defer()
    J.message("Receipt","Settlement")
    clock.clock+=1 J.tickBanner(false,nil) J.tickBanner(false,nil)
    check(#calls==initial+2 and calls[#calls].body=="Settlement","settlement preempts advisory")
    phone.is_open=real
    -- Approximate the captured 2560px native banner (350px title, 312px
    -- first body line) with the phone's font advances, not character count.
    local width=require("rydeme/ui/phone").width
    local function pixels(s) return width(s,"semibold",28) end
    local function copy(sample,world)
        local start=#calls
        J.dispatcher({},sample,world) J.tickBanner(false,nil)
        local a=calls[#calls]
        check(#calls==start+1 and J.messages[1].title==a.title and J.messages[1].body==a.body,"identical copy")
        check(350*pixels(a.title)/pixels("Dispatcher / Aguilar Apts")<=382,"one banner heading")
        local lines,line=1,""
        for word in a.body:gmatch("%S+") do
            local nextLine=if line=="" then word else line.." "..word
            if 312*pixels(nextLine)/pixels("High demand / 0.49 km")>380 then
                lines+=1 line=word
            else line=nextLine end
        end
        check(lines<=2 and width(a.body,"semibold",22)<=550,"short banner and feed fit "..a.body)
        return a
    end
    local localTip={zone="Residential",name="Aguilar Apts",level="High",distance=489.6,rate=1.35}
    local dry=copy(localTip)
    check(dry.title=="High demand nearby" and dry.body=="Aguilar Apts, 490 m away. Fares could reach 1.35x.","captured location")
    localTip.name="VCIA"
    local short=copy(localTip)
    check(short.title=="High demand near VCIA" and short.body=="You're 490 m away. Fares could reach 1.35x.","short title")
    localTip.level,localTip.rate,localTip.wet="Very high",1.75,.4
    localTip.name="Aguilar Apts"
    local wet=copy(localTip)
    check(wet.title=="Very high demand nearby" and wet.body=="Aguilar Apts, 490 m away. Heavy rain. Up to 1.75x.","rain nearby")
    for _,level in {"High","Very high"} do
        localTip.level=level
        for _,name in {"VCIA","Aguilar Apts","VCIA Terminal","Banner Hotel & Spa",string.rep("W",96),string.rep("界",48)} do
            localTip.name=name
            for _,r in {0,.05,.25,.55,.80,.95} do
                local q=D.quote(8,31,r)
                localTip.wet,localTip.rate,localTip.distance=q.wet,q.rate,749.7
                local notice=copy(localTip)
                check(notice.title:find(level,1,true)==1 and notice.body:find("750 m away.",1,true),"level and metres")
                if r>0 then
                    local city=copy(nil,q)
                    check(city.title==q.level.." demand citywide" and not city.body:find("away",1,true),"citywide has no distance")
                end
            end
        end
    end
    Pref.values.demandAlerts=false
end
do
    local priorNative,priorPicture=vise.native.call,vise.gameui.picture_load
    local taxiKey="0x123456789012ABCD"
    vise.gameui.picture_load=function(path,name)
        if name=="rydeme_taxi_sms" and path=="rydeme/media/icons/rydeme_taxi_sms.png" then return taxiKey end
        return priorPicture(path,name)
    end
    local senderName,picture
    vise.native.call=function(k,s,id,sender,title,body,cue,icon,...)
        if k=="VISE::_PHONE_NOTIFY" then
            senderName=buffer.readstring(sender,0,buffer.len(sender)-1)
            picture=icon
            return 1
        end
        return priorNative(k,s,id,sender,title,body,cue,icon,...)
    end
    J.taxiActive=true
    J.message("Passenger","Waiting")
    J.taxiActive=false
    J.tickBanner(false,nil)
    check(senderName=="RydeTaxi" and picture==taxiKey,"pending taxi SMS retains taxi badge")
    J.message("Passenger","Waiting") J.tickBanner(false,nil)
    check(senderName=="RydeME Partner" and picture==registered,"ordinary service restores original badge")
    J.message("RydeTaxi repair","Paid") J.tickBanner(false,nil)
    check(senderName=="RydeTaxi" and picture==taxiKey,"offline repair receipt badge")
    vise.native.call,vise.gameui.picture_load=priorNative,priorPicture
end
do
    local api,attempts=vise.native.call,0
    local time=require("rydeme/core/util")
    vise.native.call=function(k,...)
        if k=="VISE::_PHONE_NOTIFY" then
            attempts+=1
            if attempts~=2 then error("vise.native.call failed: unavailable") end
            return 77
        end
        return api(k,...)
    end
    J.message("RydeTaxi repair","Covered")
    J.tickBanner(false,nil)
    local row=J.messages[1]
    time.clock+=.4 J.tickBanner(false,nil)
    check(attempts==1,"notification retry waits")
    time.clock+=.2 J.tickBanner(false,nil)
    time.clock+=2 J.tickBanner(false,nil)
    check(attempts==2 and J.messages[1]==row,"single receipt after recovery")
    local rider={phase="wait"}
    J.message("Passenger","Waiting",rider)
    J.tickBanner(false,rider)
    rider.phase="done"
    time.clock+=1 J.tickBanner(false,rider)
    check(attempts==3,"stale passenger suppresses retry")
    J.message("RydeTaxi repair","Covered")
    for i=1,6 do time.clock+=2 J.tickBanner(false,nil) end
    check(attempts==7 and J.queue[#J.queue].taxi,"bounded fallback")
    table.clear(J.queue)
    vise.native.call=api
end
broken=true
J.message("RydeTaxi repair","$0 deducted. Covered by your collision waiver.")
J.tickBanner(false,nil)
check(J.queue[#J.queue].taxi and J.queue[#J.queue].detail:find("Waiver"),"taxi receipt fallback")
table.clear(J.queue)
for i=1,4 do J.message("Passenger","Message "..i) J.tickBanner(false,nil) end
check(#J.messages==3 and J.messages[1].body=="Message 4" and J.messages[3].body=="Message 2","fallback and cap")
check(not natives["VISE::_ADD_TEXT_MESSAGE"] and credits==0,"no save SMS or extra credit")
for _,mode in {"missing","throw","both"} do
    local fallback=loaders["rydeme/notifications/journal"]()
    loaded["rydeme/notifications/journal"]=fallback
    local app=loaders["rydeme/ui/app"]()
    registered=nil
    vise.gameui.picture_load=function(path,name)
        if path==newPath and mode=="throw" then error("picture unavailable") end
        if mode~="both" and path==oldPath and name=="rdyeme_icon" then return oldKey end
        return nil
    end
    local bannerIcon=nil
    vise.native.call=function(name,sig,id,sender,title,body,cue,icon,...)
        if name=="VISE::_PHONE_NOTIFY" then bannerIcon=icon return 1 end
        return old(name,sig,id,sender,title,body,cue,icon,...)
    end
    app.tick()
    fallback.message("Passenger","Waiting")
    fallback.tickBanner(false,nil)
    check(registered==(if mode=="both" then 0 else oldKey) and bannerIcon==registered,"safe picture fallback "..mode)
end
