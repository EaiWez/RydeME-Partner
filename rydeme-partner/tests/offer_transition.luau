-- App.tick consumes the queue before Screen.tick synchronises the new booking.
local function press(dt)
    action,pending=0xE4985CC2,true
    frame(dt)
    check(not pending,"Select reached the phone queue")
end
table.clear(lines)
-- Simulate a held button separately from delivery of native action events.
vise.input.pad_is_down=function(k) return k=="A" end
press(.05)
check(Ride.on_shift() and Offer.peek()==request and lines["Accept ride"],"Home Select cannot act across the transition")
press(.05)
check(Offer.peek()==request,"opening debounce rejects a repeated Select")
for _=1,5 do frame() end
check(Offer.peek()==request and not request.phoneAnswer,"held A alone does not synthesize acceptance")
press(.05)
check(Offer.peek()==request and not request.phoneAnswer,"repeated Select after debounce cannot accept while A is held")
check(table.concat(logs,"\n"):find("phone offer: ignored Select before neutral frame",1,true),"held event traced")
vise.input.pad_is_down=function() return false end
frame()
back()
press(.25) -- Reopen the card from Home with neutral input.
vise.input.pad_is_down=function(k) return k=="A" end
press(.05)
for _=1,4 do frame() end
press(.05)
check(Offer.peek()==request and not request.phoneAnswer,"a press rejected during debounce must also be released")
vise.input.pad_is_down=function() return false end
frame()
local drawFrame=phoneDraw.frame
phoneDraw.frame=function() return false,false end
for _=1,5 do frame() end
press(.05)
check(Offer.peek()==request and journal.count==28,"no action after an unpainted frame")
vise.input.is_down=function(k) return k==13 end
phoneDraw.frame=drawFrame
for _=1,4 do frame() end
press(.05)
check(Offer.peek()==request and not request.phoneAnswer,"held Enter cannot accept across surface recovery")
vise.input.is_down=function() return false end
table.clear(lines)
for _=1,63 do
    if request.t>=6.2 then break end
    frame(.1)
end
check(lines["Accept ride"] and Offer.peek()==request and journal.count==28 and request.t>=6.2 and request.t<6.3,
    "paint alone never accepts")
vise.input.pad_is_down=function(k) return k=="A" end
press(6.3-request.t)
vise.input.pad_is_down=function() return false end
check(table.concat(logs,"\n"):find("booking accept after 6.3s / source=phone",1,true),"fresh phone response traced")
check(Ride.doing()=="ride: pickup" and math.abs(request.t-6.3)<.001,"a later Select on the visible offer accepts at 6.3 seconds")
