--!nonstrict
-- Activity archive. Each row is a separate flat storage value, independent of
-- the limited story blob. Receipt IDs are never payable trip tickets.
local U = require("rydeme/core/util")
local C = require("rydeme/core/config").pickup
local rideName = require("rydeme/core/config").rideName
local Pref=require("rydeme/storage/preferences")
local P=require("rydeme/career/profiles")
local J = { queue = {}, count = 0, messages = {} }

-- VISE 0.9.7 notification bridge. Keep the phone feed independent of native
-- availability and the transient HUD queue. No address-book or save writes.
local nativeName="VISE::_PHONE_NOTIFY"
local supported=nil
-- Reuse the launcher's picture registration. Keep 64-bit keys as hex strings.
local icon=0
function J.setIcon(key)
    if (type(key)=="string" and key:match("^0[xX]%x+$"))
        or (type(key)=="number" and key>0 and key==math.floor(key)) then
        icon=key
    end
end
local function cstr(text)
    local b=buffer.create(#text+1)
    buffer.writestring(b,0,text)
    return b
end
J.taxiActive=false
-- The HUD can draw the 1254px badge, but the native phone rejects it.
-- Cache the 256px taxi icon within this script's picture registration.
local taxiPicture=nil
local function taxiSender()
    if taxiPicture then return taxiPicture end
    local ui=vise.gameui
    if not ui or not ui.picture_load then return 0 end
    local ok,key=pcall(ui.picture_load,"rydeme/media/icons/rydeme_taxi_sms.png","rydeme_taxi_sms")
    if ok and ((type(key)=="string" and key:match("^0[xX]%x+$")) or (type(key)=="number" and key>0)) then
        taxiPicture=key
        return key
    end
    return 0
end
local function banner(title,body,taxi)
    if supported==nil then
        local ok,hash=pcall(vise.native.resolve,nativeName)
        supported=ok and type(hash)=="string" and hash~=""
        if not supported then U.log("Native messages unavailable, using Driver updates") end
    end
    if not supported then return false end
    local picture=if taxi then taxiSender() else icon
    local result=vise.native.call(nativeName,"u32,buf,buf,buf,u32,u64,u32->u32",
        vise.joaat(if taxi then "rdyeme_taxi" else "rydeme_partner"),cstr(if taxi then "RydeTaxi" else "RydeME Partner"),
        cstr(title),cstr(body),0,picture,4000)
    return if type(result)=="number" and result>0 then result else nil
end

-- The native queue retires banners while the phone is open. Keep only
-- the newest alert here. Driver updates always gets its copy immediately.
local pending=nil
function J.clearMessages()
    pending=nil
    table.clear(J.messages)
end
local render
local function record(title,body,uiOnly,rider,taxi)
    if type(body)~="string" or body=="" then return end
    local q=J.messages
    if #q==3 then table.remove(q) end
    table.insert(q,1,{title=title,body=body})
    if not uiOnly then pending={title=title,body=body,rider=rider,at=U.clock,
        taxi=taxi or J.taxiActive or title:find("^RydeTaxi")~=nil} end
    U.log("Driver updates / "..(if P.dev() then "Test / " else "")..title.." / "..body)
end
local pickupTitle="No reachable pickups nearby"
function J.pickupAdvice(vans)
    return pickupTitle,if vans then "Try the airport or a hotel." else "Try moving to a main road."
end
function J.pickupWarning(vans,repeatOnly,stillSearching)
    local title,body=J.pickupAdvice(vans)
    if repeatOnly then
        if not Pref.values.demandAlerts or pending or #J.queue>0 then return false end
        -- The reminder reuses the first Driver update, without a duplicate row.
        pending={title=title,body=body,at=U.clock,taxi=J.taxiActive,repeatOnly=true}
    else
        for i,row in J.messages do
            if row.title==pickupTitle then table.remove(J.messages,i) break end
        end
        if pending then
            record(title,body,true,nil)
            return false
        end
        record(title,body,false,nil)
    end
    pending.stillSearching=stillSearching
    return true
end
function J.clearPickupWarning()
    if pending and pending.title==pickupTitle then pending=nil end
end
function J.booking(body)
    record(render("booking_title","New booking"),render("booking",body,body),true,nil)
end
function J.message(title,body,rider)
    record(title,body,false,rider)
end
-- The short native banner has one heading and two body lines. Keep the same
-- words in Driver updates. Use whole characters even without the utf8 library.
local function advisoryCopy(sample,tip,rain)
    local heading=sample.level.." demand"
    local fare=string.format("Fares could reach %.2fx.",sample.rate)
    if not tip then return heading.." citywide",rain..fare end
    local width=require("rydeme/ui/phone").width
    local distance=string.format("%d m away.",math.round(tip.distance))
    local near=heading.." near "..tip.name
    if width(near,"semibold",28)<=325 and #near<=30 then
        return near,rain..(if rain=="" then "You're " else "")..distance.." "..fare
    end
    local place=tip.name
    if #place>18 or width(place..", "..distance,"semibold",28)>348 then
        local short=""
        for ch in place:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            if #short+#ch>15 or width(short..ch.."..., "..distance,"semibold",28)>348 then break end
            short..=ch
        end
        place=short:gsub("%s+$","").."..."
    end
    if rain~="" then fare=rain..string.format("Up to %.2fx.",sample.rate) end
    return heading.." nearby",place..", "..distance.." "..fare
end

-- One opt-in advisory, never a second weather queue. A local tip wins.
-- Only a measured rain premium can qualify a citywide announcement.
function J.dispatcher(history,tip,world,stillIdle)
    if not Pref.values.demandAlerts or pending or #J.queue>0 or U.clock<(history.nextAlert or 0) then return end
    local demand=require("rydeme/core/config").demand
    local sample=tip or world
    if not sample or (sample.level~="High" and sample.level~="Very high") or sample.rate<demand.waits[3][1] then
        history.alertZone=nil
        return
    end
    local wet=sample.wet or 0
    if not tip and wet==0 then
        if history.alertZone=="Citywide" then history.alertZone=nil end
        return
    end
    local zone=if tip then tip.zone else "Citywide"
    local slot=tip and tip.mapSlot
    if history.alertZone==zone and history.alertSlot==slot and history.alertLevel==sample.level
        and wet<=(history.alertWet or 0) then return end
    local rain=""
    for _,band in demand.rain do
        if wet==band[2] then
            rain=if band[3]=="Rain" then "It's raining. " else band[3]..". "
            break
        end
    end
    local title,body=advisoryCopy(sample,tip,rain)
    J.message(title,body)
    pending.advisory=true
    pending.stillIdle=stillIdle
    history.alertZone,history.alertSlot,history.alertLevel,history.alertWet=zone,slot,sample.level,wet
    history.nextAlert=U.clock+demand.adviceCooldown
    return true
end
function J.tickBanner(appOpen,job)
    local b=pending
    if not b then return end
    if b.stillSearching and (job or not b.stillSearching() or (b.repeatOnly and not Pref.values.demandAlerts)) then
        pending=nil return
    end
    if (b.rider and (job~=b.rider or job.phase~="wait"))
        or U.clock-b.at>15 then
        pending=nil
        U.log("Banner stale / "..b.title)
        return
    end
    local phone=vise.gameui and vise.gameui.phone
    local open=appOpen
    if not open and phone and phone.is_open then
        local ok,value=pcall(phone.is_open)
        open=not ok or value==true
    end
    -- A phone closing in this frame can still own the grid. Allow the normal
    -- half-second close debounce, but never replay into the next booking.
    if b.advisory and (appOpen or job or not Pref.values.demandAlerts or #J.queue>0
        or U.clock-b.at>3 or (b.stillIdle and not b.stillIdle())) then pending=nil return end
    if open then
        if not b.deferred then U.log("Banner deferred / "..b.title) end
        b.deferred=true
        b.closed=nil
        return
    end
    if b.deferred then
        b.closed=b.closed or U.clock
        if U.clock-b.closed<0.5 then return end
    end
    if b.retryAt and U.clock<b.retryAt then return end
    pending=nil
    -- Keep the full advice on Home and in Driver updates. The native heading is narrower.
    local heading=if b.title==pickupTitle then "No reachable pickups" else b.title
    local ok,id=pcall(banner,heading,b.body,b.taxi or J.taxiActive)
    if not ok then
        supported=nil
        -- An unavailable transport rejected the call before queueing. Never
        -- replay a successful submission or an ambiguous native error.
        local unavailable=tostring(id):find("call failed: unavailable",1,true)
        local retries=b.retries or 0
        if unavailable and retries<3 and U.clock-b.at<12 then
            b.retries=retries+1
            b.retryAt=U.clock+0.5*2^retries
            pending=b
            U.log("Phone transport unavailable / retry "..b.retries.." / "..heading)
            return
        end
        U.log("Phone notification rejected / "..tostring(id))
    end
    if (not ok or not id) and b.title:find("^RydeTaxi ") then
        -- Keep one inbox receipt even if the native phone is unavailable.
        local detail=b.body:match("^%$%d+ deducted%.") or b.body
        if b.body:find("collision waiver",1,true) then detail="Waiver covered the repair ($0)" end
        J.notify(b.title,detail,false,nil,nil,nil,true)
    end
    U.log(string.format("Banner %s / %s / delay=%.1fs",if ok and id then "queued id="..tostring(id)
        else "unavailable",b.title,U.clock-b.at))
end
-- Rotate each situation separately without consuming gameplay randomness.
local pickupLines={
    waiting={"Hey, I'm here! I'll keep an eye out for you.", "Hi! I'm ready when you are.", "I'm here. Give me a wave when you pull up!"},
    door={"Hey, I'm by the entrance.", "I'm just outside the door. See you in a sec!", "I'll wait by the door for you."},
    walking={"Hey, I'm walking over now.", "On my way over. See you in a sec!", "Just heading over to meet you!"},
    terminal={"We've just landed. We're waiting outside the terminal.", "We're all outside arrivals, ready for the hotel."},
    hotelTransfer={"We are outside the hotel entrance.", "Our group is ready at the hotel."},
    hotel={"We're outside the hotel, ready for the airport.", "We've checked out. See you at the hotel entrance!"},
    group={"Hey, we're here!", "We're ready. We'll keep an eye out for you.", "Hi! We're together at pickup. See you soon!"}
}
-- Shuffle each category without touching the dispatch RNG. Remember text across edits.
local seed=1
if vise.time and vise.time.clock then seed=1+math.floor(vise.time.clock()*1000000)%2147483646 end
local bags,last={},{}
local function choose(key)
    local lines=Pref.messages[key] or pickupLines[key]
    local bag=bags[key]
    if not bag or bag.source~=lines or #bag==0 then
        bag=table.clone(lines)
        bag.source=lines
        bags[key]=bag
        for i=#bag,2,-1 do
            seed=seed*48271%2147483647
            local j=1+seed%i
            bag[i],bag[j]=bag[j],bag[i]
        end
        if #bag>1 and bag[#bag]==last[key] then bag[1],bag[#bag]=bag[#bag],bag[1] end
    end
    last[key]=table.remove(bag)
    return last[key]
end
-- Format once before the feed/banner split. Never re-parse inserted user or game text.
render=function(key,fallback,field)
    if not Pref.messages[key] then return fallback end
    local text=choose(key):gsub("{(%w+)}",function(name)
        return if name=="driver" then P.name() else field
    end)
    if #text>96 or text:find("[{}]") then return fallback end
    return text
end
function J.passenger(j)
    local key=if j.info.kind=="Group" and not j.reduced then "group" elseif j.porch then "door"
        elseif j.walking then "walking" else "waiting"
    if key=="group" and j.info.party and j.info.rideId=="RydeVans" then
        local custom=Pref.messages.group
        -- Respect custom group text, including live edits. The unmodified
        -- two-line example is equivalent to the built-in defaults.
        if not custom or (#custom==2 and custom[1]==pickupLines.group[1] and custom[2]==pickupLines.group[3]) then
            key=if j.info.displayPurpose=="Hotel transfer" then "hotelTransfer" elseif j.info.context.arriving then "terminal" else "hotel"
        end
    end
    local body=choose(key):gsub("{driver}",P.name())
    -- Preserve custom files, including the two old shipped examples on disk.
    if key=="group" and (j.info.pax or 0)>=3 then
        if body=="Hey, we're both here!" then body="Hey, we're all here!" end
        if body=="Hi! There are two of us. See you soon!" then body=if j.info.pax==3 then "Hi! There are three of us. See you soon!" else "Hi! There are "..j.info.pax.." of us. See you soon!" end
    end
    J.message(if j.third and j.info.kind=="Shared" then "Third passenger" elseif j.first then render("second_passenger_title","Second passenger") else render("passenger_title","Passenger"),body,j)
end
local memory = {}
local head = "pro_history_count"
local writable = true
local function get(k)
    local ok,v = pcall(function() return vise.storage.get(k) end)
    if not ok then writable = false end
    return ok and v or nil
end
local sessions={}
local prefix=""
local function restore()
    prefix=if P.id==1 and P.revision(1)==0 then "" else "p"..P.id.."_"..P.revision(P.id).."_"
    head=prefix.."pro_history_count"
    J.count=0
    memory={}
    writable=true
    if P.dev() then return end
    local meta = get(head)
    if type(meta) == "table" and type(meta.n) == "number" and meta.n >= 0 and meta.n % 1 == 0 then
        J.count = meta.n
    elseif meta ~= nil then
        writable = false
    end
end
restore()
function J.switch(old,reset)
    J.taxiActive=false
    table.clear(bags)
    if reset then sessions[old]=nil
    else sessions[old]={count=J.count,memory=memory,writable=writable,head=head,prefix=prefix} end
    table.clear(J.queue)
    J.clearMessages()
    local state=sessions[P.id]
    if state then
        J.count,memory,writable,head,prefix=state.count,state.memory,state.writable,state.head,state.prefix
    else restore() end
end
-- Only these notices also reach the phone. Keep queue and receipt identities stable.
local phoneTitles={
    ["Ride complete"]="ride_complete_title", ["Dispatch suspended"]="dispatch_suspended_title",
    ["Suspension ended"]="suspension_ended_title", ["Second pickup"]="second_pickup_title",
    ["Rider waiting"]="rider_waiting_title",
}
-- Capture the job on the HUD event itself. The ride may have ended by display time.
function J.jobNotice(record,title,detail,warning,value,template,field)
    local taxi=record and record.row and record.row.service=="RydeTaxi"
    J.notify(title,detail,warning,value,template,field,taxi)
end
function J.notify(title, detail, warning, value, template, field,taxi)
    taxi=taxi or J.taxiActive
    -- Never rewrite financial amounts, warnings or directions.
    if Pref.values.humour and not warning then
        if title=="Booking missed" and detail=="No rating penalty" then
            detail="They walked. No rating penalty"
        elseif title=="At pickup" and detail=="Wait for the passenger" then
            detail="Give your rider a moment"
        end
    end
    local q = J.queue
    -- Discard obsolete notices if a trip ends or a new urgent event supersedes them.
    if title=="At pickup" or title=="Passenger onboard" or title=="Ride complete" or title=="Both riders aboard" or title=="5 riders aboard" or title=="4 riders aboard" or title=="3 riders aboard" or title=="2 riders aboard" or title=="Driver cancelled"
        or title=="Damage cancellation" or title=="Passenger cancelled" or title=="Pickup cancelled" or title=="Interrupted"
        or title=="Grace period" or title=="Late pickup" or title=="Booking accepted" or title=="Unconfirmed" then
        for i=#q,1,-1 do
            local name=q[i].title
            local riderNotice=name=="Rider 2 unavailable" and (title=="At pickup" or title=="Passenger onboard")
            if not riderNotice and name~="History storage unavailable" and name~="Driver rating" then table.remove(q,i) end
        end
    end
    -- Keep the impact and fare cap readable if cornering triggers on the next sample.
    if title=="Passenger concerned" then
        for _,pending in q do
            if pending.title=="Vehicle damaged" or pending.title=="One major hit left" then return end
        end
    end
    local last = q[#q]
    if last and last.title == title and last.detail == detail and last.value == value and last.taxi==(taxi==true) then return end
    if warning and title~="History storage unavailable" then
        for i=#q,1,-1 do
            local t=q[i].title
            if t~="History storage unavailable" and t~="Driver rating" and t~="Ride complete" then table.remove(q,i) end
        end
    end
    local phoneTitle=phoneTitles[title]
    if phoneTitle then
        local body=if template then render(template,detail,field) else detail
        -- Keep the verified total separate from editable templates. Match
        -- only the original and current stock lines, preserving custom text.
        if template=="test_fare" and (not string.find(body,"No payout",1,true)
            or body=="Test fare "..tostring(field).." / No payout") then body=detail end
        if title=="Ride complete" and value then
            local earned=if value=="$0" then "No payout" else "You earned "..value:gsub("^%+","")
            if template=="payment" and (body=="Payment confirmed" or body=="Payment confirmed.") then
                body=earned.."."
            elseif template=="payment_deductions" and field and
                (body=="After "..field.." in deductions" or body=="Deductions totaled "..field..".") then
                body=earned.." after "..field.." in deductions."
            elseif template=="payment_bonus" and field and
                (body=="Includes "..field.." bonus" or body=="Your bonus was "..field..".") then
                body=earned..", including your "..field.." bonus."
            elseif template=="payment_incentive" and field and
                (body=="Includes "..field.." incentive" or body=="Your incentive was "..field..".") then
                body=earned..", including your "..field.." incentive."
            else
                body=earned..". "..body
            end
        end
        record(render(phoneTitle,title),body,false,nil,taxi)
    end
    if #q >= 4 then table.remove(q,1) end
    q[#q+1] = {title=title,detail=detail or "",warning=warning,value=value,taxi=taxi==true,untilAt=0}
    U.log("notice " .. title .. " / " .. (detail or "") .. (if value then " / "..value else ""))
end
function J.current()
    local q = J.queue
    if q[1] and q[1].untilAt > 0 and U.clock >= q[1].untilAt then table.remove(q,1) end
    if q[1] and q[1].untilAt == 0 then q[1].untilAt = U.clock + 2.7 end
    return q[1]
end
local function key(n) return prefix.."pro_trip_" .. tostring(n) end
local function store(k, v)
    if not writable then return false end
    local ok, done = pcall(function() return vise.storage.set(k, v) end)
    return ok and done == true
end
local function persist(row, first)
    local n = row.id
    if P.dev() then memory[n]=row return true end
    local k = key(n)
    if first and writable and get(k) ~= nil then writable = false end
    if not store(k,table.clone(row)) or (first and not store(head,{n=n})) then
        writable = false
        memory[n] = row
        J.notify("History storage unavailable","New receipts are session only",true)
        return false
    end
    return true
end

-- A missing index after the first row write must not reopen paid intake
-- on restart. Never infer a successful deposit from the receipt itself.
function J.indexed(state,ticket)
    if P.dev() then return true end
    if not writable then return false end
    local meta=get(head)
    if not writable or not (meta==nil and J.count==0 or type(meta)=="table" and meta.n==J.count)
        or get(key(J.count+1))~=nil or not writable then return false end
    if J.count==0 then return state==nil end
    local row=get(key(J.count))
    if not writable or type(row)~="table" or row.id~=J.count or type(row.status)~="string" then return false end
    if not state then return true end
    return state.row.id==J.count and state.ticket==ticket and row.status=="Interrupted"
        and row.gross==ticket.gross and row.date==state.row.date
end
function J.read(n)
    local row = memory[n] or (not P.dev() and get(key(n)))
    if type(row) ~= "table" or row.id ~= n or type(row.status) ~= "string" then return nil end
    if n==J.count and row.status=="Completed" and require("rydeme/storage/stats").unresolved(n) then
        row=table.clone(row)
        row.status="Unconfirmed"
        row.reason="Check payment and history"
    end
    return row
end
local function clock(field)
    local ok,v=U.call(field,"->i32")
    if ok and type(v)=="number" then return v end
    return 0
end
function J.grace(stars,reviews)
    if reviews>0 and (tonumber(string.format("%.2f",stars/reviews)) or 0)>=C.minimumRating then return C.grace end
    return 0
end
-- Developer comparison samples live only for the current shift. The receipt
-- stays the authority for money. Never put samples in the saved row.
function J.sampleShift()
    if not P.dev() or P.value(11)=="Off" then return nil end
    return {epoch=P.epoch,session=require("rydeme/locations/pick").session or 0,
        start=U.clock,offers=0,returns=0,reversals=0,retries=0,
        accepted=0,completed=0,total=0,other=0}
end

local function comparison(info)
    return info.test and info.kind=="Group" and (info.rideId=="RydeVans" or info.rideId=="Economy XL")
end

function J.sampleOffer(m,info)
    if not comparison(info) then m.other+=1 return end
    if m.service and m.service~=info.rideId then m.mixed=true end
    m.service=info.rideId
    m.offers+=1
    if info.returnKind=="curb" or info.returnKind=="reverse" then m.returns+=1 end
    if info.returnKind=="reverse" then m.reversals+=1 end
end

function J.sampleStart(m,j,at,approach,drop)
    if not comparison(j.info) or not j.ticket.simulated then return end
    if j.info.drops and #j.info.drops>1 then m.mixed=true end
    m.accepted+=1
    j.record.sample={last=at,empty=0,loaded=0,approach=approach,drop=drop,
        idle=U.clock-(m.lastEnd or m.start)}
end

-- Reuse the position already read by the ride tick. Distances are sampled
-- path lengths, distinct from the quoted road lengths.
function J.samplePosition(s,at)
    local t=s.sample
    if s.closed then return end
    local meters=U.distance(t.last,at)
    if t.depart then t.loaded+=meters else t.empty+=meters end
    t.last=at
end

function J.sampleEnd(m,j)
    m.lastEnd=U.clock
    local s=j.record
    local t=s.sample
    if not t then return end
    s.sample=nil
    if not P.dev() or m.epoch~=P.epoch then return end
    local r=s.row
    if r.status=="Completed" then m.completed+=1 m.total+=r.total end
    local function duration(a,b)
        return if a and b then math.max(0,b-a) else -1
    end
    -- VISE truncates each call at 256 bytes including the Partner prefix.
    -- Keep the financial outcome first. Require both numbered parts and their
    -- end markers before admitting a ticket to a timing comparison.
    local key=string.format("#%d %s session=%d",j.ticket.id,rideName(r.service),m.session)
    U.log(string.format("compare %s 1/2 %s pax=%d drops=%d quote=%d surge=%.2f supplement=%d late=%d damage=%d fuel=%d tip=%d rewards=%d net=%d end",
        key,r.status,r.riders,if j.info.drops then #j.info.drops else 1,r.gross,r.surge,j.info.supplement or 0,
        r.late,r.damage,r.fuel or 0,r.tip,(r.reward or 0)+(r.incentive or 0)+(r.distanceBonus or 0),r.total))
    U.log(string.format("timing %s 2/2 party=%s route=%d/%d return=%s plan_m=%.0f/%.0f driven_m=%.0f/%.0f idle_s=%.1f approach_s=%.1f board_s=%.1f ride_s=%.1f exit_s=%.1f active_s=%.1f end",
        key,j.info.party or "-",j.pickup.slot or 0,t.drop or 0,j.info.returnKind or "-",t.approach,j.ticket.meters,t.empty,t.loaded,t.idle,
        duration(s.start,s.arrivedAt),duration(s.arrivedAt,t.depart),duration(t.depart,t.paid),
        duration(t.paid,U.clock),U.clock-s.start+t.idle))
end

function J.sampleStop(m)
    if not P.dev() or P.epoch~=m.epoch or (m.offers==0 and m.retries==0) then return end
    local elapsed=U.clock-m.start
    U.log(string.format("compare shift service=%s active_s=%.1f offers=%d returns=%d reversals=%d retries=%d other=%d accepted=%d completed=%d net=%d net_per_min=%.2f session=%d end",
        rideName(m.service or "unknown"),elapsed,m.offers,m.returns,m.reversals,m.retries,m.other,m.accepted,m.completed,m.total,
        if elapsed>0 and m.offers>0 and m.other==0 and not m.mixed then 60*m.total/elapsed else -1,m.session))
end

function J.begin(ticket, info, meters,stars,reviews)
    J.count = J.count + 1
    local limit = math.ceil(C.base + math.max(0,meters)*C.perKm/1000) + (info.extra or 0)
    local date = string.format("%04d-%02d-%02d   %02d:%02d",clock("CLOCK::GET_CLOCK_YEAR"),
        clock("CLOCK::GET_CLOCK_MONTH")+1,clock("CLOCK::GET_CLOCK_DAY_OF_MONTH"),
        clock("CLOCK::GET_CLOCK_HOURS"),clock("CLOCK::GET_CLOCK_MINUTES"))
    local row = {id=J.count, service=ticket.name, rate=ticket.rate, km=ticket.meters/1000,
        car=info.car or "Vehicle", pickup=info.pickup, via=info.via, via3=info.via3, drop=if info.drops then info.drops[#info.drops].name else info.destination,
        stop1=if info.drops then info.drops[1].name else nil,
        stop2=if info.drops and #info.drops==3 then info.drops[2].name else nil,
        kind=info.kind or (if info.via then "Shared" else "Solo"), riders=info.pax or (if ticket.pair then 2 else 1),
        date=date, status="Interrupted", reason="No final receipt", total=0,
        gross=ticket.gross or require("rydeme/economy/pay").estimate(ticket.meters,ticket.rate*(ticket.surge or 1)),
        surge=ticket.surge or 1, bonus=info.bonus or 0, demand=info.demand or "", extra=info.extra or 0,
        tip=0, late=0, damage=0, stars=0, duration=0, wait=0, limit=limit}
    local state={policy=Pref.policy(ticket.name),graceTime=J.grace(stars or 0,reviews or 0),cancelTime=C.cancelAfter,row=row, start=U.clock, left=limit, late=0, damage=0}
    state.ticket=ticket
    row.grace=state.graceTime
    persist(row,true)
    J.jobNotice(state,"Booking accepted","Head to "..info.pickup)
    return state
end
function J.nextPickup(s,meters,third)
    s.thirdPickup=third
    s.usedGrace=s.usedGrace or s.row.wait>s.row.limit or (s.left or 0)<0
    s.firstWait,s.firstLimit,s.firstLate=(s.firstWait or 0)+s.row.wait,(s.firstLimit or 0)+s.row.limit,s.late
    s.row.firstWait,s.row.firstLimit=s.firstWait,s.firstLimit
    s.pickupStart=U.clock
    s.pickupPrompt,s.pickupPromptShown=nil,nil
    s.row.limit=math.ceil(C.base+math.max(0,meters)*C.perKm/1000)
    s.left,s.arrived,s.grace,s.warned,s.legLate=s.row.limit,false,false,false,0
    s.arrivedAt=nil
    if third then
        local detail="2 riders aboard, head to "..s.row.via3
        J.message("Third pickup",detail)
        J.jobNotice(s,"Third pickup",detail)
    else J.jobNotice(s,"Second pickup","1 rider aboard, head to "..s.row.via,false,nil,"second_pickup",s.row.via) end
end
function J.time(t)
    local n=math.ceil(math.abs(t))
    return string.format("%02d:%02d",math.floor(n/60),n%60)
end
function J.timer(s)
    local left=s.left
    local mode=if left>=0 then "pickup" elseif -left<=s.graceTime then "grace" else "late"
    local seconds=math.ceil(if mode=="pickup" then left elseif mode=="grace" then s.graceTime+left
        else math.max(0,s.graceTime+s.cancelTime+left))
    if s.timerSecond~=seconds or s.timerMode~=mode or s.timerFee~=s.late then
        s.timerSecond,s.timerMode,s.timerFee=seconds,mode,s.late
        local time=J.time(seconds)
        s.timerValue=if seconds<600 then string.sub(time,2) else time
        s.timerText=if mode=="pickup" then "Pickup in "..time elseif mode=="grace" then "Grace "..time
            else string.format("Late -%d%%  /  Cancel in %s",s.late,time)
    end
    return s.timerText
end
-- The live clock owns timing and fees. Give the passenger the spare HUD
-- notice slot only for this leg, without queuing a phone or history entry.
local function pickupPrompt(s,late)
    if s.pickupPromptShown then return end
    local title="Passenger"
    if s.row.kind=="Group" then title="Group"
    elseif s.row.kind=="Shared" then
        title=if s.thirdPickup then "Third passenger" elseif s.pickupStart then "Second passenger" else "First passenger"
    end
    s.pickupPrompt={title=title,detail=if late then "I’m still waiting" else "Are you nearby?",
        late=late,untilAt=U.clock+2.7}
end
function J.approach(s, arrived)
    if s.arrived then return false end
    local elapsed=U.clock-(s.pickupStart or s.start)
    local late=elapsed-s.row.limit
    s.left=-late
    if late>=s.graceTime+s.cancelTime then return true end
    local fee=0
    if late>s.graceTime then fee=C.latePercent end
    if fee~=(s.legLate or 0) then
        s.legLate=fee
        s.late=math.max(s.firstLate or 0,fee)
        if not arrived then pickupPrompt(s,true) end
    elseif not arrived and late>0 and late<=s.graceTime and not s.grace then
        s.grace=true
        J.jobNotice(s,"Grace period","Reach pickup to avoid a deduction",true)
    elseif not arrived and late>=-30 and late<=0 and not s.warned then
        s.warned=true
        pickupPrompt(s,false)
    end
    if arrived then
        s.arrived=true
        s.arrivedAt=U.clock
        s.row.wait=math.floor(elapsed)
        -- Shared has a separate clock and one boarding tracker per stop.
        -- A late charge is a financial warning, not a routine arrival.
        if fee>0 then
            J.jobNotice(s,"At pickup","Late pickup, -"..fee.."% fare",true)
        elseif s.row.kind~="Shared" then
            J.jobNotice(s,"At pickup",if s.row.kind=="Group" then "Wait for boarding" else "Wait for the passenger")
        end
    end
    return false
end
function J.net(s,gross,tip,stars)
    if not s then return gross,tip,stars,0,0 end
    -- Round against the quote, then apply in receipt order up to the remaining fare.
    local late=math.min(gross,math.floor(gross*s.late/100+0.5))
    local damage=math.min(gross-late,math.floor(gross*s.damage/100+0.5))
    if s.damage>=25 then tip=0 end
    stars=math.min(stars,s.starCap or 5)
    if s.comfort and (not s.row or s.row.service~="Saver") then
        if s.comfort<50 then stars=math.min(stars,3) end
        if s.comfort<25 then stars=math.min(stars,2) end
    end
    local fuel=math.min(gross-late-damage,math.floor(gross*(s.fuelFee or 0)/100+0.5))
    return math.max(0,gross-late-damage-fuel),tip,stars,late,damage,fuel
end
function J.finish(s,status,reason,result,review,rating)
    if not s or s.closed then return end
    if s.claim and (P.id~=s.claim.owner or P.epoch~=s.claim.epoch or P.revision(P.id)~=s.claim.revision
        or s.row.id~=s.claim.receipt or s.row.id~=J.count) then return false end
    s.closed=true
    local row=s.row
    if s.comfort then row.comfort=math.floor(s.comfort) end
    if s.minComfort then
        row.minimum=math.floor(s.minComfort)
        row.incidents=s.incidents or 0
    end
    row.arrival=if s.arrived then (if s.late>0 then "Late" elseif row.wait>row.limit or (s.left or 0)<0 then "Grace" else "On time") else "Not reached"
    if s.baseline then
        row.loss=if s.worstLoss then math.floor(s.worstLoss*10)/10 else nil
        row.impacts=if s.worstLoss then s.impacts or 0 else nil
        row.corners=if s.policy.turns then s.corners or 0 else nil
        row.fast=if s.policy.speed then s.speedSeconds or 0 else nil
        row.cap=s.ceiling
    end
    if s.journey then
        row.journey=s.journey.status
        row.traffic=math.floor(s.journey.traffic)
        row.target=s.journey.base
        row.reward=0
    end
    row.status=status
    row.reason=reason
    row.duration=math.floor(U.clock-s.start)
    if not s.arrived then row.wait=math.floor(U.clock-(s.pickupStart or s.start)) end
    if s.firstWait then
        row.wait+=s.firstWait
        row.limit+=s.firstLimit
        if row.arrival=="On time" and (s.usedGrace or s.firstWait>s.firstLimit) then row.arrival="Grace" end
    end
    row.stars=review or 0
    if result then
        -- Keep the original quote indexed until the payment claim has been
        -- reserved. Only the completed receipt includes verified waiting.
        if row.service=="RydeTaxi" and result.gross then
            row.quoted,row.gross=row.gross,result.gross
            row.waiting,row.counter=result.waiting,result.counter
        end
        row.reward=result.reward or 0
        row.incentive=result.incentive or 0
        if row.stop1 then row.completedStops=if row.stop2 then 3 else 2 end
        if (result.distanceBonus or 0)>0 then row.distanceBonus=result.distanceBonus end
        row.total=result.fare+result.tip+row.reward+row.incentive+(row.distanceBonus or 0)
        row.tip=result.tip
        row.late=result.late
        row.fuel=result.fuel or 0
        row.damage=result.damage
        row.stars=result.stars
        -- J.begin locked the quote. Retain assessed rates separately from applied dollars.
        row.latePercent,row.damagePercent,row.fuelPercent=s.late,s.damage,s.fuelFee or 0
    end
    local stored=persist(row,false)
    if result and s.claim then
        local receipt=if stored then get(key(row.id)) else nil
        if not (type(receipt)=="table" and receipt.id==s.claim.receipt and receipt.status=="Completed"
            and receipt.total==s.claim.due and J.indexed() and require("rydeme/storage/stats").complete(s.claim)) then
            -- A confirmed money movement is not permission to reconstruct
            -- an incomplete archive. Keep the claim and surface the error.
            row.status="Unconfirmed"
            row.reason="Check payment and history"
            memory[row.id]=row
            J.jobNotice(s,row.status,row.reason,true)
            return false
        end
    end
    local detail=reason
    if result then
        local fees=row.late+row.damage+row.fuel
        detail=if row.incentive>0 then "Your incentive was $"..row.incentive.."."
            elseif row.reward>0 then "Your bonus was $"..row.reward.."."
            elseif fees>0 then "Deductions totaled $"..fees.."." else "Payment confirmed."
    end
    if result and result.simulated then detail="Test fare $"..row.total..". No payout." end
    if result then
        local key,amount="payment",nil
        local fees=row.late+row.damage+row.fuel
        if result.simulated then key,amount="test_fare",row.total
        elseif row.incentive>0 then key,amount="payment_incentive",row.incentive
        elseif row.reward>0 then key,amount="payment_bonus",row.reward
        elseif fees>0 then key,amount="payment_deductions",fees end
        J.jobNotice(s,"Ride complete",detail,false,if result.simulated then nil elseif row.total==0 then "$0" else "+$"..row.total,
            key,if amount then "$"..amount else nil)
    else
        J.jobNotice(s,status,if status=="Pickup cancelled" then "Unsafe area"
            elseif status=="Unconfirmed" then "Check your payment records." else detail,true)
    end
    if row.stars>0 then
        J.jobNotice(s,"Driver rating",if result then "Passenger review" else "Cancellation rating",false,row.stars.." of 5")
    end
    return true
end
function J.advice(r)
    if r.status=="Damage cancellation" or (r.loss or 0)>=1 then return "Leave more space to avoid collisions" end
    if r.reason=="Pickup deadline exceeded" or (r.late or 0)>0 then return "Head directly to pickup to avoid late fees" end
    if (r.fast or 0)>0 then return "Ease off earlier on long straights" end
    if r.journey and r.reward==0 and r.status=="Completed" and r.journey~="On time" then return "Stay on route and keep a steady pace" end
    if (r.corners or 0)>0 then return "Slow down before turning" end
    if (r.impacts or 0)>0 then return "Give traffic a wider gap" end
    if r.status=="Driver cancelled" then return "Decline before accepting to protect rating" end
    if r.status~="Completed" or not r.arrival then return r.reason or r.status end
    return "Keep a steady pace and protect your tip"
end

-- Fetch at most ten flat receipts once when the driver opens Insights.
function J.insights()
    local v={n=0,done=0,stars=0,reviews=0,paid=0,fees=0,bonus=0,onTime=0,pickups=0,clean=0,samples=0}
    local issues,earnings={},{}
    local worst,best=0,-1
    for i=J.count,math.max(1,J.count-9),-1 do
        local r=J.read(i)
        if not r then continue end
        v.n+=1
        if (r.stars or 0)>0 then v.stars+=r.stars v.reviews+=1 end
        if r.arrival and r.arrival~="Not reached" or r.reason=="Pickup deadline exceeded" then
            v.pickups+=1
            if r.arrival=="On time" then v.onTime+=1 end
        end
        if r.loss and r.impacts then
            v.samples+=1
            if r.loss<0.25 and r.impacts==0 then v.clean+=1 end
        end
        if r.status=="Completed" and r.total then
            v.done+=1
            v.fees+=(r.damage or 0)+(r.late or 0)+(r.fuel or 0)
            v.bonus+=r.bonus or 0
            v.paid+=r.total
            local name=rideName(r.service)
            earnings[name]=(earnings[name] or 0)+r.total
            if earnings[name]>best then best=earnings[name] v.top=name end
        end
        if (r.impacts or 0)+(r.fast or 0)+(r.corners or 0)+(r.late or 0)>0 or r.reason=="Pickup deadline exceeded" or r.status=="Damage cancellation" then
            local hint=J.advice(r)
            issues[hint]=(issues[hint] or 0)+1
            if issues[hint]>worst then worst=issues[hint] v.tip=hint end
        end
    end
    return v
end
return J
