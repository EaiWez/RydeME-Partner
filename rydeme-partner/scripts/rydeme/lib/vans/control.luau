-- Session filter only. The normal dispatcher and Group job own the whole ride.
local Profiles=require("rydeme/career/profiles")
local V={model="0xC38702A78B32861B"} -- vise-validate: model-hash
local epoch
local load=4

function V.enabled()
    return Profiles.dev() and epoch~=nil and Profiles.epoch==epoch
end

function V.reset()
    epoch=nil
    load=4
end

function V.toggle()
    if not Profiles.dev() or require("rydeme/dispatch/offer").pending() then return end
    if V.enabled() then epoch=nil else epoch=Profiles.epoch end
    load=4
end

function V.size() return load end
function V.accepted()
    load=9-load
end

return V
