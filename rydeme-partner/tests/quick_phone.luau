local api=vise.gameui.phone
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
check(pref.values.quickPhone==true,"default on without saved choice")
check(pref.configure(#pref.items-1,1) and not loaders["rydeme/storage/preferences"]().values.quickPhone,"saved off overrides default")
open()
selectRow()
close()
frame()
phone=true frame()
check(claims==0,"disabled while online")
check(pref.configure(#pref.items-1,1) and pref.values.quickPhone,"enable shortcut")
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
local before=pops
back() frame()
check(token==0 and claims==1 and pops==before+1,"Back restores native grid once")
close() frame()
token=123 phone=true frame()
token=0 frame()
check(claims==1,"respect existing overlay")
close() frame()
phone=true frame()
check(claims==2,"next opening")
event(0xDE4D21CB) frame()
check(token==0 and claims==2,"consume grid close as Back")
phone=false frame()
phone=true frame()
check(claims==3,"reopen without close event")
phone=false frame()
check(token==0,"release after missed close")
phone=true frame(1)
table.clear(lines)
event(0xE15DE0A1) frame()
check(lines["You're Offline"],"grid Open selects Go Offline")
back() close() frame()
phone=true frame()
check(claims==4 and token==0,"offline opens native grid")
print("Quick Phone Access",checks)
