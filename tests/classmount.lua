-- LazyRider class mount notes (no game needed): lua tests/classmount.lua
local said, class, side, level, known, done
LazyRiderDB, SlashCmdList = nil, {}
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
UnitName = function() return "Me" end
GetRealmName = function() return "Realm" end
UnitClass = function() return "x", class end
UnitFactionGroup = function() return side end
UnitLevel = function() return level end
IsSpellKnown = function(id) return known[id] == true end
C_QuestLog = { IsQuestFlaggedCompleted = function(id) return done[id] == true end }
local ns = {}
assert(loadfile("LazyRider/Core.lua"))("LazyRider", ns)
assert(loadfile("LazyRider/ClassMount.lua"))("LazyRider", ns)
local addon = ns.addon

local passed, failed = 0, 0
local function test(name, fn)
    said, known, done = {}, {}, {}
    LazyRiderDB = nil; addon.InitDB()
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function heard(t) for _, m in ipairs(said) do if m:find(t, 1, true) then return true end end return false end

test("a paladin at 40 hears once where the Warhorse is, for their side", function()
    class, side, level = "PALADIN", "Alliance", 40
    addon.MountNotes()
    assert(heard("Duthorian Rall") and not heard("Danitha"), "Alliance note")
    said = {}; addon.MountNotes()
    assert(#said == 0, "only once")
    addon.MountNotes(true)
    assert(heard("Duthorian Rall"), "again when asked")
end)
test("a Horde paladin is sent to Tirisfal", function()
    class, side, level = "PALADIN", "Horde", 40
    addon.MountNotes()
    assert(heard("Danitha Morr") and not heard("Duthorian"))
end)
test("nothing below 40, and asking says when", function()
    class, side, level = "WARLOCK", "Horde", 39
    addon.MountNotes()
    assert(#said == 0)
    addon.MountNotes(true)
    assert(heard("level 40"))
end)
test("a learned mount is not mentioned; at 60 only the next one is", function()
    class, side, level = "WARLOCK", "Alliance", 60
    known[5784] = true
    addon.MountNotes()
    assert(heard("Dreadsteed") and not heard("Felsteed"))
end)
test("a finished quest counts as done, and other classes hear nothing", function()
    class, side, level = "PALADIN", "Alliance", 60
    done[1661], done[7647] = true, true
    addon.MountNotes(true)
    assert(heard("Nothing to fetch"))
    said = {}; class = "MAGE"; addon.MountNotes()
    assert(#said == 0)
end)
test("unticked: no notes on their own, but /rider mount still answers", function()
    class, side, level = "WARLOCK", "Horde", 40
    addon.GetDB().mountTips = false
    addon.MountNotes()
    assert(#said == 0)
    SlashCmdList.LAZYRIDER("mount")
    assert(heard("Strahad Farsan"))
end)
test("a level-up note uses the new level", function()
    class, side, level = "WARLOCK", "Horde", 39
    addon.MountNotes(false, 40)
    assert(heard("Felsteed"))
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end