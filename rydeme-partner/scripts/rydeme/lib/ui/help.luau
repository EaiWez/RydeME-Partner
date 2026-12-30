--!nonstrict
-- Native translation of rydeme-help-centre-v2.html. Keep text in the phone font atlas.
local Phone=require("rydeme/ui/phone")
local Config=require("rydeme/core/config")
local I18n=require("rydeme/core/i18n")
local H={}
-- Keep each short example tied to its catalogue model. Live checks still apply.
H.exampleModels={
    Moto={model="0x10D323D555AC74DB",label="Sanchez"}, -- vise-validate: model-hash
    Saver={model="0x81BDC927EE9C8D03",label="Bison"}, -- vise-validate: model-hash
    Economy={model="0xBF0A70C52349C98F",label="Stanier G2"}, -- vise-validate: model-hash
    ["Economy XL"]={model="0xBCAF15C845737BDD",label="Vivanite"}, -- vise-validate: model-hash
    Premium={model="0xAC66DA55BED1EB5F",label="Baller"}, -- vise-validate: model-hash
    ["Premium XL"]={model="0x96CED66C211414ED",label="Aleutian"}, -- vise-validate: model-hash
    Executive={model="0xFC18BB001EEEAB2F",label="Schafter S"}, -- vise-validate: model-hash
}
H.vehicleExamples=setmetatable({},{__index=function(_,name)
    local example=H.exampleModels[name]
    return if example then I18n.f("e.g. {1}",example.label) else nil
end})
function H.fareLabel(rate)
    local amount=string.format("%.2f",rate):gsub("0$","")
    return I18n.f("{1}x fare",amount)
end
H.descriptions={
    RydeVans="Vapid Shuttle only",
    Moto="Motorcycle ride",Saver="Budget ride",Economy="Everyday ride",
    ["Economy XL"]="Larger SUV/MPV / up to 3",Premium="Premium ride",
    ["Premium XL"]="Larger premium / up to 3",Executive="Executive ride",
}
H.pool="2 or 3 pickups, up to 3 destinations."
local services={}
for _,service in Config.services do
    table.insert(services,{name=Config.rideName(service.name),description=H.descriptions[service.name]})
end
table.insert(services,{name="RydeVans",description=H.descriptions.RydeVans})
local topics={
    {title="Getting started",icon="power",
        {"How do I start receiving rides?","Enter an eligible vehicle, select your preferred ride types and go online. We'll notify you when a booking becomes available."},
        {"Can I use RydeME while walking?","Yes. You can review your earnings, manage your preferences and check your progress. New bookings require an eligible vehicle."},
    },
    {title="Rides and vehicles",icon="car",
        {"Why are some ride types locked?","Your vehicle, its condition and your rating affect access. Enable a lower ride type to rebuild your rating."},
        {"Can I accept multiple passengers?","XL means a larger vehicle. Ordinary Group has 2 or 3 passengers; RydeVans has 4 or 5. RydePool has {1} Passenger counts exclude the driver."},
        {"What do the ride types mean?",lines=services},
    },
    {title="Earnings and payments",icon="money",
        {"How are fares calculated?","Fares reflect distance, ride type and demand. Longer pickups, groups and RydePool pay extra. Reviews affect tips."},
        {"Why was my payout reduced?","Late pickups, vehicle damage and other applicable deductions can reduce your final payout. Review your receipt for a breakdown."},
    },
    {title="Ratings and membership",icon="star",
        {"How can I improve my rating?","After 10 rides, ratings below 4.20 get local trips. Drive smoothly and arrive on time to unlock longer rides."},
        {"How do I upgrade my membership?","Complete rides to progress through membership levels. Visit Career to review your benefits and progress."},
    },
    {title="Dispatch and demand",icon="trend",
        {"What is surge pricing?","When demand increases, eligible bookings may offer higher fares."},
        {"Why am I waiting for bookings?","Your vehicle eligibility, enabled ride types and dispatch priority can affect how quickly you receive requests."},
    },
    {title="Safety and restrictions",icon="shield",
        {"Why is my account suspended?","Safety incidents can temporarily restrict your access to new bookings. Visit Safety history to review your restrictions."},
        {"When can I drive again?","Once your suspension expires and you meet the required safety conditions, you can resume receiving bookings."},
    },
    {title="Settings and preferences",icon="settings",
        {"Can I customize my gameplay?","Yes. Visit Settings to adjust your driving experience, including fares, difficulty and notifications."},
        {"Will changing profiles affect my progress?","Lucia and Jason maintain separate driving records. Safety restrictions are shared between both profiles."},
    },
}
local guide,service,vehicle
local tile,row,expanded,direct=0,0,0,false
function H.open(directEntry)
    guide=nil
    tile,row,expanded,direct=1,0,0,directEntry
end
function H.close()
    guide=nil
    tile,row,expanded,direct=0,0,0,false
end
function H.active() return tile>0 end
function H.back()
    if guide then guide=nil return true end
    if row>0 then row,expanded=0,0 return true end
    local stay=not direct
    H.close()
    return stay
end
function H.select()
    if guide then
        local nextPage=math.ceil(vehicle/5)*5+1
        vehicle=if nextPage>#guide[service].models then 1 else nextPage
    elseif row==0 then row=1
    elseif row==#topics[tile]+1 then H.back()
    else expanded=if expanded==row then 0 else row end
end
function H.move(dx,dy)
    if guide then
        if dx~=0 then service,vehicle=(service-1+dx)%#guide+1,1
        else vehicle=(vehicle-1+dy)%#guide[service].models+1 end
    elseif row>0 and tile==2 and dx>0 then
        guide,service,vehicle=require("rydeme/dispatch/tiers").guide(),1,1
    elseif row>0 then row=math.clamp(row+dy,1,#topics[tile]+1)
    elseif dy~=0 then
        if tile==7 and dy<0 then tile=5
        elseif tile+dy*2>0 then tile=math.min(7,tile+dy*2) end
    elseif tile<7 then
        tile=tile-(tile-1)%2+(if dx>0 then 1 else 0)
    end
end

local white,muted,purple,pink={244,235,255},{142,129,169},{159,78,247},{255,54,154}
local card,accent={3,2,5},{10,4,17}
local function wrap(text,width,size)
    local lines={}
    local line=""
    for word in text:gmatch("%S+") do
        local nextLine=if line=="" then word else line.." "..word
        if line~="" and Phone.width(nextLine,"regular",size)>width then
            table.insert(lines,line)
            line=word
        else line=nextLine end
    end
    table.insert(lines,line)
    return lines
end
-- Translate and wrap at draw time so a language change updates immediately.
local wrapped,wrappedLang={},nil
local function displayLines(q)
    local lang=I18n.active()
    if wrappedLang~=lang then table.clear(wrapped) wrappedLang=lang end
    local hit=wrapped[q]
    if hit then return hit end
    local lines={}
    if q.lines then
        for _,entry in q.lines do
            table.insert(lines,I18n.f("{1} / {2}",entry.name,I18n.t(entry.description)))
        end
    else
        lines=wrap(I18n.f(q[2],I18n.t(H.pool)),552,25)
    end
    wrapped[q]=lines
    return lines
end
function H.draw(a,label,glyph)
    local function box(x,y,w,h,on,fill)
        if not on and not fill and Phone.menu("panel",x,y,w,h,nil,a) then return end
        Phone.round_rect(x,y,w,h,22,if on then pink else {18,11,25},a)
        local b=if on then 4 else 2
        Phone.round_rect(x+b,y+b,w-2*b,h-2*b,20,fill or (if on then {23,7,40} else card),a)
    end
    local function icon(name,x,y)
        local safety=name=="shield"
        Phone.round_rect(x,y,52,52,15,if safety then {32,6,13} else {19,7,35},a)
        glyph(name,x+26,y+26,34,if safety then pink else purple,a)
    end
    Phone.round_rect(40,131,58,58,16,card,a)
    glyph("back",69,160,33,white,a)
    label(117,160,I18n.t("Help Centre"),40,520,white,a)
    if guide then
        local g=guide[service]
        local item=g.models[vehicle]
        local page=math.ceil(vehicle/5)
        label(40,236,I18n.t("Vehicle Eligibility Guide"),34,608,white,a)
        box(40,284,610,103,false,accent)
        label(63,335,I18n.f("<   {1}   >",Config.rideName(g.name)),31,356,purple,a)
        Phone.line(626,335,I18n.f("{1} / {2}",service,#guide),"medium",23,muted,a,"right")
        for i=1,5 do
            local n=(page-1)*5+i
            local entry=g.models[n]
            if not entry then break end
            local y=412+(i-1)*82
            box(40,y,610,72,n==vehicle)
            label(65,y+36,entry.name,25,553,if n==vehicle then white else muted,a)
        end
        label(42,850,I18n.t("Potential Ride Types"),23,360,muted,a)
        Phone.line(647,850,I18n.f("Page {1} / {2}",page,math.ceil(#g.models/5)),"medium",21,muted,a,"right")
        label(42,895,table.concat(item.types," / "),25,605,white,a)
        if item.capacity>0 then
            label(42,946,I18n.f("Shuttle / {1} verified passenger seats",item.capacity),23,605,purple,a)
            label(42,987,I18n.t("Enable Group and select RydeVans while offline."),22,605,white,a)
        else
            local note=if g.name=="Economy XL" or g.name=="Premium XL"
                then "Larger SUV/MPV; up to 3 passengers, excluding driver."
                else "Catalogue classes; seats and live checks still apply."
            label(42,946,I18n.t(note),22,605,white,a)
            label(42,987,I18n.t("Unlisted cars may qualify for RydeLite or RydeGo."),22,605,muted,a)
        end
        label(42,1031,I18n.t("Ride Types checks doors, free seats, condition and rating."),21,605,muted,a)
        label(42,1084,I18n.t("Left / right service    Up / down model    Select next page"),20,605,purple,a)
        return
    end
    if row==0 then
        box(40,222,610,171,false,accent)
        icon("help",566,250)
        label(68,269,I18n.t("How can we help?"),35,466,white,a)
        Phone.line(68,320,I18n.t("Everything you need to know about"),"regular",24,muted,a)
        Phone.line(68,353,I18n.t("driving with RydeME."),"regular",24,muted,a)
        label(40,443,I18n.t("Browse by topic"),30,430,white,a)
        Phone.line(650,443,I18n.t("7 topics"),"medium",23,muted,a,"right")
        for i,t in topics do
            local x,y=40+(i-1)%2*313,485+math.floor((i-1)/2)*181
            local wide=i==7
            local w=if wide then 610 else 297
            box(x,y,w,if wide then 104 else 165,tile==i)
            icon(t.icon,x+18,y+(if wide then 26 else 16))
            glyph("chevron",x+w-32,y+(if wide then 52 else 42),27,muted,a)
            local tx,ty=x+(if wide then 90 else 17),y+(if wide then 36 else 98)
            label(tx,ty,I18n.t(t.title),24,if wide then 435 else 264,white,a)
            Phone.line(tx,ty+35,I18n.f("{1} questions",#t),"regular",21,muted,a,nil,"topics")
        end
        return
    end
    local t=topics[tile]
    box(40,224,610,137,false,if tile==6 then {20,4,9} else accent)
    icon(t.icon,62,266)
    label(140,269,I18n.t(t.title),33,482,white,a)
    if tile==2 then label(140,316,I18n.t("Right  /  Vehicle Eligibility Guide  >"),23,485,purple,a)
    else Phone.line(140,316,I18n.f("{1} questions  /  Choose a question",#t),"regular",23,muted,a) end
    local y=if tile==2 then 380 else 395
    for i=1,#t do
        local q=t[i]
        local lines=if expanded==i then displayLines(q) else nil
        local h=if expanded==i then 120+35*#lines elseif tile==2 then 84 else 100
        box(40,y,610,h,row==i)
        label(66,y+50,I18n.t(q[1]),26,510,white,a)
        Phone.rect(595,y+48,24,4,purple,a)
        if expanded~=i then Phone.rect(605,y+38,4,24,purple,a)
        else
            for j,line in lines do Phone.line(66,y+75+35*j,line,"regular",Phone.fit(line,"regular",25,552),muted,a) end
        end
        y+=h+(if tile==2 then 10 else 20)
    end
    box(40,y,610,84,row==#t+1)
    glyph("back",84,y+42,30,purple,a)
    label(115,y+42,I18n.t("All topics"),26,460,white,a)
end
return H
