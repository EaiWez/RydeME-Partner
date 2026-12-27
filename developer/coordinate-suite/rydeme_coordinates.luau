-- Optional VISE script. All persistent writes belong to this script's staging file.
local Bridge=require("menu_bridge")
local UI=require("ui_kit")
local H=require("vise_helpers")
local U=require("rydeme/core/util")
local Travel=require("coordinate_travel")
local bridge=Bridge.new()
local title="RydeME Coordinate Suite"
local page=bridge:add_menu("rydeme_coordinates",title,"F6 opens these controls directly. Test with Developer signed out.")
local menu=UI.menu(title,{}, {blur=false})
local categories={"Other","Airport","Hotel","Nightlife","Business","Shopping","Residential","Transport","Leisure"}
local purposes={"Standard","Airport transfer","Hospitality","Nightlife","Business","Shopping","Residential commute","Transport connection","Leisure"}
local enabled,hud,dirty=false,false,false
local survey,category,status
local returnToMenu=false
local function blank(message)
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
    survey.tests=value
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
    local last=0
    for _,key in vise.storage.keys() do
        last=math.max(last,tonumber(key:match("^survey_(%d+)$")) or 0)
    end
    local key=string.format("survey_%04d",last+1)
    survey.category=categories[category]
    survey.purpose=purposes[category]
    if vise.storage.get(key)~=nil or not vise.storage.set(key,survey) then return end
    local saved=vise.storage.get(key)
    if saved and matches(saved,survey) then return key end
end

local preset={label="VCIA South Alternate",point={x=-1976.6,y=-916.7,z=1.9,heading=270}}
local target,custom=preset,nil
local function cycleTarget()
    local choices={preset}
    if custom then table.insert(choices,custom) end
    local keys=vise.storage.keys()
    table.sort(keys)
    for _,key in keys do
        if not key:match("^survey_%d+$") then continue end
        local saved=vise.storage.get(key)
        if type(saved)~="table" or saved.schema~=1 or type(saved.name)~="string" then continue end
        for _,field in {"stop","wait","entrance"} do
            if Travel.valid(saved[field]) then
                table.insert(choices,{id=key..field,label=saved.name.." / "..field,point=saved[field],foot=field~="stop"})
            end
        end
    end
    local nextTarget=preset
    for i,v in choices do
        if v==target or (v.id and v.id==target.id) then nextTarget=choices[i%#choices+1] break end
    end
    target=nextTarget
    status=if #choices==1 then "Preset only" else "Destination selected"
end

local function act(id,on)
    if id=="enable" then
        enabled=on
        if not enabled then Travel.cancel() clear() hud=false end
        status=if enabled then "Ready" else "Disabled"
    elseif not enabled then status="Enable survey first"
    elseif id=="hud" then hud=on
    elseif id=="clear" then clear()
    elseif id=="reset" then Travel.cancel() clear() blank("Survey reset")
    elseif id=="board" then
        if survey.tests.active then test("board") else status="Test spawning first" end
    elseif id=="travel" then
        if survey.tests.active then status="Clear passengers first" return end
        status=Travel.start(target.point,target.foot)
    elseif Travel.active() then status="Cancel teleport first"
    elseif id=="destination" then cycleTarget()
    elseif id=="custom" then
        local resume=UI.busy()
        if resume then menu:close() end
        UI.keyboard({title="X, Y, ground Z, heading",max=58,on_done=function(text)
            local q=Travel.parse(text)
            if q then
                custom={label=string.format("%.2f, %.2f, %.2f / %.1f",q.x,q.y,q.z,q.heading),point=q}
                target=custom
                status="Custom point selected"
            else status="Invalid coordinates - unchanged" end
            dirty,returnToMenu=true,resume
        end,
        on_cancel=function() returnToMenu=resume end}):open()
    elseif id=="name" then
        local resume=UI.busy()
        if resume then menu:close() end
        UI.keyboard({title="Location name",value=survey.name,max=36,on_done=function(text)
            survey.name=Bridge.sanitize_text(text,36)
            status,dirty="Name updated",true
            returnToMenu=resume
        end,
        on_cancel=function() returnToMenu=resume end}):open()
    elseif id=="save" then
        if survey.name=="" then status="Enter a location name" return end
        if not survey.stop or not survey.wait then status="Capture stop and wait point" return end
        clear()
        local ok,key=pcall(persist)
        if ok and key then blank("Saved "..key) else status="Save unverified - draft kept" end
    elseif survey.tests.active then status="Clear passengers first"
    elseif id=="category" then category=category%#categories+1 invalidate()
    elseif id=="count" then survey.count=survey.count%5+1 invalidate()
    elseif id=="spawn" then
        if not survey.stop or not survey.wait then status="Capture stop and wait point" return end
        test("spawn")
    elseif id=="stop" or id=="wait" or id=="entrance" then capture(id) end
end

-- Both VISE entry points use exactly the same actions and state.
local function row(id,label,description,toggle)
    local function selectRow(value)
        dirty=true
        local ok,err=pcall(act,id,value)
        if not ok then status="Action failed - see vise.log" vise.log(tostring(err)) end
    end
    local opts={id=id,desc=description}
    if toggle then
        page:add_toggle(id,label,description,false,selectRow)
        menu:add(UI.toggle(label,false,selectRow,opts))
    else
        page:add_action(id,label,description,selectRow)
        menu:add(UI.action(label,selectRow,opts))
    end
end
row("enable","Enable survey","Disable to release passengers and hide the HUD.",true)
row("hud","Live XYZ and heading","Use vehicle coordinates while seated.",true)
row("name","Location name","Type or use the on-screen keyboard.")
row("category","Category","Select to cycle location categories.")
row("stop","Capture vehicle stop","Park at the curb in the driver seat.")
row("wait","Capture waiting point","Stand on the pavement within 10 m of the stop.")
row("entrance","Capture entrance","Optional. Stand at the building entrance.")
row("count","Passengers","Select to cycle 1 to 5.")
row("spawn","Test spawning","Developer offline. Use RydeVans only and a Shuttle for 4 or 5.")
row("board","Test boarding","Stay parked. Boarding can start during spawning.")
row("clear","Clear test passengers","Release this survey's riders. Keep the test results.")
row("save","Save location and reset","Write a new staging record and start a fresh survey.")
row("reset","Reset without saving","Discard the current survey and clear riders.")
row("destination","Destination","Cycle VCIA South Alternate, custom and saved points. Waiting points and entrances require walking.")
row("custom","Enter XYZ and heading","Use commas and ground Z. Example -1976.6,-916.7,1.9,270. Select Teleport separately.")
row("travel","Teleport","Developer offline only. Stay still. Select again to cancel loading.")
local function refresh()
    local function label(id,text)
        menu:get(id).label=text
        page:set_label(id,text)
    end
    page:set_toggle("enable",enabled)
    page:set_toggle("hud",hud)
    menu:get("enable").value=enabled
    menu:get("hud").value=hud
    label("enable","Survey / "..status)
    label("destination","To / "..target.label)
    label("travel",(if Travel.active() then "Cancel / " else "Teleport / ")..status)
    label("name","Name / "..(if survey.name=="" then "Enter name" else survey.name))
    label("category","Category / "..categories[category])
    label("count","Passengers / "..survey.count)
    label("stop","Capture vehicle stop"..(if survey.stop then " [set]" else ""))
    label("wait","Capture waiting point"..(if survey.wait then " [set]" else ""))
    label("entrance","Capture entrance"..(if survey.entrance then " [set]" else " (optional)"))
    label("spawn","Test spawning / "..survey.tests.spawn)
    label("board","Test boarding / "..survey.tests.board)
    dirty=false
    if bridge:is_dirty() then bridge:sync() end
end
refresh()

UI.hud(function()
    if not enabled or not hud or UI.busy() then return end
    if vise.gameui.phone and vise.gameui.phone.is_open then
        local ok,open=pcall(vise.gameui.phone.is_open)
        if ok and open then return end
    end
    local q,cab=sample()
    local draw=UI.draw
    local x=draw.width()-480
    draw.rect(x,56,424,86,{18,16,33,0.92})
    draw.rect(x,56,4,86,{194,149,255,1})
    draw.text((if cab then "Vehicle" else "On foot").."   /   "..status,x+16,66,
        {size=21,bold=true,max_width=390,color={221,193,255,1}})
    draw.text(if q then string.format("X %.2f   Y %.2f   Z %.2f   H %.1f",q.x,q.y,q.z,q.heading)
        else "Position unavailable",x+16,102,{size=20,max_width=398,color={255,255,255,1}})
end)

local down,wasBusy=false,false
local nextMenu,nextTest=0,0
vise.on_tick(function(dt)
    local now=vise.time.clock()
    local key=vise.input.is_down("F6")
    if key and not down then
        if UI.busy() then UI.close_all() else menu:open() end
    end
    down=key
    if now>=nextMenu then
        nextMenu=now+(if enabled then 0.1 else 0.2)
        bridge:poll()
        if bridge:is_dirty() then bridge:sync() end
    end
    if survey.tests.active and now>=nextTest then
        nextTest=now+0.25
        local previous=status
        test("status")
        if status~=previous or not survey.tests.active then dirty=true end
    end
    if Travel.active() then
        local message=Travel.tick()
        if message then status,dirty=message,true end
    end
    local busy=UI.busy()
    if busy or wasBusy or hud then UI.tick(dt) end
    if returnToMenu then returnToMenu=false menu:open() end
    if dirty then refresh() end
    wasBusy=busy
end)
vise.on_unload(function() Travel.cancel() clear() end)
