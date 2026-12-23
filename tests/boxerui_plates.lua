-- BoxerUI nameplates (no game needed): lua tests/boxerui_plates.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local calls = {}
local function Frame(name)
    local f = { name = name, attrs = {}, events = {}, shown = true, parent = false, alpha = 1, scale = 1 }
    return setmetatable(f, { __index = function(t, k)
        return function(self, ...)
            calls[#calls + 1] = (rawget(self, "name") or "?") .. ":" .. k
            if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
            if k == "RegisterEvent" then self.events[(...)] = true end
            if k == "SetParent" then self.parent = (...) end
            if k == "Show" then self.shown = true end
            if k == "Hide" then self.shown = false end
            if k == "IsShown" then return self.shown end
            if k == "SetAlpha" then self.alpha = (...) end
            if k == "SetScale" then self.scale = (...) end
            if k == "SetText" then self.text = (...) end
            if k == "SetValue" then self.value = (...) end
            if k == "SetMinMaxValues" then self.min, self.max = ... end
            if k == "SetStatusBarColor" then self.color = { ... } end
            if k == "SetVertexColor" then self.vcolor = { ... } end
            if k == "GetStatusBarTexture" or k == "CreateTexture" or k == "CreateFontString" or k == "CreateMaskTexture" then return Frame() end
            if k == "GetFrameLevel" then return 1 end
            return self
        end
    end })
end
local created = {}
CreateFrame = function(kind, name, parent) local f = Frame(name); f.parent = parent or false; created[#created + 1] = f; return f end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_AddOns = { IsAddOnLoaded = function() return false end }
RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
GetTime = function() return 100 end

-- a pretend game: one enemy at nameplate1
local unitState = { nameplate1 = { name = "Defias Thug", hp = 40, max = 100, reaction = 2, attack = true, combat = true, threat = nil, player = false, target = false } }
local plates = {}
local function NewPlate(unit) local pl = Frame("plate"); pl.namePlateUnitToken = unit; pl.UnitFrame = Frame("blizzUnitFrame"); pl.UnitFrame.boxerHooked = false; pl.UnitFrame.boxerOwned = false; return pl end
plates.nameplate1 = NewPlate("nameplate1")
C_NamePlate = { GetNamePlateForUnit = function(u) return plates[u] end, GetNamePlates = function() local l = {}; for _, p in pairs(plates) do l[#l + 1] = p end; return l end }
UnitCanAttack = function(_, u) return unitState[u] and unitState[u].attack end
UnitName = function(u) return unitState[u].name end
UnitHealth = function(u) return unitState[u].hp end
UnitHealthMax = function(u) return unitState[u].max end
UnitReaction = function(u) return unitState[u].reaction end
UnitIsPlayer = function(u) return unitState[u].player end
UnitAffectingCombat = function(u) return unitState[u].combat end
UnitThreatSituation = function(_, u) return unitState[u].threat end
UnitIsTapDenied = function() return false end
UnitIsUnit = function(u, other) return other == "target" and unitState[u].target or false end
UnitGroupRolesAssigned = function() return "NONE" end
UnitClass = function() return "Mage", "MAGE" end
local cast = nil
UnitCastingInfo = function() if cast then return cast.name, "", "tex", cast.start, cast.finish, false, "id", cast.shielded end end
UnitChannelInfo = function() end
local hooked = {}
hooksecurefunc = function(obj, method, fn)
    local orig = obj[method]
    obj[method] = function(self, ...) orig(self, ...); fn(self, ...) end
    hooked[#hooked + 1] = obj
end
-- the game's UnitFrame needs real SetAlpha, so replace it with a recorder
local ufCalls
plates.nameplate1.UnitFrame.SetAlpha = function(self, a) self.alpha = a; ufCalls = (ufCalls or 0) + 1 end

local ns = {}
for _, f in ipairs({ "Core", "Nameplates" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
local B = ns.B
B.StartPlates()
local ev = B.plateEvents
local function Fire(event, unit) ev.onOnEvent(ev, event, unit) end

test("off to start with: an added enemy plate gets nothing", function()
    Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(not B.PlatesOn() and #created > 0)
    assert(plates.nameplate1.UnitFrame.alpha == 1)
end)

test("on: our plate is a child of the game's plate, and the game's art goes see-through", function()
    B.SetPlates(true)
    local p
    for _, f in ipairs(created) do if f.parent == plates.nameplate1 then p = f end end
    assert(p and p.shown, "our plate sits on the game's plate")
    assert(plates.nameplate1.UnitFrame.alpha == 0)
    assert(p.nameText.text == "Defias Thug")
    assert(p.health.value == 40 and p.health.max == 100)
end)

test("the game's plate is only ever touched by its alpha", function()
    for _, c in ipairs(calls) do
        assert(not c:find("^blizzUnitFrame:Hide") and not c:find("^blizzUnitFrame:SetParent") and not c:find("^blizzUnitFrame:ClearAllPoints")
            and not c:find("^blizzUnitFrame:SetPoint") and not c:find("^blizzUnitFrame:Show"), c)
    end
end)

test("if the game puts its plate's alpha back, it is set to see-through again", function()
    plates.nameplate1.UnitFrame:SetAlpha(1)
    assert(plates.nameplate1.UnitFrame.alpha == 0)
end)

test("a friendly unit's plate is left to the game", function()
    unitState.nameplate2 = { name = "Guard", hp = 1, max = 1, reaction = 5, attack = false }
    plates.nameplate2 = NewPlate("nameplate2")
    Fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    assert(plates.nameplate2.UnitFrame.alpha == 1)
end)

test("health colour: hostile red when nobody holds threat", function()
    local r, g, b = B.PlateColor("nameplate1")
    assert(r > 0.7 and g < 0.3)
end)

test("health colour by threat, for someone who is not tanking: it is on you = bright red, building = yellow", function()
    unitState.nameplate1.threat = 3
    local r1, g1 = B.PlateColor("nameplate1")
    assert(r1 > 0.9 and g1 < 0.2)
    unitState.nameplate1.threat = 1
    local r2, g2 = B.PlateColor("nameplate1")
    assert(r2 > 0.9 and g2 > 0.7)
end)

test("health colour for a tank: holding it = green, someone else has it = red", function()
    B.PlatesDB().role = "tank"
    unitState.nameplate1.threat = 3
    local r1, g1 = B.PlateColor("nameplate1")
    assert(g1 > 0.7 and r1 < 0.3)
    unitState.nameplate1.threat = 0
    local r2, g2 = B.PlateColor("nameplate1")
    assert(r2 > 0.8 and g2 < 0.3)
    B.PlatesDB().role = "auto"
    unitState.nameplate1.threat = nil
end)

test("a hidden threat value falls back to the plain colour and nothing is compared", function()
    local secret = setmetatable({}, { __lt = function() error("compared") end, __eq = function() error("compared") end })
    issecretvalue = function(v) return v == secret end
    unitState.nameplate1.threat = secret
    local r = B.PlateColor("nameplate1")
    assert(r > 0.7)
    issecretvalue = nil
    unitState.nameplate1.threat = nil
end)

test("a player enemy takes the class colour", function()
    unitState.nameplate1.player = true
    local r, g, b = B.PlateColor("nameplate1")
    assert(math.abs(r - 0.25) < 0.01 and math.abs(g - 0.78) < 0.01)
    unitState.nameplate1.player = false
end)

test("the target is a little bigger", function()
    unitState.nameplate1.target = true
    Fire("PLAYER_TARGET_CHANGED")
    local p
    for _, f in ipairs(created) do if f.parent == plates.nameplate1 then p = f end end
    assert(p.scale > 1.1)
    unitState.nameplate1.target = false
    Fire("PLAYER_TARGET_CHANGED")
    assert(p.scale == 1)
end)

test("a cast shows its name and fills from the clock", function()
    cast = { name = "Shadow Bolt", start = 99000, finish = 101000, shielded = false }
    Fire("UNIT_SPELLCAST_START", "nameplate1")
    local p
    for _, f in ipairs(created) do if f.parent == plates.nameplate1 then p = f end end
    assert(p.cast.shown and p.cast.text.text == "Shadow Bolt")
    assert(p.cast.shield.alpha == 0, "can be stopped: no grey")
    cast.shielded = true
    Fire("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "nameplate1")
    assert(p.cast.shield.alpha > 0.5, "cannot be stopped: grey over the bar")
    cast = nil
    Fire("UNIT_SPELLCAST_STOP", "nameplate1")
    assert(not p.cast.shown)
end)

test("a hidden 'cannot be interrupted' value only sets an alpha, it is never compared", function()
    local secret = setmetatable({}, { __eq = function() error("compared") end, __lt = function() error("compared") end })
    issecretvalue = function(v) return v == secret end
    local got
    cast = { name = "Frostbolt", start = 99000, finish = 101000, shielded = secret }
    Fire("UNIT_SPELLCAST_START", "nameplate1")
    local p
    for _, f in ipairs(created) do if f.parent == plates.nameplate1 then p = f end end
    p.cast.shield.SetAlphaFromBoolean = function(self, v, a, b) got = { v == secret, a, b } end
    Fire("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "nameplate1")
    assert(got and got[1] and got[2] > 0.5 and got[3] == 0)
    issecretvalue = nil
    cast = nil
end)

test("the plate goes when the unit goes, and the game's plate is given back", function()
    Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    assert(plates.nameplate1.UnitFrame.alpha == 1)
    for _, f in ipairs(created) do if f.parent == plates.nameplate1 then error("still on the plate") end end
end)

test("off again: every plate of ours is put away", function()
    Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    B.SetPlates(false)
    assert(plates.nameplate1.UnitFrame.alpha == 1 and not B.PlatesOn())
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
