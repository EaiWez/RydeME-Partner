-- R19: verify the complete receipt and the wallet credit for each ride.
local stats=require("rydeme/storage/stats")
local pay=require("rydeme/economy/pay")
local journal=require("rydeme/notifications/journal")
local wallet=require("rydeme/economy/wallet")
local BANK=0x545AA73A
stats.tick()
pay.tip=function() return 0 end
loaded.vise_helpers.get_wanted_level=function() return true,0 end
local nativeCall=vise.native.call
local bankWrites=0
vise.native.call=function(name,sig,a,b,...)
    if name=="VISE::_ADD_CASH" and (a==BANK or a==nil) then
        if b~=nil and b~=0 then bankWrites+=1 end
    end
    return nativeCall(name,sig,a,b,...)
end
local fees=0
local function ride(gross,late,damage,fuel,due,appliedLate,appliedDamage,appliedFuel)
    local before=wallet.balance()
    local bankBefore=vise.native.call("VISE::_ADD_CASH","u32,i64->i64",BANK,0)
    local writesBefore=bankWrites
    local t=pay.accept(cab,{name="Economy",rate=1},2000,1,false,gross-78)
    check(t and t.gross==gross,"fixture quote")
    local s=journal.begin(t,{pickup="A",destination="B"},1000,5,1)
    s.late,s.damage,s.fuelFee=late,damage,fuel
    pay.start(t)
    pay.tick(100,15)
    local result=pay.finish(t,cab,1,s)
    check(result and result.fare==due,"net fare")
    check(not pay.finish(t,cab,1,s),"no second settlement")
    check(wallet.balance()-before==due and bankWrites==writesBefore
        and vise.native.call("VISE::_ADD_CASH","u32,i64->i64",BANK,0)==bankBefore,
        "wallet delta and no direct bank credit")
    local entries=wallet.history()
    if due>0 then
        local entry=entries[1]
        check(entry and entry.kind=="ride" and entry.amount==due and entry.ref==s.row.id
            and entry.service=="Economy" and entry.after==wallet.balance(),"wallet deposit entry")
    end
    check(journal.finish(s,"Completed","OK",result)~=false,"archive")
    local earned=if due>0 then "You earned $"..due else "No payout"
    check(journal.messages[1].body==earned.." after $"..(gross-due).." in deductions.","net earnings in Driver updates")
    local q=journal.queue
    check(q[#q-1].value==(if due>0 then "+$"..due else "$0") and q[#q].value==result.stars.." of 5","HUD payout and rating")
    check(not stats.last:find("/",1,true) and not stats.ratingText():find("/",1,true),"session receipt and player rating")
    local reopened=loaders["rydeme/notifications/journal"]()
    local row=reopened.read(s.row.id)
    check(row.latePercent==late and row.damagePercent==damage and row.fuelPercent==fuel,"assessed rates survive reload")
    check(row.gross==gross,"original quote $"..gross.." displayed as $"..row.gross)
    check(row.late==appliedLate and row.damage==appliedDamage and row.fuel==appliedFuel,"applied breakdown")
    check(row.total==due and row.gross-row.late-row.damage-row.fuel==due,"receipt reconciles")
    fees+=gross-due
    check(reopened.insights().fees==fees and not stats.blocked(),"insights and terminal claim")
end
ride(78,100,0,10,0,78,0,0)
ride(92,100,10,0,0,92,0,0)
ride(81,75,20,10,0,61,16,4)
ride(81,10,10,10,57,8,8,8)
print("Receipt checks",checks)
