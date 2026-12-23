-- BoxerUI action bars (no game needed): lua tests/boxerui_bars.lua
-- The button library is a stand-in here: what is checked is what OUR code asks of the game, and when.
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local events, calls = {}, {}
local function Frame(name)
    local f = { name = name, attrs = {}, events = {}, shown = true, parent = false, unregistered = false, kind = false, template = false }
    return setmetatable(f, { __index = function(t, k)
        return function(self, ...)
            calls[#calls + 1] = (rawget(self, "name") or "?") .. ":" .. k
            if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
            if k == "RegisterEvent" then self.events[(...)] = true end
            if k == "UnregisterEvent" then self.events[(...)] = nil end
            if k == "UnregisterAllEvents" then self.events = {}; self.unregistered = true end
            if k == "SetParent" then self.parent = (...) end
            if k == "Show" then self.shown = true end
            if k == "Hide" then self.shown = false end
            if k == "SetShown" then self.shown = (...) and true or false end
            if k == "IsShown" then return self.shown end
            if k == "SetAttribute" then local a, v = ...; self.attrs[a] = v end
            if k == "GetAttribute" then return self.attrs[(...)] end
            if k == "GetFrameLevel" then return 1 end
            if k == "IsForbidden" then return false end
            if k == "GetName" then return self.name end
            if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
            return self
        end
    end })
end

local inCombat = false
local created = {}
CreateFrame = function(kind, name, parent, template)
    local f = Frame(name); f.kind, f.template, f.parent = kind, template, parent
    created[#created + 1] = f
    return f
end
UIParent, UISpecialFrames, SlashCmdList = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
InCombatLockdown = function() return inCombat end
C_AddOns = { IsAddOnLoaded = function() return false end }

-- the game's own bars, as stand-ins
local gameBars = {}
for _, n in ipairs({ "MainMenuBar", "MultiBarBottomLeft", "MultiBarRight", "StanceBar", "PetActionBar", "OverrideActionBar" }) do
    gameBars[n] = Frame(n); _G[n] = gameBars[n]
end

-- the button library stand-in
local buttons = {}
local lab = { CreateButton = function(_, id, name, header, config)
    local b = Frame(name); b.id, b.header, b.config, b.states = id, header, config, {}; b.icon, b.Icon, b.NormalTexture, b.SlotBackground = false, false, false, false
    b.SetState = function(self, state, kind, action) self.states[state] = { kind, action } end
    buttons[#buttons + 1] = b
    return b
end }
LibStub = function(name, silent) if name == "LibActionButton-1.0-ElvUI" then return lab end end
local drivers, overrides = {}, {}
RegisterStateDriver = function(frame, state, cond) drivers[#drivers + 1] = { frame, state, cond } end
GetBindingKey = function(cmd) if cmd == "ACTIONBUTTON1" then return "1", "NUMPAD1" end end
SetOverrideBindingClick = function(owner, _, key, button) overrides[#overrides + 1] = { key, button } end
ClearOverrideBindings = function() end

local ns = {}
for _, f in ipairs({ "Core", "Panels", "Bars" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
local B = ns.B
local function Login() for _, f in ipairs(created) do if f.onOnEvent and f.events.PLAYER_LOGIN then f.onOnEvent(f, "PLAYER_LOGIN") end end end

test("bars are on by default, and when switched off nothing is built and the game's bars are left alone", function()
    assert(B.BarsOn(), "on by default")
    B.SetBars(false)
    Login()
    assert(#buttons == 0 and not gameBars.MainMenuBar.unregistered and not gameBars.MainMenuBar.parent)
    assert(not B.BarsOn())
end)

test("turning them on is remembered, and starts nothing until the next login", function()
    B.SetBars(true)
    assert(B.BarsOn() and #buttons == 0)
end)

test("on login the game's action bars are parked, and only those", function()
    assert(B.StartBars())  -- the next login
    for _, n in ipairs({ "MainMenuBar", "MultiBarBottomLeft", "MultiBarRight" }) do
        assert(gameBars[n].parent and gameBars[n].parent.name == "BoxerUIHidden", n)
        assert(gameBars[n].unregistered, n)
    end
    for _, n in ipairs({ "StanceBar", "PetActionBar", "OverrideActionBar" }) do
        assert(not gameBars[n].parent and not gameBars[n].unregistered, n .. " must be left alone")
    end
end)

test("eight bars of twelve buttons are made by the library, each on a secure header", function()
    assert(#buttons == 96)
    for _, b in ipairs(buttons) do
        assert(b.header.template == "SecureHandlerStateTemplate, SecureHandlerMouseWheelTemplate")
        assert(b.header.name:match("^BoxerUIBar%d$"))
        assert(b.attrs["*unit2"] == "player" and b.attrs.unit == nil, "right click is on yourself, left click as ever")
    end
end)

test("bar 1 pages like the game's own: ten pages, page p button i is slot (p-1)*12+i", function()
    local b = buttons[5]                      -- bar 1, button 5
    for p = 1, 10 do assert(b.states[p][1] == "action" and b.states[p][2] == (p - 1) * 12 + 5) end
    assert(#drivers == 1 and drivers[1][2] == "page" and drivers[1][3]:find("bonusbar:1"))
    assert(drivers[1][1].attrs["_onstate-page"]:find("ChildUpdate"))
end)

test("every bar starts on the page that holds its own slots (bar 2: slots 61-72 = page 6, bar 3: 49-60 = page 5, bar 4: 3, bar 5: 4) and the wheel turns pages", function()
    local want = { [2] = 6, [3] = 5, [4] = 3, [5] = 4 }
    for bar = 2, 5 do
        local b = buttons[(bar - 1) * 12 + 3]
        assert(b.header.attrs["nativepage"] == want[bar], bar)
        local page = want[bar]
        assert(b.states[page][2] == (page - 1) * 12 + 3, bar)       -- its own slots are on that page
        assert(b.header.attrs["_onmousewheel"]:find("manualpage"), "the wheel turns the pages")
    end
end)

test("a page saved by an older version is dropped: bar 2 logs in on its own page (6), not on the empty page 2", function()
    local ran, bound = {}, #overrides
    SecureHandlerExecute = function(frame, body) ran[frame.name] = body end
    B.BarDB(2).page = 2
    B.UpdateBars()
    assert(B.BarDB(2).page == nil)
    assert(ran.BoxerUIBar2:find('"state", 6)', 1, true), ran.BoxerUIBar2)
    buttons[13].header.attrs.manualpage = 4   -- turned by the wheel since login: kept through a zone change
    B.UpdateBars()
    assert(ran.BoxerUIBar2:find('"state", 4)', 1, true) and B.BarDB(2).page == nil)
    buttons[13].header.attrs.manualpage = nil
    SecureHandlerExecute = nil
    for i = #overrides, bound + 1, -1 do overrides[i] = nil end
end)

test("key bindings follow the game's: both keys of a command go to the bar's button", function()
    assert(#overrides == 2 and overrides[1][1] == "1" and overrides[2][1] == "NUMPAD1")
    assert(overrides[1][2] == "BoxerUIBar1Button1")
end)

test("nothing of ours calls a function on the game's own bars after they are parked", function()
    for _, c in ipairs(calls) do
        assert(not c:find("^MainMenuBar:Show") and not c:find("^MultiBarBottomLeft:Show"), c)
    end
end)

test("in combat a change waits, and happens when the fight is over", function()
    local ran = 0
    inCombat = true
    assert(B.Safe(function() ran = ran + 1 end) == false and ran == 0)
    B.UpdateBars()
    local watcherFrame
    for _, f in ipairs(created) do if f.events.PLAYER_REGEN_ENABLED then watcherFrame = f end end
    assert(watcherFrame, "waiting for the end of combat")
    inCombat = false
    watcherFrame.onOnEvent(watcherFrame, "PLAYER_REGEN_ENABLED")
    assert(ran == 1)
    assert(not watcherFrame.events.PLAYER_REGEN_ENABLED)
end)

test("the bar is not moved or shown in combat", function()
    inCombat = true
    local before = #calls
    B.BarsLayout(true)
    for i = before + 1, #calls do assert(not calls[i]:find("^BoxerUIBar%d:SetShown"), calls[i]) end
    inCombat = false
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
