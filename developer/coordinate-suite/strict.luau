helpers.entity_coords=function(p)
    if world[p] and not positions[p] then positions[p]={x=world[p].x,y=point.y,z=point.z} end
    return originalCoords(p)
end
local calls=vise.native.call
vise.native.call=function(name,sig,a,...)
    if name=="VISE::_CREATE_PED" and expected[a] then
        local px,py,pz=...
        local ok=calls(name,sig,a,...)
        positions[string.format("%016d",nextPed)]={x=px,y=py,z=pz}
        return ok
    end
    if name=="ENTITY::DOES_ENTITY_EXIST" or name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then
        if world[a]==nil then return previous(name,sig,a,...) end
    end
    return calls(name,sig,a,...)
end
check(pilot.strict(),"strict provider")
check(command("spawn",input(1)).active,"strict started")
progress("spawn","passed")
check(created==1 and samples>=3,"actual wardrobe readbacks")
command("board")
progress("board","passed")
command("clear")
for i=1,50 do frame() end
check(not next(world) and not next(occupants),"tracked exit")
clean()
resetWorld()
check(command("spawn",input(5)).active,"full wardrobe party")
command("board")
check(progress("board","passed").seated==5 and created==6,"five tracked seated")
command("clear")
for i=1,50 do frame() end
check(not next(world) and not next(occupants),"all tracked exited")
clean()
resetWorld()
mode="load"
loaded["rydeme/passengers/peds"].passer_by=function() return "donor",1 end
check(command("spawn",input(1)).active,"recovery start")
progress("spawn","passed")
check(#requests==1 and roster[1]=="A" and cleanup.guard("A"),"ordinary donor claimed")
check(table.concat(logs," "):find("recovery donor attempt"),"recovery ran")
command("clear")
clean()
return "Strict wardrobe, verified entry, appearance recovery and donor fallback passed"
