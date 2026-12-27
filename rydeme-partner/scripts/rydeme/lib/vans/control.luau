-- Session filter only. The normal dispatcher and Group job own the whole ride.
local Profiles=require("rydeme/career/profiles")
local V={model="0xC38702A78B32861B"} -- vise-validate: model-hash
local epoch
-- Only journey-tested configurations. The reported total includes
-- positions without demonstrated natural access.
local verified={
    [V.model]=table.freeze({class=12,doors=6,layout=0xE67690A6,
        ids=table.freeze({0,1,2,3,4})}),
}

function V.enabled()
    return Profiles.dev() and epoch~=nil and Profiles.epoch==epoch
end

function V.reset()
    epoch=nil
end

function V.toggle()
    if not Profiles.dev() or require("rydeme/dispatch/offer").pending() then return end
    if V.enabled() then epoch=nil else epoch=Profiles.epoch end
end

function V.vehicle(model)
    return verified[model]
end

function V.size(model)
    local spec=verified[model]
    return if spec then #spec.ids else 0
end

-- These are presentation and wardrobe cues only. Reuse the booking draw.
function V.party(period,arriving,roll)
    local business=if period==1 or period==3 then 0.40 else 0.18
    if roll<business then return "Business" end
    if roll<business+(if arriving then 0.22 else 0.30) then return "Family" end
    return "Tourists"
end

return V
