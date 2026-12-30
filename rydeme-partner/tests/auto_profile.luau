-- Automatic driver profile by active protagonist; Test mode lives in Settings.
local Profiles=require("rydeme/career/profiles")
local Session=require("rydeme/career/session")
local Pref=require("rydeme/storage/preferences")
local LUCIA,HASH_JASON=0xD058819F,0x072B3FF4

check(characterHash==0 and not Session.auto(),"unknown native hash keeps the legacy path")
characterHash=LUCIA
playerModel="lucia_model"
check(Session.auto() and Session.character_id()==1,"Lucia hash detected")
phone=true
event(0xE15DE0A1)
frame(2.6)
check(Profiles.id==1 and lines["Lucia"] and not lines["Select Driver"],"auto Lucia opens Home without chooser")
check(not lines["Choose driver"],"splash names the driver instead of asking to choose")

-- Switching the game protagonist selects Jason automatically.
table.clear(lines)
characterHash=HASH_JASON
playerModel="jason_model"
frame(0.3)
check(Session.character_id()==2,"Jason hash detected")
check(Profiles.id==2 and Pref.values.group,"Jason profile selected automatically")
table.clear(lines)
frame(0.3)
check(lines["Jason"] and not lines["Select Driver"],"Home follows Jason without chooser")
check(kv.rdyeme_test_mode_v1==nil,"Test mode starts off")

-- Test mode is a Settings toggle that activates the Developer profile.
table.clear(lines)
move(88)
check(lines["Test mode"] and lines["Off"] and not lines["Choose driver"],"Settings shows Test mode instead of Choose driver")
selectRow()
check(Profiles.dev() and Session.test_mode() and kv.rdyeme_test_mode_v1==true,"Test mode activates Developer")
check(lines["Test mode"] and lines["On"],"Settings shows Test mode on")
back()
check(lines["Developer profile"] and lines["TEST MODE"],"Developer Home after leaving Settings")

-- Test mode stays on when the protagonist changes.
characterHash=LUCIA
playerModel="lucia_model"
frame(0.3)
check(Profiles.dev() and Session.test_mode(),"protagonist change keeps Test mode")

-- Turning Test mode off returns to the active protagonist profile.
table.clear(lines)
move(88)
check(lines["Test mode"] and lines["On"],"Settings available from Developer Home")
selectRow()
check(not Profiles.dev() and not Session.test_mode() and kv.rdyeme_test_mode_v1==false,"Test mode off")
check(Profiles.id==1 and lines["Test mode"] and lines["Off"],"restores the protagonist profile")
back()
table.clear(lines)
frame(0.3)
check(lines["Lucia"] and not lines["Developer profile"],"normal Home follows Lucia")
print("auto_profile passed")
