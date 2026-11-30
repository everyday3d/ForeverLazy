-- The tracker's sorting and quest timers (no game needed): lua tests/trackersort.lua
local made, all = {}, {}
local function Frame()
    local f = { shown = true, scripts = {} }
    local methods = {
        Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end,
        IsShown = function(s) return s.shown end, SetShown = function(s, v) s.shown = v and true or false end,
        SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end,
        SetScript = function(s, w, fn) s.scripts[w] = fn end, GetScript = function(s, w) return s.scripts[w] end,
        CreateFontString = function() local x = Frame(); all[#all + 1] = x; return x end, CreateTexture = function() return Frame() end,
        GetStringWidth = function() return 100 end, GetStringHeight = function() return 12 end,
        GetWidth = function() return 280 end, GetHeight = function() return 240 end, GetScale = function() return 1 end,
        GetVerticalScrollRange = function() return 0 end, GetVerticalScroll = function() return 0 end,
        GetFrameLevel = function() return 1 end, GetFont = function() return "f", 12 end,
        IsMouseOver = function() return false end, GetPoint = function() return "TOP" end,
    }
    setmetatable(f, { __index = function(_, k) if methods[k] then return methods[k] end if type(k) == "string" and k:match("^%u") then return function() end end end })
    return f
end
CreateFrame = function(_, name) local f = Frame(); all[#all + 1] = f; if name then made[name] = f end return f end
UIParent = Frame()
local now = 100
GetTime = function() return now end
UnitLevel = function() return 58 end
UnitRace = function() return "Orc", "Orc", 2 end
UnitClass = function() return "Warrior", "WARRIOR", 1 end
UnitFactionGroup = function() return "Horde" end
local zone, sub, instance, kind, inside = "Azshara", "", "Kalimdor", "none", false
GetRealZoneText = function() return zone end
GetZoneText = function() return zone end
GetMinimapZoneText = function() return sub end
GetInstanceInfo = function() return instance, kind, 0, "", 0, 0, false, 1 end
IsInInstance = function() return inside, kind end

local CLAWS = { questID = 92069, title = "Claws That Rend, Tusks that Gore", level = 58 }
local OTHER = { questID = 8153, title = "Another quest", level = 45 }
local log = {}
C_QuestLog = {
    GetNumQuestLogEntries = function() return #log end,
    GetInfo = function(i) return log[i] end,
    IsComplete = function() return false end,
    GetQuestObjectives = function() return { { text = "Claws of the Great Bear: 0/1" } } end,
}

local db = { trackerOn = true, noQuestie = true, waypoints = {}, pos = {} }
local addon = { GetDB = function() return db end, Print = function() end, ModuleOn = function() return true end,
    HandleExtraCommand = function() end }
local ns = { L = function(s) return s end, addon = addon }
ns.api = { hbd = { GetWorldCoordinatesFromZone = function(_, x, y) return x * 1000, y * 1000, 1 end,
    GetPlayerWorldPosition = function() return 1, 1, 1 end, GetPlayerZone = function() return 1447 end } }
local function Load(p) return assert(loadfile("ForeverLazy/" .. p))("ForeverLazy", ns) end
Load("Data.lua")
for line in io.lines("ForeverLazy/ForeverLazy.toc") do
    local p = line:match("^(data[\\/][%w_]+%.lua)")
    if p then Load((p:gsub("\\", "/"))) end
end
ns.api.QuestieReady = function() return true end
ns.api.GetQuestie = function() return ns.data.Facade(ns.data.Module("QuestieDB")), ns.data.Module("ZoneDB") end
do  -- the quest log reader, as in Extras.lua
    local fh = assert(io.open("ForeverLazy/Extras.lua", "rb")); local src = fh:read("a"):gsub("\r\n", "\n"); fh:close()
    local body = assert(src:match("(local function ReadQuestLog%(%).-\n    return out\nend)"))
    ns.api.ReadQuestLog = load(body .. "\nreturn ReadQuestLog")()
end
Load("Dungeons.lua")
Load("Tracker.lua")
addon.TrackerSet(true)

local function Draw()
    now = now + 60
    for _, f in ipairs(all) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 3) end end
    return made.ForeverLazy_Tracker
end

local passed, failed = 0, 0
local function test(label, fn)
    zone, sub, instance, kind, inside = "Azshara", "", "Kalimdor", "none", false
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. label) else failed = failed + 1; print("FAIL  " .. label .. "\n      " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "differs") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function has(s, part) if not (s and s:find(part, 1, true)) then error("no '" .. part .. "' in: " .. tostring(s), 2) end end

local R = addon.TrackerRules
local function E(id, level, zoneName, done) return { q = { id = id, level = level, zone = zoneName, complete = done } } end
local function Shape(groups)
    local out = {}
    for _, g in ipairs(groups) do
        local ids = {}
        for _, e in ipairs(g.quests) do ids[#ids + 1] = e.q.id end
        out[#out + 1] = g.zone .. ":" .. table.concat(ids, ",")
    end
    return table.concat(out, " | ")
end
local list = { E(1, 30, "Westfall"), E(2, 10, "Elwynn"), E(3, 20, "Duskwood", true), E(4, 12, "Westfall") }
local done = { [1] = 0.2, [2] = 0.9, [3] = 1, [4] = 0 }
local function Sorted(mode, accepted) return Shape(R.Group(list, mode, "Westfall", function(q) return done[q.id] end, accepted or {})) end

test("the usual way keeps my plan's order, by zone, my zone first", function()
    eq(Sorted(nil), "Westfall:1,4 | Elwynn:2 | Duskwood:3")
    eq(Sorted("nonsense"), Sorted("plan"))
end)
test("by zone: my zone, then the others by name, low levels first", function()
    eq(Sorted("zone"), "Westfall:4,1 | Duskwood:3 | Elwynn:2")
end)
test("by level, closest to done and newest first make one list", function()
    eq(Sorted("level"), "By level:2,4,3,1")
    eq(Sorted("ready"), "Closest to done:3,2,1,4")
    eq(Sorted("new", { [4] = 200, [2] = 100 }), "Newest first:4,2,1,3")
end)
test("sorting never changes the list it was given", function()
    Sorted("level")
    eq(list[1].q.id, 1)
end)
test("the clock reads as minutes, hours when long, red in the last minute", function()
    has(R.TimerLine(285), "Time left: 4:45"); has(R.TimerLine(3725), "1:02:05"); has(R.TimerLine(59.7), "|cffff4040Time left: 0:59")
end)
test("both ways the game may tell about timed quests are read", function()
    C_QuestLog.GetQuestTimers = function() return { { questID = 8153, questTimer = 125 } } end
    eq(R.Timers()[8153], 125)
    C_QuestLog.GetQuestTimers = nil
    log = { OTHER }
    C_QuestLog.GetTimeAllowed = function(id) if id == 8153 then return 300, 100 end end
    eq(R.Timers()[8153], 200)
    C_QuestLog.GetTimeAllowed = nil
    eq(next(R.Timers()), nil)
end)
test("on the tracker a timed quest shows its clock, even compact, and the choice of sorting is kept", function()
    log = { { isHeader = true, title = "Azshara" }, OTHER }
    C_QuestLog.GetQuestTimers = function() return { { questID = 8153, questTimer = 65 } } end
    db.trackerCompact = true
    local win = Draw()
    local found
    for _, f in ipairs(all) do if f.text and tostring(f.text):find("Time left: 1:05", 1, true) then found = true end end
    assert(found, "no clock on the tracker")
    eq(win.timed, true)
    addon:HandleExtraCommand("tracker", "sort level")
    eq(db.trackerSort, "level")
    Draw()
    addon:HandleExtraCommand("tracker", "sort plan")
    eq(db.trackerSort, nil)
    C_QuestLog.GetQuestTimers, db.trackerCompact = nil, nil
    Draw()
    eq(win.timed, false)
end)
test("picking up a quest is remembered for newest first, and forgotten when it goes", function()
    time = time or os.time
    local function Event(...) for _, f in ipairs(all) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, ...) end end end
    Event("QUEST_ACCEPTED", 8153)
    local who
    for _, v in pairs(db.trackerAccepted) do who = v end
    assert(who and who[8153], "not remembered")
    Event("QUEST_REMOVED", 8153, false)
    eq(who[8153], nil)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
