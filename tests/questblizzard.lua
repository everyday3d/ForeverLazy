-- Blizzard's quest markers and icons (no game needed): lua tests/questblizzard.lua
local function Frame()
    return setmetatable({}, { __index = function() return function() end end })
end
CreateFrame = Frame
local cvar, sets = "0", {}
GetCVar = function(name) assert(name == "questPOI"); return cvar end
SetCVar = function(name, v) assert(name == "questPOI"); cvar = v; sets[#sets + 1] = v end
local db = {}
local addon = { GetDB = function() return db end, Print = function() end }
local ns = { L = function(s) return s end, addon = addon, api = {}, data = { Field = function() end }, dataset = {} }
assert(loadfile("ForeverLazy/QuestMap.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

test("off until ticked: the game's setting is left alone, my icons keep their colours", function()
    addon.QuestMapBlizzardApply()
    assert(#sets == 0 and db.questMapBlizzard == nil)
    local tex, colour = addon.QuestMapPicture("give", "pvp")
    assert(tex:find("AvailableQuestIcon", 1, true) and colour == "pvp")
end)
test("ticked: the game's markers go on, and its own pictures are used", function()
    addon.QuestMapBlizzardSet(true)
    assert(cvar == "1" and db.questPOIBefore == "0")
    local tex, colour = addon.QuestMapPicture("give", "pvp")
    assert(tex:find("AvailableQuestIcon", 1, true) and colour == nil, "tinted")
    tex = addon.QuestMapPicture("give", "again"); assert(tex:find("DailyQuestIcon", 1, true), tex)
    tex = addon.QuestMapPicture("turnin", "again"); assert(tex:find("DailyActiveQuestIcon", 1, true), tex)
    local _, low = addon.QuestMapPicture("give", "low"); assert(low == "low", "too-low quests stay grey")
end)
test("ticking twice keeps what the setting was before; it is set again if something changed it", function()
    addon.QuestMapBlizzardSet(true)
    assert(db.questPOIBefore == "0")
    cvar = "0"; addon.QuestMapBlizzardApply(); assert(cvar == "1")
end)
test("unticked: the game's setting is put back as it was", function()
    addon.QuestMapBlizzardSet(false)
    assert(cvar == "0" and db.questMapBlizzard == nil and db.questPOIBefore == nil)
end)
test("if the game's markers were already on, unticking leaves them on", function()
    cvar = "1"
    addon.QuestMapBlizzardSet(true); addon.QuestMapBlizzardSet(false)
    assert(cvar == "1")
end)
test("/lazy questmap blizzard on and off work", function()
    cvar = "0"
    addon:HandleExtraCommand("questmap", "blizzard on"); assert(db.questMapBlizzard == true and cvar == "1")
    addon:HandleExtraCommand("questmap", "blizzard off"); assert(db.questMapBlizzard == nil and cvar == "0")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
