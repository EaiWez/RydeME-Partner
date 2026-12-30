-- Use fresh stores per outcome. Measure writes independently of requests and receipt totals.
local q={name="Economy",rate=1}
local H=loaded.vise_helpers
local BANK=0x545AA73A
local originalStore=vise.storage.set
local function reset()
    table.clear(kv) table.clear(blobs)
    walletFail=nil
    vise.storage.set=originalStore
    for _,id in {"storage/stats","notifications/journal","economy/pay","career/career"} do
        loaded["rydeme/"..id]=nil
    end
    local stats=require("rydeme/storage/stats")
    local pay=require("rydeme/economy/pay")
    pay.tip=function() return 0 end
    stats.tick()
    H.get_wanted_level=function() return true,0 end
    return stats,pay,require("rydeme/notifications/journal"),require("rydeme/economy/wallet")
end
local function attempt(kind)
    local stats,pay,journal,wallet=reset()
    local t=pay.accept(cab,q,2000)
    pay.start(t)
    pay.tick(100,15)
    if kind=="capacity" then
        kv[wallet.key()]={version=1,balance=999999999-10,nextId=1,entries={}}
        local before=wallet.balance()
        local r,why=pay.finish(t,cab,1)
        check(not r and why=="Wallet capacity unavailable" and wallet.balance()==before
            and not stats.blocked(),"wallet capacity refuses before reservation")
        return
    end
    if kind=="refuse" then
        walletFail="refuse"
    elseif kind=="applied-fault" then
        walletFail="applied-fault"
    elseif kind=="storage" then
        vise.storage.set=function(key,value)
            if key==wallet.key() then return false end
            return originalStore(key,value)
        end
    end
    local interrupted=kind=="unknown" or kind=="heat" or kind=="vehicle"
    local r,why=pay.finish(t,cab,1,nil,nil,nil,function()
        if kind=="unknown" then H.get_wanted_level=function() error("unavailable") end end
        if kind=="heat" then H.get_wanted_level=function() return true,1 end end
        return kind~="vehicle"
    end)
    if interrupted then
        check(not r and wallet.balance()==0 and stats.now.rides==0 and not stats.blocked(),kind.." safe abort")
        check(why==(if kind=="unknown" then "Wanted status unavailable" elseif kind=="heat" then "Wanted level" else "Trip verification failed"),kind.." reason")
        return
    end
    check(not pay.finish(t,cab,1),"already consumed")
    if kind=="success" then
        check(r and stats.now.rides==1 and stats.now.money==r.fare+r.tip+r.reward+r.incentive+(r.distanceBonus or 0)
            and wallet.balance()==stats.now.money and not stats.blocked(),"wallet settlement")
        local bankBefore=vise.native.call("VISE::_ADD_CASH","u32,i64->i64",BANK,0)
        check(bankBefore==0,"ride payment does not touch the bank")
        local entry=wallet.history()[1]
        check(entry and entry.kind=="ride" and entry.amount==stats.now.money and entry.after==wallet.balance(),
            "wallet history records the fare")
    elseif kind=="refuse" then
        check(not r and why=="Wallet storage unavailable" and stats.now.rides==0
            and wallet.balance()==0 and not stats.blocked(),"preflight wallet failure aborts cleanly")
    elseif kind=="applied-fault" then
        local due=r and 0 or nil
        check(not r and stats.now.rides==0 and wallet.balance()>0 and stats.blocked(),
            "fault after wallet credit stays unresolved")
        local restarted=loaders["rydeme/storage/stats"]()
        restarted.tick()
        check(restarted.blocked() and not pay.accept(cab,q,2000),"unresolved wallet credit survives restart")
        check(restarted.paymentReview().due==wallet.balance(),"unresolved wallet amount is exposed")
    elseif kind=="storage" then
        check(not r and stats.now.rides==0 and wallet.balance()==0 and stats.blocked(),
            "unverified wallet write is unresolved")
        local restarted=loaders["rydeme/storage/stats"]()
        restarted.tick()
        check(restarted.blocked() and not pay.accept(cab,q,2000),"unverified wallet write survives restart")
    end
end
for _,kind in {"capacity","refuse","success","applied-fault","storage","unknown","heat","vehicle"} do
    attempt(kind)
end

-- Cross the wallet boundary with a locked premium quote and a real journal.
-- A save generation change after the wallet credit must block the receipt.
local function boundary(kind)
    table.clear(kv) table.clear(blobs)
    walletFail=nil
    vise.storage.set=originalStore
    local function boot()
        for _,id in {"storage/stats","notifications/journal","economy/pay","career/career"} do
            loaded["rydeme/"..id]=nil
        end
        local stats=require("rydeme/storage/stats")
        stats.tick()
        return stats,require("rydeme/economy/pay"),require("rydeme/notifications/journal"),require("rydeme/economy/wallet")
    end
    local stats,pay,journal,wallet=boot()
    pay.tip=function() return 0 end
    H.get_wanted_level=function() return true,0 end
    local gross=pay.estimate(2000,1.65)+6
    check(not pay.accept(cab,q,2000,1.65,true,6,gross+1),"reject stale offer")
    local t=assert(pay.accept(cab,q,2000,1.65,true,6,gross))
    local record=journal.begin(t,{pickup="A",destination="B",kind="Group",pax=2},1000,5,1)
    if kind=="generation" then
        vise.storage.set=function(key,value)
            local done=originalStore(key,value)
            if key==wallet.key() and value.entries and #value.entries>0 then gen+=1 end
            return done
        end
    end
    pay.start(t)
    check(not pay.finish(t,cab,1,record,false) and wallet.balance()==0,"incomplete party cannot submit")
    record.pendingDrops=1
    check(not pay.finish(t,cab,1,record,true) and wallet.balance()==0,"no intermediate credit")
    record.pendingDrops=0
    local result=pay.finish(t,cab,1,record,true)
    local success=kind=="exact"
    local blocked=kind=="generation"
    check((result~=nil)==success,"settlement outcome "..kind)
    if success then
        check(journal.finish(record,"Completed","OK",result)~=false,"terminal receipt")
        check(wallet.balance()==gross and wallet.history()[1].kind=="ride","wallet credited once")
    end
    check(not pay.finish(t,cab,1,record,true),"consumed ticket "..kind)
    vise.storage.set=originalStore
    local restarted,fresh,archive,restartedWallet=boot()
    check(restarted.blocked()==blocked and not fresh.finish(t,cab,1,record,true),"restart "..kind)
    local row=archive.read(1)
    check(row.gross==gross and row.surge==1.65 and (row.status=="Completed")==success,"saved quote "..kind)
    check(restarted.now.money==(if success then gross else 0) and restarted.now.rides==(if success then 1 else 0),
        "no unverified progress "..kind)
    check(restartedWallet.balance()==(if success or blocked then gross else 0),"wallet survives "..kind)
    if blocked then
        check(restarted.paymentReview().due==gross and not fresh.accept(cab,q,2000),"unresolved credit locked")
    end
end
for _,kind in {"exact","generation"} do boundary(kind) end
print("Single-submission checks",checks)
