-- Tracked achievements and recipes on the tracker (no game needed): lua tests/trackerextras.lua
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

local X = addon.TrackerExtras
local stopped = {}
local function Shown(part)
    for _, f in ipairs(all) do if f.text and tostring(f.text):find(part, 1, true) then return true end end
    return false
end
local function Achievement()
    Enum = { ContentTrackingType = { Achievement = 2 }, ContentTrackingStopType = { Manual = 1 } }
    C_ContentTracking = { GetTrackedIDs = function(kind) return kind == 2 and { 11 } or {} end, StopTracking = function(_, id) stopped[#stopped + 1] = id end }
    GetAchievementInfo = function(id) return id, "Explore Azshara", 10, false, 1, 1, 1, "Explore the zone." end
    GetAchievementNumCriteria = function() return 3 end
    GetAchievementCriteriaInfo = function(_, i)
        if i == 1 then return "Ravencrest Monument", 0, true, 1, 1 end
        if i == 2 then return "Bay of Storms", 0, false, 0, 1 end
        return "Kill nagas", 0, false, 4, 10
    end
end
local function Recipe(have)
    C_TradeSkillUI = {
        GetRecipesTracked = function() return { 500 } end,
        GetRecipeSchematic = function() return { name = "Copper Bar", reagentSlotSchematics = { { required = true, quantityRequired = 2, reagents = { { itemID = 2770 } } } } } end,
        SetRecipeTracked = function(id) stopped[#stopped + 1] = id end,
    }
    C_Item = { GetItemNameByID = function() return "Copper Ore" end }
    ItemUtil = { GetCraftingReagentCount = function() return have end }
end

test("a client without them shows nothing and does not fail", function()
    eq(X.AchievementsSupported(), false); eq(X.RecipesSupported(), false)
    eq(#X.Achievements(), 0); eq(#X.Recipes(), 0)
    db.trackerAchievements, db.trackerRecipes = true, true
    eq(#X.Sections(), 0)
    db.trackerAchievements, db.trackerRecipes = nil, nil
end)
test("an achievement shows what is left, counts, and how many parts are done", function()
    Achievement()
    local a = X.Achievements()[1]
    eq(a.name, "Explore Azshara")
    eq(a.lines[1], "- Bay of Storms"); eq(a.lines[2], "- Kill nagas: 4/10"); has(a.lines[3], "1 of 3 done")
end)
test("a recipe shows each material, and says when I have enough", function()
    Recipe(1)
    local r = X.Recipes()[1]
    eq(r.name, "Copper Bar"); has(r.lines[1], "Copper Ore: 1/2")
    Recipe(5)
    r = X.Recipes()[1]
    has(r.lines[1], "everything for one"); has(r.lines[2], "5/2")
end)
test("both stay off the tracker until ticked", function()
    Achievement(); Recipe(1)
    log = { { isHeader = true, title = "Azshara" }, OTHER }
    Draw()
    assert(not Shown("Explore Azshara") and not Shown("Copper Bar"))
end)
test("ticked, they sit under the quests, also with an empty quest log", function()
    Achievement(); Recipe(1)
    db.trackerAchievements, db.trackerRecipes = true, true
    log = {}
    local win = Draw()
    assert(Shown("Explore Azshara") and Shown("Copper Bar") and Shown("Achievements") and Shown("Recipes"), "not on the tracker")
    eq(win.empty.shown, false)
end)
test("stop tracking tells the game, each its own way", function()
    Achievement(); Recipe(1)
    stopped = {}
    X.Stop(X.Achievements()[1]); X.Stop(X.Recipes()[1])
    eq(stopped[1], 11); eq(stopped[2], 500)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
