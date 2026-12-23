-- BoxerUI combat text (no game needed): lua tests/boxerui_combattext.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local lines = {}
local function Frame(name)
    local f = { name = name, shown = true, alpha = 1 }
    return setmetatable(f, { __index = function(t, k) return function(self, ...)
        if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
        if k == "RegisterEvent" then self.registered = (...) end
        if k == "Show" then self.shown = true end
        if k == "Hide" then self.shown = false end
        if k == "SetShown" then self.shown = (...) and true or false end
        if k == "SetAlpha" then self.alpha = (...) end
        if k == "SetText" then self.text = (...) end
        if k == "SetFormattedText" then self.text = string.format(...) ; self.formatted = true end
        if k == "SetPoint" then self.pt = { ... } end
        if k == "SetScale" then self.scale = (...) end
        if k == "SetTextColor" then self.col = { ... } end
        if k == "SetFont" then self.size = select(2, ...) end
        if k == "GetCenter" then return 100, 100 end
        if k == "CreateFontString" then local fs = Frame(); lines[#lines + 1] = fs; return fs end
        if k == "CreateTexture" then return Frame() end
        return self end end })
end
local created = {}
CreateFrame = function(kind, name) local f = Frame(name); created[#created + 1] = f; return f end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_AddOns = { IsAddOnLoaded = function() return false end }
local now = 50
GetTime = function() return now end
UnitCanAttack = function() return true end
UnitAffectingCombat = function() return true end
UnitIsUnit = function(a, b) return a == "nameplate1" and b == "target" end
IsShiftKeyDown = function() return false end
InCombatLockdown = function() return false end

local ns = {}
for _, f in ipairs({ "Core", "CombatText" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
local B = ns.B
local function Live() local l = {}; for _, fs in ipairs(lines) do if fs.text and fs.shown then l[#l + 1] = fs end end; return l end

test("off to start with: nothing is shown for a hit", function()
    B.CombatTextHandle("target", "WOUND", "", 500, 1)
    assert(#Live() == 0)
end)

test("on: a hit on your target is a number in the Out area, coloured by school", function()
    B.SetCombatText(true)
    B.CombatTextHandle("target", "WOUND", "", 500, 4)
    local l = Live()
    assert(#l == 1 and l[1].text == "500")
    assert(l[1].col[1] == 1 and l[1].col[2] == 0.5)
end)

test("blizzard style (the usual one): every hit is its own number on the target's nameplate, a crit bigger with its mark", function()
    assert(B.CombatTextDB().style == "blizzard")
    local plate = Frame("plate")
    C_NamePlate = { GetNamePlateForUnit = function() return plate end }
    B.CombatTextHandle("target", "WOUND", "", 31, 1)
    B.CombatTextHandle("target", "WOUND", "", 32, 1)
    B.CombatTextHandle("target", "WOUND", "CRITICAL", 33, 1)
    local seen = {}
    for _, fs in ipairs(Live()) do seen[fs.text] = fs end
    assert(seen["31"] and seen["32"] and seen["33!"], "not merged")
    assert(seen["33!"].size > seen["31"].size)
    assert(seen["31"].pt[2] == plate, "on the nameplate")
    C_NamePlate = nil
end)

test("a crit is bigger and has a mark", function()
    B.CombatTextSet("style", "scroll")
    B.CombatTextHandle("target", "WOUND", "CRITICAL", 900, 16)
    local crit
    for _, fs in ipairs(Live()) do if fs.text == "900!" then crit = fs end end
    assert(crit and crit.size > B.CombatTextDB().size)
end)

test("quick readable hits of one kind merge into one number", function()
    B.CombatTextHandle("target", "WOUND", "", 100, 8)
    B.CombatTextHandle("target", "WOUND", "", 120, 8)
    local found
    for _, fs in ipairs(Live()) do if fs.text == "220" then found = true end end
    assert(found, "100 and 120 became 220")
end)

test("what hits you is red in the In area, heals are green with a plus", function()
    B.CombatTextHandle("player", "WOUND", "", 77, 1)
    B.CombatTextHandle("player", "HEAL", "", 200, 1)
    local hit, heal
    for _, fs in ipairs(Live()) do if fs.text == "-77" then hit = fs end; if fs.text == "+200" then heal = fs end end
    assert(hit and hit.col[1] == 1 and hit.col[2] < 0.5)
    assert(heal and heal.col[2] == 1)
end)

test("a dodge or miss shows as a word", function()
    B.CombatTextHandle("target", "DODGE", "", 0, 1)
    local found
    for _, fs in ipairs(Live()) do if fs.text == "Dodge" then found = true end end
    assert(found)
end)

test("a hidden amount is handed to the text to fill in and is never compared", function()
    local secret = setmetatable({}, { __lt = function() error("compared") end, __le = function() error("compared") end,
        __eq = function() error("compared") end, __add = function() error("added") end })
    issecretvalue = function(v) return v == secret end
    B.CombatTextHandle("target", "WOUND", "", secret, 1)
    issecretvalue = nil
end)

test("nameplate hits are off unless asked for, and the target's own is not shown twice", function()
    local before = #Live()
    B.CombatTextHandle("nameplate2", "WOUND", "", 50, 1)
    assert(#Live() == before)
    B.CombatTextSet("nameplates", true)
    B.CombatTextHandle("nameplate2", "WOUND", "", 51, 1)
    assert(#Live() == before + 1)
    B.CombatTextHandle("nameplate1", "WOUND", "", 52, 1)    -- nameplate1 is the target
    assert(#Live() == before + 1)
    B.CombatTextSet("nameplates", false)
end)

test("lines rise and fade, then go back to the pool", function()
    now = now + 0.5
    B.CombatTextAnimate(now)
    local rising
    for _, fs in ipairs(Live()) do if fs.pt and fs.pt[5] and fs.pt[5] > 0 then rising = true end end
    assert(rising)
    now = now + 5
    B.CombatTextAnimate(now)
    assert(#Live() == 0)
end)

test("layout mode shows the two areas and lets them be moved; arrows nudge", function()
    B.CombatTextLayout(true)
    local a
    for _, f in ipairs(created) do if rawget(f, "name") == "BoxerUICombatTextout" then a = f end end
    assert(a and a.moving)
    local x0 = B.CombatTextDB().areas.out.x
    a.onOnKeyDown(a, "RIGHT")
    assert(B.CombatTextDB().areas.out.x == x0 + 1)
    B.CombatTextLayout(false)
    assert(not a.moving)
end)

test("styles and size stay inside what is allowed", function()
    B.CombatTextSet("style", "fountain"); assert(B.CombatTextDB().style == "fountain")
    B.CombatTextSet("style", "wobble"); assert(B.CombatTextDB().style == "fountain")
    B.CombatTextSet("size", 500); assert(B.CombatTextDB().size == 48)
end)

test("the test command shows samples", function()
    B.CombatTextTest()
    assert(#Live() >= 3)
end)

test("off again: a hit shows nothing", function()
    now = now + 10; B.CombatTextAnimate(now)
    B.SetCombatText(false)
    B.CombatTextHandle("target", "WOUND", "", 500, 1)
    assert(#Live() == 0)
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
