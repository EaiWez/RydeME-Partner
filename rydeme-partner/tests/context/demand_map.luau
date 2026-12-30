check(utf8==nil,"map replay must match VISE without utf8")
local D=require("rydeme/dispatch/demand")
local tip=D.recommend(D.quote(18,30,0),{x=-2575,y=-780},true)
local styles={}
local images,labels={},{}
local row,serialKey,fault=nil,1000,nil
local holds={}
local logo="rydeme/media/icons/rydeme_demand.png"
local icons,offset={},{}
for i,kind in {"Airport","Nightlife","Business","Hotel","Residential","Transport","Shopping","Leisure","General"} do
    icons[kind]="rydeme/media/icons/rydeme_"..string.lower(kind)..".png"
    offset[kind]=(i-1)*0x1000000
end
icons.Hub="rydeme/media/icons/rydeme_hub.png"
offset.Hub=10*0x1000000
icons.Office="rydeme/media/icons/rydeme_office.png"
offset.Office=11*0x1000000
icons.Taxi="rydeme/media/icons/rydeme_taxi.png"
offset.Taxi=9*0x1000000
local function spriteId(name)
    local zone,rgb=name:match("^rydeme_(%a+)_(%x%x%x%x%x%x)$")
    assert(icons[zone],"unexpected demand sprite")
    return tonumber(rgb,16)+offset[zone],zone
end
local function addRow(name,o)
    if name=="rydeme_stands" then
        assert(not row and o.image==icons.Taxi and o.label=="Taxi Stands")
        row=778 return row
    end
    assert(not row and name=="rydeme_demand" and o.image==logo and o.label=="RydeME Demand" and not o.glyph and not o.parent)
    if fault=="row" then return nil end
    row=777 return row
end
local function dropRow(id)
    assert(row==id and not next(images))
    if fault=="dropRow" then return false end
    row=nil return true
end
local function addSprite(name,o)
    local id,zone=spriteId(name)
    assert(row and not images[id] and o.image==icons[zone] and o.shape=="rounded" and o.fit=="inside" and o.rim>0 and o.rim_color==id%0x1000000)
    if fault=="sprite" then return nil end
    images[id]=o return id
end
local function dropSprite(id)
    assert(images[id] and not styles[id])
    if fault=="dropSprite" then return false end
    images[id]=nil return true
end
local gps={[0]="player",[2]="other mod"}
local handles={[3]={x=70,y=10,z=0,style=888}}
local calls,removed,serial,epoch=0,0,20,1
local owner,broken,delay,deny,mission,now=true,false,false,false,false,5
local other,ride,nextStop=3,nil,nil
local sample=nil
local weather="valid"
local badNative=nil
local function call(n,s,a,b,c,d,e,f)
    calls+=1
    if n=="MAP::_BLIP_SET_TEXT_BY_HASH" then
        assert(s=="i32,u32->" and handles[a] and images[handles[a].style] and labels[b])
        if fault=="bind" then error("bind rejected") end
        handles[a].key=b
    elseif n=="MAP::GET_BLIP_COORDS" then
        assert(s=="i32->v3")
        if broken then error("unreadable") end
        local p=handles[a]
        if not p then return 0,0,0 end
        return p.x,p.y,p.z
    elseif n=="MAP::DOES_BLIP_EXIST" then
        assert(s=="i32->b")
        return owner and handles[a]~=nil
    elseif n=="MAP::REMOVE_BLIP" then
        assert(s=="buf->" and buffer.len(a)==4)
        local id=buffer.readi32(a,0)
        assert(id~=other and handles[id] and owner)
        if not delay then handles[id]=nil removed+=1 buffer.writei32(a,0,0) end
    elseif n=="MAP::BLIP_ADD_FOR_COORDS" or n=="MAP::BLIP_ADD_FOR_RADIUS" then
        local radius=n=="MAP::BLIP_ADD_FOR_RADIUS"
        if radius then assert(s=="u32,v3,f32,b->i32" and (e==300 or e==750) and f==false)
        else assert(s=="u32,v3->i32" and e==nil) end
        if deny then return 0 end
        serial+=1
        local id=if radius then -serial else serial
        handles[id]={x=b,y=c,z=d,style=a,radius=e}
        if a==123 then sample=id elseif a==456 then nextStop=id elseif not styles[a] then ride=id end
        return id
    elseif n=="PATH::_HAS_ROUTE_IN_GPS_SLOT" then return gps[a]~=nil
    elseif n=="VISE::_START_GPS_ROUTE_TO_BLIP" then
        assert(a==1 and d==ride and gps[a]==nil)
        gps[a]=d return 1
    elseif n=="PATH::_STOP_ROUTE_IN_GPS_SLOT" then
        assert(a==1 and gps[a]==ride)
        gps[a]=nil
    elseif n=="MISC::GET_CURR_WEATHER_STATE" then
        assert(s=="buf,buf,buf->" and buffer.len(a)==4 and buffer.len(b)==4 and buffer.len(c)==4)
        if weather=="error" then error("no weather") end
        if weather=="missing" then return end
        buffer.writeu32(a,0,0x12345678)
        buffer.writeu32(b,0,0x88888888)
        buffer.writef32(c,0,if weather=="invalid" then 1.5 else 0.25)
    else
        badNative=n
        error(n)
    end
end
local nativeApi={available=yes,resolve=function() return "resolved" end,call=call}
vise.native=nativeApi
local allowStyle=true
local function addStyle(name,opts)
    if opts.category then
        local id=opts.sprite
        assert(row and opts.category==row and not opts.parent and not opts.sprite_color
            and images[id] and spriteId(name)==id and opts.frame_color==images[id].rim_color and not styles[id])
        if fault=="style" then return nil end
        styles[id]=opts.frame_color return id
    end
    assert(opts.parent==0x1857A152 and opts.sprite_color==opts.frame_color)
    local id=if name=="rdyeme_next" then 456 elseif name=="rydeme_demand_probe_071" then 123 else opts.sprite_color
    assert((id==456 or id==123 or name==string.format("rydeme_demand_%06X",id)) and not styles[id])
    styles[id]=opts.sprite_color
    return id
end
local function dropStyle(id)
    assert(styles[id] and id~=456)
    for _,p in handles do assert(p.style~=id,"premature style removal") end
    if not allowStyle then return false end
    styles[id]=nil return true
end
local function host() return setmetatable({},{__index=function() return noop end}) end
local bridge=host()
bridge.available=yes
bridge.generation=function() return epoch end
bridge.mission_flag=function() return mission end
bridge.phone,bridge.pause,bridge.settings,bridge.radio=host(),host(),host(),host()
bridge.status=function() return "map=ready map_rows=ready map_sprites=ready text=ready" end
bridge.text_key=function(text)
    if fault=="key" then return nil end
    -- Equal words may share a key. Each request still owns one hold.
    for k,value in labels do
        if value==text then holds[k]+=1 return k end
    end
    serialKey+=1 labels[serialKey]=text holds[serialKey]=1 return serialKey
end
bridge.text_key_release=function(key)
    assert(labels[key])
    if fault=="dropKey" then return false end
    if holds[key]>1 then holds[key]-=1 return true end
    for _,h in handles do assert(h.key~=key,"released a visible label") end
    holds[key]=nil
    labels[key]=nil return true
end
bridge.map={style_add=addStyle,style_remove=dropStyle,row_add=addRow,row_remove=dropRow,
    sprite_add=addSprite,sprite_remove=dropSprite}
vise.gameui=bridge
loaded.prompt_helpers,loaded.list_menu_helpers={},{}
loaded.rydeme_demand_probe_071=probe
local ui
if installed then
    ui=require("game_ui")
    check(ui.capabilities.map_styles=="native","installed adapter accepted host")
else
    ui={capabilities={map_styles="native",map_sprites="native",map_rows="native",text_keys="native"},
        map={row=addRow,remove_row=function(name) return (name=="rydeme_demand" or name=="rydeme_stands") and dropRow(row) end,
        sprite=addSprite,remove_sprite=function(name) return dropSprite(spriteId(name)) end,
        style=addStyle,remove_style=function(name)
        return dropStyle(if name=="rydeme_demand_probe_071" then 123 else spriteId(name))
    end}}
    loaded.game_ui=ui
end
local function create() return probe.new("1.2.0","1.0.2.1",ui,nativeApi,bridge) end
check(not probe.new("1.2.0","unknown",ui,nativeApi,bridge)
    and not probe.new("unknown","1.0.2.1",ui,nativeApi,bridge),"build gate")
check(not probe.new("1.2.0","1.0.2.1",{capabilities={}},nativeApi,bridge)
    and tip.text=="Stay near the airport","guidance independent")
local trial,duplicate=create(),create()
check(trial and trial.show(tip,"point") and styles[123]==0xE85540,"point style")
for _=1,1000 do check(not duplicate.show(tip,"point") and not trial.show(tip,"radius",300),"bounded") end
owner=false
check(not trial.clear() and styles[123] and handles[sample] and removed==0,"false does not prove absence")
broken=true
check(not trial.clear() and styles[123] and removed==0,"unknown readback")
owner,broken,delay=true,false,true
check(not trial.clear() and styles[123] and removed==0,"deferred removal")
delay,allowStyle=false,false
check(not trial.clear() and not handles[sample] and removed==1 and styles[123],"retain style lease")
allowStyle=true
check(trial.clear() and trial.clear() and removed==1 and not styles[123],"idempotent")
check(not trial.show(tip,"radius",5000) and not trial.show({point=tip.point},"point"),"invalid")
check(trial.show(tip,"radius",300) and sample<0,"signed radius")
local p=handles[sample]
p.x+=1
check(not trial.clear() and removed==1,"foreign coordinates")
p.x-=1
check(not trial.clear() and removed==1,"no reuse after mismatch")
handles[sample]=nil
check(trial.clear() and removed==1,"external deletion")
deny=true
check(not trial.show(tip,"point") and not styles[123],"failed creation")
deny=false
for _,kind in {"error","missing","invalid"} do
    weather=kind
    check(not probe.weather(nativeApi),"unknown weather")
end
weather="valid"
check(probe.weather(nativeApi)=="prev=12345678 next=88888888 blend=0.250","SDK output order")
-- Exercise real RydeME marker ownership beside a player waypoint and foreign route.
loaded["rydeme/locations/marks"]=nil
local marks=require("rydeme/locations/marks")
marks.target(marks.STYLE_FARE,{x=40,y=50,z=3})
marks.second({x=120,y=100,z=2})
local function coexist()
    return gps[0]=="player" and gps[1]==ride and gps[2]=="other mod" and handles[other]
        and handles[ride] and handles[nextStop] and styles[456]==0x8E5CF7 and not badNative
end
check(coexist(),"RydeME GPS installed")
local held=false
vise.version=function() return {version="0.2.0"} end
vise.input.is_down=function(k) return held and k=="F3" end
vise.time.clock=function() return now end
local function press(duration)
    held,keys.F3=true,true
    tick()
    keys.F3=false
    now+=duration
    tick()
    held=false
    tick()
end
local before=calls
local versionApi,priorTick=vise.version,tick
vise.version=function() return {version="1.2.0"} end
manualEntry()
check(tick==priorTick and logs[#logs]:find("unsupported Luau plugin"),"bundle is not plugin version")
vise.version=versionApi
manualEntry()
check(tick~=priorTick and logs[#logs]:find("ready / hold F3"),"actual plugin registers F3")
keys.F7,keys.F8,keys.F9=true,true,true
tick()
keys.F7,keys.F8,keys.F9=false,false,false
mission=true
press(1)
mission=false
check(calls==before and not styles[123],"no automatic work or mission")
press(.25)
check(logs[#logs]:find("blend=0.250") and calls==before+1,"manual weather")
local blue,amber,red=0x478BC9,0xEBA937,0xE85540
for i,rgb in {blue,amber,red,red,red,blue,amber,amber,amber} do
    press(1)
    local expected=if i==4 or i==8 then 300 elseif i==5 or i==9 then 750 else nil
    check(styles[123]==rgb and handles[sample] and handles[sample].radius==expected,logs[#logs])
    check(coexist(),"simultaneous slots and other markers")
    print(logs[#logs])
    local saved=sample
    held=true now+=1 tick() held=false tick()
    check(sample==saved,"single marker")
    if i==1 then now+=45 tick()
    elseif i==2 then mission=true tick() mission=false
    elseif i==3 then owner=false press(.1) owner=true tick()
    elseif i==9 then unload("reload")
    else press(.1) end
    check(not handles[saved] and not styles[123] and coexist(),"cleanup isolated")
end
-- Production path beside the active pickup, job GPS, second stop and foreign blip.
local text=require("rydeme/ui/text")
local drops=require("rydeme/locations/drops")
local district="São Norte"
local resolved={}
text.words_of=function(hash) resolved[hash]=true return district end
local live=require("rydeme/locations/demand_map")
do
    local layer=live.stands
    local points=require("rydeme/dispatch/curb").standPoints()
    check(#points==14,"fourteen pickup stands")
    local first=serial
    layer.tick(1,true,1)
    check(serial==first+#points+3 and row==778,"all stands plus hub")
    for i,p in points do
        local h=handles[first+i]
        check(layer.contains(p.slot) and h and h.x==p.x and h.y==p.y and h.z==p.z and not h.radius,"stand coordinates")
        check(labels[h.key]==p.label and p.label==(if p.slot==-3 then "VCIA Taxi Yard" else district),"stand name")
    end
    local hub=handles[first+#points+1]
    check(layer.contains(-1) and labels[hub.key]=="VCIA Main Taxi Hub" and images[hub.style].image==icons.Hub,"distinct shop icon")
    local second=handles[first+#points+2]
    check(layer.contains(-4) and labels[second.key]=="Gellhorn Taxi" and images[second.style].image==icons.Hub,"Gellhorn rental marker")
    local office=handles[first+#points+3]
    check(layer.contains(-5) and labels[office.key]=="RydeME Rental Office" and images[office.style].image==icons.Office,"separate office artwork")
    check(not layer.contains(-2),"no collection marker")
    layer.tick(120,true,1)
    check(serial==first+#points+3 and coexist(),"no duplicate pins or GPS changes")
    layer.tick(120.1,true,1,true)
    check(layer.contains(-1) and not layer.contains(5585) and not layer.contains(-2) and serial==first+#points+3 and coexist(),"off duty keeps only hub")
    layer.tick(120.2,true,1,false)
    check(layer.contains(-1) and layer.contains(5585) and serial==first+2*#points+3 and coexist(),"stand pins restored once")
    layer.tick(121,false,1)
    check(not row and not layer.contains(5585) and coexist(),"opt out cleans only stands")
    layer.tick(122,true,1)
    layer.stop()
    check(not row and not next(labels) and coexist(),"stand shutdown")
end
local original=D.current
local world=D.quote(4,30,0)
D.current=function() return world end
local function expectZones(airport,nightlife)
    local seen={}
    local counts,active,total={Airport=0,Nightlife=0},{},0
    for _,p in D.mapZones(world) do
        local sample=D.at(world,p)
        local area=drops.area_label(C.resolve(p.slot)[9] or 0)
        local name=p.zone..(if p.colour==red then " | Very high demand" else " | High demand")
        check(p.level==sample.level,"label uses the same local demand tier")
        if area~=0 and district=="São Norte" then
            check(resolved[area],"area hash resolved")
            name=district.." | "..name
        end
        check(not seen[p.slot] and sample.rate==p.rate and p.rate>=1.25 and p.radius==750,"unique local wave")
        active[offset[p.zone]+p.colour]=true
        seen[p.slot]=true
        check((sample.level=="High" and p.colour==amber) or (sample.level=="Very high" and p.colour==red),
            "shared high demand level and rim")
        local matched=0
        for _,h in handles do
            if h.x==p.x and h.y==p.y and h.z==p.z and styles[h.style]==p.colour and h.radius==750
                and images[h.style].image==icons[p.zone] and images[h.style].rim_color==p.colour
                and labels[h.key]==name then matched+=1 end
        end
        check(matched==1,"one correctly labelled radius per location")
        counts[p.zone]=(counts[p.zone] or 0)+1
        total+=1
    end
    local visible,keys=0,0
    for _,h in handles do if images[h.style] then visible+=1 end end
    for _,n in holds do keys+=n end
    check(counts.Airport==airport and counts.Nightlife==nightlife,"eligible representative counts")
    check(row and visible==total and total<=12 and keys==visible and coexist(),"one row, no duplicate handles, GPS retained")
    for id in images do check(active[id],"no unused category sprite") end
    return counts
end
local function empty()
    for id in handles do if id~=other and id~=ride and id~=nextStop then return false end end
    for id in styles do if id~=456 then return false end end
    return not row and not next(labels) and not next(holds) and not next(images) and coexist()
end
local catalog=require("rydeme/locations/index")
local both=D.quote(22,30,0)
local zones=D.mapZones(both)
for category,zone in {airport_transfer="Airport",nightlife="Nightlife"} do
    for _,slot in catalog[category] do
        local x,y=catalog.data[slot+4]/10,catalog.data[slot+5]/10
        local covered=false
        for _,p in zones do
            if p.zone==zone and (x-p.x)^2+(y-p.y)^2<=p.radius^2 then
                local quote=D.at(both,{x=x,y=y})
                check(quote.rate==p.rate and quote.level==p.level,"pickup and marker agree")
                covered=true
            end
        end
        check(covered,"active curb inside radius")
    end
end
before=calls
live.tick(0,false,1)
check(calls==before and empty(),"default off")
live.tick(0,true,1)
check(not empty() and #D.mapZones(world)==0 and #D.displayZones(world)==4,"quiet guidance separate from waves")
for _,p in D.displayZones(world) do check(p.colour==blue and p.level=="Pickup","quiet blue pickup guidance") end
before=calls
for frame=1,899 do live.tick(frame/60,true,1) end
check(calls==before,"no frame polling")
local start=serial
live.tick(15,true,1)
check(serial==start,"no churn")
world=D.quote(18,30,0)
live.tick(30,true,1)
expectZones(1,0)
check(styles[red] and serial>start,"airport peak")
world=D.quote(0,30,0)
live.tick(45,true,1)
expectZones(0,11)
check(styles[amber+0x1000000],"nightlife surge")
live.tick(46,true,2)
check(empty(),"profile handoff")
live.tick(47,true,2)
owner=false
before=removed
live.tick(48,false,2)
check(removed==before and not empty(),"wrong creator waits")
owner=true
live.tick(49,false,2)
check(empty(),"retry after sign out")
live.tick(50,true,2)
live.stop("reload")
check(empty(),"reload retires handles and styles")
live.tick(51,true,2)
before=calls
live.stop("shutdown")
check(calls==before,"no shutdown natives")
live.stop()
check(empty(),"explicit stop")
deny=true
live.tick(52,true,2)
check(empty(),"failed creation rolls back")
deny=false
live.tick(53,false,2)
live.tick(54,true,2)
expectZones(0,11)
for id in handles do if id~=other and id~=ride and id~=nextStop then handles[id]=nil end end
before=removed
live.forget()
check(empty() and removed==before,"world invalidation")
live.tick(55,true,2)
local reused=handles[serial] and serial or -serial
local prior=handles[reused].x
handles[reused].x=prior+10
live.tick(70,true,2)
check(handles[reused] and coexist(),"foreign marker protected")
handles[reused].x=prior
live.tick(71,false,2)
check(handles[reused] and coexist(),"reused handle never reclaimed")
handles[reused]=nil
live.tick(72,false,2)
check(empty(),"lease released after external deletion")
local resolve=nativeApi.resolve
nativeApi.resolve=function(n) return n~="MAP::_BLIP_SET_TEXT_BY_HASH" and resolve(n) end
live.tick(73,true,2)
check(empty() and D.recommend(D.quote(18,30,0),{x=-2575,y=-780},true),"missing label native leaves Home available")
live.tick(74,false,2)
nativeApi.resolve=resolve
world=both
live.tick(88,true,2)
expectZones(1,11)
handles[-serial]=nil
before=serial
live.tick(103,true,2)
check(serial==before+1,"one vanished radius replaced")
expectZones(1,11)
allowStyle=false
live.stop()
check(row and next(images) and not next(labels) and coexist(),"style hold defers row and sprite release")
allowStyle=true
live.tick(104,false,2)
check(empty(),"retry releases remaining resources")
for i,kind in {"row","sprite","style","key","bind","dropKey","dropSprite","dropRow"} do
    local t=100+i*20
    local releasing=kind:sub(1,4)=="drop"
    if releasing then live.tick(t,true,2) expectZones(1,11) end
    fault=kind
    live.tick(t+1,not releasing,2)
    check(coexist() and empty()~=releasing,"scoped failure "..kind)
    fault=nil
    live.tick(t+2,false,2)
    check(empty(),"no leaked resources after "..kind)
end
local noWave=D.quote(4,30,.95)
local low=D.quote(15,30,0)
local boundary=D.quote(17,2,0)
check(noWave.level=="Very high" and #D.mapZones(noWave)==0,"citywide surge without a local wave")
local localLow=D.at(low,tip.point)
check(localLow.zone=="Airport" and localLow.level=="Increased" and #D.mapZones(low)==0,"below High")
check(D.at(boundary,tip.point).rate==1.25,"exact threshold fixture")
for cycle=1,3 do
    local t=300+(cycle-1)*105
    world=boundary live.tick(t,true,2) expectZones(1,0)
    check(styles[amber] and not styles[blue],"threshold is amber")
    world=both live.tick(t+15,true,2) expectZones(1,11)
    check(styles[amber] and styles[amber+0x1000000],"same amber rim, distinct aircraft and cocktail")
    local steady=serial
    live.tick(t+30,true,2)
    check(serial==steady,"stable overlap does not create new handles")
    world=D.quote(22,30,.95) live.tick(t+45,true,2) expectZones(1,11)
    check(styles[red] and styles[red+0x1000000],"same red rim, distinct aircraft and cocktail")
    world=D.quote(23,30,.95) live.tick(t+60,true,2) expectZones(0,11)
    check(styles[red+0x1000000],"very high nightlife uses red")
    world=noWave live.tick(t+75,true,2)
    check(not empty() and #D.mapZones(world)==0,"quiet guidance after last wave")
    world=low live.tick(t+90,true,2)
    check(not empty() and #D.mapZones(world)==0,"pickup row below threshold")
end
for i,s in {{8,0,"Hotel","Residential","Transport"},{11,.55,"Shopping","Leisure","Hotel"},
        {16,.55,"Business","General","Transport"},{18,0,"Business","Airport","Transport"}} do
    world=D.quote(s[1],30,s[2])
    live.tick(600+i*20,true,2)
    local counts=expectZones(if s[1]>=15 then 1 else 0,0)
    for j=3,#s do check(counts[s[j]]~=nil,"icon "..s[j]) end
end
live.stop()
check(empty(),"all extra icons and styles retired")
for i,invalid in {"",string.rep("界",22),"name | venue","name~s~","bad\nline","missing"} do
    district=if invalid=="missing" then nil else invalid
    for tier,sample in {both,D.quote(22,30,.95)} do
        world=sample
        live.tick(700+i*40+tier*15,true,2)
        expectZones(1,11)
        live.stop()
        check(empty(),"label fallback cleanup for both tiers")
    end
end
D.current=original
print("Maximum simultaneous high demand zones",#zones)
marks.clear_all()
check(gps[0]=="player" and not gps[1] and gps[2]=="other mod" and handles[other]
    and not handles[ride] and not handles[nextStop],"GPS after job")
press(1)
epoch+=1
before=calls
press(.1)
for i=1,200 do tick() end
check(calls==before and handles[sample] and logs[#logs]:find("attempts=120"),"stale host stops safely")
check(not next(roads) and writes==0 and credits==0 and badNative==nil,"no gameplay side effects")
print(if tagged then "VISE 1.2.1 tagged facade + adapter / simulated natives"
    elseif installed then "VISE 1.2.0 facade + adapter / simulated natives" else "Demand map mock",checks)
