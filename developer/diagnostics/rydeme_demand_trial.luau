-- Temporary manual UAT entry only. Install after independent verification of
-- VISE 1.2.0, matched 1.0.2.1 profile, module hashes and an idle game.
-- Hold F3 for one second to show, press again to clear. Tap while idle for weather.
local plugin=vise.version().version -- Luau runtime, independent of the preflighted bundle
if plugin~="0.2.0" then vise.log("[RydeME demand UAT] unsupported Luau plugin "..tostring(plugin)) return end
local probe=require("rydeme_demand_probe_071")
local input=vise.input
local function log(s) vise.log("[RydeME demand UAT] "..s) end
local current,expires,tries=nil,0,0
local step=0
local stopping=false
local function stop()
    if not current then return end
    stopping=true
    local done,reason=current.clear()
    tries+=1
    if done then
        current,stopping,tries=nil,false,0
        log("clear confirmed")
    elseif tries==1 or tries==120 then
        log("STOP / cleanup pending / "..reason.." / attempts="..tries)
    end
end
local function onUnload(reason)
    if not current then return end
    if reason~="shutdown" then stop() end
    if current then log("STOP / unconfirmed cleanup on "..tostring(reason)) end
end
local ui=nil
local function sample()
    if not ui then
        ui=require("game_ui")
        -- VISE runs handlers newest first. Clear the owned handle before
        -- this script's facade drops its private style table.
        vise.on_unload(onUnload)
    end
    local trial=probe.new("1.2.0","1.0.2.1",ui,vise.native,vise.gameui)
    if not trial then log("map unavailable") return end
    local D=require("rydeme/dispatch/demand")
    local index=require("rydeme/locations/index")
    local cfg=require("rydeme/core/config").demand
    if not cfg.dynamic or type(D.at)~="function" then log("missing trial runtime") return end
    -- Same sampled curb, controlled dry times. Do not set game time or weather.
    local n=step%9+1
    local air=n<=5
    local slot=if air then index.airport_transfer[1] else index.nightlife[1]
    local a=index.data
    local p=table.freeze({x=a[slot+4]/10,y=a[slot+5]/10,z=a[slot+6]/10})
    local hour=if n==1 or n==6 then 4 elseif n==2 then 15 elseif air then 18 else 22
    local q=D.at(D.quote(hour,30,0),p)
    local radius=if n==4 or n==8 then cfg.coreRadius elseif n==5 or n==9 then cfg.edgeRadius else nil
    local mode=if radius then "radius" else "point"
    current=trial
    expires=vise.time.clock()+45
    local ok,why=trial.show({point=p,rate=q.rate},mode,radius)
    if not ok then log("STOP / "..why) stop() return end
    step=n
    log(string.format("%d %s %s %dm %.2fx (%.1f,%.1f,%.1f) %s / verify visuals manually",
        n,if air then "airport" else "nightlife",mode,radius or 0,q.rate,p.x,p.y,p.z,why))
end
local pressedAt=nil
local function tick()
    if stopping then
        if tries<120 then stop() end
        return
    end
    local pressed=input.just_pressed("F3")
    if current then
        if pressed or vise.time.clock()>=expires
            or vise.gameui.mission_flag()~=false then stop() end
        return
    end
    if pressed then pressedAt=vise.time.clock() end
    if not pressedAt then return end
    if not input.is_down("F3") then
        pressedAt=nil
        log(probe.weather(vise.native) or "weather unavailable")
    elseif vise.time.clock()-pressedAt>=1 then
        pressedAt=nil
        if vise.gameui.mission_flag()~=false then log("mission or unknown state") return end
        sample()
    end
end
local fault=false
vise.on_tick(function()
    if fault and (not current or tries>=120) then return end
    local ok,why=pcall(if fault then stop else tick)
    if not ok then
        if not fault then log("STOP / "..tostring(why)) else tries+=1 end
        fault=true
    end
end)
log("Luau "..plugin.." ready / hold F3 to show, press to clear, tap while idle for weather")
