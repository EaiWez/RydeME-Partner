// Standalone Developer diagnostic checks. Uses real diagnostics and cleanup with synthetic native reads.
import fs from 'node:fs'
import { LuauState } from 'luau-web'
import { fileURLToPath } from 'node:url'

process.chdir(fileURLToPath(new URL('../',import.meta.url)))
const read = path => fs.readFileSync(path,'utf8')
const vm = await LuauState.createAsync()
try {
  const code = `
local logs={}
local flags={dev=true,detail="Detailed",enabled=true}
local P={epoch=9,dev=function() return flags.dev end,value=function(i) assert(i==11) return flags.detail end}
local U={clock=0,log=function(line) table.insert(logs,line) end}
local now,reads=0,0
local car,driver,empty=string.rep("v",16),string.rep("d",16),string.rep("\\0",16)
local people={string.rep("a",16),string.rep("b",16),string.rep("c",16),string.rep("e",16)}
local occupied,exists={},{}
local max,total,available,layout=7,8,8,0xE67690A6
local model="0xC38702A78B32861B"
local altered,abort,velocity,unknown,warp,dead=false,false,0,false,6,false
local V={model=model,enabled=function() return flags.enabled end}
local forbidden={}
local function native(name,sig,a,b,c)
    reads+=1
    if name=="PED::GET_VEHICLE_PED_IS_USING" then return car end
    if name=="ENTITY::GET_ENTITY_SPEED" then return velocity end
    if name=="ENTITY::IS_ENTITY_DEAD" then return dead end
    if name=="VEHICLE::IS_VEHICLE_ON_ALL_WHEELS" then return true end
    if name=="ENTITY::GET_ENTITY_MODEL" then return if a==car then model else "rider" end
    if name=="ENTITY::GET_ENTITY_COORDS" then return -5966.8,-2450.3,1.7 end
    if name=="ENTITY::GET_ENTITY_HEADING" then return 24 end
    if name=="VISE::_GET_TEXT_LABEL" then buffer.writestring(b,0,"Test airport") return 12 end
    if name=="VEHICLE::GET_VEHICLE_LAYOUT_HASH" then return layout end
    if name=="VEHICLE::GET_VEHICLE_CLASS" then return 12 end
    if name=="VEHICLE::GET_NUMBER_OF_VEHICLE_DOORS" then return 6 end
    if name=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return max end
    if name=="VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS" then return total end
    if name=="VEHICLE::_GET_NUM_AVAILABLE_VEHICLE_SEATS" then return available end
    if name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then
        if b==-1 then return if abort then empty else driver end
        return occupied[b] or empty
    end
    if name=="VEHICLE::IS_SEAT_WARP_ONLY" then
        if unknown and b==1 then error("unreadable") end
        return b==warp
    end
    if name=="VEHICLE::IS_VEHICLE_SEAT_FREE" then return not occupied[b] and not (altered and b==1) end
    if name=="VEHICLE::_GET_ENTRY_POINT_POSITION" then return -5965.4,-2450.3,1.7 end
    if name=="PED::IS_PED_SITTING_IN_VEHICLE" or name=="PED::IS_PED_IN_VEHICLE" then return true end
    table.insert(forbidden,name)
    error(name)
end
local vise={native={call=native},time={clock=function() return now end}}
U.call=function(...) return pcall(native,...) end
U.exists=function(h) return exists[h]==true end
local modules={
    ["vise_helpers"]={player_ped=function() return driver end},
    ["rydeme/vans/control"]=V,
    ["rydeme/career/profiles"]=P,
    ["rydeme/core/util"]=U,
    ["rydeme/core/config"]={version="dev-test"},
    ["rydeme/vehicles/cabs"]={indices=function() return {0,1,2,3,4} end},
    ["rydeme/dispatch/context"]={resolve=function(id)
        if id==1729 then return {5,-59668,-24503,17,24,0,0,0,0,0x2C8C47AE} end
    end},
}
local function require(k) return assert(modules[k],k) end
local C=(function()
${read('scripts/rydeme/lib/passengers/cleanup.luau')}
end)()
modules["rydeme/passengers/cleanup"]=C
local D=(function()
${read('../developer/diagnostics/diagnostics.luau')}
end)()
${read('tests/vans_diagnostics.luau')}`
  await vm.loadstring(code,'vans_diagnostics',true)()
} finally { vm.destroy() }
