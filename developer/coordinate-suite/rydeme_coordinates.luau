-- Optional VISE script. All persistent writes belong to this script's staging file.
local Bridge=require("menu_bridge")
local UI=require("ui_kit")
local H=require("vise_helpers")
local U=require("rydeme/core/util")
local Travel=require("coordinate_travel")
local bridge=Bridge.new()
local title="RydeME Coordinate Suite"
local page=bridge:add_menu("rydeme_coordinates",title,"F2 opens the survey. Walk with WASD or left stick. Enter opens lists. Stay signed out as Developer.")
local menu={cursor=1,blur=false}
local categories={"Other","Airport","Hotel","Nightlife","Business","Shopping","Residential","Transport","Leisure"}
local purposes={"Standard","Airport transfer","Hospitality","Nightlife","Business","Shopping","Residential commute","Transport connection","Leisure"}
local enabled,hud,dirty=false,false,false
local survey,category,status
local editing,confirmUntil,confirmation,editKey,original
local popup,removed
local history={}
local markers=true
local section="home"
local function go(name,index)
    popup=nil
    section,menu.cursor=name,index or 1
    confirmation,confirmUntil=nil,nil
end
local function confirmed(id)
    local now=vise.time.clock()
    if confirmation==id and now<=confirmUntil then
        confirmation,confirmUntil=nil,nil
        return true
    end
    confirmation,confirmUntil=id,now+4
    status="Select again to confirm"
    return false
end
local travelStatus="Ready"
local function blank(message)
    editKey,original=nil,nil
    table.clear(history)
    survey={schema=1,name="",count=1,tests={spawn="untested",board="untested"}}
    category,status=1,message
end
blank("Disabled")

local function sample()
    local ped=H.player_ped()
    if not ped then return end
    local cab=H.current_vehicle(ped)
    local ent=cab or ped
    local q=U.position(ent)
    local ok,h=U.call("ENTITY::GET_ENTITY_HEADING","h->f32",ent)
    if not q or not ok then return end
    for _,v in {q.x or false,q.y or false,q.z or false,h or false} do
        if type(v)~="number" or not (math.abs(v)<100000) then return end
    end
    q.heading=h%360
    return q,cab,ped
end

local function invalidate()
    survey.tests={spawn="untested",board="untested"}
end

local function capture(key)
    local prior={point=survey[key],roadNode=survey.roadNode}
    local q,cab,ped=sample()
    if not q then status="Position unavailable" return end
    if key=="stop" then
        if not cab then status="Park in the driver seat" return end
        local ok,driver=U.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",cab,-1)
        if not ok or driver~=ped or U.speed(cab)>=0.5 then status="Park in the driver seat" return end
        local read,node=pcall(vise.exports.call,"rydeme.coordinates.v1","road",q)
        survey.roadNode=if read and node then node else false
    elseif cab then status="Capture on foot" return end
    -- The entity origin can be about a metre above the walk surface.
    -- Preserve the measurement, and record only a nearby ground readback.
    local height=buffer.create(4)
    local ok,hit=U.call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",
        q.x,q.y,q.z+2.5,height,buffer.create(16))
    if ok and hit==true then
        local z=buffer.readf32(height,0)
        if z<=q.z+0.2 and z>=q.z-1.6 then q.groundZ=z end
    end
    if key~="entrance" then invalidate() end
    history[key]=prior
    survey[key]=q
    status=if key=="stop" and not survey.roadNode then "Captured - no road node" else "Captured"
end

local function test(cmd)
    local ok,value=pcall(vise.exports.call,"rydeme.coordinates.v1",cmd,
        {stop=survey.stop,wait=survey.wait,count=survey.count,purpose=purposes[category]})
    if not ok or type(value)~="table" then
        local t=survey.tests
        t.active=false
        if t.spawn=="running" then t.spawn="incomplete" end
        if t.board=="running" then t.board="incomplete" end
        t.reason="Partner hook unavailable"
        status=t.reason
        return
    end
    -- Tag the result with the category used at spawn, even if the draft is renamed later.
    local tested=if cmd=="spawn" then categories[category] else survey.tests.testedCategory
    survey.tests=table.clone(value)
    survey.tests.testedCategory=tested
    status=value.reason or (if value.board=="passed" then "Boarding passed"
        elseif value.board=="running" then "Seated "..value.seated.." / "..survey.count
        elseif value.spawn=="passed" then "Spawn passed"
        else "Spawned "..value.spawned.." / "..survey.count)
end

local function clear()
    if survey.tests.active then test("clear") end
end

local function matches(a,b)
    if a==b then return true end
    if type(a)=="number" and type(b)=="number" then return math.abs(a-b)<0.00001 end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in a do if not matches(v,b[k]) then return false end end
    for k in b do if a[k]==nil then return false end end
    return true
end

local function persist()
    local last=tonumber(vise.storage.get("lastSurveyId")) or 0
    for _,key in vise.storage.keys() do
        last=math.max(last,tonumber(key:match("^survey_(%d+)$")) or 0)
    end
    local key=editKey or string.format("survey_%04d",last+1)
    if editKey then
        if not matches(vise.storage.get(key),original) then return end
    elseif vise.storage.get(key)~=nil or not vise.storage.set("lastSurveyId",last+1) then return end
    survey.category=categories[category]
    survey.purpose=purposes[category]
    if not vise.storage.set(key,survey) then return end
    local saved=vise.storage.get(key)
    if saved and matches(saved,survey) then return key end
end

local preset={label="VCIA South Alternate",point={x=-1976.6,y=-916.7,z=1.9,heading=270}}
local target,custom=preset,nil
local records,recordIndex,selected={},1,nil
local function listSaved()
    records={}
    for _,key in vise.storage.keys() do
        if key:match("^survey_%d+$") then table.insert(records,key) end
    end
    table.sort(records,function(a,b) return a>b end)
    recordIndex=1
end
local function readSaved(key)
    if not key then return end
    local r=vise.storage.get(key)
    if type(r)=="table" and r.schema==1 and type(r.name)=="string" then return r end
end
local function selectRecord(delta)
    if #records>0 then recordIndex=(recordIndex-1+delta)%#records+1 end
    selected=readSaved(records[recordIndex])
end
local function reloadList()
    listSaved()
    selectRecord(0)
end
local function manage(id)
    local key,r=records[recordIndex],selected
    if not key or not r then status="No saved location" return end
    if not matches(readSaved(key),r) then reloadList() status="List changed / select again" return end
    if id=="remove" or id=="availability" then
        if key==editKey then status="Finish the current edit first" return end
        if id=="remove" then
            if not confirmed(id) then return end
            -- Do not recycle IDs already referenced by other development chats.
            local n=tonumber(key:sub(8))
            if n>(tonumber(vise.storage.get("lastSurveyId")) or 0) and not vise.storage.set("lastSurveyId",n) then
                status="Storage full / kept location" return
            end
            if not vise.storage.remove(key) or vise.storage.get(key)~=nil then status="Removal failed" return end
            removed={key=key,record=r}
            reloadList()
            status="Removed "..key
        else
            local updated=table.clone(r)
            updated.disabled=not r.disabled
            if not vise.storage.set(key,updated) or not matches(readSaved(key),updated) then
                status="Update failed" return
            end
            selected=updated
            status=if updated.disabled then "Location disabled" else "Location enabled"
        end
        if target.key==key then target=preset travelStatus="Ready" end
        return
    end
    if r.disabled then status="Enable this location first" return end
    if not Travel.valid(r.stop) or not Travel.valid(r.wait) then status="Invalid saved points" return end
    if id=="visit" then
        target={point=r.stop,label=r.name.." / stop",key=key,id=key.."stop"}
        travelStatus="Stop selected / press Teleport"
        go("travel",3)
        return
    end
    if survey.stop or survey.wait or survey.entrance or survey.name~="" or category~=1 then
        status="Save or discard this draft first"
        return
    end
    blank("Loaded "..key)
    survey.name=Bridge.sanitize_text(r.name,36)
    survey.stop,survey.wait=r.stop,r.wait
    if Travel.valid(r.entrance) then survey.entrance=r.entrance end
    survey.roadNode=r.roadNode or false
    category=table.find(categories,r.category) or 1
    if type(r.count)=="number" and r.count%1==0 and r.count>=1 and r.count<=5 then survey.count=r.count end
    if id=="edit" then
        editKey,original=key,r
        if type(r.tests)=="table" then survey.tests=table.clone(r.tests) survey.tests.active=false end
        go("location")
    else
        go("test")
    end
end
local function destinations()
    local choices={preset}
    if custom then table.insert(choices,custom) end
    for _,key in records do
        local saved=readSaved(key)
        if not saved or saved.disabled then continue end
        for _,field in {"stop","wait","entrance"} do
            if Travel.valid(saved[field]) then
                table.insert(choices,{key=key,id=key..field,label=saved.name.." / "..field,point=saved[field],foot=field~="stop"})
            end
        end
    end
    for i,v in choices do
        if v==target or (v.id and v.id==target.id) then return choices,i end
    end
    return choices,1
end
local function cycleTarget(delta)
    local choices,i=destinations()
    target=choices[(i-1+delta)%#choices+1]
    travelStatus=if #choices==1 then "Preset only" else "Destination selected"
end

-- Read physical keys only while editing. Never open a keyboard overlay.
local punctuation={SPACE=" ",MINUS="-",COMMA=",",PERIOD=".",APOSTROPHE="'"}
local typeKeys={"SPACE","MINUS","COMMA","PERIOD","APOSTROPHE"}
for i=65,90 do table.insert(typeKeys,string.char(i)) end
for i=0,9 do table.insert(typeKeys,tostring(i)) end
local function typeField()
    local e=editing
    local inp=vise.input
    if inp.just_pressed("ESCAPE") then
        editing=nil
    elseif inp.just_pressed("RETURN") then
        if e.id=="name" then
            survey.name=Bridge.sanitize_text(e.text,36)
            status="Name updated"
        else
            local q=Travel.parse(e.text)
            if not q then e.invalid=true return end
            custom={label=string.format("%.2f, %.2f, %.2f / %.1f",q.x,q.y,q.z,q.heading),point=q}
            target=custom
            travelStatus="Custom point selected"
        end
        editing=nil
    elseif inp.just_pressed("BACK") then
        e.text=if inp.is_down("CTRL") then "" else e.text:sub(1,-2)
        e.invalid=false
    else
        for _,key in typeKeys do
            if not inp.just_pressed(key) then continue end
            local ch=punctuation[key] or key
            if e.id=="custom" and not ch:match("[%d%.,%s%-]") then continue end
            if not inp.is_down("SHIFT") then ch=ch:lower() end
            if #e.text<(if e.id=="name" then 36 else 58) then e.text..=ch end
            e.invalid=false
        end
    end
    if not editing then dirty=true UI.input.settle() end
end

local function act(id,on,delta)
    local d=delta or 1
    if id~=confirmation then confirmation,confirmUntil=nil,nil end
    if id=="enable" then
        enabled=on
        if not enabled then Travel.cancel() clear() hud=false travelStatus="Ready" end
        status=if enabled then "Ready" else "Disabled"
    elseif not enabled then status="Enable survey first"
    elseif id=="hud" then hud=on
    elseif id=="markers" then markers=on
    elseif id=="clear" then clear()
    elseif id=="board" then
        if survey.tests.active then test("board") else status="Spawn passengers first" end
    elseif id=="travel" then
        if survey.tests.active then travelStatus="Clear passengers first" return end
        travelStatus=Travel.start(target.point,target.foot)
    elseif Travel.active() then travelStatus="Cancel teleport first"
    elseif id=="destination" then cycleTarget(d)
    elseif id=="custom" or id=="name" then
        editing={id=id,text=if id=="name" then survey.name else ""}
        if not UI.busy() then
            go(if id=="name" then "location" else "travel",if id=="name" then 1 else 2)
            UI.focus(menu)
        end
    elseif id=="save" then
        if survey.tests.active and survey.tests.board~="passed" then status="Finish or clear the test first" return end
        if survey.name=="" then status="Enter a location name" return end
        if not survey.stop or not survey.wait then status="Capture stop and wait point" return end
        if editKey and not confirmed("save") then return end
        clear()
        local ok,key=pcall(persist)
        if ok and key then
            if target.key==key then target=preset travelStatus="Ready" end
            blank("Saved "..key)
            reloadList()
            go("home",2)
        else status="Save unverified - draft kept" end
    elseif survey.tests.active then status="Clear passengers first"
    elseif id=="reset" then
        if confirmed(id) then blank("Draft discarded") go("home",2) end
    elseif id=="restore" then
        if not removed then status="Nothing to restore" return end
        local k,r=removed.key,removed.record
        if vise.storage.get(k)~=nil or not vise.storage.set(k,r) or not matches(readSaved(k),r) then
            status="Restore failed" return
        end
        removed=nil
        reloadList()
        selectRecord((table.find(records,k) or 1)-1)
        status="Restored "..k
    elseif id=="removePoint" or id=="undoPoint" then
        local k=on
        local prior=history[k]
        if id=="removePoint" then
            history[k]={point=survey[k],roadNode=survey.roadNode}
            survey[k]=nil
            if k=="stop" then survey.roadNode=nil end
            status="Point removed / select to undo"
        elseif prior then
            survey[k]=prior.point
            if k=="stop" then survey.roadNode=prior.roadNode end
            history[k]=nil
            status="Last point change undone"
        else return end
        if k~="entrance" then invalidate() end
    elseif id=="record" then selectRecord(d) status="Location selected"
    elseif id=="edit" or id=="remove" or id=="availability" or id=="retest" or id=="visit" then manage(id)
    elseif id=="category" then
        category=(category-1+d)%#categories+1
        status="Category updated"
    elseif id=="count" then
        survey.count=(survey.count-1+d)%5+1
        invalidate()
        status="Testing "..survey.count..(if survey.count==1 then " passenger" else " passengers")
    elseif id=="spawn" then
        if not survey.stop or not survey.wait then status="Capture stop and wait point" return end
        test("spawn")
    elseif id=="stop" or id=="wait" or id=="entrance" then capture(id) end
end

-- The F2 panel and VISE extension share actions. The installed menu bridge
-- provides actions and toggles only, so Enter cycles its selectors.
local pages={
    home={"SURVEY","enable","location","points","test","finish","saved","travel"},
    location={"01   LOCATION","name","category","points"},
    points={"02   CAPTURE POINTS","hud","markers","stop","wait","entrance","test"},
    test={"03   PASSENGER TEST","count","spawn","board","clear","finish"},
    finish={"04   FINISH SURVEY","save","test","reset"},
    saved={"SAVED LOCATIONS","record","retest","visit","edit","availability","remove","restore"},
    travel={"TELEPORT","destination","custom","travelAction"},
}
local homeAt={location=2,points=3,test=4,finish=5,saved=6,travel=7}
local rows={}
local function dispatch(id,on,delta)
    if editing or popup then return end
    dirty=true
    local ok,err=pcall(act,id,on,delta)
    if not ok then status="Action failed / see vise.log" vise.log(tostring(err)) end
end
local function row(id,text,help,kind,prefix)
    local r={id=id,text=text,help=help,kind=kind,prefix=prefix}
    rows[id]=r
    if kind=="link" then return end
    local key=if id=="travelAction" then "travel" else id
    if kind=="toggle" then
        page:add_toggle(key,text,help,false,function(on) dispatch(key,on) end)
    else
        page:add_action(key,text,help,function() dispatch(key) end)
    end
end
row("location","01   Location","Name the site and choose its category.","link")
row("points","02   Capture points","Park first. Capture the other points on foot.","link")
row("test","03   Passenger test","Developer off shift. Park at the captured stop.","link")
row("finish","04   Finish survey","Save the draft or return to the test.","link")
row("saved","Saved locations","Review, retest, edit or disable a saved site.","link")
row("travel","Teleport","Choose a destination before moving.","link")
row("enable","Survey","Enable the tools. Turn off to clear riders.","toggle")
row("name","Name","Type a name. Enter applies, Esc cancels.",nil,"01")
row("category","Category","Enter opens the list. Left or right cycles.","choice","01")
row("hud","Live XYZ and heading","Read XYZ here, or hide the panel to walk.","toggle","02")
row("markers","Point markers","Blue stop, amber wait, green entrance.","toggle","02")
row("stop","Vehicle stop","Park at the curb. Select a set point to edit.",nil,"02")
row("wait","Waiting point","Stand 3 to 8 m away on the same level.",nil,"02")
row("entrance","Entrance","Optional. Stand at the door on foot.",nil,"02")
row("count","Passengers","Enter opens the list. Left from 1 selects 5.","choice","03")
row("spawn","Spawn passengers","Stay in the driver seat within 3 m of stop.",nil,"03")
row("board","Board passengers","Start boarding as passengers appear.",nil,"03")
row("clear","Clear riders","Keep points and results. Wait for riders to exit.",nil,"03")
row("save","Save and start new","Write to staging, then clear the draft.",nil,"04")
row("reset","Discard draft","Select twice. No saved record is deleted.",nil,"04")
row("record","Location","Enter opens the list. Left or right cycles.","choice","Saved")
row("retest","Test as new survey","Copy points. Saving creates a new record.",nil,"Saved")
row("visit","Use stop for teleport","Select the stop. Teleport still requires Enter.",nil,"Saved")
row("edit","Edit location","Load a draft. Save updates this record.",nil,"Saved")
row("availability","Disable location","Keep the record. Exclude from use and review.",nil,"Saved")
row("remove","Remove location","Select twice to delete this staging record.",nil,"Saved")
row("restore","Undo removal","Restore the last saved location removed this session.",nil,"Saved")
row("destination","To","Enter opens the list. Left or right cycles.","choice","Travel")
row("custom","Enter XYZ and heading","Type X,Y,ground Z,heading with commas.",nil,"Travel")
row("travelAction","Teleport","Stand still or park. Select again to cancel.",nil,"Travel")

local function refresh()
    local t,n=survey.tests,survey.count
    local riders=if n==1 then "1 passenger" else n.." passengers"
    rows.enable.on,rows.hud.on,rows.markers.on=enabled,hud,enabled and markers
    rows.name.value=if survey.name=="" then "Enter name" else survey.name
    rows.category.value=categories[category]
    rows.location.value=if survey.name=="" then "Set up" else survey.name
    rows.points.value=((if survey.stop then 1 else 0)+(if survey.wait then 1 else 0)).." / 2"
    for _,key in {"stop","wait","entrance"} do
        rows[key].value=if survey[key] then "Set  >" elseif history[key] then "Undo  >" elseif key=="entrance" then "Optional" else "Capture"
    end
    rows.test.value=if t.board=="passed" then n.." / "..n.." seated" else riders
    rows.count.value=if n==5 then "5  Shuttle" else tostring(n)
    rows.spawn.text="Spawn "..riders
    rows.spawn.value=if t.spawned then t.spawned.." / "..n else t.spawn
    rows.spawn.help=if n>3 then "Use RydeVans only and a parked Shuttle." else "Park within 3 m of the saved stop."
    rows.board.text="Board "..riders
    rows.board.value=if t.seated then t.seated.." / "..n else t.board
    rows.clear.value=if t.active then "Keep points" else "None"
    rows.save.text=if editKey then "Update "..editKey else "Save and start new"
    rows.save.value=if confirmation=="save" then "Confirm" else t.board
    rows.finish.value=if editKey then "Editing" elseif survey.stop then "Draft" else nil
    rows.reset.value=if confirmation=="reset" then "Confirm" else nil
    rows.saved.value=tostring(#records)
    rows.record.value=if selected then selected.name else "None"
    rows.availability.text=if selected and selected.disabled then "Enable location" else "Disable location"
    rows.availability.help=if selected and selected.disabled then "Restore this site for testing and review." else "Keep saved but exclude from use and review."
    rows.restore.value=if removed then removed.key else "None"
    rows.remove.value=if confirmation=="remove" then "Confirm" else nil
    rows.destination.value=target.label
    rows.travelAction.text=if Travel.active() then "Cancel loading" else "Teleport"
    rows.travelAction.value=travelStatus
    for id,r in rows do
        if r.kind=="link" then continue end
        local key=if id=="travelAction" then "travel" else id
        local label=if r.prefix then r.prefix.."   "..r.text else r.text
        if r.kind=="toggle" then page:set_toggle(key,r.on) end
        if id=="enable" then label..=" / "..status elseif r.value then label..=" / "..r.value end
        page:set_label(key,label)
    end
    dirty=false
    if bridge:is_dirty() then bridge:sync() end
end
reloadList()
refresh()

-- The kit has a private instance in each VISE script. In this instance only,
-- keep its normal control policy for typing, vehicles and teleport. On foot
-- consume the menu buttons and conflicting actions, leaving locomotion alone.
-- Control IDs from the installed ui_kit_game for build 1.0.2.1.
local normalBlock=UI.input.block_game
local walking=false
local reserved={
    0x4CF871D0,0x0F39B3D4,0x972F8D1E,0xE8342FF2,0x580C4473, -- phone and HUD
    0xAC4BD4F1,0xD9D0E1C0,0x8FFC75D6,0xCEFD9220, -- wheel, jump, sprint, enter
    0x07CE1E61,0xF84FA74F,0xB2F377E8,0xE30CD707,0xDE794E3E, -- combat
    0xDB096B85,0x06052D11,0x7DCA9C75,0xB73BCA77,0xF19BE385, -- actions
    0x9469BE68,0xCEE12B50,0xD0842EDF,0xF78D7337,0x7F8D09B8,0x9959A6F0,
    0xF8982F00,0xF63A17F9,0x26A18F47,0x09A92B8B,0xF6BB7378,0x424BD2D2,
}
function UI.input.block_game()
    walking=false
    if not UI.busy() or editing or Travel.active() then return normalBlock() end
    local ped=H.player_ped()
    if not ped then return normalBlock() end
    local ok,seated=U.call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,false,false,false)
    if not ok or seated~=false then return normalBlock() end
    walking=true
    for _,control in reserved do
        U.call("PAD::DISABLE_CONTROL_ACTION","i32,u32,b->",0,control,false)
    end
end

-- UI Kit treats left-stick deflection as menu navigation. VODKA also maps
-- WASD to that stick, so only accept explicit directions while moving.
local arrows={up="UP",down="DOWN",left="LEFT",right="RIGHT"}
local function pressed(action)
    if not UI.input.pressed(action) then return false end
    if not walking then return true end
    local input=vise.input
    if action=="accept" and input.is_down("SHIFT") and not input.is_down("RETURN") then return false end
    local key=arrows[action]
    if not key or input.is_down(key) or (input.pad_is_down and input.pad_is_down("DPAD_"..key)) then return true end
    if input.is_down("W") or input.is_down("A") or input.is_down("S") or input.is_down("D") then return false end
    if input.pad_axis and (math.abs(input.pad_axis("LX") or 0)>0.3 or math.abs(input.pad_axis("LY") or 0)>0.3) then
        return false
    end
    return true
end

local function openList(id)
    local options,index={},1
    if id=="category" then
        options,index=categories,category
    elseif id=="count" then
        options,index={"1 passenger","2 passengers","3 passengers","4 passengers","5 passengers   /   Shuttle"},survey.count
    elseif id=="record" then
        index=recordIndex
        for i,k in records do
            local r=readSaved(k)
            options[i]=k:sub(8).."   "..(if r then (if r.disabled then "[Off] " else "")..r.name else "Unavailable")
        end
    elseif id=="destination" then
        local list,current=destinations()
        index=current
        for i,v in list do
            options[i]=(if v.key then v.key:sub(8).."   " else "")..v.label
        end
    else
        table.insert(options,if survey[id] then "Replace with current position" else "Capture current position")
        if survey[id] then table.insert(options,"Remove point") end
        if history[id] then table.insert(options,"Undo last change") end
    end
    if #options==0 then status="No saved locations" return end
    popup={id=id,options=options,index=index,initial=index}
end

local function listInput()
    local p=popup
    if pressed("back") or vise.input.just_pressed("ESCAPE") then popup=nil return end
    local d=if pressed("up") or pressed("left") then -1 elseif pressed("down") or pressed("right") then 1 else 0
    if d~=0 then
        p.index=(p.index-1+d)%#p.options+1
    elseif pressed("accept") then
        popup=nil
        local action=p.options[p.index]
        if rows[p.id].kind=="choice" then
            if p.initial~=p.index then dispatch(p.id,nil,p.index-p.initial) end
        elseif action=="Remove point" then dispatch("removePoint",p.id)
        elseif action=="Undo last change" then dispatch("undoPoint",p.id)
        else dispatch(p.id) end
    end
end

function menu:_closed()
    editing,confirmation,confirmUntil,popup=nil,nil,nil,nil
    dirty=true
end
function menu:update()
    if editing then typeField() return true end
    if popup then listInput() return true end
    local ids=pages[section]
    if pressed("back") then
        if section=="home" then return false end
        if confirmation then status="Cancelled" end
        go("home",homeAt[section])
        dirty=true
        return true
    end
    local step=if pressed("down") then 1 elseif pressed("up") then -1 else 0
    if step~=0 then
        self.cursor=(self.cursor-1+step)%(#ids-1)+1
        if confirmation then confirmation,confirmUntil=nil,nil status="Cancelled" dirty=true end
        return true
    end
    local r=rows[ids[self.cursor+1]]
    local dir=if pressed("left") then -1 elseif pressed("right") then 1 else nil
    if not pressed("accept") and (not dir or (r.kind~="choice" and r.kind~="toggle")) then return true end
    if r.kind=="link" then
        if not enabled then status="Enable survey first"
        else go(r.id) end
    elseif not dir and (r.kind=="choice" or survey[r.id] and (r.id=="stop" or r.id=="wait" or r.id=="entrance") or history[r.id]) then
        if not enabled then status="Enable survey first"
        elseif Travel.active() then travelStatus="Cancel teleport first"
        elseif survey.tests.active then status="Clear passengers first"
        else openList(r.id) end
    elseif r.kind=="toggle" then
        dispatch(r.id,if dir then dir>0 else not r.on)
    else
        dispatch(if r.id=="travelAction" then "travel" else r.id,nil,dir)
    end
    dirty=true
    return true
end

local function guide()
    if not enabled then return "Enable Survey to begin" end
    if section=="travel" then return travelStatus end
    if section=="saved" then
        if not selected then return "No saved locations" end
        local t=selected.tests or {}
        local state=if selected.disabled then "Disabled" else selected.category or "Other"
        local result=if t.board=="passed" then "seated" else t.board or "untested"
        return string.format("%s   /   %s   /   %d   /   %s",records[recordIndex],state,selected.count or 1,result)
    end
    if confirmation then return "Confirm within 4 seconds" end
    if section=="finish" then
        return string.format("%s   /   %d passengers   /   %s",categories[category],survey.count,survey.tests.board)
    end
    if survey.tests.active then
        if survey.tests.board=="passed" then return "Next   Clear riders, then finish" end
        if survey.tests.board=="running" then return "Stay parked until everyone is seated" end
        return "Next   Board passengers"
    end
    if survey.name=="" then return "Next   01  Name the location" end
    if not survey.stop then return "Next   02  Capture the parked vehicle" end
    if not survey.wait then return "Next   02  Capture the waiting point" end
    if survey.tests.board=="passed" then return "Next   04  Save your results" end
    return "Next   03  Choose riders and spawn"
end

local blue,white,muted,ink={86,177,255,1},{239,244,251,1},{169,185,205,1},{11,19,32,1}
local green,amber={72,229,160,1},{255,190,72,1}
local draw=UI.draw
function menu:draw()
    local ids=pages[section]
    local x,y,w=32,38,444
    local function line(text,top,size,color,bold,right,width)
        draw.text(text,if right then x+w-16 else x+16,y+top,
            {size=size,color=color,bold=bold,align=if right then "right" else "left",max_width=width or w-32,capline=true})
    end
    draw.rect(x,y,w,50,{16,48,93,0.98})
    draw.rect(x,y+48,w,2,blue)
    line("RydeME",14,29,white,true)
    line("COORDINATE SUITE",19,17,blue,true,true)
    y+=50
    if popup then
        local p=popup
        local first=math.clamp(p.index-2,1,math.max(1,#p.options-4))
        draw.rect(x,y,w,38,ink)
        line(rows[p.id].text,12,20,blue,true)
        line(p.index.."  /  "..#p.options,13,17,muted,true,true)
        y+=38
        for i=first,math.min(first+4,#p.options) do
            local active=p.index==i
            draw.rect(x,y,w,37,if active then white else {18,28,43,0.98})
            draw.rect(x,y,4,37,if active then blue else ink)
            line(p.options[i],11,20,if active then ink else white,active)
            y+=37
        end
        draw.rect(x,y,w,39,ink)
        line(if UI.input.device()=="pad" then "D-pad   Navigate       A   Apply       B   Cancel"
            else "Arrows   Navigate       Enter   Apply       Backspace   Cancel",13,16,muted,false)
        return
    end
    draw.rect(x,y,w,37,ink)
    line(ids[1],12,18,blue,true)
    line(self.cursor.."  /  "..(#ids-1),12,17,muted,true,true)
    y+=37
    for i=2,#ids do
        local r=rows[ids[i]]
        local active=i-1==self.cursor
        local bg=if active then white elseif i%2==0 then {16,24,36,0.97} else {21,30,43,0.97}
        draw.rect(x,y,w,39,bg)
        if active then draw.rect(x,y,4,39,blue) end
        local fg=if active then ink else white
        local value=r.value
        local tint=if active then ink else muted
        if r.kind=="link" then value=(if value then value.."   " else "")..">"
        elseif r.kind=="choice" then value="<  "..value.."  >"
        elseif r.kind=="toggle" then
            value=if r.on then "ON" else "OFF"
            if r.on and not active then tint=green end
        elseif value=="Set  >" and not active then tint=green end
        local width=math.min(w-48,draw.measure(r.text,21,active)+12)
        line(r.text,12,21,fg,active,false,width)
        if value then line(value,13,19,tint,active,true,w-width-32) end
        y+=39
    end
    draw.rect(x,y,w,2,blue)
    draw.rect(x,y+2,w,108,ink)
    local r=rows[ids[self.cursor+1]]
    if editing then
        local text=editing.text
        while #text>0 and draw.measure(text.."|",22)>w-34 do text=text:sub(2) end
        line(if editing.id=="name" then "LOCATION NAME" else "X, Y, GROUND Z, HEADING",13,17,blue,true)
        line(text.."|",39,22,white,false)
        line(if editing.invalid then "Invalid / use -1976.6,-916.7,1.9,270" else "Enter   Apply       Esc   Cancel       Ctrl+Back   Clear",78,17,muted,false)
    else
        local help=if r.kind=="choice" and r.value and draw.measure(r.value,19)>230 then r.value else r.help
        line(guide(),12,18,blue,true)
        line(if section=="travel" then target.label else status,37,18,white,false)
        line(help,62,17,muted,false)
        local pad=UI.input.device()=="pad"
        line(if pad then "Stick   Walk     D-pad   Menu     A   Select     B   Back" else "WASD   Walk    Arrows   Menu    Enter   Select    Backspace   Back",86,15,muted,false)
    end
end

-- Coordinate blips use the installed VISE waypoint style, without claiming
-- the player's only GPS slot. The HUD and map follow the same three points.
local pins={
    {"stop","STOP",blue,vise.joaat("COLOR_BLUE"),0x41DD2EAF},
    {"wait","WAIT",amber,0x96085F9C,0x96085F9C},
    {"entrance","DOOR",green,vise.joaat("COLOR_GREEN"),0x333FC632},
}
local function visiblePoints()
    if not enabled or not markers then return nil end
    if UI.busy() and section=="saved" then
        if selected and not selected.disabled then return selected end
        return nil
    end
    return survey
end
local function removeOwned(pin,generation)
    local handle=pin.handle
    pin.handle=nil
    if not handle or generation~=pin.generation then return end
    local ok,x,y,z=U.call("MAP::GET_BLIP_COORDS","i32->v3",handle)
    local q=pin.point
    if not ok or type(x)~="number" or type(y)~="number" or type(z)~="number"
        or math.abs(x-q.x)>0.25 or math.abs(y-q.y)>0.25 or math.abs(z-q.z)>0.25 then return end
    local b=buffer.create(4)
    buffer.writei32(b,0,handle)
    U.call("MAP::REMOVE_BLIP","buf->",b)
end
local function syncMap(points)
    local generation
    for _,pin in pins do
        local q=points and points[pin[1]]
        if q==pin.point then continue end
        if generation==nil then
            local ok,g=pcall(vise.gameui.save_get,"Ober Pro Stats")
            if not ok or type(g)~="number" then return end
            generation=g
        end
        removeOwned(pin,generation)
        pin.point,pin.generation=q,generation
        if not q or not Travel.valid(q) then continue end
        local ok,id=U.call("MAP::BLIP_ADD_FOR_COORDS","u32,v3->i32",0x85C4987B,q.x,q.y,q.z)
        if not ok or type(id)~="number" or id==0 then continue end
        pin.handle=id
        local sent,colored=U.call("MAP::_BLIP_OVERRIDE_COLOUR","i32,b,u32->b",id,true,pin[4])
        if not sent or not colored then
            U.call("MAP::_BLIP_OVERRIDE_COLOUR","i32,b,u32->b",id,true,pin[5])
        end
        U.call("HUD::SET_BLIP_SCALE","i32,f32->b",id,0.75)
    end
end
local function drawPins(points)
    local project=UI.hooks.world_to_screen
    local position=UI.hooks.player_pos
    if not project or not position or not points then return end
    local px,py,pz=position()
    if not px or not py or not pz then return end
    for i,pin in pins do
        local q=points[pin[1]]
        if not q or not Travel.valid(q) or (px-q.x)^2+(py-q.y)^2+(pz-q.z)^2>10000 then continue end
        local sx,sy=project(q.x,q.y,(q.groundZ or q.z)+0.12)
        if not sx or not sy or sx<0 or sx>1 or sy<0 or sy>1 then continue end
        local x,y=sx*draw.width(),sy*draw.height()
        local h=30+(i-1)*16
        draw.rect(x-2,y-h,4,h,pin[3])
        draw.rect(x-6,y-3,12,6,pin[3])
        draw.rect(x-32,y-h-25,64,26,ink)
        draw.text(pin[2],x,y-h-19,{size=17,bold=true,color=pin[3],align="center",capline=true})
    end
end
UI.hud(function()
    if not enabled or (not hud and not markers) then return end
    if vise.gameui.phone and vise.gameui.phone.is_open then
        local ok,open=pcall(vise.gameui.phone.is_open)
        if ok and open then return end
    end
    local points=visiblePoints()
    if points and (points.stop or points.wait or points.entrance) then drawPins(points) end
    if not hud or (UI.busy() and (section~="points" or popup)) then return end
    local q,cab=sample()
    local x=draw.width()-480
    if UI.busy() then
        draw.rect(x,56,444,40,ink)
        draw.rect(x,56,4,40,blue)
        draw.text(if q then string.format("X %.2f   Y %.2f   Z %.2f   H %.1f",q.x,q.y,q.z,q.heading)
            else "Position unavailable",x+16,64,{size=20,max_width=412,color=white})
        return
    end
    draw.rect(x,56,444,78,ink)
    draw.rect(x,56,4,78,blue)
    draw.text((if cab then "Vehicle" else "On foot").."   /   "..status,x+16,64,
        {size=20,bold=true,max_width=410,color=blue})
    draw.text(if q then string.format("X %.2f   Y %.2f   Z %.2f   H %.1f",q.x,q.y,q.z,q.heading)
        else "Position unavailable",x+16,96,{size=20,max_width=412,color=white})
end)

local down,wasBusy=false,false
local nextMenu,nextTest=0,0
vise.on_tick(function(dt)
    local now=vise.time.clock()
    local key=vise.input.is_down("F2")
    if key and not down then
        if UI.busy() then UI.close_all() else UI.focus(menu) end
    end
    down=key
    if confirmUntil and now>confirmUntil then confirmation,confirmUntil=nil,nil status="Cancelled" dirty=true end
    if now>=nextMenu then
        nextMenu=now+(if enabled then 0.1 else 0.2)
        bridge:poll()
        if bridge:is_dirty() then bridge:sync() end
    end
    if survey.tests.active and now>=nextTest then
        nextTest=now+0.25
        local previous,t=status,survey.tests
        test("status")
        if status~=previous or not survey.tests.active or t.spawned~=survey.tests.spawned
            or t.seated~=survey.tests.seated then dirty=true end
    end
    if Travel.active() then
        local message=Travel.tick()
        if message then travelStatus,dirty=message,true end
    end
    local busy=UI.busy()
    local showPins=enabled and markers and (survey.stop or survey.wait or survey.entrance)
    if busy or wasBusy or hud or showPins then UI.tick(dt) end
    if dirty or wasBusy~=UI.busy() or busy~=UI.busy() then syncMap(visiblePoints()) end
    if dirty then refresh() end
    wasBusy=busy
end)
vise.on_unload(function() Travel.cancel() clear() syncMap(nil) end)
