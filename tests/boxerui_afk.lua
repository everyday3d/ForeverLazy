-- The AFK screen: comes up when the game marks you away, goes when you are back or move. Run: lua tests\boxerui_afk.lua
local failed, passed = 0, 0
local function check(name, ok) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end end

local function Fake()
    local o = { shown = true, scripts = {} }
    setmetatable(o, { __index = function() return function() return Fake() end end })
    o.Show = function(s) s.shown = true end
    o.Hide = function(s) s.shown = false end
    o.IsShown = function(s) return s.shown end
    o.SetScript = function(s, k, f) s.scripts[k] = f end
    o.SetText = function(s, t) s.text = t end
    return o
end

local frames, afk, now = {}, false, 100
UIParent = Fake()
function CreateFrame(_, name) local f = Fake(); if name then frames[name] = f end; return f end
function UnitIsAFK() return afk end
function UnitName() return "Bad" end
function GetTime() return now end
function InCombatLockdown() return false end

local db = {}
local ns = { B = { DB = function() return db end, Print = function() end } }
local B = ns.B
assert(loadfile("BoxerUI/AfkScreen.lua"))("BoxerUI", ns)
B.AfkStart()
local function fire(e, u) B.afkEvents.scripts.OnEvent(B.afkEvents, e, u) end
local function up() return frames.BoxerUIAfk ~= nil and frames.BoxerUIAfk:IsShown() end

check("on to start with", B.AfkOn())
afk = true; fire("PLAYER_FLAGS_CHANGED", "party1"); check("someone else going away does nothing", not up())
fire("PLAYER_FLAGS_CHANGED", "player"); check("comes up when you go away", up())
afk = false; fire("PLAYER_FLAGS_CHANGED", "player"); check("goes when you are back", not up())
afk = true; fire("PLAYER_FLAGS_CHANGED", "player"); fire("PLAYER_STARTED_MOVING"); check("goes when you move", not up())
fire("PLAYER_FLAGS_CHANGED", "player"); check("does not come back while the game still says away", not up())
local function back() afk = false; fire("PLAYER_FLAGS_CHANGED", "player"); afk = true; fire("PLAYER_FLAGS_CHANGED", "player") end
local speed = 0
function GetUnitSpeed() return speed end
local function tick() frames.BoxerUIAfk.scripts.OnUpdate(frames.BoxerUIAfk, 0.1) end
back(); tick(); check("stays up standing still", up())
speed = 7; tick(); check("moving with no announcement still wakes it", not up())
speed = 30; back(); tick(); check("already under way (a flight path) does not close it", up())
speed = 0; tick(); speed = 7; tick(); check("setting off again does", not up())
speed = 0; back(); fire("PLAYER_STARTED_TURNING"); check("turning wakes it", not up())
back(); B.AfkHide()
db.afk = false; fire("PLAYER_FLAGS_CHANGED", "player"); check("stays away when off", not up())
B.AfkCommand(""); check("/boxer afk shows it even when off", up())
check("times read well", B.AfkTime(45) == "45s" and B.AfkTime(187) == "3m 07s" and B.AfkTime(3725) == "1h 02m")

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
