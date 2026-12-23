-- Dungeon quest prep against the shipped quest data. Run: lua tests\boxerui_prep.lua
-- a race the old data never heard of (a new one on the Alliance side)
function UnitRace() return "Highborne", "Highborne", 33 end
function UnitFactionGroup() return "Alliance" end
function UnitClass() return "Druid", "DRUID", 11 end
function UnitLevel() return 22 end
function CreateFrame() return setmetatable({}, { __index = function() return function() end end }) end
C_QuestLog = { IsQuestFlaggedCompleted = function() return false end, IsOnQuest = function() return false end }
local ns = { B = { ModuleSkip = function() return false end, DB = function() return {} end } }
for _, f in ipairs({ "Data", "data/Quests", "data/Npcs", "data/Objects", "data/Items", "data/Zones" }) do
    assert(loadfile("BoxerUI/Modules/TrueNorth/" .. f .. ".lua"))("BoxerUI", ns)
end
assert(loadfile("BoxerUI/QuestPrep.lua"))("BoxerUI", ns)
local failed, passed = 0, 0
local function check(name, ok) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end end
local mines, pvp
for _, e in ipairs(ns.B.PrepDungeons()) do
    if e.name == "The Deadmines" then mines = e end
    if e.name == "Warsong Gulch" then pvp = e end
end
check("a new race still gets its side's quests", mines ~= nil)
check("no battlegrounds in the list", pvp == nil)
local first = mines and mines.quests[1]
C_QuestLog.IsQuestFlaggedCompleted = function(id) return id == first end
local lines, done, seen, twice = mines and ns.B.PrepLines(mines) or {}, false, {}, false
for _, l in ipairs(lines) do
    if l:find("^Completed: ") then done = true end
    if seen[l] then twice = true end
    seen[l] = true
end
check("a finished quest is shown", done)
check("no card twice", not twice)
local saved = {}
ns.B.DB = function() return saved end
local near = ns.B.PrepShown()
saved.prepRange = "all"
local all = ns.B.PrepShown()
saved.prepRange = "20"
local twenties, inRange = ns.B.PrepShown(), true
for _, e in ipairs(twenties) do if e.level < 20 or e.level > 29 then inRange = false end end
check("near my level is a short list", #near > 0 and #near < #all)
check("a picked range holds only its levels", inRange)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
