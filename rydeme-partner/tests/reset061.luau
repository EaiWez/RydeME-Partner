-- Coordinated profile resets use in-memory host faults only. No real saves.
local originalStore,originalRemove=vise.storage.set,vise.storage.remove
local originalGet=vise.storage.get
local originalSave,originalRead=vise.gameui.save_set,vise.gameui.save_get
local function copy(value)
    if type(value)~="table" then return value end
    local result={}
    for k,v in value do result[k]=copy(v) end
    return result
end
local function same(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in a do if not same(v,b[k]) then return false end end
    for k in b do if a[k]==nil then return false end end
    return true
end
local function record(rides,money)
    return string.format('{"v":3,"stars":%d,"reviews":%d,"rides":%d,"meters":12000,"money":%d,"best":3,"day":0,"day_rides":0,"day_money":0,"day_seconds":0,"accepted":150,"declined":1,"expired":2,"cancelled":0,"goalDay":0,"daily":0,"week":0,"weekly":0,"areas":""}',rides*5,rides,rides,money)
end
local function booking()
    return {group=false,shared=false,reduced=false,length="Long",preferred="Business"}
end
local function boot(id,unified,absent)
    table.clear(kv) table.clear(blobs)
    for name in loaded do if loaders[name] then loaded[name]=nil end end
    vise.storage.get,vise.storage.set,vise.storage.remove=originalGet,originalStore,originalRemove
    vise.gameui.save_set,vise.gameui.save_get=originalSave,originalRead
    failedWrites,status=false,nil
    gen+=1
    local config=require("rydeme/core/config")
    config.unifiedFixture=unified==true
    blobs["Ober Pro Stats"]=record(150,1000)
    if not absent then
        kv.rdyeme_profiles_v1={created=true,stats=record(30,300),rev1=7,rev2=11,future={keep=42}}
        if unified then
            kv.rdyeme_profiles_v1.schema=1
            kv.rdyeme_profiles_v1.migration="complete"
            kv.rdyeme_profiles_v1.lucia=record(150,1000)
        end
        for _,key in {"pro_settings_v1","rdyeme_second_preferences"} do
            kv[key]=booking()
            kv[key].preset1=booking()
            kv[key].baseFare,kv[key].minimum=31,57
            kv[key].future={keep="untouched"}
        end
        for _,key in {"pro_disabled","rdyeme_second_services"} do
            kv[key]={Saver=true,Economy=true,Comfort=true,RydeVans=false,FutureService=true,future={keep=9}}
        end
    end
    local stats=require("rydeme/storage/stats")
    local profiles=require("rydeme/career/profiles")
    local pref=require("rydeme/storage/preferences")
    local tiers=require("rydeme/dispatch/tiers")
    local career=require("rydeme/career/career")
    local journal=require("rydeme/notifications/journal")
    stats.tick()
    local function activate(target,action)
        local old=profiles.id
        local ok,why=stats.activate(target,action)
        if ok then
            career.switch(old,action~=nil)
            check(pref.switch(old,action~=nil),"verified preference handoff")
            check(tiers.switch(old,action~=nil),"verified service handoff")
            journal.switch(old,action~=nil)
        end
        return ok,why
    end
    if id~=1 then check(activate(id),"initial profile") end
    return {stats=stats,profiles=profiles,pref=pref,tiers=tiers,activate=activate}
end
local function snapshot()
    return {kv=copy(kv),blobs=copy(blobs)}
end
local function retained(e,before,why)
    check(why=="Change not saved. Profile kept.","verified failure message")
    check(same(kv,before.kv) and same(blobs,before.blobs),"all original records restored")
    check(not e.stats.blocked(),"verified rollback remains usable")
end

for _,unified in {false,true} do
    for _,id in {1,2} do
        local e=boot(id,unified)
        local before=snapshot()
        local prefKey=if id==1 then "pro_settings_v1" else "rdyeme_second_preferences"
        local serviceKey=if id==1 then "pro_disabled" else "rdyeme_second_services"
        local otherPref=if id==1 then "rdyeme_second_preferences" else "pro_settings_v1"
        local otherServices=if id==1 then "rdyeme_second_services" else "pro_disabled"
        check(e.activate(id,"reset") and e.stats.now.rides==0 and e.stats.now.money==0,"career reset")
        check(e.pref.values.group and e.pref.values.length=="Any" and not e.pref.preset(1,{rides=150}),"live preferences reset")
        check(kv[prefKey].group and kv[prefKey].length=="Any" and not kv[prefKey].preset1,"durable preferences reset")
        check(kv[prefKey].baseFare==31 and kv[prefKey].minimum==57 and same(kv[prefKey].future,before.kv[prefKey].future),"global and unknown preference fields retained")
        check(kv[serviceKey].Saver==nil and kv[serviceKey].RydeVans==nil and kv[serviceKey].FutureService and kv[serviceKey].future.keep==9,"known services only reset")
        check(same(kv[otherPref],before.kv[otherPref]) and same(kv[otherServices],before.kv[otherServices]),"other driver settings retained")
        check(kv.rdyeme_profiles_v1.future.keep==42,"unknown profile metadata retained")
        check(e.tiers.toggle({name="Saver",on=true}) and kv[serviceKey].FutureService,"unknown service flag survives next toggle")
    end
    local e=boot(2,unified)
    local before=snapshot()
    check(e.activate(1,"delete") and e.profiles.id==1 and not e.profiles.exists(),"Jason deletion selects Lucia")
    check(e.stats.now.money==1000 and same(kv.pro_settings_v1,before.kv.pro_settings_v1) and same(kv.pro_disabled,before.kv.pro_disabled),"deletion preserves Lucia")
    check(kv.rdyeme_second_preferences.group and kv.rdyeme_second_services.Saver==nil,"deletion resets Jason preferences and services")
end

for _,id in {1,2} do
    local prefKey=if id==1 then "pro_settings_v1" else "rdyeme_second_preferences"
    local serviceKey=if id==1 then "pro_disabled" else "rdyeme_second_services"
    for _,key in {prefKey,serviceKey,"rdyeme_profiles_v1"} do
        for _,fault in {"false","throw","noop","write-false","write-throw"} do
            local e=boot(id)
            local before=snapshot()
            local hit=false
            vise.storage.set=function(k,v)
                if k==key and not hit then
                    hit=true
                    if fault=="write-false" or fault=="write-throw" then originalStore(k,v) end
                    if fault=="throw" or fault=="write-throw" then error("injected reset write") end
                    return fault=="noop"
                end
                return originalStore(k,v)
            end
            local ok,why=e.activate(id,"reset")
            check(hit and not ok and e.profiles.id==id and e.stats.now.rides>0,"refuse "..key.." / "..fault)
            retained(e,before,why)
        end
    end
end

for _,fault in {"false","throw","noop","write-false","write-throw"} do
    local e=boot(1)
    local before=snapshot()
    local hit=false
    vise.gameui.save_set=function(k,g,v)
        if k=="Ober Pro Stats" and not hit then
            hit=true
            if fault=="write-false" or fault=="write-throw" then originalSave(k,g,v) end
            if fault=="throw" or fault=="write-throw" then error("injected story write") end
            return fault=="noop"
        end
        return originalSave(k,g,v)
    end
    local ok,why=e.activate(1,"reset")
    check(hit and not ok and e.stats.now.rides==150,"refuse ambiguous story reset")
    retained(e,before,why)
end

for _,fault in {"false","throw","noop","write-false","write-throw"} do
    local e=boot(1)
    check(e.stats.spendAllowance("cancel",e.stats.allowances(),function() return true end),"seed consumed protection")
    local before=snapshot()
    local hit=false
    vise.gameui.save_set=function(k,g,v)
        if k=="RydeME Benefits 1" and not hit then
            hit=true
            if fault=="write-false" or fault=="write-throw" then originalSave(k,g,v) end
            if fault=="throw" or fault=="write-throw" then error("injected usage write") end
            return fault=="noop"
        end
        return originalSave(k,g,v)
    end
    local ok,why=e.activate(1,"reset")
    check(hit and not ok and e.stats.now.rides==150,"refuse ambiguous usage reset")
    retained(e,before,why)
end

-- If original keys did not exist, verified rollback must remove them again.
do
    local e=boot(1,false,true)
    local before=snapshot()
    failedWrites=true
    local ok,why=e.activate(1,"reset")
    failedWrites=false
    check(not ok and kv.pro_settings_v1==nil and kv.pro_disabled==nil and kv.rdyeme_profiles_v1==nil,"absent records remain absent")
    retained(e,before,why)
end

for _,key in {"pro_settings_v1","pro_disabled"} do
    local e=boot(1)
    local hit=false
    vise.storage.set=function(k,v)
        if k==key and not hit then
            hit=true
            local changed=copy(v)
            changed.future={external="preserve"}
            kv[k]=changed
            return true
        end
        return originalStore(k,v)
    end
    local ok,why=e.activate(1,"reset")
    check(not ok and why=="Change incomplete. Check storage." and e.stats.blocked(),"unexpected prepared-record edit fails closed")
    check(kv[key].future.external=="preserve" and e.stats.now.rides==150,"unexpected prepared-record edit is not overwritten")
end

-- Do not overwrite an unexpected edit under the guise of rollback.
for _,field in {"future","stats","rev2","missing"} do
    local e=boot(1)
    local hit=false
    vise.storage.set=function(k,v)
        if k=="rdyeme_profiles_v1" and not hit then
            hit=true
            local changed=copy(v)
            if field=="future" then changed.future.keep=99
            elseif field=="stats" then changed.stats=record(31,999)
            elseif field=="rev2" then changed.rev2=999 end
            kv[k]=if field=="missing" then nil else changed
            return true
        end
        return originalStore(k,v)
    end
    local ok,why=e.activate(1,"reset")
    check(not ok and why=="Change incomplete. Check storage." and e.stats.blocked(),"unexpected metadata is not success")
    check(not e.stats.activate(2),"incomplete rollback blocks switching")
    check(if field=="missing" then kv.rdyeme_profiles_v1==nil elseif field=="future" then kv.rdyeme_profiles_v1.future.keep==99 elseif field=="stats" then kv.rdyeme_profiles_v1.stats==record(31,999) else kv.rdyeme_profiles_v1.rev2==999,"unexpected metadata edit is preserved")
end

for _,fault in {"noop","throw","missing-remove"} do
    local absent=fault=="missing-remove"
    local e=boot(1,false,absent)
    local prefWrites=0
    vise.storage.set=function(k,v)
        if k=="pro_disabled" then return false end
        if k=="pro_settings_v1" then
            prefWrites+=1
            if prefWrites>1 then
                if fault=="throw" then error("injected rollback") end
                return true
            end
        end
        return originalStore(k,v)
    end
    if absent then vise.storage.remove=nil end
    local ok,why=e.activate(1,"reset")
    check(not ok and why=="Change incomplete. Check storage." and e.stats.blocked(),"unverified preference rollback blocks progress")
    check(e.stats.now.rides==150 and e.profiles.revision(1)==(if absent then 0 else 7),"failed preparation never clears career")
end

do
    local e=boot(1)
    local before=snapshot()
    local attempts=0
    vise.storage.set=function(k,v) attempts+=1 return originalStore(k,v) end
    check(not e.activate(2,"reset") and attempts==0,"reset target validation precedes preparation")
    status="not_read" gen+=1 e.stats.tick()
    check(not e.activate(1,"reset") and attempts==0,"unreadable story precedes preparation")
    check(same(kv,before.kv) and same(blobs,before.blobs),"refused reset keeps storage untouched")
end
print("Coordinated reset checks",checks)
