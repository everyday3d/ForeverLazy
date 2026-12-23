-- BoxerUI cooldown timeline (no game needed): lua tests/boxerui_cooldowns.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function Frame(name)
    local f = { name = name, events = {}, shown = true, alpha = 1, scale = 1 }
    return setmetatable(f, { __index = function(t, k) return function(self, ...)
        if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
        if k == "RegisterEvent" then self.events[(...)] = true end
        if k == "Show" then self.shown = true end
        if k == "Hide" then self.shown = false end
        if k == "IsShown" then return self.shown end
        if k == "SetAlpha" then self.alpha = (...) end
        if k == "SetScale" then self.scale = (...) end
        if k == "SetText" then self.text = (...) end
        if k == "SetSize" then self.w, self.h = ... end
        if k == "SetPoint" then self.point = { ... } end
        if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
        return self end end })
end
local created = {}
CreateFrame = function(kind, name) local f = Frame(name); created[#created + 1] = f; return f end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_AddOns = { IsAddOnLoaded = function() return false end }
local now = 1000
GetTime = function() return now end
local book = { { "Shield Slam", "icon1", 0, 0 }, { "Taunt", "icon2", 0, 0 }, { "Charge", "icon3", 0, 0 } }
GetNumSpellTabs = function() return 1 end
GetSpellTabInfo = function() return "General", "x", 0, #book end
GetSpellBookItemName = function(i) return book[i][1] end
GetSpellBookItemTexture = function(i) return book[i][2] end
GetSpellCooldown = function(i) return book[i][3], book[i][4], 1 end

local ns = {}
for _, f in ipairs({ "Core", "Cooldowns" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
local B = ns.B
local function Lane() for _, f in ipairs(created) do if rawget(f, "name") == "BoxerUICooldowns" then return f end end end
local function Ticker() for _, f in ipairs(created) do if rawget(f, "onOnUpdate") then return f end end end
local function Icons() local l = {}; for _, f in ipairs(created) do if rawget(f, "time") and f.shown then l[#l + 1] = f end end; return l end

test("the strip puts short times near the ready end and long ones far", function()
    assert(B.CooldownPos(0) == 0)
    assert(math.abs(B.CooldownPos(5) - 0.30) < 1e-6)
    assert(B.CooldownPos(2.5) < B.CooldownPos(30) and B.CooldownPos(30) < B.CooldownPos(120))
    assert(B.CooldownPos(9999) == 1)
end)

test("off to start with: no strip is built", function()
    assert(not B.CooldownsOn() and not Lane())
end)

test("on: a spell on cooldown shows as an icon, the global cooldown does not", function()
    B.SetCooldowns(true)
    assert(Lane() and Lane().shown)
    book[1][3], book[1][4] = now, 20      -- 20 s cooldown
    book[2][3], book[2][4] = now, 1.5     -- global cooldown only
    B.CooldownRefresh()
    B.CooldownTick(0.1)
    local icons = Icons()
    assert(#icons == 1, #icons)
    assert(icons[1].time.text == "20")
end)

test("the icon slides toward ready as the time runs down", function()
    local ic = Icons()[1]
    local first = ic.point[4]
    now = now + 15
    B.CooldownTick(0.1)
    assert(ic.time.text == "5.0" and ic.point[4] < first)
end)

test("when it is ready the icon fades out and goes away", function()
    now = now + 5.1
    B.CooldownTick(0.1)
    assert(Icons()[1].fadeStarted ~= nil or Icons()[1].alpha <= 1)
    now = now + 0.2; B.CooldownTick(0.1)
    now = now + 0.6; B.CooldownTick(0.1)
    assert(#Icons() == 0)
end)

test("a hidden timing value is never compared and the spell keeps counting", function()
    now = now + 1
    book[3][3], book[3][4] = now, 30
    B.CooldownRefresh(); B.CooldownTick(0.1)
    assert(#Icons() == 1)
    local secret = setmetatable({}, { __lt = function() error("compared") end, __le = function() error("compared") end, __eq = function() error("compared") end })
    issecretvalue = function(v) return v == secret end
    book[3][3], book[3][4] = secret, secret
    B.CooldownRefresh()
    now = now + 10; B.CooldownTick(0.1)
    assert(#Icons() == 1 and Icons()[1].time.text == "20")
    issecretvalue = nil
end)

test("settings are kept inside sensible limits", function()
    B.CooldownsSet("width", 5000); assert(B.CooldownsDB().width == 900)
    B.CooldownsSet("size", 1); assert(B.CooldownsDB().size == 16)
end)

test("off again: the strip and its icons go away", function()
    B.SetCooldowns(false)
    assert(not Lane().shown and #Icons() == 0)
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
