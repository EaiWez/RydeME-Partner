--!strict
-- Standard context prompts require a fresh press after a confirmed release.
local U = require("rydeme/core/util")

local call, log = U.call, U.log

local M = {}

-- The game's "Accept" and "Decline" (global text block, in the player's language).
local ACCEPT_LABEL, DECLINE_LABEL = 0x44C423F6, 0x1DC4BA7F
local ACCEPT_ACTION, DECLINE_ACTION = vise.joaat("INPUT_CONTEXT_A"), vise.joaat("INPUT_CONTEXT_B")


-- Borrow the app's three label slots only while its phone page is closed.
local FARE_LABELS = {0xBF03BCA5,0x26806143,0x4E692A09}
local fare_id: number? = nil
local borrowed = 0
local accept_id: number? = nil
local decline_id: number? = nil
local was_down: { [string]: boolean } = {}
-- A button held through a map close must be released first.
local armed: { [string]: boolean } = {}

local function bindLabel(id:number,label:number):boolean
    local ok,result=call("HUD::UI_PROMPT_SET_TEXT","i32,i32->",id,if label>=0x80000000 then label-0x100000000 else label)
    return ok and result~=false
end

local function make(action: number, label: number): number?
    local ok, id = call("HUD::_UI_PROMPT_REGISTER_BEGIN", "->i32")
    if not ok or type(id) ~= "number" or id <= 0 then
        return nil
    end
    call("HUD::_UI_PROMPT_SET_CONTROL_ACTION", "i32,u32->i32", id, action)
    local bound = bindLabel(id,label)
    call("HUD::_UI_PROMPT_SET_STANDARD_MODE", "i32,i32->", id, 0)
    call("HUD::_UI_PROMPT_END_REGISTRATION", "i32->", id)
    if not bound then
        call("HUD::_UI_PROMPT_DELETE", "i32->", id)
        return nil
    end
    call("HUD::_UI_PROMPT_SET_ENABLED", "i32,b->", id, true)
    call("HUD::_UI_PROMPT_SET_VISIBLE", "i32,b->", id, true)
    return id
end

local function remove(first: number?, second: number?)
    for _, id in { first, second } do
        if id ~= nil then
            local ok, valid = call("HUD::_UI_PROMPT_IS_VALID", "i32->b", id)
            if ok and valid then
                call("HUD::_UI_PROMPT_DELETE", "i32->", id)
            end
        end
    end
end

-- Page prompts are independent of the Accept and Decline prompts.
local PREV, NEXT = vise.joaat("INPUT_GAME_MENU_TAB_LEFT"), vise.joaat("INPUT_GAME_MENU_TAB_RIGHT")
local previous: number? = nil
local following: number? = nil
local retryAt = 0
function M.pages(active: boolean, left: number, right: number)
    if not active then
        if previous or following then remove(previous, following) end
        previous, following, retryAt = nil, nil, 0
    elseif not previous and U.clock >= retryAt then
        previous, following = make(PREV, left), make(NEXT, right)
        if not previous or not following then
            remove(previous, following)
            previous, following, retryAt = nil, nil, U.clock + 2
            log("phone page prompts unavailable")
        end
    end
end

function M.clear()
    if fare_id then remove(fare_id,nil) end
    fare_id=nil
    for i=1,borrowed do call("VISE::_CLEAR_TEXT_LABEL","u32->b",FARE_LABELS[i]) end
    borrowed=0
    remove(accept_id, decline_id)
    accept_id, decline_id = nil, nil
    was_down = {}
    armed = {}
end

function M.forget()
    fare_id,borrowed=nil,0
    previous, following, retryAt = nil, nil, 0
    accept_id, decline_id = nil, nil
    was_down, armed = {}, {}
end

function M.releaseFare()
    if borrowed>0 then M.clear() end
end

function M.hasFare(): boolean return fare_id~=nil end

function M.setFare(gross:number,step:number):boolean
    if not fare_id or not accept_id or gross<=0 then return false end
    local extra=step*5
    local label=if step==0 then "Select meter (+0%)" else string.format("Select $%d fixed (+%.1f%%)",gross+extra,100*extra/gross)
    local ok,set=call("VISE::_SET_TEXT_LABEL","u32,str->b",FARE_LABELS[2],label)
    if not ok or set~=true then return false end
    return bindLabel(accept_id,FARE_LABELS[2])
end

function M.offer(negotiable: boolean?): boolean
    M.clear()
    if negotiable and not previous and not following then
        for i,words in {"Change fare (D-pad L/R)","Select meter (+0%)","Decline"} do
            local ok,set=call("VISE::_SET_TEXT_LABEL","u32,str->b",FARE_LABELS[i],words)
            if not ok or set~=true then break end
            borrowed=i
        end
        if borrowed==3 then
            fare_id=make(vise.joaat("INPUT_CONTEXT_X"),FARE_LABELS[1])
            accept_id=make(ACCEPT_ACTION,FARE_LABELS[2])
            decline_id=make(DECLINE_ACTION,FARE_LABELS[3])
            if fare_id and accept_id and decline_id then return true end
        end
        -- Preserve ordinary Accept/Decline and the phone if registration fails.
        M.clear()
    end
    accept_id = make(ACCEPT_ACTION, ACCEPT_LABEL)
    decline_id = make(DECLINE_ACTION, DECLINE_LABEL)
    if accept_id == nil or decline_id == nil then
        log("offer prompts not made")
        M.clear()
        return false
    end
    return true
end

local function pressed(id: number?, key: string): boolean
    if id == nil then
        return false
    end
    local ok, down = call("HUD::_UI_PROMPT_IS_PRESSED", "i32->b", id)
    if not ok or type(down) ~= "boolean" then return false end
    local now = down
    if key=="fare" then
        local pad=vise.input :: any
        now=now or pad.just_pressed(82) or (pad.pad_just_pressed and pad.pad_just_pressed("X"))==true
            or select(2,call("PAD::IS_CONTROL_PRESSED","i32,u32->b",0,vise.joaat("INPUT_CONTEXT_X")))==true
    end
    if not armed[key] then
        armed[key] = not now
        was_down[key] = now
        return false
    end
    local new = now and not was_down[key]
    was_down[key] = now
    return new
end

-- Darner can expose the game controls while VISE reports no pad.
-- Sample every open frame, including frames when a modal ignores navigation.
local controls: {[string]:number} = { LB=PREV, RB=NEXT }
for _, direction in {"UP","DOWN","LEFT","RIGHT"} do
    controls["DPAD_"..direction]=vise.joaat("INPUT_GAME_MENU_"..direction)
end
local held: {[string]:boolean} = {}
local edges: {[string]:boolean} = {}

local function gameDown(group:number, action:number):boolean
    local ok, down=pcall(vise.native.call,"PAD::IS_CONTROL_PRESSED","i32,u32->b",group,action)
    return ok and down==true
end

function M.sampleNavigation()
    local pad=vise.input :: any
    -- Re-arm from a neutral sample after a switch to native controls, just
    -- as on phone open. A held bumper must not switch pages a second time.
    if pad.pad_just_pressed and pad.pad_connected and pad.pad_connected() then
        if next(held) then M.resetNavigation() end
        return
    end
    for key,action in controls do
        local down=gameDown(0,action) or gameDown(2,action)
        local id=if key=="LB" then previous elseif key=="RB" then following else nil
        if id and not down then
            local ok,value=call("HUD::_UI_PROMPT_IS_PRESSED","i32->b",id)
            down=ok and value==true
        end
        edges[key]=down and held[key]==false
        held[key]=down
    end
end

function M.resetNavigation()
    table.clear(held)
    table.clear(edges)
end

function M.navigationPressed(key:string):boolean
    return edges[key]==true
end

function M.navigationHeld(key:string):boolean
    return held[key]==true
end

function M.valid(): boolean
    for _, id in { accept_id, decline_id, fare_id } do
        local ok, valid = call("HUD::_UI_PROMPT_IS_VALID", "i32->b", id)
        if ok and valid == false then return false end
    end
    return true
end

local function fareDirection(key:string):boolean
    local pad=vise.input :: any
    if pad.pad_just_pressed and pad.pad_connected and pad.pad_connected() then
        was_down[key]=nil
        return pad.pad_just_pressed(key)==true
    end
    local down=gameDown(0,controls[key]) or gameDown(2,controls[key])
    local edge=down and was_down[key]==false
    was_down[key]=down
    return edge
end

function M.answer(): string?
    local yes = pressed(accept_id, "accept")
    local change = pressed(fare_id,"fare")
    if pressed(decline_id, "decline") then return "decline" end
    if fare_id then
        local left,right=fareDirection("DPAD_LEFT"),fareDirection("DPAD_RIGHT")
        if left~=right then return if left then "lower" else "higher" end
    end
    if change then return "cycle" end
    return if yes then "accept" else nil
end

return M
