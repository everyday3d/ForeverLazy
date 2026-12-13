-- LazyBars (no game needed): lua tests/bars.lua
local made, drivers, bound, loaded = {}, {}, {}, {}
-- the bar's secure code gives each button its real action once it is drawn, and the game's attribute handlers run then
function RefreshActions()
    for _, b in pairs(made) do
        if type(b) == "table" and b.attrs and b.attrs.slotinit and b.attrs.action == 0 then
            b.attrs.action = b.attrs.slotinit
            if b.scripts.hookOnAttributeChanged then b.scripts.hookOnAttributeChanged(b, "action") end
        end
    end
end
StaticPopupDialogs = {}
local inCombat, forms = false, 0
local function Thing(name, parent)
    local t = { shown = true, attrs = {}, scripts = {}, name = name, parent = parent, w = 45, h = 45, alpha = 1 }
    local methods = {
        CreateTexture = function() return Thing() end, CreateFontString = function() return Thing() end,
        CreateMaskTexture = function() return Thing() end,
        GetNormalTexture = function(self) self.normal = self.normal or Thing(); return self.normal end,
        SetAttribute = function(self, a, v) self.attrs[a] = v end, SetAttributeNoHandler = function(self, a, v) self.attrs[a] = v end,
        Execute = function() RefreshActions() end,
        GetAttribute = function(self, a) return self.attrs[a] end,
        SetScript = function(self, a, v) self.scripts[a] = v end,
        HookScript = function(self, a, v) self.scripts["hook" .. a] = v end,
        SetPoint = function(self, ...) self.point = { ... } end,
        GetPoint = function(self) return (table.unpack or unpack)(self.point) end,
        SetText = function(self, v) self.text = v end,
        SetSize = function(self, w, h) self.w, self.h = w, h end,
        GetWidth = function(self) return self.w end, GetHeight = function(self) return self.h end,
        SetScale = function(self, v) self.scale = v end,
        SetAlpha = function(self, v) self.alpha = v end,
        SetParent = function(self, p) self.parent = p end, GetParent = function(self) return self.parent end,
        GetName = function(self) return self.name end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end, IsShown = function(self) return self.shown end,
        GetFrameLevel = function() return 1 end,
        SetTexture = function(self, v) self.texture = v end,
    }
    return setmetatable(t, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) ~= "string" then return nil end
        for _, verb in ipairs({ "^Set%u", "^Get%u", "^Register", "^Unregister", "^Enable", "^Clear", "^Add%u", "^Remove%u", "^Start", "^Stop" }) do
            if k:find(verb) then return function() end end
        end
        return nil
    end })
end
local events
CreateFrame = function(_, name, parent, template)
    if name and parent and name:find("^%$parent") then name = parent.name .. name:sub(8) end
    local f = Thing(name, parent); f.template = template
    if template == "StanceButtonTemplate" or template == "ActionButtonTemplate, SecureActionButtonTemplate" then f.icon, f.IconMask = Thing(), Thing() end
    if name then made[name] = f; _G[name] = f end
    if not events and not name and template == nil and made.extrasEvents then events = f end
    if not name then made.extrasEvents = true end
    return f
end
UIParent = Thing("UIParent")
InCombatLockdown = function() return inCombat end
UnitName = function() return "Tank Hanks" end
GetRealmName = function() return "Forever" end
GetActionBarToggles = function() return true, false, false, false end
HasAction = function(slot) return slot == 1 or slot == 62 end
GetBindingKey = function(c)
    if c == "ACTIONBUTTON1" then return "1" end
    if c == "CLICK DominosActionButton15:HOTKEY" then return "Q" end
    if c == "MULTIACTIONBAR1BUTTON2" then return "SHIFT-MOUSEWHEELUP" end
    return nil
end
ClearOverrideBindings = function(f) bound[f] = nil end
SetOverrideBindingClick = function(f, _, key, name) bound[f] = bound[f] or {}; bound[f][key] = name end
RegisterStateDriver = function(f, state, rule) drivers[f] = drivers[f] or {}; drivers[f][state] = rule; RefreshActions() end
UnregisterStateDriver = function(f, state) if drivers[f] then drivers[f][state] = nil end end
local WRAPPED = { OnAttributeChanged = "OnAction", OnDragStart = "OnDrag", OnReceiveDrag = "OnDrop", PostClick = "OnPost", OnEnter = "OnOver", OnLeave = "OnOut" }
-- a wrapped script calls back into the controller's method, as the secure CallMethod does
SecureHandlerWrapScript = function(b, script, w)
    local method = WRAPPED[script]
    if method then b.scripts["hook" .. script] = function(self) w[method](w, self.name) end end
end
if not GetCursorInfo then GetCursorInfo = function() return nil end end
hooksecurefunc = function() end
C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] end }
GetNumShapeshiftForms = function() return forms end
GetShapeshiftFormInfo = function() return 123, false, true end
NUM_PET_ACTION_SLOTS = 10
for i = 1, 10 do _G["PetActionButton" .. i] = Thing("PetActionButton" .. i) end
MainActionBar = Thing("MainActionBar")
UnitXP = function() return 5800 end
UnitXPMax = function() return 10000 end
GetXPExhaustion = function() return 1200 end
UnitLevel = function() return 24 end
StatusTrackingBarManager, MicroMenuContainer, BagsBar = Thing("StatusTrackingBarManager"), Thing("MicroMenuContainer"), Thing("BagsBar")
MicroMenu = Thing("MicroMenu", MicroMenuContainer)
for _, name in ipairs({ "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot", "KeyRingButton" }) do _G[name] = Thing(name) end

local db, said = {}, {}
local addon = { GetDB = function() return db end, Print = function(m) said[#said + 1] = m end }
local ns = { addon = addon, L = function(s) return s end }
local function load()
    events, made.extrasEvents = nil, nil
    for _, file in ipairs({ "BarSkins", "BarExtras", "Bars" }) do assert(loadfile("ForeverLazy/" .. file .. ".lua"))("ForeverLazy", ns) end
end
load()
local function fire(e) events.scripts.OnEvent(events, e) end

local passed, failed = 0, 0
GetActionTexture = function(slot) return "icon" .. slot end
IsUsableAction = function(slot) return slot == 1, slot == 62 end
IsActionInRange = function() return true end
IsCurrentAction = function(slot) return slot == 1 end
local picked
PickupAction = function(slot) picked = slot end
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

test("bars use the game's own slots and bindings", function()
    assert(addon.BarsSlot(1, 1) == 1 and addon.BarsSlot(2, 1) == 61 and addon.BarsSlot(3, 12) == 60)
    assert(addon.BarsSlot(4, 1) == 25 and addon.BarsSlot(5, 1) == 37 and addon.BarsSlot(9, 3) == 15 and addon.BarsSlot(14, 12) == 132)
    assert(addon.BarsCommand(1) == "ACTIONBUTTON1" and addon.BarsCommand(61) == "MULTIACTIONBAR1BUTTON1")
    assert(addon.BarsCommand(49) == "MULTIACTIONBAR2BUTTON1" and addon.BarsCommand(36) == "MULTIACTIONBAR3BUTTON12")
    assert(addon.BarsCommand(13) == nil and addon.BarsCommand(145) == "MULTIACTIONBAR5BUTTON1")
    assert(addon.BarsShortKey("SHIFT-MOUSEWHEELUP") == "sWU" and addon.BarsShortKey("CTRL-BUTTON4") == "cM4")
end)

test("the box fits the buttons", function()
    local w, h, cols, rows = addon.BarsShape(12, 12, 2, 2, 45)
    assert(w == 12 * 45 + 11 * 2 + 4 and h == 49 and cols == 12 and rows == 1)
    w, h, cols, rows = addon.BarsShape(12, 5, 0, 0, 10)
    assert(w == 50 and h == 30 and rows == 3)
end)

test("off until switched on", function()
    fire("PLAYER_LOGIN")
    assert(not addon.BarsRunning() and not made.ForeverLazyBar1 and MainActionBar.parent == nil)
end)

test("stays out of the way of Dominos", function()
    db.bars, db.barsExperimental, loaded.Dominos = true, true, true
    fire("PLAYER_LOGIN")
    assert(not addon.BarsRunning() and said[#said]:find("Dominos"))
    loaded.Dominos = nil
end)

test("switched on: bars made, game's bar put away, paging and keys set", function()
    forms = 3
    fire("PLAYER_LOGIN")
    assert(addon.BarsRunning())
    assert(made.ForeverLazyBar1 and made.ForeverLazyBar2 and not made.ForeverLazyBar3, "the game's shown bars only")
    assert(MainActionBar.parent ~= nil and not MainActionBar.shown)
    assert(made.ForeverLazyBarButton1.attrs.action == 1 and made.ForeverLazyBarButton61.attrs.action == 61)
    assert(drivers[made.ForeverLazyBar1].page:find("%[bonusbar:1%]7"))
    assert(bound[made.ForeverLazyBarButton1Key]["1"] == "ForeverLazyBarButton1Key")
    assert(bound[made.ForeverLazyBarButton62Key]["SHIFT-MOUSEWHEELUP"])
    assert(made.ForeverLazyBarButton1.alpha == 1 and made.ForeverLazyBarButton2.alpha == 0, "empty slots are see-through")
    assert(not made.ForeverLazyBarpet and PetActionButton1.parent == nil, "the game's pet bar is left alone")
    assert(made.ForeverLazyStanceButton3)
end)

test("my buttons are the game's own, and the game draws them", function()
    local one = made.ForeverLazyBarButton1
    assert(one.attrs.type == "action" and one.attrs.useOnKeyDown == false)
    assert(one.template == "ActionBarButtonTemplate", "the game's own button, as Dominos uses")
    assert(one.scripts.OnUpdate == nil and one.scripts.PostClick == nil and one.scripts.OnReceiveDrag == nil, "nothing set on it")
    assert(one.lazyCooldown, "a cooldown swipe of mine")
end)

test("cooldowns are drawn from the game's duration objects", function()
    local one, given = made.ForeverLazyBarButton1, nil
    C_ActionBar = { GetActionCooldownDuration = function(slot) return "time for " .. slot end }
    one.lazyCooldown.SetCooldownFromDurationObject = function(_, d) given = d end
    fire("ACTIONBAR_UPDATE_COOLDOWN")
    assert(given == "time for 1", tostring(given))
    C_ActionBar = nil
end)

test("a dragged spell shows the empty slots", function()
    fire("ACTIONBAR_SHOWGRID")
    assert(made.ForeverLazyBarButton2.alpha == 1)
    fire("ACTIONBAR_HIDEGRID")
    assert(made.ForeverLazyBarButton2.alpha == 0)
end)

test("commands change a bar, and wait for combat to end", function()
    addon.BarsCommandLine("1 buttons 8")
    assert(not made.ForeverLazyBarButton9.shown and made.ForeverLazyBarButton8.shown)
    addon.BarsCommandLine("1 columns 4")
    assert(made.ForeverLazyBar1.rows == 2)
    inCombat = true
    addon.BarsCommandLine("1 size 150")
    assert(made.ForeverLazyBar1.scale == 1)
    inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(made.ForeverLazyBar1.scale == 1.5)
end)

test("keys set on Dominos buttons carry over", function()
    addon.BarsCommandLine("9 on")
    assert(bound[made.ForeverLazyBarButton15Key].Q)
    addon.BarsCommandLine("9 off")
    assert(bound[made.ForeverLazyBarButton15Key].Q and not made.ForeverLazyBar9.shown, "a hidden bar still answers its keys")
end)



test("every kind of key carries over", function()
    local plain = GetBindingKey
    local theirs = {
        ["ACTIONBUTTON1"] = { "1", "F1", "NUMPAD1" },
        ["CLICK DominosActionButton133:HOTKEY"] = { "ALT-1" },
        ["CLICK BT4Button2:Keybind"] = { "R" },
        ["CLICK BT4Button109:LeftButton"] = { "T" },
        ["SHAPESHIFTBUTTON1"] = { "F5" },
        ["CLICK BT4StanceButton2:LeftButton"] = { "F6" },
        ["CLICK BT4PetButton3:LeftButton"] = { "F7" },
    }
    GetBindingKey = function(c) if theirs[c] then return (table.unpack or unpack)(theirs[c]) end return nil end
    fire("UPDATE_BINDINGS")
    local one = bound[made.ForeverLazyBarButton1Key]
    assert(one["1"] and one.F1 and one.NUMPAD1, "all of a command's keys")
    assert(bound[made.ForeverLazyBarButton2Key].R)
    assert(bound[made.ForeverLazyBarButton145Key]["ALT-1"], "Dominos counts slot 145 as its button 133")
    assert(made.ForeverLazyBar13 and not made.ForeverLazyBar13.shown and bound[made.ForeverLazyBarButton109Key].T, "a key that arrives late")
    assert(bound[made.ForeverLazyStanceButton1].F5 == "ForeverLazyStanceButton1" and bound[made.ForeverLazyStanceButton2].F6)
    GetBindingKey = plain
    fire("UPDATE_BINDINGS")
end)

test("unlocking shows every bar, locking puts the off ones away", function()
    addon.BarsCommandLine("move")
    assert(addon.BarsMoving() and made.ForeverLazyBar14.shown and made.ForeverLazyBar1.cover.shown)
    assert(made.ForeverLazyBarsDone.shown)
    made.ForeverLazyBarsDoneButton.scripts.OnClick()
    assert(not addon.BarsMoving() and not made.ForeverLazyBarsDone.shown)
    addon.BarsMove(true)
    made.ForeverLazyBarsDone:Hide()                 -- Escape
    made.ForeverLazyBarsDone.scripts.OnHide()
    assert(not addon.BarsMoving())
    addon.BarsMove(true)
    fire("PLAYER_REGEN_DISABLED")
    assert(not made.ForeverLazyBarsDone.shown)
    assert(not addon.BarsMoving() and not made.ForeverLazyBar14.shown and not made.ForeverLazyBar1.cover.shown)
end)

test("every skin goes on and off", function()
    for _, s in ipairs(addon.BARSKINS) do
        addon.BarsCommandLine("skin " .. s.key)
        assert(addon.BarSkinName() == s.name)
        local ring = made.ForeverLazyBarButton1.lazyArt and made.ForeverLazyBarButton1.lazyArt.ring
        if s.key ~= "classic" then assert(ring.shown and ring.texture:find("bar_" .. s.key .. "_button"), s.key) end
    end
    addon.BarsCommandLine("skin classic")
    assert(db.barsSkin == nil and not made.ForeverLazyBarButton1.lazyArt.ring.shown and made.ForeverLazyBarButton1.normal.alpha == 1)
end)

test("a Dominos layout is copied", function()
    DominosDB = { profileKeys = { ["Tank Hanks"] = "Paladin" }, profiles = { Paladin = { frames = {
        [1] = { point = "BOTTOM", x = 0, y = 14, numButtons = 12, spacing = 2, padW = 2 },
        [2] = { hidden = true },
        [4] = { point = "BOTTOMRIGHT", x = -106, y = 48, numButtons = 5 },
        [9] = { point = "BOTTOM", y = 63 },
        pet = { point = "BOTTOM", y = 112, spacing = 6, anchor = { point = "BOTTOM", relFrame = 9, relPoint = "TOP" } },
        class = { point = "BOTTOMRIGHT", x = -122, y = 120 },
    } } } }
    addon.BarsCommandLine("copy")
    local layout = addon.BarsLayout()
    assert(layout.bars[1].on and not layout.bars[2].on and layout.bars[4].on and layout.bars[4].n == 5 and layout.bars[4].cols == 5)
    assert(layout.bars[9].on and layout.bars[9].y == 63 and not layout.bars[3].on)
    assert(layout.pet.anchor.to == 9 and layout.stance.x == -122)
end)

test("another addon's places are noted and used, but not over my own", function()
    UnitName = function() return "Sam Skinison" end
    DominosDB.profileKeys["Sam Skinison"] = "Paladin"
    loaded.Dominos = true
    fire("PLAYER_LEAVING_WORLD")
    assert(db.barsPickup["Sam Skinison-Forever"].from == "Dominos")
    loaded.Dominos, DominosDB = nil, nil
    assert(addon.BarsPickUp() == nil and db.barsPickup["Sam Skinison-Forever"], "kept after it is gone")
    assert(addon.BarsCopy() and addon.BarsLayout().bars[4].n == 5)
    addon.BarsSet(4, "n", 7)
    assert(addon.BarsLayout().mine and db.barsPickup["Sam Skinison-Forever"].layout.bars[4].n == 5)
    addon.BarsCopy()
    assert(addon.BarsLayout().bars[4].n == 5 and not addon.BarsLayout().mine)
    UnitName = function() return "Tank Hanks" end
end)

test("a bar is measured from the screen", function()
    local function button(name, x, y)
        _G[name] = { IsVisible = function() return true end, GetCenter = function() return x, y end,
            GetEffectiveScale = function() return 1 end, GetWidth = function() return 36 end }
    end
    UIParent.GetEffectiveScale = function() return 1 end
    for i = 0, 5 do button("Probe" .. (i + 1), 100 + (i % 3) * 40, 200 - math.floor(i / 3) * 40) end
    local m = addon.BarsMeasure({ "Probe1", "Probe2", "Probe3", "Probe4", "Probe5", "Probe6" }, 45)
    assert(m.n == 6 and m.cols == 3 and m.scale == 0.8 and m.spacing == 5)
    assert(math.abs(m.x - (82 / 0.8 - 2)) < 0.01 and math.abs(m.y - (218 / 0.8 + 2)) < 0.01)
    assert(addon.BarsMeasure({ "Nothing1" }, 45) == nil)
end)

test("experience, bags and menu come along, and move like the rest", function()
    assert(made.ForeverLazyBarxp and made.ForeverLazyBarbags and made.ForeverLazyBarmenu)
    assert(MicroMenu.parent == made.ForeverLazyBarmenu and MainMenuBarBackpackButton.parent == made.ForeverLazyBarbags)
    assert(BagsBar.parent == addon.BarsHidden and not StatusTrackingBarManager.shown)
    assert(made.ForeverLazyBarbags.w == 4 * 45 + 3 * 2 + 4, "four bag buttons in a row")
    assert(addon.XPText(24, 5800, 10000, 1200) == "Level 24  -  5,800 / 10,000  (58%)  -  rested 12%")
    addon.BarsSet("xp", "width", 5000)
    assert(made.ForeverLazyBarxp.w == 1600)
    addon.BarsSet("menu", "on", false)
    assert(not made.ForeverLazyBarmenu.shown)
    addon.BarsSet("menu", "on", true)
    for _, s in ipairs(addon.XPSKINS) do
        db.xpSkin = s.key
        addon.BarsRefresh()
        for _, part in ipairs({ "fill", "mid", "cap", "spark" }) do
            local art = io.open("ForeverLazy/media/xp_" .. s.key .. "_" .. part .. ".tga", "rb")
            assert(art, s.key .. " " .. part)
            art:close()
        end
    end
    db.xpSkin = nil
    local l = addon.BarsFromDominos({ exp = { width = 1024, height = 14 }, bags = { hidden = true }, menu = { point = "TOPRIGHT" } })
    assert(l.xp.on and l.xp.width == 1024 and l.xp.height == 14 and l.xp.y == 0)
    assert(not l.bags.on and l.bags.y == 40 and l.menu.point == "TOPRIGHT" and l.menu.y == 0)
end)

test("turned on with nothing noted, it says why the places are not mine", function()
    C_AddOns.GetAddOnInfo = function() return "Dominos", "Dominos", nil, false, "DISABLED" end
    local keep = { db.barsPickup, db.bars }
    db.barsPickup, db.bars, said = nil, true, {}
    load()
    fire("PLAYER_LOGIN")
    db.barsPickup = keep[1]
    C_AddOns.GetAddOnInfo = nil
    assert(addon.BarsRunning())
    local told = false
    for _, m in ipairs(said) do told = told or m:find("usual places") ~= nil end
    assert(told)
end)

test("a dropped bar snaps to its neighbours, unless that is off", function()
    local other = { l = 100, r = 600, b = 40, t = 89 }
    local dx, dy = addon.BarsSnapOffset({ l = 108, r = 608, b = 95, t = 144 }, { other }, 14)
    assert(dx == -8 and dy == -6, "stacked on top and lined up")
    dx, dy = addon.BarsSnapOffset({ l = 607, r = 700, b = 45, t = 94 }, { other }, 14)
    assert(dx == -7 and dy == -5, "side by side")
    dx, dy = addon.BarsSnapOffset({ l = 900, r = 950, b = 500, t = 550 }, { other }, 14)
    assert(dx == 0 and dy == 0, "far away is left alone")

    local function place(f, l, b)
        f.GetLeft = function() return l end
        f.GetBottom = function() return b end
        f.GetEffectiveScale = function() return 1 end
    end
    UIParent.GetEffectiveScale = function() return 1 end
    addon.BarsSet(1, "on", true)
    addon.BarsSet(2, "on", true)
    local one, two = made.ForeverLazyBar1, made.ForeverLazyBar2
    place(one, 100, 40)
    place(two, 105, 40 + one.h + 7)
    two.StartMoving, two.StopMovingOrSizing = function() end, function() end
    addon.BarsMove(true)
    two.point = { "CENTER", UIParent, "CENTER", 1, 2 }
    two.cover.scripts.OnDragStop()
    local c = addon.BarsConfig(2)
    local s = two.scale or 1
    assert(c.point == "BOTTOMLEFT" and math.abs(c.x * s - 100) < 0.01, "lined up")
    db.barsSnap = false
    two.point = { "CENTER", UIParent, "CENTER", 1, 2 }
    two.cover.scripts.OnDragStop()
    assert(addon.BarsConfig(2).point == "CENTER" and addon.BarsConfig(2).x == 1)
    db.barsSnap = nil
    addon.BarsMove(false)
end)

test("each character keeps its own layout", function()
    UnitName = function() return "Jim Mie" end
    assert(addon.BarsLayout().bars[4].n == 12)
    UnitName = function() return "Tank Hanks" end
    assert(addon.BarsLayout().bars[4].n == 5)
end)

test("experimental: it is switched off once, and turning it on asks first", function()
    local db = addon.GetDB()
    local shown
    StaticPopup_Show = function(which) shown = which end
    db.bars, db.barsExperimental = true, nil
    fire("PLAYER_LOGIN")
    assert(db.bars == nil and db.barsExperimental, "switched off once")
    addon.BarsCommandLine("on")
    assert(shown == "FOREVERLAZY_BARS_EXPERIMENTAL" and db.bars == nil, "asks before turning on")
    StaticPopupDialogs[shown].OnAccept()
    assert(db.bars == true, "on after yes")
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
