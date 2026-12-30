--!nonstrict
-- Optional Maria WAV pack. Dispatch never waits for audio and never queues stale calls.
local U=require("rydeme/core/util")
local Voice=require("rydeme/passengers/voice")
local Radio={}
local root="rydeme/media/dispatch/maria/"
local enabled,busy,epoch=false,true,nil
local playing,owner,event,started
local failures,nextTry=0,0
local stopping,attempts,retryTicks=false,0,0
local cursor={}
local lastSource,pending
local nextDialogueCheck=0
local function dialogueActive()
    local known,talking=U.call("AUDIO::_IS_ANY_SCRIPTED_CONVERSATION_ONGOING","b->b",false)
    return known and talking==true
end

-- Only lines that agree with the facts on the current card. Alternate
-- variants in order without touching the gameplay random number stream.
local variants={
    shift={"shift_02","shift_03"},
    off={"shift_06","shift_07","shift_09","shift_10"},
    app={"pickup_01","pickup_02","pickup_03","pickup_04","pickup_05","pickup_06",
        "pickup_08","pickup_09","pickup_10","pickup_11","pickup_12","pickup_13","pickup_14","pickup_15"},
    street={"pickup_07","pickup_12","pickup_05"},
    pair={"group_01","group_03","group_05","group_07","group_09"},
    trio={"group_02","group_04","group_06","group_08","group_10"},
    stand={"stand_01"},standPair={"stand_03"},standTrio={"stand_06"},
    accepted={"accepted_01","accepted_02","accepted_03","accepted_04","accepted_05",
        "accepted_06","accepted_07","accepted_08","accepted_09","accepted_10"},
    nearby={"accepted_07","accepted_08","accepted_01"},
    cancel={"cancel_02","cancel_03","cancel_06","cancel_07"},
    weather={"weather_02","weather_05"},demand={"demand_01"},
}

local function selectLine(name,info)
    if name=="pickup" then
        if type(info)~="table" then return nil end
        local n,source=info.pax,info.taxiSource
        if n~=1 and n~=2 and n~=3 then return nil end
        if source~="App" and source~="Stand" and source~="Street" then return nil end
        lastSource=source
        if source=="Stand" then return if n==2 then "standPair" elseif n==3 then "standTrio" else "stand" end
        if n>1 then return if n==2 then "pair" else "trio" end
        return if source=="Street" then "street" else "app"
    elseif name=="accepted" then
        local source=if type(info)=="table" and info.taxiSource then info.taxiSource else lastSource
        return if source=="App" then "accepted" else "nearby"
    elseif name=="shift" or name=="off" or name=="cancel" or name=="weather" or name=="demand" then
        return name
    end
    return nil
end

local function available()
    local a=vise and vise.audio
    if type(a)=="table" and type(a.play_at)=="function" and type(a.playing)=="function"
        and type(a.stop)=="function" then return a end
    return nil
end

local function clear()
    playing,owner,event,started=nil,nil,nil,nil
    stopping,attempts,retryTicks=false,0,0
end

local function halt()
    if not playing then return true end
    if attempts>=3 or retryTicks>0 then return false end
    attempts+=1
    local ok,done=pcall(owner.stop,playing)
    if ok and done==true then clear() return true end
    local checked,active=pcall(owner.playing,playing)
    if checked and active==false then clear() return true end
    -- No replacement can start while this handle might still be active.
    stopping,retryTicks=true,15
    return false
end

function Radio.stop()
    pending=nil
    Voice.watchRadio(false)
    enabled,busy,lastSource=false,true,nil
    failures,nextTry=0,0
    return halt()
end

local function update(on,blocked,generation)
    if retryTicks>0 then retryTicks-=1 end
    local changed=epoch~=generation
    epoch=generation
    if enabled and on~=true then failures,nextTry=0,0 end
    if not enabled and on==true and stopping and attempts>=3 then
        -- After the retry limit, only a deliberate re-enable may verify
        -- natural completion. Keep blocking playback if still uncertain.
        local checked,active=pcall(owner.playing,playing)
        if checked and active==false then clear() end
    end
    enabled=on==true and type(generation)=="number" and generation>=0 and generation<math.huge
    Voice.watchRadio(enabled)
    busy=blocked~=false or Voice.radioSpeaking()
    if changed or not enabled then lastSource,pending=nil,nil end
    if not playing then return end
    if changed or not enabled or busy or stopping or U.clock-started>=9 or available()~=owner then
        halt()
        return
    end
    if U.clock>=nextDialogueCheck then
        nextDialogueCheck=U.clock+0.1
        if dialogueActive() then halt() return end
    end
    local ok,active=pcall(owner.playing,playing)
    if ok and active==false then clear()
    elseif not ok or active~=true then halt() end
end

local function play(name,key)
    if not enabled or busy or stopping or failures>=3 or U.clock<nextTry or Voice.radioSpeaking() then return false end
    local audio=available()
    if not key or not audio then return false end
    if dialogueActive() then return false end
    if playing then
        -- Never interrupt another line with an offer. Resolved calls may
        -- replace their own now-obsolete pickup announcement.
        if name~="off" and not ((name=="accepted" or name=="cancel") and event=="pickup") then return false end
        if not halt() then return false end
    end
    local lines=variants[key]
    local index=(cursor[key] or 0)%#lines+1
    cursor[key]=index
    local ok,id=pcall(audio.play_at,root..lines[index]..".wav",0,0,0,{volume=0.65})
    if not ok or type(id)~="number" or not (id>0 and id<math.huge and id%1==0) then
        -- Retry only on a new event after a cooldown. Three consecutive
        -- failures silence the optional pack until the next off/on cycle.
        failures+=1
        nextTry=U.clock+5*failures
        return false
    end
    failures,nextTry=0,0
    nextDialogueCheck=U.clock+0.1
    playing,owner,event,started=id,audio,name,U.clock
    return true
end

-- Only retain a dispatch while its originating offer or advisory is live.
function Radio.say(name,info,valid)
    if not enabled then return false end
    local key=selectLine(name,info)
    if not key then return false end
    pending=nil
    local before=failures
    if play(name,key) then return true end
    if valid and available() and failures==before and failures<3 then
        pending={name=name,key=key,valid=valid,expires=U.clock+12,retry=U.clock+0.2}
    end
    return false
end

function Radio.tick(on,blocked,generation)
    update(on,blocked,generation)
    local q=pending
    if not q then return end
    if U.clock>=q.expires or not q.valid() then pending=nil return end
    if busy or playing or stopping or U.clock<q.retry or U.clock<nextTry then return end
    q.retry=U.clock+0.2
    local before=failures
    if play(q.name,q.key) or failures~=before or not available() then pending=nil end
end

function Radio.status()
    if not enabled then return "Off" end
    if stopping or failures>0 or not available() then return "Text only" end
    if busy then return "Paused" end
    return if playing then "Speaking" else "Ready"
end

return Radio
