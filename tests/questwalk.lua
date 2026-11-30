-- Walking creatures from the real data, and drawing them (no game needed): lua tests/questwalk.lua
unpack = unpack or table.unpack
local pins = {}
local function Frame()
    local f = { scripts = {}, shown = true }
    f.CreateTexture = function() return Frame() end
    f.CreateLine = function() return Frame() end
    f.SetScript = function(self, w, fn) self.scripts[w] = fn end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self) self.shown = false end
    f.IsShown = function(self) return self.shown end
    f.SetShown = function(self, v) self.shown = v and true or false end
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
    return f
end
CreateFrame = function() return Frame() end
UIParent, GameTooltip = Frame(), Frame()
local PINS = { RemoveAllWorldMapIcons = function() pins = {} end, RemoveAllMinimapIcons = function() end,
    AddWorldMapIconMap = function(_, _, f, map) pins[#pins + 1] = { f = f, map = map } end, AddMinimapIconMap = function() end }
LibStub = function() return PINS end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local db = {}
local ns = { L = function(s) return s end, addon = { GetDB = function() return db end, Print = function() end }, api = {} }
for _, f in ipairs({ "Data.lua", "data/Quests.lua", "data/Npcs.lua", "data/Items.lua", "data/Zones.lua", "data/Paths.lua" }) do assert(loadfile("ForeverLazy/" .. f))("ForeverLazy", ns) end

-- a quest whose giver or taker walks
local walkingQuest, walker
for id in pairs(ns.dataset.quests) do
    local by = ns.data.Field("quests", id, "finishedBy")
    for _, npc in pairs(by and by[1] or {}) do
        if ns.dataset.paths[npc] and (not walkingQuest or id < walkingQuest) then walkingQuest, walker = id, npc end
    end
end
assert(walkingQuest, "no quest is handed in to a walking creature")
local function FirstMap()
    for areaId in pairs((load or loadstring)("return " .. ns.dataset.paths[walker])()) do return ns.dataset.zones.areaToMap[areaId] end
end
local here = nil
ns.api.hbd = { GetPlayerZone = function() return here end, GetPlayerWorldPosition = function() return nil end,
    GetWorldCoordinatesFromZone = function(_, x, y) return x, y, 0 end }
ns.api.AddNpcs, ns.api.AddObjects = function() end, function() end
C_QuestLog = { GetNumQuestLogEntries = function() return 1 end, GetInfo = function() return { questID = walkingQuest, title = "Walking quest" } end,
    IsComplete = function() return true end, GetQuestObjectives = function() return {} end }
assert(loadfile("ForeverLazy/QuestMap.lua"))("ForeverLazy", ns)
local addon = ns.addon
here = FirstMap()

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function Draw()
    addon.QuestMapRefresh()
    local run = timers; timers = {}
    for _, fn in ipairs(run) do fn() end
end

test("every walk in the data reads, and stays on its map", function()
    local n = 0
    for id in pairs(ns.dataset.paths) do
        for _, s in ipairs(addon.QuestMapWalk(id) or {}) do
            n = n + 1
            assert(#s.points >= 2, "a walk of one point: " .. id)
            for _, p in ipairs(s.points) do assert(p[1] >= 0 and p[1] <= 1 and p[2] >= 0 and p[2] <= 1, "off the map: " .. id) end
        end
    end
    assert(n > 200, "stretches: " .. n)
end)
test("a creature that stands still has none", function() assert(addon.QuestMapWalk(197) == nil) end)
test("off until ticked: no walking line is drawn", function()
    pins = {}
    Draw()
    assert(#pins == 0, "pins: " .. #pins)
end)
test("ticked, the one I hand in to gets a line joined point to point, left open", function()
    db.questMapPaths = true
    Draw()
    assert(#pins >= 2, "pins: " .. #pins)
    local joined, ends = 0, 0
    for _, p in ipairs(pins) do if p.f.to then joined = joined + 1 else ends = ends + 1 end end
    assert(joined >= 1 and ends >= 1 and pins[1].f.info[2] == "Walks along this line")
end)
test("unticked again, the line goes", function()
    db.questMapPaths = nil
    Draw()
    assert(#pins == 0)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
