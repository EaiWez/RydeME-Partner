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
local originalCall=vise.native.call
vise.native.call=function(name,sig,a,b,c,d,...)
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
local kb,create= nil,UI.keyboard
UI.keyboard=function(o) kb=o return create(o) end
local f6=false
vise.input.is_down=function(k) return k=="F6" and f6 end
click("enable",true)
loaders.rydeme_coordinates()
local client=tick
tick=mainTick
local function step(id,value)
    if id then click(id,value) end
    clock+=0.26
    client(0.05)
end
step()
check(json:find("Disabled"),"no replay")
step("spawn")
check(#requests==0,"disabled")
f6=true step() check(UI.busy(),"F6 opens")
f6=false step()
local function press(key)
    UI.input.set_test({[key]=true})
    step()
    UI.input.set_test({})
    step()
end
press("accept")
check(json:find("Survey / Ready"),"F6 enable toggle")
press("down") press("accept")
press("down") press("accept")
check(kb and kb.title=="Location name","keyboard opened")
step()
keys.R=true step() keys.R=false
keys.RETURN=true step() keys.RETURN=false step()
check(json:find("Name / [rR]") and UI.busy(),"keyboard accepted and menu resumed")
f6=true step() check(not UI.busy(),"F6 closes")
f6=false step()
check(UI.draw.count()>0,"HUD draw")
step("name")
kb.on_done(" River Hotel ")
UI.close_all()
step("category") step("category")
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
for i=1,4 do step("count") end
step("spawn")
for i=1,500 do
    frame() step()
    if json:find("Spawn passed") then break end
end
check(json:find("Spawn passed"),json)
step("board")
for i=1,500 do
    frame() step()
    if json:find("Boarding passed") then break end
end
check(json:find("Boarding passed"),json)
check(not command("travelGate"),"test passengers block teleport")
step("clear")
local staged={}
vise.storage.keys=function() return {"survey_0001"} end
vise.storage.set=function() return false end
step("save")
check(json:find("draft kept") and json:find("River Hotel"),"write failed")
vise.storage.set=function(k,v) staged[k]=v return true end
vise.storage.get=function(k) return staged[k] end
step("save")
local saved=staged.survey_0002
check(saved and saved.entrance.x==point.x+10 and saved.wait.heading==42.5 and saved.roadNode and saved.stop.x~=saved.roadNode.x and json:find("Enter name"),"saved and reset")
check(math.abs(saved.wait.z-saved.tests.lead.z-1)<0.01,"ground correction preserves raw height")
check(not next(errors) and credits==wallet and writes==beforeWrites,"isolation")
-- travel fixture
return require("menu_bridge").encode_json(saved)
