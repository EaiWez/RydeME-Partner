do
    check(not command("travelGate"),"wait for cleanup")
    local mind=loaded["rydeme/passengers/mind"]
    mind.busy=function() return "ambient task" end
    for i=1,80 do frame() end
    mind.busy=nil
    resetWorld()
    local helper=loaded.vise_helpers
    local real=require("travel_helpers")
    for _,k in {"load_scene_start_sphere","is_load_scene_active","is_load_scene_loaded","load_scene_stop","teleport_entity"} do
        helper[k]=real[k]
    end
    local travel=require("coordinate_travel")
    local scene,loadedScene,deck,crowded=false,true,1.9,false
    local last,moves,heading=nil,0,90
    local streamStarts,streamStops=0,0
    local driving=true
    local old=vise.native.call
    helper.current_vehicle=function() return if driving then cab else nil end
    loaded["rydeme/passengers/peds"].scan=function()
        return if crowded then {size=1,handles={"visitor"}} else {size=0,handles={}}
    end
    vise.native.handle_valid=function(e) return e=="player" or e==cab end
    vise.native.call=function(name,sig,a,b,c,d,...)
        if name=="PED::IS_PED_IN_ANY_VEHICLE" then return driving end
        if name=="STREAMING::IS_LOAD_SCENE_ACTIVE" then return scene end
        if name=="STREAMING::LOAD_SCENE_START_SPHERE" then
            streamStarts+=1 scene=true return true
        end
        if name=="STREAMING::IS_LOAD_SCENE_LOADED" then return loadedScene end
        if name=="STREAMING::LOAD_SCENE_STOP" then streamStops+=1 scene=false return end
        if name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
            if not deck then return false end
            buffer.writef32(d,0,if scene then deck else 1.9)
            return true
        end
        if name=="ENTITY::GET_ENTITY_HEADING" then return heading end
        if name=="ENTITY::SET_ENTITY_HEADING" then heading=b return end
        if name=="ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then
            moves+=1
            last=a
            positions[a]={x=b,y=c,z=d}
            return
        end
        return old(name,sig,a,b,c,d,...)
    end
    vise.storage.keys=function() return {"survey_0002"} end
    check(json:find("VCIA South Alternate"),"default preset")
    for _,bad in {"1,2,3","1,2,3,4,5","1,2,nan,1","50000,1,2,3","1,2,3,361"} do
        check(not travel.parse(bad),"invalid coordinates")
    end
    local function finish()
        for i=1,40 do if not travel.active() then return end step() end
        error("unbounded travel")
    end
    scene=true step("travel")
    check(scene and streamStops==0 and not travel.active(),"leave other stream alone")
    scene=false
    wrongDriver=true step("travel") wrongDriver=false
    check(not travel.active(),"reject passenger seat")
    local actualDev=P.dev
    P.dev=function() return false end
    step("travel") check(not travel.active(),"Developer only")
    P.dev=actualDev
    step("travel") check(scene,"load requested "..tostring(json:match("Travel   Teleport / ([^\"]+)")))
    step("travel") check(not scene,"cancel while loading")
    step("travel") Ride.busy=yes step() Ride.busy=busy
    check(not scene and not travel.active(),"booking interruption")
    step("travel") driving=false step() driving=true
    check(not scene and not travel.active(),"driver changed")
    loadedScene=false step("travel") finish() loadedScene=true
    check(not scene,"timeout")
    deck=9 step("travel") finish() deck=1.9
    check(json:find("Wrong deck"),"upper level blocked")
    crowded=true step("travel") finish() crowded=false
    check(moves==0 and not scene,"no move on failed requests")
    step("travel") finish()
    check(last==cab and moves==1 and positions[cab].x==-1976.6 and positions[cab].y==-916.7 and heading==270,"preserve vehicle")
    check(json:find("Teleport verified"),"location readback")
    step("custom") typeText("-105.25, 14, 1.9, 89") typeKey("RETURN") UI.close_all() step()
    check(moves==1,"editing does not move")
    step("travel") finish()
    check(moves==2 and positions[cab].x==-105.25 and heading==89,"custom")
    step("destination") check(json:find("River Hotel 2 / stop"),"saved stop")
    step("travel") finish()
    check(moves==3 and math.abs(positions[cab].x-saved.stop.x)<0.01,"saved stop target")
    step("destination") step("travel")
    check(not travel.active() and moves==3,"never move car to entrance or wait")
    driving=false
    step("travel") finish()
    check(last=="player" and moves==4 and positions.player.x==saved.wait.x,"saved wait on foot")
    step("destination") check(json:find("River Hotel 2 / wait W2"),"another wait in same location")
    step("destination") check(json:find("River Hotel 2 / entrance"),"saved entrance")
    step("travel")
    for i=1,8 do if moves==5 then break end step() end
    check(moves==5 and positions.player.x==saved.entrance.x,"entrance on foot")
    step("travel")
    check(json:find("Move unconfirmed") and not travel.active(),"cancel after move never reports rollback")
    step("travel") step("enable",false)
    check(not travel.active() and moves==5,"disable cancels loading")
    step("travel") check(not travel.active(),"disabled travel")
    check(streamStarts==streamStops and not scene and not Ride.busy() and credits==wallet,"balanced streams")
end
