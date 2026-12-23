-- BoxerUI info bar (no game needed): lua tests/boxerui_info.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local function Frame(name)
    local f = { name = name, events = {}, shown = true, over = false, w = 100 }
    return setmetatable(f, { __index = function(t, k)
        return function(self, ...)
            if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
            if k == "RegisterEvent" then self.events[(...)] = true end
            if k == "UnregisterAllEvents" then self.events = {} end
            if k == "Show" then self.shown = true end
            if k == "Hide" then self.shown = false end
            if k == "SetShown" then self.shown = (...) and true or false end
            if k == "IsShown" then return self.shown end
            if k == "SetText" then self.text = (...) end
            if k == "SetWidth" then self.w = (...) end
            if k == "GetWidth" then return self.w end
            if k == "GetStringWidth" then return 50 end
            if k == "IsMouseOver" then return self.over end
            if k == "GetFrameLevel" then return 1 end
            if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
            return self
        end
    end })
end
local created = {}
CreateFrame = function(kind, name) local f = Frame(name); f.kind = kind; created[#created + 1] = f; return f end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_AddOns = { IsAddOnLoaded = function() return false end }
date = os.date
local gold = 123456
GetMoney = function() return gold end
GetFramerate = function() return 59.6 end
GetNetStats = function() return 0, 0, 42, 40 end
UnitXP, UnitXPMax, UnitLevel, GetMaxPlayerLevel = function() return 50 end, function() return 200 end, function() return 12 end, function() return 60 end
HasNewMail = function() return false end
IsInGuild = function() return true end
GetNumGuildMembers = function() return 30, 7, 9 end
C_FriendList = { GetNumOnlineFriends = function() return 3 end }
NUM_BAG_SLOTS = 4
C_Container = { GetContainerNumFreeSlots = function() return 5 end, GetContainerNumSlots = function() return 16 end }
GetInventoryItemDurability = function(slot) if slot == 1 then return 40, 100 elseif slot == 2 then return 90, 100 end end
GetSubZoneText, GetZoneText = function() return "" end, function() return "Stormwind City" end

local ns = {}
for _, f in ipairs({ "Core", "Panels", "Bars", "Nameplates", "InfoBar", "Backup", "Profiles", "KeyBind", "Window" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
local B = ns.B
for _, f in ipairs(created) do if f.onOnEvent and f.events.PLAYER_LOGIN then f.onOnEvent(f, "PLAYER_LOGIN") end end

test("off to start with: no band is built", function()
    assert(not B.InfoOn())
    for _, f in ipairs(created) do assert(f.name ~= "BoxerUIInfoBar") end
end)

test("the elements read what the game says", function()
    local E = B.INFO
    assert(E.gold.text() == B.Money(123456) and E.gold.text():find("12"))
    assert(E.fps.text() == "60 fps  42 ms")
    assert(E.bags.text():find("25") and E.bags.text():find("/80"))
    assert(E.durability.text():find("40%%"), "the lowest piece counts")
    assert(E.xp.text() == "XP 25%")
    assert(E.location.text() == "Stormwind City")
    assert(E.friends.text() == "Friends 3" and E.guild.text() == "Guild 7")
    assert(E.mail.text():find("No mail"))
    assert(#E.clock.text() == 5)
end)

test("at the top level a hidden or missing value does not break an element", function()
    local secret = {}
    issecretvalue = function(v) return v == secret end
    GetMoney = function() return secret end
    assert(B.INFO.gold.text())          -- no error
    UnitXP = function() return secret end
    assert(B.INFO.xp.text() == "XP -")
    issecretvalue = nil
    GetMoney = function() return gold end
    UnitXP = function() return 50 end
end)

test("turning it on builds a band that starts empty, in the middle at the top", function()
    B.SetInfoBar(true)
    local band
    for _, f in ipairs(created) do if f.name == "BoxerUIInfoBar" then band = f end end
    assert(band and band.shown and B.InfoOn())
    assert(band.empty.shown, "an empty bar says how to fill it")
end)

test("ticking an element in the menu puts it on the bar, and it is remembered", function()
    assert(B.InfoToggleItem("clock") == true)
    assert(B.InfoToggleItem("gold") == true)
    local items = B.InfoDB().items
    assert(#items == 2 and items[1] == "clock" and items[2] == "gold")
    local band
    for _, f in ipairs(created) do if f.name == "BoxerUIInfoBar" then band = f end end
    assert(not band.empty.shown)
    assert(band.w >= 160)
    assert(B.InfoToggleItem("clock") == false and #B.InfoDB().items == 1)
end)

test("only the events of the chosen elements are listened for", function()
    local listener
    for _, f in ipairs(created) do if f.onOnEvent and f.kind == "Frame" and f.events.PLAYER_MONEY then listener = f end end
    assert(listener, "gold listens for money")
    assert(not listener.events.BAG_UPDATE_DELAYED and not listener.events.FRIENDLIST_UPDATE)
end)

test("a change redraws the bar", function()
    gold = 999999
    local btn
    for _, f in ipairs(created) do if f.kind == "Button" and rawget(f, "element") and rawget(f, "element").key == "gold" and f.shown then btn = f end end
    assert(btn)
    B.InfoDraw()
    assert(btn.text.text:find("99"))
end)

test("unpinned: the band folds to a handle, and the mouse on the handle opens it", function()
    B.InfoDB().pinned = false
    local band, handle
    for _, f in ipairs(created) do if f.name == "BoxerUIInfoBar" then band = f end; if f.name == "BoxerUIInfoHandle" then handle = f end end
    handle.onOnEnter(handle)
    assert(band.shown and not handle.shown)
    -- the mouse is away: after a moment it folds up again
    band.over = false
    local ticker
    for _, f in ipairs(created) do if rawget(f, "onOnUpdate") then ticker = f end end
    ticker.onOnUpdate(ticker, 0.4); assert(band.shown)
    ticker.onOnUpdate(ticker, 0.4); assert(not band.shown and handle.shown)
end)

test("it stays open while the mouse is on it", function()
    local band, handle, ticker
    for _, f in ipairs(created) do if f.name == "BoxerUIInfoBar" then band = f end; if f.name == "BoxerUIInfoHandle" then handle = f end; if rawget(f, "onOnUpdate") then ticker = f end end
    handle.onOnEnter(handle)
    band.over = true
    for _ = 1, 10 do ticker.onOnUpdate(ticker, 0.5) end
    assert(band.shown)
    band.over = false
    B.InfoDB().pinned = true
    for _ = 1, 10 do ticker.onOnUpdate(ticker, 0.5) end
    assert(band.shown, "pinned stays open")
end)

test("another addon can add an element, and its key cannot clash with ours", function()
    local ok = BoxerUI_API.RegisterInfoElement({ key = "clock", label = "Mine", text = function() return "hello" end })
    assert(ok and B.INFO["api:clock"] and B.INFO["api:clock"].text() == "hello")
    assert(B.INFO.clock.label == "Clock")
    assert(BoxerUI_API.RegisterInfoElement({ key = "bad" }) == false)
end)

test("the menu opens on right-click and lists every element", function()
    B.InfoMenu()
    local menu
    for _, f in ipairs(created) do if f.name == "BoxerUIInfoMenu" then menu = f end end
    assert(menu and menu.shown)
    B.InfoMenu()
    assert(not menu.shown)
end)

test("our addons and other addons' feeds can go on the bar, and a left click reaches them", function()
    local clicked
    local feed = { type = "data source", text = "12 kills", label = "Counter", OnClick = function(_, button) clicked = button end }
    LibStub = function() return { DataObjectIterator = function() return pairs({ Counter = feed }) end } end
    local opened
    B.embedded.deepster = true
    local run = B.Open
    B.Open = function(m) opened = m.key end
    B.InfoGather()
    assert(B.INFO["ldb:Counter"].text() == "12 kills" and B.INFO["ldb:Counter"].addon)
    B.INFO["ldb:Counter"].click("LeftButton")
    assert(clicked == "LeftButton")
    assert(B.INFO["addon:deepster"].text():find("Deepster"))
    B.INFO["addon:deepster"].click()
    assert(opened == "deepster")
    assert(not B.INFO["addon:bragbook"], "one that is not loaded is not offered")
    B.Open, B.embedded.deepster, LibStub = run, nil, nil
end)
test("even a pinned bar tucks away when left alone, unless that is switched off", function()
    local band, handle, ticker
    for _, f in ipairs(created) do if f.name == "BoxerUIInfoBar" then band = f end; if f.name == "BoxerUIInfoHandle" then handle = f end; if rawget(f, "onOnUpdate") then ticker = f end end
    B.InfoDB().pinned, band.over = true, false
    handle.onOnEnter(handle)
    band.over = true; ticker.onOnUpdate(ticker, 0.1); band.over = false
    for _ = 1, 70 do ticker.onOnUpdate(ticker, 0.5) end
    assert(band.shown and B.InfoSlide() == 1, "still there at thirty five seconds")
    for _ = 1, 9 do ticker.onOnUpdate(ticker, 0.5) end
    ticker.onOnUpdate(ticker, 0.5)
    ticker.onOnUpdate(ticker, 0.1)
    for _ = 1, 4 do ticker.onOnUpdate(ticker, 0.05) end
    assert(not band.shown and handle.shown and B.InfoSlide() == 0)
    handle.onOnEnter(handle)
    ticker.onOnUpdate(ticker, 0.1)
    assert(band.shown and B.InfoSlide() > 0 and B.InfoSlide() < 1, "it slides back down")
    for _ = 1, 100 do ticker.onOnUpdate(ticker, 0.5) end
    assert(not band.shown)
    B.InfoDB().tuck = false
    handle.onOnEnter(handle)
    for _ = 1, 400 do ticker.onOnUpdate(ticker, 0.5) end
    assert(band.shown)
    B.InfoDB().tuck = nil
end)
test("off again: nothing is shown", function()
    B.SetInfoBar(false)
    local band
    for _, f in ipairs(created) do if f.name == "BoxerUIInfoBar" then band = f end end
    assert(not B.InfoOn())
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
