--!strict
-- A street party has a single speaker and a single private budget. The
-- display copy can never create a payable adjustment by itself.
local M={}
local deals:any=setmetatable({},{__mode="k"})

local urgent={"Can we leave right away?","I am running late!","I have a train to catch.","Can you get me there soon?"}
local normal={"How much for the ride?","What will that cost?","Could we agree on a price?","Is the meter running?"}

function M.offer():any
    local kind=math.random(1,100)
    local low,high,chance=0,4,5
    if kind>70 then low,high,chance=15,22,52
    elseif kind>45 then low,high,chance=10,14,30
    elseif kind>20 then low,high,chance=5,9,12 end
    local hurry=math.random(1,100)<=chance
    local lines=if hurry then urgent else normal
    local deal={clue=lines[kind%#lines+1],
        asked=false,refused=false,extra=0}
    deals[deal]={budget=math.random(low,high),extra=0,asked=false,refused=false}
    return deal
end

function M.counter(deal:any,dollars:number):boolean
    local state=deals[deal]
    if not state or state.asked or (dollars~=5 and dollars~=10 and dollars~=15) then return false end
    state.asked=true
    state.refused=dollars>state.budget
    state.extra=if state.refused then 0 else dollars
    deal.asked,deal.refused,deal.extra=true,state.refused,state.extra
    return not state.refused
end

function M.adjustment(deal:any):number?
    local state=deals[deal]
    if not state or state.refused or state.asked~=deal.asked or state.extra~=deal.extra or deal.refused then return nil end
    return state.extra
end

function M.consume(deal:any)
    deals[deal]=nil
end

-- The distance component follows verified progress toward the destination.
-- Reaching the booked stop completes the locked route, irrespective of detours.
-- Only the separately bounded traffic charge can raise that amount.
function M.newMeter(start:number,quote:number):any
    return {start=math.min(start,quote),quote=quote,progress=0,seconds=0,pending=0,anchor=0}
end

local function disarm(m:any)
    m.armed=false
    m.pending=0
    m.anchor=m.progress
end

function M.advance(m:any,dt:number,speed:number,left:number,driving:boolean)
    if not driving or not (dt>0 and dt<=1 and speed>=0 and speed<100 and left>=0 and left<math.huge) then
        disarm(m)
        m.last=nil
        return
    end
    if not m.initial then
        m.initial=math.max(1,left)
        m.best=left
    end
    local prior=m.last
    m.last=left
    if not prior or math.abs(prior-left)>math.max(2,(speed+5)*dt+1) then
        -- Skip discontinuities and never let a jump become billable later.
        m.best=math.min(m.best,left)
        disarm(m)
        return
    end
    if left>m.best+8 then disarm(m) return end
    local step=math.max(0,m.best-left)
    m.best=math.min(m.best,left)
    if speed>=1 then m.progress+=math.min(step,(speed+2)*dt) end
    if m.pending>0 and m.progress>=m.stopped+8 then
        m.seconds=math.min(60,m.seconds+m.pending)
        disarm(m)
    end
    if m.progress>=m.anchor+50 and speed>=4 then m.armed=true end
    if m.armed and left>20 and speed<1 and left<=m.best+1 then
        if m.pending==0 then m.stopped=m.progress end
        m.pending=math.min(15,m.pending+dt)
    end
end

function M.waiting(m:any):number
    return if m then math.floor((m.seconds+1e-6)/10) else 0
end

function M.read(m:any):(number,number)
    local fraction=math.min(1,m.progress/(m.initial or 1))
    local waiting=M.waiting(m)
    return m.start+math.floor((m.quote-m.start)*fraction+0.5)+waiting,waiting
end

return M
