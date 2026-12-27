-- Optional read-only projection of the R1 index. No DB table crosses the bridge.
local Context=require("rydeme/dispatch/context")
local Index=require("rydeme/locations/index")
local Drops=require("rydeme/locations/drops")
local Text=require("rydeme/ui/text")
local M={}
local categories={[0]="Other","Airport","Hospitality","Nightlife","Business","Shopping","Residential","Transport","Leisure"}
local names={
    [5585]="VCIA Central Lower",[5609]="VCIA North Lower",[5617]="VCIA South Lower",
    [6185]="Banner Hotel & Spa",[2809]="Kowaachobee Hotel",[10177]="The High Life Hotel",
    [10881]="High Tide Hotel",[10889]="Hotel Sapphire",[10897]="Y Hotel",
}
local cache,rows,labels={},{},{}
local nextSlot=1
local previous,results
local function name(d,slot)
    if names[slot] then return names[slot] end
    local hash=if d.label~=0 then d.label else Drops.area_label(d.area)
    if hash and hash~=0 and labels[hash]==nil then labels[hash]=Text.words_of(hash) or false end
    local label=labels[hash] or d.name
    return (label:gsub("~.-~",""):gsub("[%c]"," "))
end

local function resolve(slot)
    if cache[slot] then return cache[slot] end
    local raw,tag=Context.resolve(slot)
    if not raw then return end
    local d=Drops.decode(raw)
    local stop={x=d.x,y=d.y,z=d.z,heading=d.heading}
    local category=Index.stays[slot] or categories[tag] or "Other"
    local item={key="db_"..slot,schema=1,name=name(d,slot),category=category,stop=stop,
        eligible=Context.surveyStop~=nil and Context.surveyStop(slot)~=nil}
    if d.wait then item.wait={id="W1",x=d.wait.x,y=d.wait.y,z=d.wait.z,heading=d.heading} end
    cache[slot]=item
    return item
end

local function copy(item)
    if not item then return end
    local row=table.clone(item)
    row.stop=table.clone(item.stop)
    if item.wait then row.wait=table.clone(item.wait) end
    return row
end

function M.get(key)
    if type(key)~="string" then return end
    local slot=tonumber(key:match("^db_([1-9]%d*)$") or "")
    if not slot or slot>#Index.data or (slot-1)%8~=0 then return end
    return copy(resolve(slot))
end

-- Lazy and incremental. Resolve at most 16 records per unpaused tick.
local warming=false
function M.tick()
    if not warming then return end
    for _=1,16 do
        if nextSlot>#Index.data then warming=false return end
        local item=resolve(nextSlot)
        nextSlot+=8
        if item then
            table.insert(rows,{item=item,search=string.lower(item.name.." "..item.category.." "..item.key)})
        end
    end
end

function M.page(filter)
    if nextSlot<=#Index.data then
        warming=true
        return {ready=false,total=0,items={}}
    end
    filter=filter or {}
    local query=string.lower(filter.query or "")
    local near=filter.near
    local category=filter.category
    local eligible=filter.eligible==true
    -- Reuse the same ordered matches across page turns. No per-frame scanning.
    local signature=string.format("%s/%s/%s/%.2f/%.2f/%s",tostring(category),tostring(eligible),
        tostring(near~=nil),if near then near.x else 0,if near then near.y else 0,query)
    if previous~=signature then
        local list={}
        for i,entry in rows do
            local item=entry.item
            if eligible and not item.eligible then continue end
            if category and category~="" and category~="All" and category~=item.category then continue end
            if query~="" and not string.find(entry.search,query,1,true) then continue end
            local distance
            if near then distance=math.sqrt((item.stop.x-near.x)^2+(item.stop.y-near.y)^2) end
            table.insert(list,{index=i,distance=distance})
        end
        if near then
            table.sort(list,function(a,b)
                if a.distance==b.distance then return a.index<b.index end
                return a.distance<b.distance
            end)
        end
        previous,results=signature,list
    end
    local offset=math.max(0,math.floor(filter.offset or 0))
    local items={}
    for i=offset+1,math.min(offset+8,#results) do
        local match=results[i]
        local item=copy(rows[match.index].item)
        item.distance=match.distance
        table.insert(items,item)
    end
    return {ready=true,items=items,total=#results}
end

return M
