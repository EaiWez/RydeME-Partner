-- Optional VISE script. All persistent writes belong to this script's staging file.
local Bridge=require("menu_bridge")
local UI=require("ui_kit")
local H=require("vise_helpers")
local U=require("rydeme/core/util")
local Travel=require("coordinate_travel")
local bridge=Bridge.new()
local title="RydeME Coordinate Suite"
local page=bridge:add_menu("rydeme_coordinates",title,"F2 opens the compact menu with left/right controls. Stay signed out as Developer.")
local menu={cursor=1,blur=false}
local categories={"Other","Airport","Hotel","Nightlife","Business","Shopping","Residential","Transport","Leisure"}
local purposes={"Standard","Airport transfer","Hospitality","Nightlife","Business","Shopping","Residential commute","Transport connection","Leisure"}
local enabled,hud,dirty=false,false,false
local survey,category,status
local editing,confirmUntil,confirmation,editKey,original
local markers=true
local section="home"
local function go(name,index)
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
local function cycleTarget(delta)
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
        if v==target or (v.id and v.id==target.id) then
            target=choices[(i-1+delta)%#choices+1]
            break
        end
    end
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
    saved={"SAVED LOCATIONS","record","retest","visit","edit","availability","remove"},
    travel={"TELEPORT","destination","custom","travelAction"},
}
local homeAt={location=2,points=3,test=4,finish=5,saved=6,travel=7}
local rows={}
local function dispatch(id,on,delta)
    if editing then return end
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
row("category","Category","Left or right changes the location type.","choice","01")
row("hud","Live XYZ and heading","Close the menu to see the HUD.","toggle","02")
row("markers","Point markers","Blue stop, amber wait, green entrance.","toggle","02")
row("stop","Vehicle stop","Park in the driver seat at the pickup curb.",nil,"02")
row("wait","Waiting point","Stand 3 to 8 m away on the same level.",nil,"02")
row("entrance","Entrance","Optional. Stand at the door on foot.",nil,"02")
row("count","Passengers","Left from 1 selects 5. Changes reset results.","choice","03")
row("spawn","Spawn passengers","Stay in the driver seat within 3 m of stop.",nil,"03")
row("board","Board passengers","Start boarding as passengers appear.",nil,"03")
row("clear","Clear riders","Keep points and results. Wait for riders to exit.",nil,"03")
row("save","Save and start new","Write to staging, then clear the draft.",nil,"04")
row("reset","Discard draft","Select twice. No saved record is deleted.",nil,"04")
row("record","Location","Left or right selects a saved record.","choice","Saved")
row("retest","Test as new survey","Copy points. Saving creates a new record.",nil,"Saved")
row("visit","Use stop for teleport","Select the stop. Teleport still requires Enter.",nil,"Saved")
row("edit","Edit location","Load a draft. Save updates this record.",nil,"Saved")
row("availability","Disable location","Keep the record. Exclude from use and review.",nil,"Saved")
row("remove","Remove location","Select twice to delete this staging record.",nil,"Saved")
row("destination","To","Left or right cycles destinations.","choice","Travel")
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
        rows[key].value=if survey[key] then "Set" elseif key=="entrance" then "Optional" else "Capture"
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

function menu:_closed()
    editing,confirmation,confirmUntil=nil,nil,nil
    dirty=true
end
function menu:update()
    if editing then typeField() return true end
    local pressed=UI.input.pressed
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
        elseif value=="Set" and not active then tint=green end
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
        line(if pad then "D-pad   Move / change      A   Select      B   Back" else "Arrows   Move / change     Enter   Select     Backspace   Back",86,15,muted,false)
    end
end

-- Camera projection uses the installed VISE native wrapper. No blips, GPS
-- changes or persistent world objects. Disabling Survey removes every pin.
local pins={{"stop","STOP",blue},{"wait","WAIT",amber},{"entrance","DOOR",green}}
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
    if markers then
        local preview=UI.busy() and section=="saved"
        if preview then
            if selected and not selected.disabled then drawPins(selected) end
        elseif survey.stop or survey.wait or survey.entrance then drawPins(survey) end
    end
    if not hud or UI.busy() then return end
    local q,cab=sample()
    local x=draw.width()-480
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
    if dirty then refresh() end
    wasBusy=busy
end)
vise.on_unload(function() Travel.cancel() clear() end)
