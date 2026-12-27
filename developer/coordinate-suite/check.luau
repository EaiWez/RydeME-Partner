check(V.enabled(),"Developer Shuttle setup")
close()
local function command(cmd,data)
    return vise.exports.call("rydeme.coordinates.v1",cmd,data)
end
local function input(n)
    return {stop=point,wait={x=point.x+4,y=point.y,z=point.z},count=n,purpose="Hospitality"}
end
local function resetWorld()
    for _,t in {roster,positions,requests,entered,seatOf,occupants,releases,exits} do table.clear(t) end
end
local function progress(key,expected)
    for i=1,700 do
        frame()
        local r=command("status")
        if r[key]==expected then return r end
        if not r.active then
            print(table.concat(logs," | ",math.max(1,#logs-9)))
            error(tostring(r.reason))
        end
    end
    error("Timeout "..key)
end
local beforeWrites,wallet= writes,credits
local offer=Offer.pending
Offer.pending=yes
check(command("spawn",input(1)).spawn=="blocked","pending offer")
Offer.pending=offer
services.active={}
check(command("spawn",input(1)).spawn=="blocked","service")
services.active=nil
local dev=P.dev
P.dev=function() return false end
check(command("spawn",input(1)).spawn=="blocked","normal driver")
P.dev=dev
local far=input(2)
far.wait.z+=5
check(command("spawn",far).spawn=="blocked","another deck")
local van=V.enabled
V.enabled=function() return false end
check(command("spawn",input(4)).spawn=="blocked","restricted seats")
V.enabled=van
check(command("spawn",input(6)).spawn=="blocked","count")
wrongDriver=true
check(command("spawn",input(2)).spawn=="blocked","driver")
wrongDriver=false
local busy=Ride.busy
Ride.busy=yes
check(command("spawn",input(3)).spawn=="blocked" and #requests==0,"booking lock")
Ride.busy=busy
check(command("spawn",input(2)).active,"start")
frame()
Ride.busy=yes
frame()
check(not command("status").active and not next(paths) and #requests==0,"stop mid search")
Ride.busy=busy
for n=1,5 do
    resetWorld()
    local r=command("spawn",input(n))
    check(r.active,r.reason)
    if n==4 then command("board") end
    r=progress("spawn","passed")
    check(#roster==n and r.spawned==n,"exact count")
    if n~=4 then
        check(not next(entered),"explicit boarding gate")
        command("board")
    end
    r=progress("board","passed")
    check(r.seated==n and not Ride.busy(),"verified all seats")
    command("clear")
    local mind=loaded["rydeme/passengers/mind"]
    mind.busy=function() return "ambient task" end
    for i=1,80 do frame() end
    mind.busy=nil
    for _,ped in roster do check(releases[ped]==1 and not cleanup.guard(ped),"released once") end
    check(not command("status").active and not next(occupants) and not next(paths),"clear")
    check(#errors==0,table.concat(errors," / "))
end
check(credits==wallet and writes==beforeWrites,"no settlement or save")
resetWorld()
local function checkPanel()
local seat=false
local movement,blocked=false,false
local map,nextId,deleted,global={},10,0,0
local function nativeTest(name,a,b,c,d)
    if name=="PED::IS_PED_IN_ANY_VEHICLE" and a=="player" then return true,seat end
    if name=="PAD::DISABLE_CONTROL_ACTION" then
        if b==0x4D8FB4C1 or b==0xFDA83190 then movement=true end
        if b==0x4CF871D0 then blocked=true end
        return true
    end
    if name=="MAP::BLIP_ADD_FOR_COORDS" then
        nextId+=1
        map[nextId]={x=b,y=c,z=d}
        return true,nextId
    end
    if name=="MAP::_BLIP_OVERRIDE_COLOUR" then map[a].color=c return true,true end
    if name=="HUD::SET_BLIP_SCALE" then map[a].scale=b return true,true end
    if name=="MAP::REMOVE_BLIP" then
        local id=buffer.readi32(a,0)
        if not map[id] then global+=1 end
        map[id]=nil
        deleted+=1
        buffer.writei32(a,0,0)
        return true
    end
    if name:find("SET_.-WAYPOINT") or name:find("GPS_ROUTE") then global+=1 end
end
local originalCall=vise.native.call
vise.native.call=function(name,sig,a,b,c,d,...)
    if name=="MAP::GET_BLIP_COORDS" and map[a] then return map[a].x,map[a].y,map[a].z end
    local handled,value=nativeTest(name,a,b,c,d)
    if handled then return value end
    if name=="ENTITY::GET_ENTITY_HEADING" then return 42.5 end
    if name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
        buffer.writef32(d,0,point.z)
        return true
    end
    if name=="PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING" then
        buffer.writef32(d,0,a+1) buffer.writef32(d,4,b) buffer.writef32(d,8,c)
        return true
    end
    return originalCall(name,sig,a,b,c,d,...)
end
local UI=require("ui_kit")
UI.draw.use("record")
local hostBlock=UI.input.block_game
UI.input.block_game=function() movement=true hostBlock() end
local raw,json,seq=nil,nil,0
local function click(id,value)
    seq+=1
    raw=require("menu_bridge").encode_json({seq=seq,session="mock",menu_id="rydeme_coordinates",item_id=id,
        type=if value==nil then "action" else "toggle",value=value})
end
local clock=0
vise.time.clock=function() return clock end
vise.menu={poll_cmd=function() return raw end,sync=function(s) json=s return true end}
local mainTick=tick
local f2=false
vise.input.is_down=function(k) return (k=="F2" and f2) or keys[k]==true end
local texts,peak={},0
-- Capture the first rendered glyph of each label, including the fallback
-- text path. Compare actual screen positions with each 444-wide row.
local bands,labels,pendingLabel={},{}
local originalRect,originalText=UI.draw.rect,UI.draw.text
UI.draw.rect=function(x,y,w,h,color,...)
    if x==32 and w==444 and h>=30 then
        table.insert(bands,{y=y,h=h,active=color[1]==239})
    end
    return originalRect(x,y,w,h,color,...)
end
vise.observe=function(str) texts[str]=true pendingLabel=str end
local function recordLabel(y)
    if pendingLabel then
        table.insert(labels,{name=pendingLabel,y=y,band=bands[#bands]})
        pendingLabel=nil
    end
end
UI.draw.text=function(str,x,y,...)
    recordLabel(y)
    return originalText(str,x,y,...)
end
local function checkLayout(title,results)
    check(texts[title],"expected browser screen "..title)
    local active,items,footer=0,0,0
    for _,v in labels do
        local b=v.band
        if not b then continue end
        check(v.y>=b.y and v.y<b.y+b.h,string.format("%s: %s at %.1f outside row %.1f..%.1f",
            title,v.name,v.y,b.y,b.y+b.h))
        if b.h==37 and not b.seen then
            items+=1
            if b.active then active+=1 end
            b.seen=true
        elseif b.h==61 then footer+=1 end
    end
    check(items>0 and items<=8 and footer==2,"rows and footer present")
    if results then check(active==1,"one selected result label") end
end
local image=UI.draw.image
local inter=0
UI.draw.image=function(pic,x,y,w,h,c,uv)
    if pic.name=="rydeme_survey_inter" then
        check(uv[1]>=0 and uv[2]>=0 and uv[3]<=1 and uv[4]<=1 and w>0 and h>0,"Inter atlas bounds")
        recordLabel(y)
        inter+=1
    end
    return image(pic,x,y,w,h,c,uv)
end
UI.keyboard=function() error("on-screen keyboard") end
click("enable",true)
vise.storage.keys=function() return {} end
loaders.rydeme_coordinates()
local client=tick
tick=mainTick
local function step(id,value)
    if id then click(id,value) end
    clock+=0.26
    table.clear(texts)
    table.clear(bands) table.clear(labels) pendingLabel=nil
    client(0.05)
    peak=math.max(peak,UI.draw.count())
end
step()
check(json:find("Disabled"),"no replay")
step("spawn")
check(#requests==0,"disabled")
keys.F5=true step() keys.F5=false step()
check(not UI.busy(),"F5 is free")
f2=true step() check(UI.busy(),"F2 opens")
f2=false step()
local function press(key)
    UI.input.set_test({[key]=true})
    step()
    UI.input.set_test({})
    step()
end
press("accept")
check(texts.On and texts["Off   /   Current"],"enable dropdown first")
press("back") check(texts.OFF and texts["COORDINATE TOOLS"],"cancel enable")
press("accept") press("accept")
check(json:find("Survey / Ready"),"F2 enable toggle")
local function typeKey(k)
    keys[k]=true step() keys[k]=false step()
end
local function typeText(s)
    local codes={[" "]="SPACE",["-"]="MINUS",[","]="COMMA",["."]="PERIOD"}
    for c in s:gmatch(".") do
        keys.SHIFT=c:match("%u")~=nil
        typeKey(codes[c] or c:upper())
    end
    keys.SHIFT=false
end
check(inter>0,"Inter font rendered")
check(texts["01   Location"] and texts["Saved locations"],"guided home")
check(blocked and not movement,"walking allowed, phone blocked")
seat=true step() check(movement,"normal controls in car") seat=false movement=false
keys.W=true press("up") keys.W=false
check(texts["1  /  7"],"WASD cannot move menu")
vise.input.pad_axis=function(axis) return if axis=="LY" then -1 else 0 end
press("down") check(texts["1  /  7"],"left stick cannot move menu")
vise.input.pad_axis=nil
press("down") press("accept")
press("accept")
typeText("River Hotex")
check(movement,"typing captures movement keys")
typeKey("BACK") typeText("l") typeKey("RETURN")
check(json:find("Name / River Hotel") and UI.busy(),"physical input")
press("accept") typeText("x") typeKey("ESCAPE")
check(not json:find("Hotelx"),"cancel")
press("down") press("left")
check(json:find("Category / Leisure"),"category wraps")
press("accept") press("down") check(texts.Other and texts.Airport,"category dropdown")
press("back") check(json:find("Category / Leisure"),"cancel list preserves category")
press("right") press("right") press("right")
check(json:find("Category / Hotel"),"category right")
press("down") press("accept")
check(texts["02   CAPTURE POINTS"],"step two")
press("right")
f2=true step() check(not UI.busy(),"F2 closes")
f2=false step()
check(UI.draw.count()>0,"HUD draw")
step("stop")
local current=loaded.vise_helpers.current_vehicle
loaded.vise_helpers.current_vehicle=function() return nil end
positions.player=input(5).wait
positions.player.z+=1
step("wait")
positions.player={x=point.x+10,y=point.y,z=point.z}
step("entrance")
positions.player=nil
loaded.vise_helpers.current_vehicle=current
local pins=0
UI.hooks.player_pos=function() return point.x,point.y,point.z end
UI.hooks.world_to_screen=function() pins+=1 return 0.5,0.5 end
step()
check(pins==0 and not texts.STOP and not texts.WAIT and not texts.DOOR,"no text pins")
check(nextId==13 and map[11].color==0x333FC632 and map[12].color==0x96085F9C and map[13].color==0x41DD2EAF,"native blip colors")
check(map[11].scale==0.75,"marker scale")
step("markers",false) step()
check(not texts.STOP and deleted==3 and not next(map),"pins off")
step("markers",true)
f2=true step() f2=false step()
for i=1,2 do press("down") end
for _,field in {"Vehicle stop","Waiting points","Entrance"} do
    press("accept")
    if field=="Waiting points" then
        check(texts["Add here"],"add to same area")
        press("down") press("accept")
        check(texts["Remove W1"],"waiting point menu")
    else check(texts["Remove point"],"point menu") end
    press("down") press("accept")
    check(json:find(field.." / Undo"),"point removed")
    press("accept") press("down") press("accept")
    check(json:find(field.." / Set") or json:find(field.." / 1 set"),"point restored")
    if field=="Waiting points" then
        loaded.vise_helpers.current_vehicle=function() return nil end
        positions.player=input(5).wait
        positions.player.z+=1
        press("accept") press("accept")
        check(json:find("Already captured"),"reject duplicate")
        positions.player.y+=2
        press("accept") press("accept")
        check(json:find("Waiting points / 2 set"),"second point in one area")
        positions.player=nil
        loaded.vise_helpers.current_vehicle=current
    end
    press("down")
end
press("accept")
check(texts["03   PASSENGER TEST"],"step three")
press("left")
check(texts["Spawn 5 passengers"] and json:find("Passengers / 5"),"one step to Shuttle five")
press("right")
check(texts["Spawn 1 passenger"],"wrap")
press("accept") check(texts["5 passengers   /   Shuttle"],"passenger dropdown")
press("up") press("accept")
check(texts["Spawn 5 passengers"],"commit five")
press("down") press("accept")
check(texts["Random per group"],"anchor dropdown")
press("down") press("down") press("accept")
check(json:find("Spawn point / W2"),"fixed point test")
local spot=loaded["rydeme/locations/spot"]
local settle=spot.settle
local tried={}
spot.settle=function(j)
    table.insert(tried,j.spot_cand.id)
    return "failed"
end
step("spawn") frame() step()
check(#tried==1 and tried[1]=="W2" and json:find("No local walk"),"fixed point does not reroll")
table.clear(tried)
spot.settle=function(j,...)
    if #tried==0 then
        table.insert(tried,j.spot_cand.id)
        return "failed"
    end
    return settle(j,...)
end
press("right")
check(json:find("Spawn point / Random"),"back to random")
f2=true step() f2=false step()
step("spawn")
for i=1,500 do
    frame() step()
    if json:find("Spawn passed") then break end
end
check(json:find("Spawn passed"),json)
spot.settle=settle
step("board")
for i=1,500 do
    frame() step()
    if json:find("Boarding passed") then break end
end
check(json:find("Boarding passed") and json:find("Board 5 passengers / 5 / 5"),json)
check(not command("travelGate"),"test passengers block teleport")
step("clear")
local staged={}
vise.storage.keys=function()
    local out={"survey_0001"}
    for k in staged do table.insert(out,k) end
    return out
end
vise.storage.set=function() return false end
step("save")
check(json:find("draft kept") and json:find("River Hotel"),"write failed")
vise.storage.set=function(k,v) staged[k]=v return true end
vise.storage.get=function(k) return staged[k] end
step("category")
check(json:find("Board 5 passengers / 5 / 5"),"late category retains evidence")
for i=1,8 do step("category") end
step("save")
local saved=staged.survey_0002
check(saved.schema==2 and #saved.waitingPoints==2 and saved.wait.id=="W1","legacy primary and two waits")
check(saved.tests.waitMode=="random" and (saved.tests.waitId=="W1" or saved.tests.waitId=="W2"),"chosen anchor")
local failed,attempt=saved.tests.attempts[1],saved.tests.attempts[2]
check(#saved.tests.attempts==2 and failed.id~=attempt.id and failed.reason=="No local walk to waiting point","one fallback before spawn")
check(attempt.id==saved.tests.waitId and attempt.count==5 and attempt.board=="passed" and attempt.seated==5,"attempt evidence")
check(saved and saved.tests.testedCategory=="Hotel" and saved.entrance.x==point.x+10 and saved.wait.heading==42.5 and saved.roadNode and saved.stop.x~=saved.roadNode.x and json:find("Enter name"),"saved and reset")
check(math.abs(saved.wait.z-saved.tests.lead.z-1)<0.01,"ground correction preserves raw height")
check(not next(errors) and credits==wallet and writes==beforeWrites,"isolation")
-- Exercise staged edits, review controls and explicit destructive confirmation.
local function checkLibrary()
    vise.storage.remove=function(k) staged[k]=nil return true end
    f2=true step() f2=false step()
    press("up") press("up") press("up") press("accept")
    check(texts["SAVED LOCATIONS"] and texts["0002   River Hotel"] and texts.Remove,"dropdown opens on entry")
    press("right") press("accept")
    check(texts["Remove saved location?"] and texts["River Hotel"] and texts.Cancel,"removal names the record")
    press("accept")
    check(texts["0002   River Hotel"] and staged.survey_0002,"cancel by default")
    press("left") press("accept")
    check(texts["SAVED LOCATIONS"] and texts["River Hotel"],"saved page")
    check(not texts.WAIT and next(map),"native preview only")
    press("accept") check(texts["0002   River Hotel"],"record dropdown") press("back")
    step("availability")
    check(staged.survey_0002.disabled and not next(map),"disabled preview hidden")
    step("retest")
    check(json:find("Enable this location"),"disabled test")
    step("destination")
    check(json:find("Preset only"),"disabled target excluded")
    step("availability")
    check(not staged.survey_0002.disabled,"enabled again")
    step("edit")
    check(texts["01   LOCATION"],"edit opens draft")
    press("accept") typeText(" 2") typeKey("RETURN")
    step("save")
    check(staged.survey_0002.name=="River Hotel" and json:find("Confirm"),"edit requires confirmation")
    step("save")
    check(staged.survey_0002.name=="River Hotel 2" and staged.survey_0002.tests.seated==5,"edit in place")
    step("retest")
    check(texts["03   PASSENGER TEST"] and json:find("Spawn 5 passengers / untested") and json:find("Vehicle stop / Set"),"retest as copy")
    step("edit") check(json:find("Save or discard"),"protect current draft")
    step("save")
    check(staged.survey_0003.name=="River Hotel 2" and staged.survey_0002.tests.board=="passed","new result independent")
    -- The record under the cursor can differ from the currently selected record.
    for i=1,4 do press("down") end
    press("accept")
    check(texts["0003   River Hotel 2"] and texts["0002   River Hotel 2"],"duplicate names distinguished by id")
    press("down") press("right") press("accept")
    check(texts.survey_0002 and texts["Confirm removal"],"confirm the highlighted id")
    press("down") press("accept")
    check(staged.survey_0003 and not staged.survey_0002,"removed only highlighted record")
    step("restore")
    check(staged.survey_0002 and staged.survey_0002.tests.seated==5,"undo preserves boarding evidence")
    press("accept") press("up") press("accept")
    check(json:find("Location selected"),"choose another location")
    step("remove")
    check(staged.survey_0003 and json:find("Confirm"),"delete needs confirmation")
    for i=1,18 do step() end
    step("remove") check(staged.survey_0003,"expired confirmation")
    step("remove")
    check(not staged.survey_0003 and staged.survey_0002,"remove only selected")
    step("restore") check(staged.survey_0003,"undo removal")
    step("remove") step("remove")
    step("retest") step("save")
    check(staged.survey_0004 and not staged.survey_0003,"never recycle ids")
    step("remove") step("remove")
    step("retest") step("reset")
    check(json:find("Vehicle stop / Set"),"draft protected")
    step("reset")
    check(json:find("Vehicle stop / Capture"),"discard confirmed")
    press("up") press("up") press("accept") press("accept")
    check(texts["VCIA South Alternate"],"teleport dropdown") press("back")
    UI.close_all() step()
    check(global==0 and not next(map),"native markers cleared and GPS untouched")
    for _,line in logs do check(not line:find("ui_kit: .- failed:") and not line:find("Action failed"),line) end
    print("Panel peak",peak)
    check(peak<360,"VISE sprite limit")
end
checkLibrary()
local function checkBookings()
    local key="survey_0002"
    local read=api["rydeme.survey.read.v1"]
    local r=staged[key]
    check(read(key)==r and not read("testRun_01") and not read("lastSurveyId") and not read("survey_0003"),"record export scope")
    check(staged.testRun_01.outcome=="Failed" and staged.testRun_02.outcome=="Fallback"
        and staged.testRun_03.outcome=="Seated" and staged.testRun_03.seated==5,"direct attempt history")
    check(staged.testRun_03.key==key and staged.testRun_03.point.id==r.tests.waitId,"bind draft after save")
    local real=api["rydeme.coordinates.v1"]
    local state={developer=false,active=false,reason="Developer required"}
    local requests,polls,queries={},0,{}
    local airport={key="db_5585",name="VCIA Central",category="Airport",schema=1,eligible=true,stop=r.stop,wait=r.wait}
    local banner={key="db_6185",name="Banner",category="Hotel",schema=1,eligible=true,stop=r.stop,wait=r.wait}
    local shop={key="db_17",name="Shop",category="Shopping",schema=1,eligible=false,stop=r.stop}
    local warm=true
    api["rydeme.coordinates.v1"]=function(cmd,data)
        if cmd=="locations" then
            table.insert(queries,data)
            if warm then warm=false return {ready=false} end
            local items={}
            for _,e in {airport,banner,shop} do
                if data.eligible and not e.eligible or data.category and data.category~=e.category then continue end
                if not e.name:lower():find(data.query or "",1,true) then continue end
                table.insert(items,e)
            end
            return {ready=true,items=items,total=#items}
        elseif cmd=="location" then
            for _,e in {airport,banner,shop} do if data.key==e.key then return e end end
        elseif cmd=="bookingStatus" then
            polls+=1
            return state
        elseif cmd=="booking" then
            table.insert(requests,data)
            local q=data.pickup.record.wait
            state={active=true,developer=true,key=data.pickup.key,attempt="trip"..#requests,reason="Pending",
                count=data.count,pickupKey=data.pickup.key,dropKey=data.drop.key,
                waitId=if data.waitId=="Random" then q.id else data.waitId}
            return state
        end
        return real(cmd,data)
    end
    local function move(n)
        for i=1,math.abs(n) do press(if n>0 then "down" else "up") end
    end
    local function finish(outcome)
        state.active,state.outcome,state.reason=false,outcome,"Test ended"
        if outcome=="Completed" then state.boarded,state.exited,state.cleanup=state.count,state.count,true end
        state.riders={{id=1,seat=4,door=2,seconds=16.14,failure="Late entry"},{id=2,seat=0,door=0,seconds=3}}
        for i=1,9 do step() end
    end
    step("bookings")
    check(not UI.busy() and json:find("Developer driver"),"driver gate")
    state.developer=true
    r.disabled=true
    check(not read(key),"disabled export")
    step("bookings")
    check(not UI.busy(),"disabled setup")
    r.disabled=nil
    local hotel=table.clone(r)
    hotel.waitingPoints={table.clone(r.wait),table.clone(r.waitingPoints[2]),table.clone(r.wait)}
    hotel.waitingPoints[1].x=hotel.stop.x+11
    hotel.waitingPoints[2].id="W3"
    hotel.waitingPoints[3].id="W6"
    hotel.waitingPoints[3].z+=4
    hotel.waitingPoints[3].groundZ=nil
    hotel.wait=hotel.waitingPoints[1]
    staged[key]=hotel
    step("record") step("record")
    step("bookings") step()
    check(texts["TEST BOOKING"] and texts["River Hotel 2"],"saved pickup to independent destination")
    local function accept() press("accept") end
    accept()
    for i=1,6 do step() end
    check(texts["TEST  >  Choose destination"] and #queries==2 and queries[2].category=="Airport","warm then direct list")
    checkLayout("TEST  >  Choose destination",true)
    press("back")
    move(-1) accept() check(texts["Type a name or ID"],"search dropdown")
    accept() typeText("vcia") typeKey("RETURN")
    check(queries[#queries].query=="vcia" and texts["TEST  >  Choose destination"],"search opens matches")
    press("back")
    move(3) accept() check(texts["On   /   Nearest first"],"distance dropdown")
    move(1) accept() check(queries[#queries].near,"nearby search")
    check(next(map) and pins>0,"nearby map and projected pins")
    move(-2) accept() accept()
    check(texts["VCIA Central"] and texts["River Hotel 2"],"independent DB destination")
    accept() check(texts["5 passengers   /   Shuttle"],"booking count dropdown")
    move(1) accept() move(1) accept()
    check(texts["Random   /   1 in range"],"range and deck filter")
    move(1) accept()
    move(1) accept() check(#requests==0,"fixed out of range")
    move(-1) press("right") move(4) accept()
    check(texts["OK   Developer"] and texts["OK   Enabled and unchanged"],"readiness")
    press("back") move(-3)
    staged[key]=r
    accept() check(#requests==0 and texts["Location changed / reselect"],"changed pickup")
    staged[key]=hotel
    accept()
    local a=requests[1]
    check(a.pickup.key==key and a.pickup.record==hotel and a.waitId=="W3" and a.count==1
        and a.drop.key==airport.key,"saved to DB, fixed sparse ID")
    accept() step("availability") step("spawn") step("enable",false)
    check(#requests==1 and not hotel.disabled and not staged.testRun_04,"busy lock")
    f2=true step() f2=false step()
    finish("Completed")
    local done=staged.testRun_04
    check(done.attempt=="trip1" and done.waitId=="W3" and done.point.y==hotel.waitingPoints[2].y
        and done.riders[1].failure=="Late entry" and not staged.testRun_05,"terminal once while hidden")
    check(staged.uat_survey_0002.points.W3.state=="Passed" and staged.uat_db_5585.drop.state=="Passed","durable roles")
    local prior=polls
    for i=1,12 do step() end
    check(polls==prior,"no idle polling")
    f2=true step() f2=false step()
    check(texts["TRIP RESULT"],"result ready")
    accept()
    check(texts["Cleanup confirmed"],"cleanup evidence")
    move(6)
    check(texts["#1   Seat 4   Door 2   16.14s"] and texts["  #1  Late entry"],"timing and failure")
    press("back") move(1) accept()
    check(texts.W3 and #requests==1,"repeat retained configuration")
    move(1) accept()
    check(texts.Random and #requests==1,"swap resets W")
    move(-1) accept()
    check(requests[2].pickup.key==airport.key and requests[2].drop.key==key,"DB to saved")
    finish("Cancelled")
    check(staged.testRun_05.outcome=="Cancelled" and not staged.testRun_06,"cancel distinct")
    move(2) accept()
    check(texts.Random and #requests==2,"reverse needs explicit Start")
    move(-4) accept()
    move(1) accept()
    move(2) accept()
    check(requests[3].pickup.key==banner.key and requests[3].drop.key==airport.key,"DB to DB")
    finish("Failed")
    move(3) accept()
    check(texts.Select,"new booking empty")
    local savedAirport=table.clone(airport)
    savedAirport.key=nil
    staged.survey_0001=savedAirport
    accept() checkLayout("TEST  >  Choose pickup",true) accept()
    accept() checkLayout("TEST  >  Choose destination",true) accept()
    move(2) accept()
    check(requests[4].pickup.key==key and requests[4].drop.key=="survey_0001","saved to saved")
    state.attempt="unrelated"
    finish("Completed")
    check(not staged.testRun_07,"mismatched result")
    staged.survey_0001=nil
    press("back")
    check(texts["RYDEME TESTING"],"testing tab")
    press("left") check(texts["COORDINATE TOOLS"],"tools tab")
    press("right") move(1) accept()
    accept() move(3) accept()
    check(texts["Browse only / no Shuttle route"] and not texts["Select as pickup"],"DB browse only")
    press("back") press("back") press("back")
    move(1) accept() accept() accept()
    check(texts["Pickup W3   Passed  1/1"],"point progress")
    press("back") press("back") press("back")
    step("stop") check(json:find("Nearby"),"duplicate warning")
    step("reset") step("reset")
    UI.close_all() step()
    api["rydeme.coordinates.v1"]=real
    staged[key]=r
    step("record") step("record")
    for _,line in logs do check(not line:find("ui_kit: .- failed:") and not line:find("Action failed"),line) end
    check(peak<360 and credits==wallet and writes==beforeWrites,"booking UI budget and isolation")
    print("Booking UI passed",peak)
end
checkBookings()

-- Drive the installed UI kit's actual keyboard/pad mappings against the
-- Partner catalogue, without registering any native input or live ride.
local function checkBrowserFlow()
    local pressedPad
    vise.input.pad_is_down=function(k) return pressedPad==k end
    UI.input.set_test(nil)
    local function pad(k)
        pressedPad=k step() pressedPad=nil step()
    end
    f2=true step() f2=false step()
    pad("DPAD_RIGHT") pad("DPAD_DOWN") pad("A")
    check(texts["LOCATION BROWSER"],"pad opens browser")
    for i=1,112 do frame() step() end
    checkLayout("BROWSE  >  LOCATIONS",false)
    check(texts["1 / 172"],"actual page count")
    check(texts["SEARCH ALL LOCATIONS"] and texts.CATEGORIES and texts.Hotel,"grouped browser")
    pad("A")
    check(texts["1  /  1373"],"saved and all DB records in one list")
    pad("DPAD_RIGHT") pad("DPAD_DOWN")
    check(texts["10  /  1373"],"cross former page boundary")
    checkLayout("BROWSE  >  Locations",true)
    keys.CTRL=true typeKey("F") keys.CTRL=false
    check(texts["|"],"Ctrl+F opens search")
    checkLayout("BROWSE  >  LOCATIONS",false)
    typeText("xyz") typeKey("ESCAPE")
    check(texts["10  /  1373"],"Esc restores cursor")
    pad("DPAD_LEFT") pad("DPAD_UP") pad("DPAD_UP")
    check(texts["1373  /  1373"],"wrap to final entry")
    pad("DPAD_DOWN") pad("B")
    pad("DPAD_DOWN") pad("DPAD_DOWN") pad("DPAD_DOWN") pad("A")
    check(texts["Page 1     /     Stops 1 - 8"] and UI.input.device()=="pad","pad opens page list")
    pad("DPAD_RIGHT") check(texts["11  /  172"],"jump ten")
    pad("B") check(texts["1 / 172"],"B cancels page preview")
    typeKey("RETURN") typeKey("UP")
    check(texts["Page 172     /     Stops 1369 - 1372"],"wrap to last four stops")
    typeKey("RETURN")
    check(texts["1370  /  1373"] and UI.input.device()=="keyboard","Enter opens actual last four")
    typeKey("RIGHT") check(texts["1373  /  1373"],"jump lands on last partial page")
    typeKey("BACK") check(texts["172 / 172"],"Backspace retains last page")
    typeKey("DOWN") typeKey("DOWN") typeKey("RETURN")
    check(texts["BROWSE  >  Hotel"],"category opens results")
    typeKey("SLASH") typeText("Sapphire") typeKey("RETURN")
    check(texts["DB 10889  Hotel Sapphire"] and texts["1  /  1"],"real DB search")
    typeKey("BACK")
    keys.CTRL=true typeKey("F") keys.CTRL=false
    typeKey("RETURN")
    check(texts["Search catalog..."] and texts["BROWSE  >  Hotel"],"clear search retains category")
    typeKey("BACK") typeKey("SLASH") pad("B")
    check(texts["Search catalog..."] and not texts["|"],"pad exits typing")
    typeKey("UP") typeKey("UP") typeKey("UP") typeKey("RETURN")
    -- Use the real airport rows with four projected spots side by side,
    -- then at the same pixel. Each needs a separate, readable name.
    local coords,project,rect=loaded.vise_helpers.entity_coords,UI.hooks.world_to_screen,UI.draw.rect
    local airport=command("location",{key="db_5585"}).stop
    loaded.vise_helpers.entity_coords=function() return true,airport.x,airport.y,airport.z end
    local places=command("locations",{near=airport}).items
    local expected={places[1].name,places[2].name,"River Hotel 2",places[3].name}
    local boxes,offset={},0
    UI.hooks.world_to_screen=function()
        offset+=1
        return 0.62+offset*0.03,0.85
    end
    UI.draw.rect=function(x,y,w,h,...)
        if h==27 and w>20 then table.insert(boxes,{x=x,y=y,w=w}) end
        return rect(x,y,w,h,...)
    end
    local function checkNames()
        table.clear(boxes) offset=0 step()
        check(#boxes==4,"all four Nearby labels, got "..#boxes)
        for i,b in boxes do
            check(texts[expected[i]],"missing name "..expected[i])
            check(b.x>=0 and b.x+b.w<=UI.draw.width() and b.y>=0 and b.y+27<=UI.draw.height(),"label in bounds")
            check(b.x>=480 or b.y>=600,"label clear of browser")
            for j=1,i-1 do
                local a=boxes[j]
                check(a.x+a.w<=b.x or b.x+b.w<=a.x or math.abs(a.y-b.y)>=27,"overlapping Nearby labels")
            end
        end
        check(UI.draw.count()<360,"Nearby name sprite budget")
    end
    typeKey("DOWN") typeKey("RETURN")
    loaded.vise_helpers.entity_coords=coords
    check(texts["On"],"Nearby on")
    checkNames()
    UI.hooks.world_to_screen=function() return 0.99,0.01 end
    checkNames()
    UI.hooks.world_to_screen=function() return 0.5,0.5 end
    typeKey("UP") typeKey("UP") typeKey("RETURN")
    check(texts["1  /  1373"],"nearby retains full list")
    checkNames()
    typeKey("RIGHT") check(texts["6  /  1373"],"jump a full five-row Nearby page")
    typeKey("LEFT") checkNames()
    UI.hooks.world_to_screen=function() return nil end
    table.clear(boxes) step()
    check(#boxes==0,"no name behind the camera")
    UI.hooks.world_to_screen,UI.draw.rect=project,rect
    local count,yellow=0,0
    for _,pin in map do
        count+=1
        if pin.color==0x96085F9C then yellow+=1 else check(pin.color==0x41DD2EAF,"secondary white pin") end
    end
    check(yellow==1,"single highlighted map pin")
    check(count==4 and global==0,"four owned map markers")
    typeKey("DOWN") typeKey("UP") typeKey("UP")
    check(texts["1373  /  1373"],"nearby jump to last record")
    f2=true step() f2=false step()
    check(not next(map),"closing clears nearby")
    f2=true step() f2=false step()
    check(next(map),"open restores preview")
    step("markers",false) check(not next(map),"master marker toggle clears nearby pins")
    step("markers",true) check(next(map),"master toggle restores pins")
    typeKey("BACK") typeKey("UP") typeKey("RETURN")
    check(texts["TEST BOOKING"] and global==0,"back to booking without touching GPS")
    typeKey("RETURN") checkLayout("TEST  >  Choose pickup",true)
    typeKey("BACK") typeKey("BACK")
    check(texts["TEST BOOKING"],"cancel leaves route intact")
    UI.close_all() step()
    vise.input.pad_is_down=nil
    UI.input.set_test({})
    check(peak<360 and credits==wallet and writes==beforeWrites,"UI budget and profile isolation")
    for _,line in logs do check(not line:find("ui_kit: .- failed:") and not line:find("Action failed"),line) end
    print("Keyboard and pad UX: catalogue, page jumps, cancellation, search and filter passed",peak)
end
checkBrowserFlow()
staged.survey_0001={schema=1,name="Legacy",stop=saved.stop,wait=table.clone(saved.wait),category="Hotel",count=1}
staged.survey_0001.wait.id=nil
step("record") step("retest")
check(json:find("Name / Legacy") and json:find("Waiting points / 1 set"),"legacy single point")
step("reset") step("reset") step("record")
staged.survey_0001=nil
-- travel fixture
return require("menu_bridge").encode_json(saved)
end
return checkPanel()
