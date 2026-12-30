local api=vise.gameui.phone
-- The host may attach its phone API after the script starts.
do
    local saved=vise.gameui.phone
    local app=loaders["rydeme/ui/app"]()
    local count=0
    vise.gameui.phone=nil
    app.tick()
    vise.gameui.phone={}
    app.tick()
    vise.gameui.phone.app_add=function(key)
        check(key=="RdyeMe","preserve launcher key on delayed setup")
        count+=1
        return 7
    end
    app.tick()
    app.tick()
    check(count==1,"late phone API registers exactly one tile")
    vise.gameui.phone=saved
end
local pref=require("rydeme/storage/preferences")
local token,claims,pops=0,0,0
local filling,slot,generation=false,0,0
api.screen_state=function()
    return {home_active=phone,home_fill_active=filling,focused_slot=slot,home_fill_generation=generation,
        native_overlay_busy=token~=0,overlay_token=token}
end
api.overlay_set=function(id,on)
    if on then
        check(token==0,"never replace another overlay")
        claims+=1
        token=id
    elseif id==token then token=0 end
    return true
end
local native=vise.native.call
vise.native.call=function(name,...)
    if name=="UIEVENTS::EVENTS_UI_POP_MESSAGE" then pops+=1 end
    return native(name,...)
end
local quickIndex
for i,item in pref.items do if item[1]=="quickPhone" then quickIndex=i end end
check(pref.values.quickPhone==true,"default on without saved choice")
check(pref.configure(quickIndex,1) and not loaders["rydeme/storage/preferences"]().values.quickPhone,"saved off overrides default")
open()
selectRow()
close()
frame()
phone=true frame()
check(claims==0,"disabled while online")
check(pref.configure(quickIndex,1) and pref.values.quickPhone,"enable shortcut")
frame()
check(claims==0,"no takeover mid-session")
close() frame()
local overlay=api.overlay_set
api.overlay_set=nil
phone=true frame()
check(claims==0,"unavailable overlay leaves Home alone")
api.overlay_set=overlay
close() frame()
phone=true filling=true slot=-1 frame()
check(claims==0,"wait for fill")
filling=false frame()
check(claims==0,"no stale focus or unfinished opening")
generation+=1 table.clear(lines) frame()
slot=0
check(claims==1 and lines["You're Online"],"opens online Home")
-- Exercise the online overlay through the same navigation path as manual entry.
do
    local connected,call=vise.input.pad_connected,vise.native.call
    local down,reads={},0
    vise.native.call=function(name,sig,group,control,...)
        if name=="PAD::IS_CONTROL_PRESSED" then
            reads+=1
            return group==2 and down[control]==true
        end
        return call(name,sig,group,control,...)
    end
    local function screen(expected)
        table.clear(lines)
        frame(.05)
        check(token~=0 and claims==1 and lines[expected],"quick overlay expected "..expected)
    end
    vise.input.pad_connected=function() return true end
    for _=1,6 do screen("You're Online") end
    check(reads==0,"no native fallback polling while connected")
    down[4]=true
    vise.input.pad_connected=function() return false end
    screen("You're Online")
    check(reads==12,"one sample per group and navigation control")
    down[4]=false
    screen("You're Online")
    down[3],down[4]=true,true
    screen("You're Online")
    down[3],down[4]=false,false
    screen("You're Online")
    down[4]=true
    screen("RydeBike")
    screen("RydeBike")
    down[4]=false
    screen("RydeBike")
    down[3]=true
    screen("You're Online")
    vise.native.call,vise.input.pad_connected=call,connected
end
for _,input in {13,"A"} do
    tabs(3)
    check(lines["RydeME (WIP)"],"quick rentals service selector")
    table.clear(lines)
    move(input)
    check(lines.Sojourn and lines["Reserve taxi"],"open gallery without Home action "..tostring(input))
    event(0xE15DE0A1)
    check(not require("rydeme/dispatch/tiers").rentalSummary().pending,"no duplicate selection")
    tabs(-3)
end
local before=pops
back() frame()
check(token==0 and claims==1 and pops==before+1,"Back restores native grid once")
-- Both VISE queries read phone_home. Rebuild the grid and lose focus
-- without manufacturing a distinct handset signal.
filling=true slot=-1 frame()
generation+=1 filling=false frame()
slot=0 frame()
check(token==0 and claims==1,"grid rebuild after Back does not reclaim Home")
close() frame()
token=123 phone=true frame()
token=0 frame()
check(claims==1,"respect existing overlay")
close() frame()
phone=true frame()
check(claims==2,"next opening")
-- VISE 1.2.0 clears the overlay on grid clear and fill completion.
-- Deliver a queued Select as ownership disappears, before the new grid.
local app=require("rydeme/ui/app")
local oldPops=pops
check(token~=0 and app.isOpen() and Ride.on_shift(),"online overlay owns Home before rebuild")
token=0 filling=true slot=-1
event(0xE4985CC2)
check(not pending and pops==oldPops and not app.isOpen() and Ride.on_shift() and not Ride.on_ride(),
    "lost overlay cannot act on or consume a stale Select")
check(token==0 and claims==2,"no claim during refill")
generation+=1 filling=false token=0 frame()
slot=0 frame()
check(token==0 and claims==2 and not app.isOpen(),"refill leaves native Home in control for this opening")
close() frame()
phone=true frame()
check(claims==3 and token~=0 and app.isOpen(),"reopening after refill restores Quick Phone")
token=123 frame()
check(token==123 and claims==3 and not app.isOpen(),"do not release a different overlay after losing ownership")
token=0 frame()
check(claims==3,"no reclaim after another overlay leaves")
close() frame()
phone=true frame()
check(claims==4,"confirmed close restores eligibility")
event(0xDE4D21CB) frame()
check(token==0 and claims==4,"consume grid close as Back")
phone=false frame()
phone=true frame()
check(claims==5,"reopen without close event")
phone=false frame()
check(token==0,"release after missed close")
phone=true frame(1)
table.clear(lines)
event(0xE15DE0A1) frame()
check(lines["You're Offline"],"grid Open selects Go Offline")
check(table.concat(logs,"\n"):find("Quick Phone Access: press (E15DE0A1)",1,true),"Quick Phone Open event traced")
back() close() frame()
phone=true frame()
check(claims==6 and token==0,"offline opens native grid")
print("Quick Phone Access",checks)
