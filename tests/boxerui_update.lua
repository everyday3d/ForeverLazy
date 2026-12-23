-- Version and newer-version notes, heard from other players. Run: lua tests\boxerui_update.lua
local failed, passed = 0, 0
local function check(name, ok) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end end
local sent, db, said = {}, {}, {}
C_ChatInfo = { SendAddonMessage = function(_, msg, channel, target) sent[#sent + 1] = { msg, channel, target } end }
C_AddOns = { GetAddOnMetadata = function() return "0.0.11" end }
function UnitName() return "Bad" end
function CreateFrame() return { SetScript = function() end, RegisterEvent = function() end } end
local function load(version, notes)
    local ns = { B = { DB = function() return db end, Print = function(s) said[#said + 1] = s end, NOTES = notes } }
    C_AddOns.GetAddOnMetadata = function() return version end
    assert(loadfile("BoxerUI/Update.lua"))("BoxerUI", ns)
    return ns.B
end
local long = string.rep("Woof woof a very long line about bones. ", 12) .. "|TInterface\\x:0|t end"
local newer = load("0.0.12", { { version = "0.0.12", title = "Bones", lines = { "First thing.", long } } })
local messages = newer.UpdateMessages()
local fits = true
for _, m in ipairs(messages) do if #m > 255 then fits = false end end
check("every message fits", #messages >= 4 and fits)

local B = load("0.0.11", {})
B.UpdateHeard("V|0.0.11", "GUILD", "Pal-Realm"); check("the same version is no news", B.UpdateInfo() == nil)
B.UpdateHeard("V|0.0.12", "GUILD", "Bad-Realm"); check("my own echo is ignored", B.UpdateInfo() == nil)
B.UpdateHeard("V|0.0.12", "GUILD", "Pal-Realm")
check("a newer one is remembered and its notes asked for", B.UpdateInfo().version == "0.0.12" and sent[#sent][1] == "Q" and sent[#sent][3] == "Pal-Realm" and #said == 1)
B.UpdateHeard(messages[2], "WHISPER", "Stranger-Realm"); check("notes from someone else are ignored", #B.UpdateInfo().lines == 0)
for i = #messages, 1, -1 do B.UpdateHeard(messages[i], "WHISPER", "Pal-Realm") end
local u = B.UpdateInfo()
check("title and lines come together, in order, whatever order the pieces land", u.title == "Bones" and u.lines[1] == "First thing." and #u.lines == 2)
check("long lines are whole and have no escape codes", u.lines[2] == (long:gsub("|", "")))
B.UpdateHeard("V|0.0.10", "GUILD", "Old-Realm")
check("someone behind is told my version", sent[#sent][1] == "V|0.0.11" and sent[#sent][3] == "Old-Realm")
local after = load("0.0.12", {}); check("forgotten once installed", after.UpdateInfo() == nil and db.update == nil)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end