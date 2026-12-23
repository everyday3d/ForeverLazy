-- Dog tags: counting, earning, the card line. Run: lua tests\boxerui_dogtags.lua
local failed, passed = 0, 0
local function check(name, ok) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end end

local function Fake()
    local o = { shown = false, scripts = {} }
    setmetatable(o, { __index = function() return function() return Fake() end end })
    o.Show = function(s) s.shown = true end
    o.Hide = function(s) s.shown = false end
    o.IsShown = function(s) return s.shown end
    o.SetScript = function(s, k, f) s.scripts[k] = f end
    o.SetText = function(s, t) s.text = t end
    return o
end

local now, falling, money, level = 100, false, 0, 5
UIParent = Fake()
function CreateFrame() return Fake() end
function UnitName() return "Bad" end
function GetRealmName() return "Home" end
function GetTime() return now end
function IsFalling() return falling end
function GetMoney() return money end
function UnitLevel() return level end

local db = {}
local ns = { B = { DB = function() return db end, Print = function() end } }
local B = ns.B
assert(loadfile("BoxerUI/DogTags.lua"))("BoxerUI", ns)
B.TagsStart()
local function fire(...) B.tagEvents.scripts.OnEvent(B.tagEvents, ...) end
local function got(id) return B.TagData().got[id] ~= nil end

fire("PLAYER_DEAD")
check("a plain death is no fall", B.TagData().stats.deaths == 1 and not got("bonk"))
falling = true; B.TagWatchFall(now); now = now + 2; B.TagWatchFall(now); falling = false; B.TagWatchFall(now)
fire("PLAYER_DEAD"); check("a long fall then death is Bonk", got("bonk"))
falling = true; B.TagWatchFall(now); now = now + 0.5; B.TagWatchFall(now); falling = false
fire("PLAYER_DEAD"); check("a hop then death is no fall", B.TagData().stats.falls == 1)
fire("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1); now = now + 61; fire("PLAYER_DEAD"); check("drowning", got("paddle"))
money = 150 * 10000; fire("PLAYER_MONEY"); check("gold held", got("bone") and not got("hoard"))
level = 40; fire("PLAYER_LEVEL_UP", 40); check("level tag", got("leash") and not got("grown"))
for _ = 1, 10 do fire("PLAYER_DEAD") end; check("ten deaths", got("nap"))
local have, all = B.TagCount()
local row = B.TagRow()
check("card line", row[1] == "Dog tags" and row[2]:find(have .. " of " .. all, 1, true) ~= nil)
B.ShowTags(); check("list opens", true)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
