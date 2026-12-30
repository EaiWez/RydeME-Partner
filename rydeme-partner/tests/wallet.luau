-- Wallet: ride earnings stay in the app, withdraw to BuckMe with game notices.
local P=require("rydeme/career/profiles")
local Wallet=require("rydeme/economy/wallet")
local Journal=require("rydeme/notifications/journal")
table.clear(kv) table.clear(blobs)
gen=gen+1
Stats.tick()
walletFail=nil mode="bank"
check(Wallet.status()=="ok" and Wallet.balance()==0 and Wallet.count()==0,"fresh wallet")
check(Wallet.deposit(50,{ref=7,service="Economy"})==true,"deposit fare")
check(Wallet.balance()==50 and Wallet.count()==1 and Wallet.status()=="ok","wallet credits fare")
local first=Wallet.history()[1]
check(first.kind=="ride" and first.amount==50 and first.ref==7 and first.service=="Economy" and first.after==50,
    "history entry fields")
check(Wallet.deposit(25,{ref=8,service="Premium"})==true and Wallet.balance()==75 and Wallet.count()==2,"second fare")
check(Wallet.history()[1].amount==25 and Wallet.history()[2].amount==50,"newest history first")
check(not Wallet.deposit(0) and not Wallet.deposit(-1,{}) and not Wallet.deposit(1.5,{}),"invalid deposits")
check(not Wallet.canDeposit(999999999),"wallet limit")
check(type(kv[Wallet.key()])=="table" and kv[Wallet.key()].balance==75,"wallet persisted")

-- Legacy VISE host path: bank write checked against room and balance.
local bankWrites=0
local nativeCall=vise.native.call
vise.native.call=function(name,sig,a,b,...)
    if name=="VISE::_ADD_CASH" and a==0x545AA73A then
        if b==0 then return bank end
        bank+=b bankWrites+=1
        return bank
    end
    if name=="VISE::_BANK_ROOM" then return 999999999-bank end
    if name=="VISE::_PHONE_NOTIFY" then
        return 31
    end
    return nativeCall(name,sig,a,b,...)
end
vise.native.resolve=function(name) return if name=="VISE::_PHONE_NOTIFY" then "hash" else nil end
local ok,accepted,remaining=Wallet.withdraw()
check(ok and accepted==75 and remaining==0 and Wallet.balance()==0 and bank==75 and bankWrites==1,"legacy withdrawal")
check(Wallet.count()==3 and Wallet.history()[1].kind=="withdrawal" and Wallet.history()[1].amount==75
    and Wallet.history()[1].after==0,"withdrawal history")
check(Journal.messages[1].title=="Withdrawal sent to BuckMe"
    and Journal.messages[1].body=="You withdrew $75 to your BuckMe account.","BuckMe feed entry")
-- The game notification waits while our phone is open, then appears as BuckMe.
local shown=false
local phoneCall=vise.native.call
vise.native.call=function(name,sig,...)
    if name=="VISE::_PHONE_NOTIFY" then shown=true return 99 end
    return phoneCall(name,sig,...)
end
Journal.tickBanner(true,nil)
check(not shown,"BuckMe notice deferred while app is open")
U.clock+=1
Journal.tickBanner(false,nil)
U.clock+=.6
Journal.tickBanner(false,nil)
check(shown,"BuckMe notice shown after closing the app")

-- Modern VISE transaction, partial credit, refusal, error and pending lock.
vise.native.call=nativeCall
vise.native.resolve=function(name) return if name=="VISE::_BANK_CREDIT" then "credit" else nil end
local credit={result=40}
vise.native.call=function(name,sig,a,b,...)
    if name=="VISE::_BANK_CREDIT" then
        if type(credit.result)=="function" then return credit.result(b) end
        return credit.result
    end
    return nativeCall(name,sig,a,b,...)
end
check(Wallet.deposit(40,{ref=9,service="Economy"}),"fund modern withdrawal")
credit.result=10
ok,accepted,remaining=Wallet.withdraw()
check(ok and accepted==10 and remaining==30 and Wallet.balance()==30,"partial bank credit keeps remainder")
check(Wallet.history()[1].kind=="withdrawal" and Wallet.history()[1].amount==10,"partial withdrawal history")
credit.result=0
local refused,why=Wallet.withdraw()
check(not refused and why=="full" and Wallet.balance()==30 and Wallet.status()=="ok","full/refused account keeps wallet")
credit.result=-1
refused,why=Wallet.withdraw()
check(not refused and why=="unavailable" and Wallet.balance()==30 and Wallet.status()=="ok","unavailable bank keeps wallet")
credit.result=function() error("lost response") end
refused,why=Wallet.withdraw()
check(not refused and why=="pending" and Wallet.status()=="pending" and Wallet.balance()==30,"ambiguous withdraw locks books")
check(not Wallet.withdraw() and Wallet.balance()==30,"pending blocks another withdrawal")
check(not Wallet.deposit(5,{}) and Wallet.balance()==30,"pending blocks deposits")
check(Wallet.status()=="pending","pending survives")
-- A fresh profile revision starts with its own empty wallet.
P.select(2)
check(Wallet.balance()==0 and Wallet.count()==0 and Wallet.status()=="ok","profile isolation")
check(Wallet.deposit(12,{ref=1,service="Economy"}),"second profile deposit")
P.select(1)
check(Wallet.status()=="pending" and Wallet.balance()==30,"first profile restored")
table.clear(kv) table.clear(blobs)
kv.rdyeme_language_v1="en"
kv.rdyeme_guide_v1={seen=true}
gen=gen+1
Stats.tick()
vise.native.call=nativeCall
vise.native.resolve=nil

-- UI: empty state, history, confirmation and withdrawal.
local words,xs,rows={},{},{}
vise.gameui.picture_load=function(_,name) return name end
local phoneUI=require("rydeme/ui/phone")
phoneUI.frame=function(_,paint) paint() return true end
phoneUI.game_image,phoneUI.game_ready=function() return false end,function() return false end
local drawLine=phoneUI.line
phoneUI.line=function(x,y,text,...)
    words[text]=true
    if xs[text]==nil then xs[text]=x end
    return drawLine(x,y,text,...)
end
local drawRound=phoneUI.round_rect
phoneUI.round_rect=function(x,y,w,h,...)
    if x==40 and w==610 and h==88 then table.insert(rows,y) end
    return drawRound(x,y,w,h,...)
end
local screen=require("rydeme/ui/screen")
local function step(key)
    U.clock+=.5
    if key=="select" then screen.select(noop)
    elseif key=="back" then check(screen.back(),"Back consumed")
    elseif key then keys[key]=true end
    table.clear(words) table.clear(xs) table.clear(rows)
    screen.tick()
    table.clear(keys)
end
local function see(...)
    for _,word in {...} do check(words[word],"missing wallet text "..word) end
end
screen.show(true,false)
step() U.clock+=3 step()
for i=1,4 do
    step("select")
    if words["Go online"] or words["You're Offline"] then break end
end
step("LB")
see("Wallet","Available balance","Withdraw to BuckMe","Transaction history","No transactions yet",
    "Ride payments and withdrawals will appear here.")
Wallet.deposit(40,{ref=1,service="Economy"})
Wallet.deposit(35,{ref=2,service="Premium"})
step()
see("$75","+$35","+$40","RydeGo","RydePlus","Transaction history")
check(xs["Available balance"]==xs["$75"] and xs["Withdrawals go to BuckMe"]==xs["$75"],
    "balance aligns with card labels")
check(not words["No transactions yet"],"history replaces empty state")
local rides={}
for text in words do
    if text:find("Ride #",1,true) then rides[text]=true end
end
local rideRows=0
for _ in rides do rideRows+=1 end
check(rideRows==2,"both ride dates rendered")
step("select")
see("Withdraw to BuckMe?","Left / Right   Change amount","Withdraw","Cancel")
step("select")
check(Wallet.balance()==75 and bank==75,"cancel leaves wallet unchanged")
-- Partial withdrawal with the amount adjusted by Left/Right.
step("select")
step("DPAD_LEFT")
see("$70")
step("DPAD_UP")
step("select")
check(Wallet.balance()==5 and bank==145 and Wallet.status()=="ok","partial UI withdrawal")
local h=Wallet.history()[1]
check(h.kind=="withdrawal" and h.amount==70 and h.after==5,"partial withdrawal history")
see("Withdrew $70 to BuckMe","Withdrawal to BuckMe","-$70","$5")
-- Withdraw the remainder; the fourth entry still keeps only three rows.
step("select")
see("Withdraw to BuckMe?","$5")
step("DPAD_UP")
step("select")
check(Wallet.balance()==0 and bank==150 and Wallet.status()=="ok","remainder withdrawal")
see("Withdrew $5 to BuckMe")
check(#rows==3 and rows[1]==674 and rows[2]==770 and rows[3]==866,"three visible rows; no fourth slot")
step("select")
see("No funds to withdraw yet.")
check(not words["Withdraw to BuckMe?"],"empty wallet does not open confirmation")
print("Wallet checks",checks)
