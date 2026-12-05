-- LazyPanel (no game needed): lua tests/lazypanel.lua
local function Thing(name)
    local t = { shown = true, scripts = {}, name = name, w = 1600 }
    local methods = {
        CreateTexture = function() return Thing() end, CreateFontString = function() return Thing() end,
        SetScript = function(self, a, v) self.scripts[a] = v end,
        SetPoint = function(self, ...) self.point = { ... } end,
        SetText = function(self, v) self.text = v end,
        GetStringWidth = function(self) return 6 * #(self.text or "") end,
        SetTexture = function(self, v) self.texture = v end,
        SetSize = function(self, w, h) self.w, self.h = w, h end,
        SetWidth = function(self, w) self.w = w end,
        GetWidth = function(self) return self.w end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end, IsShown = function(self) return self.shown end,
    }
    return setmetatable(t, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) ~= "string" then return nil end
        for _, verb in ipairs({ "^Set%u", "^Clear", "^Register", "^Enable" }) do if k:find(verb) then return function() end end end
        return nil
    end })
end
local made, frames = {}, {}
CreateFrame = function(_, name)
    local f = Thing(name)
    frames[#frames + 1] = f
    if name then made[name] = f end
    return f
end
UIParent, UISpecialFrames = Thing("UIParent"), {}
local loaded = {}
C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] end }
local money = 1234567
GetMoney = function() return money end
UnitName = function() return "Tank Hanks" end
GetRealmName = function() return "Forever" end
UnitXP = function() return 500 end
UnitXPMax = function() return 1000 end
UnitLevel = function() return 24 end
GetInventoryItemDurability = function(slot) if slot == 5 then return 10, 100 elseif slot == 16 then return 90, 100 end end
GetContainerNumFreeSlots = function(bag) return bag == 0 and 5 or 2, bag == 4 and 1 or 0 end
GetContainerNumSlots = function() return 16 end
GetTime = function() return 100 end
GetMinimapZoneText = function() return "Goldshire" end

local clicked = {}
local objects = { Zed = { type = "data source", text = "42 things", OnClick = function() clicked.Zed = true end }, Opener = { type = "launcher", icon = "x" } }
local callbacks = {}
local LDB = { DataObjectIterator = function() return pairs(objects) end,
    RegisterCallback = function(_, event, fn) callbacks[event] = fn end }
LibStub = function() return LDB end

local db, root, said = {}, {}, {}
local addon = { GetDB = function() return db end, GetRoot = function() return root end, Print = function(m) said[#said + 1] = m end }
local ns = { addon = addon, L = function(s) return s end }
assert(loadfile("ForeverLazy/BarSkins.lua"))("ForeverLazy", ns)
assert(loadfile("ForeverLazy/LazyPanel.lua"))("ForeverLazy", ns)
local events = frames[1]

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function Words(pattern)
    for _, f in ipairs(frames) do
        local text = rawget(f, "text")
        if type(text) == "table" and type(text.text) == "string" and text.text:find(pattern) and f.shown then return text.text, f end
    end
end
local function Has(list, id) for _, v in ipairs(list) do if v == id then return true end end return false end

test("money reads as gold, silver and copper", function()
    assert(addon.PanelMoney(1234567):find("123g") and addon.PanelMoney(1234567):find("45s") and addon.PanelMoney(1234567):find("67c"))
    assert(not addon.PanelMoney(99):find("g|r") and addon.PanelMoney(-150):find("1s"))
end)

test("off until switched on, and out of the way of Titan", function()
    events.scripts.OnEvent(events, "PLAYER_LOGIN")
    assert(not addon.PanelRunning() and not made.ForeverLazyPanel)
    db.panel, loaded.Titan = true, true
    addon.PanelStart()
    assert(not addon.PanelRunning() and said[#said]:find("Titan"))
    loaded.Titan = nil
end)

test("on: my numbers and other addons' feeds", function()
    addon.PanelStart()
    assert(addon.PanelRunning() and made.ForeverLazyPanel)
    assert(Words("Goldshire") and Words("123g") and Words("10%%") and Words("11/64"), "the soul bag does not count")
    assert(Words("42 things") and root.panelGold["Tank Hanks-Forever"] == money)
    assert(Has(addon.PanelSide("L"), "feed:Zed") and not Has(addon.PanelSide("L"), "feed:Opener"), "launchers are off")
    db.panelLaunchers = true
    addon.PanelRefresh()
    assert(Has(addon.PanelSide("L"), "feed:Opener"))
end)

test("clicks reach the feed, shift+right-click hides", function()
    local _, widget = Words("42 things")
    widget.scripts.OnClick(widget, "LeftButton")
    assert(clicked.Zed)
    IsShiftKeyDown = function() return true end
    widget.scripts.OnClick(widget, "RightButton")
    assert(not Has(addon.PanelSide("L"), "feed:Zed") and not widget.shown)
    addon.PanelToggle("feed:Zed")
    assert(Has(addon.PanelSide("L"), "feed:Zed"))
end)

test("sides and order change", function()
    assert(addon.PanelSide("L")[1] == "where")
    addon.PanelShift("where", 1)
    assert(addon.PanelSide("L")[2] == "where")
    addon.PanelNextSide("where")
    assert(Has(addon.PanelSide("C"), "where") and not Has(addon.PanelSide("L"), "where"))
    addon.PanelNextSide("where")
    assert(Has(addon.PanelSide("R"), "where"))
end)

test("feeds made later turn up, and changes are written", function()
    local late = { type = "data source", text = "early" }
    callbacks.LibDataBroker_DataObjectCreated("LibDataBroker_DataObjectCreated", "Late", late)
    assert(Words("early"))
    late.text = "changed"
    callbacks.LibDataBroker_AttributeChanged("LibDataBroker_AttributeChanged", "Late")
    assert(Words("changed"))
end)

test("the chooser, skins and bottom of the screen", function()
    addon:HandleExtraCommand("infobar", "choose")
    assert(made.ForeverLazyPanelChooser.shown)
    for _, s in ipairs(addon.BARSKINS) do addon:HandleExtraCommand("infobar", "skin " .. s.key) end
    addon:HandleExtraCommand("infobar", "bottom")
    assert(db.panelBottom and made.ForeverLazyPanel.point[1] == "BOTTOMRIGHT")
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
