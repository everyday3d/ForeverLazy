-- the meter inside BoxerUI: the choices are buttons on the panel, not a line of the list
local made, names, drawn = {}, {}, {}
local function Make(kind, name)
    local o = { kind = kind, scripts = {} }
    local methods = {
        SetScript = function(self, w, f) self.scripts[w] = f end,
        CreateTexture = function() return Make("t") end,
        CreateFontString = function() return Make("s") end,
        SetText = function(self, s) self.value = s end,
        AddMessage = function(_, s) drawn[#drawn + 1] = s end,
        Clear = function() drawn = {} end,
        GetWidth = function() return 400 end, GetHeight = function() return 120 end,
        GetFrameLevel = function() return 1 end, IsShown = function() return true end,
        GetFont = function() return "f", 12 end, GetStringWidth = function() return 10 end,
    }
    return setmetatable(o, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) == "string" and k:match("^%u") then return function() end end
    end })
end
function CreateFrame(kind, name) local f = Make(kind, name); made[#made + 1] = f; if name then names[name] = f end; return f end
UIParent = Make("u"); GameTooltip = Make("g")
function GetTime() return 100 end
Enum = { DamageMeterType = { Dps = 1, DamageDone = 2, Hps = 3, HealingDone = 4 }, DamageMeterSessionType = { Current = 1, Overall = 2 } }
C_DamageMeter = { GetCombatSessionFromType = function() return { combatSources = { { name = "Shiftly", totalAmount = 4000, amountPerSecond = 71, isLocalPlayer = true } }, totalAmount = 10, durationSeconds = 5 } end }

local db = { meterOn = true, meterMetric = "dps", meterSegment = "current" }
local addon = { meterNames = "T_", GetDB = function() return db end, Print = function() end }
local host = { B = { ModuleSkip = function() return false end, embedded = { deepster = true } } }
host.mods = { Deepster = { embeddedIn = "BoxerUI", host = host, addon = addon, L = function(s) return s end, api = {} } }
assert(loadfile("BoxerUI/Modules/Deepster/Meter.lua"))("BoxerUI", host)

addon.MeterShow("current")
assert(names.T_MeterButtons, "FAIL no button strip")
local all = table.concat(drawn, "\n")
assert(all:find("Shiftly") and not all:find("flmeter:reset"), "FAIL the list still has the choice line")
assert(all:find("|cffffd100Shiftly", 1, true) or all:find("|cffffd100|Haddon", 1, true) or not all:find("ffffd100", 1, true), "FAIL own name colour")
assert(all:find("71 |cff999999", 1, true) and not all:find("4000", 1, true) and not all:find("4K", 1, true) and not all:find("4.0K", 1, true), "FAIL per second shows the total: " .. all)
local buttons = {}
for _, f in ipairs(made) do if f.kind == "Button" and f.scripts.OnClick then buttons[#buttons + 1] = f end end
assert(#buttons >= 6, "FAIL six buttons")
buttons[2].scripts.OnClick(buttons[2]); assert(db.meterMetric == "hps", "FAIL healing icon")
buttons[3].scripts.OnClick(buttons[3]); assert(db.meterMetric == "healing", "FAIL total switch")
buttons[4].scripts.OnClick(buttons[4]); assert(db.meterMetric == "hps", "FAIL per second tab")
buttons[6].scripts.OnClick(buttons[6]); assert(db.meterSegment == "overall", "FAIL all")
-- right-click Damage: its menu, and picking "Damage per second" from it
Enum.DamageMeterType.DamageTaken = 5
buttons[1].scripts.OnClick(buttons[1], "RightButton")
assert(names.T_MeterTabMenudamage, "FAIL no right-click menu")
local rows = {}
for _, f in ipairs(made) do if f.kind == "Button" and not f.spec and f.scripts.OnClick then rows[#rows + 1] = f end end
assert(#rows == 6, "FAIL six rows in the menu, got " .. #rows)
rows[2].scripts.OnClick(); assert(db.meterMetric == "dps", "FAIL menu pick")
rows[3].scripts.OnClick(); assert(db.meterMetric == "taken", "FAIL damage taken")
print("ok    meter buttons inside BoxerUI")
