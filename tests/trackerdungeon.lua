-- The tracker and dungeon quests, with the real quest data (no game needed): lua tests/trackerdungeon.lua
local function Frame()
    local f = { shown = true, scripts = {} }
    local methods = {
        Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end,
        IsShown = function(s) return s.shown end, SetShown = function(s, v) s.shown = v and true or false end,
        SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end,
        SetScript = function(s, w, fn) s.scripts[w] = fn end, GetScript = function(s, w) return s.scripts[w] end,
        CreateFontString = function() return Frame() end, CreateTexture = function() return Frame() end,
        GetStringWidth = function() return 100 end, GetStringHeight = function() return 12 end,
        GetWidth = function() return 280 end, GetHeight = function() return 240 end, GetScale = function() return 1 end,
        GetVerticalScrollRange = function() return 0 end, GetVerticalScroll = function() return 0 end,
        GetFrameLevel = function() return 1 end, GetFont = function() return "f", 12 end,
        IsMouseOver = function() return false end, GetPoint = function() return "TOP" end,
    }
    setmetatable(f, { __index = function(_, k) if methods[k] then return methods[k] end if type(k) == "string" and k:match("^%u") then return function() end end end })
    return f
end
local made, all = {}, {}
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

test("a spot outdoors that is named after a dungeon is not inside it", function()
    log = { { isHeader = true, title = "Azshara" }, OTHER }
    sub = "Blackmaw Hold"
    eq(addon.CurrentDungeon(), nil)
    local win = Draw()
    has(win.title.text, "(1/40)")
    eq(win.empty.shown, false)
end)

test("the game's own instance type is used", function()
    instance, kind, inside = "Blackmaw Hold", "party", true
    eq(addon.CurrentDungeon(), "Blackmaw Hold")
end)

test("a dungeon that reports no type is still found by its name", function()
    zone, instance, kind, inside = "Blackmaw Hold", "Blackmaw Hold", "none", true
    eq(addon.CurrentDungeon(), "Blackmaw Hold")
end)

test("only a hidden dungeon quest: the tracker says so, not that the log is empty", function()
    log = { { isHeader = true, title = "Blackmaw Hold" }, CLAWS }
    local win = Draw()
    eq(win.empty.shown, true)
    has(win.empty.text, "1 dungeon quest is hidden until you are inside")
    log = {}
    win = Draw()
    eq(win.empty.text, "No quests in your log.")
end)

test("inside, a quest filed under the dungeon shows even with no spots in the data", function()
    log = { { isHeader = true, title = "Blackmaw Hold" }, CLAWS, { isHeader = true, title = "Azshara" }, OTHER }
    zone, instance, kind, inside = "Blackmaw Hold", "Blackmaw Hold", "party", true
    local win = Draw()
    has(win.title.text, "(1)")
    eq(win.empty.shown, false)
end)

test("inside with nothing to do there, it says what it hid", function()
    log = { { isHeader = true, title = "Azshara" }, OTHER }
    instance, kind, inside = "Blackmaw Hold", "party", true
    local win = Draw()
    has(win.empty.text, "Nothing to do in Blackmaw Hold. 1 quest is hidden")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
