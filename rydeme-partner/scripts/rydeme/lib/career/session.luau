--!nonstrict
-- Automatic driver session. Normal play follows the active protagonist
-- (Lucia or Jason); Test mode is an explicit setting that activates the
-- Developer profile until it is switched off.
local U=require("rydeme/core/util")
local Profiles=require("rydeme/career/profiles")

local M={}
local PERSCHAR_JASON=0x072B3FF4
local PERSCHAR_LUCIA=0xD058819F
local TEST_KEY="rdyeme_test_mode_v1"

local testMode=false
local readOk,stored=pcall(function() return vise.storage.get(TEST_KEY) end)
if readOk and stored==true then testMode=true end

local pending: number? = nil
local retryAt = 0

-- 1 for Lucia, 2 for Jason, nil when the native cannot tell (offline mocks).
function M.character_id(): number?
    local ok,hash=U.call("PLAYER::_GET_PLAYER_CHARACTER_HASH","i32->u32",0)
    if not ok or type(hash)~="number" then return nil end
    if hash==PERSCHAR_LUCIA then return 1 end
    if hash==PERSCHAR_JASON then return 2 end
    return nil
end

function M.auto(): boolean
    return M.character_id()~=nil
end

function M.test_mode(): boolean
    return testMode
end

function M.set_test_mode(on: boolean): boolean
    testMode=on==true
    local ok,done=pcall(function() return vise.storage.set(TEST_KEY,testMode) end)
    return ok and done~=false
end

-- Normal profile for the current protagonist; falls back to the current
-- normal profile (or Lucia) when the native is unavailable.
function M.normal_id(): number
    local id=M.character_id()
    if id~=nil then return id end
    return if Profiles.id~=3 then Profiles.id else 1
end

function M.target(): number?
    if testMode then return 3 end
    return M.character_id()
end

function M.busy(): boolean
    local Offer=require("rydeme/dispatch/offer")
    local Ride=require("rydeme/rides/ride")
    local Services=require("rydeme/economy/services")
    return Offer.pending() or Ride.busy() or Services.active~=nil
end

function M.switch_to(id: number): (boolean,string?)
    if id==Profiles.id then return true end
    local old=Profiles.id
    local Stats=require("rydeme/storage/stats")
    local ok,why=Stats.activate(id)
    if not ok then return false,why or "Storage unavailable. No switch." end
    local Career=require("rydeme/career/career")
    local Pref=require("rydeme/storage/preferences")
    local Tiers=require("rydeme/dispatch/tiers")
    local Journal=require("rydeme/notifications/journal")
    local Demand=require("rydeme/dispatch/demand")
    Career.switch(old,false)
    Pref.switch(old,false)
    Tiers.switch(old,false)
    Journal.switch(old,false)
    Demand.reset()
    U.log("active profile "..Profiles.name())
    return true
end

-- Follow the protagonist or the Test mode setting. Returns true when the
-- active profile changed.
function M.sync(): boolean
    local target=M.target()
    if target==nil then
        pending=nil
        return false
    end
    if target==Profiles.id then
        pending=nil
        return false
    end
    if M.busy() then
        pending=target
        return false
    end
    local ok=M.switch_to(target)
    pending=if ok then nil else target
    return ok
end

-- Retry a deferred automatic switch once the shift/booking has ended.
function M.tick()
    if pending==nil then return end
    local target=M.target()
    if target==nil or target==Profiles.id then
        pending=nil
        return
    end
    if target~=pending then
        pending,retryAt=target,0
    end
    if M.busy() or U.clock<retryAt then return end
    if M.switch_to(pending) then
        pending=nil
    else
        retryAt=U.clock+1
    end
end

-- Toggle Test mode; the setting is written only after the profile switch
-- succeeds, so a refused switch leaves both unchanged.
function M.toggle_test_mode(force: boolean?): (boolean,string?)
    local enabled
    if force~=nil then enabled=force==true else enabled=not testMode end
    local target=3
    if not enabled then target=M.normal_id() end
    if target~=Profiles.id then
        local ok,why=M.switch_to(target)
        if not ok then return false,why end
    end
    M.set_test_mode(enabled)
    pending=nil
    return true
end

return M
