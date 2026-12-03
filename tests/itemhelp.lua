-- Item help: quest item warnings, locks and combine pieces (no game needed): lua tests/itemhelp.lua
local now = 1000
GetTime = function() return now end
local function Frame() return setmetatable({}, { __index = function() return function() end end }) end
CreateFrame = function() return Frame() end
local db = {}
local addon = { GetDB = function() return db end, Print = function() end }
local DS = { fields = { quests = { "name", "startedBy" } }, quests = {
    [10] = [[{"The Letter",{nil,nil,{500}}}]], [11] = [[{"No Item",{{1}}}]], [12] = [[{"Done Already",{nil,nil,{500}}}]] } }
local fields = { [20] = { name = "Bring Fangs", objectives = { nil, nil, { { 600 } } } }, [21] = { name = "Deliver", sourceItemId = 700 } }
local ns = { L = function(s) return s end, addon = addon, dataset = DS, data = { Field = function(_, id, f)
    if f == "name" and id < 20 then return (DS.quests[id]:match('^{"([^"]+)"')) end
    return fields[id] and fields[id][f]
end } }
C_QuestLog = { GetNumQuestLogEntries = function() return 2 end, GetInfo = function(i) return { questID = 19 + i } end,
               IsQuestFlaggedCompleted = function(id) return id == 12 end }
assert(loadfile("ForeverLazy/ItemHelp.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

test("a starter is found in slices, and a finished quest is left out", function()
    local steps = 0
    while not addon.StarterStep(1) do steps = steps + 1 end
    assert(steps == 2)
    local l = addon.ItemQuestLines(500)
    assert(#l == 1 and l[1] == "Starts the quest The Letter", l[1])
end)
test("items my quests need", function()
    assert(addon.ItemQuestLines(600)[1] == "Your quest Bring Fangs needs this")
    assert(addon.ItemQuestLines(700)[1] == "Your quest Deliver needs this")
    assert(#addon.ItemQuestLines(999) == 0)
end)
test("reagent lines", function()
    local l = addon.ParseReagents("Reagents: Top Half, |cffff0000Bottom Half|r (2)")
    assert(#l == 2 and l[1].name == "Top Half" and l[1].need == 1 and l[2].name == "Bottom Half" and l[2].need == 2)
    assert(addon.ParseReagents("Use: heals you") == nil)
    assert(addon.IsPieces(l, "Top Half") and not addon.IsPieces(l, "Something Else"))
    assert(addon.IsPieces({ { name = "Shard", need = 10 } }, "Shard"))
    assert(not addon.IsPieces({ { name = "Potion", need = 1 } }, "Potion"))
end)
test("what a lock asks for", function()
    assert(addon.LockNeed("Requires Scarlet Key") == "Scarlet Key")
    assert(addon.LockNeed("Requires Lockpicking") == "Lockpicking")
    assert(addon.LockNeed("Requires Mining") == nil)
    assert(addon.LockNeed("Requires Level 20") == nil)
    assert(addon.LockNeed("Inventory is full.") == nil)
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
