-- The map's show/hide button and the dialog icons (no game needed): lua tests/mapmarks.lua
unpack = unpack or table.unpack
local made = {}
local function Frame(kind)
    local f = { scripts = {}, hooks = {}, kind = kind, shown = true }
    f.SetScript = function(self, w, fn) self.scripts[w] = fn end
    f.HookScript = function(self, w, fn) self.hooks[w] = self.hooks[w] or {}; table.insert(self.hooks[w], fn) end
    f.SetText = function(self, t) self.text = t end
    f.IsShown = function(self) return self.shown end
    f.CreateTexture = function() return Frame() end
    f.CreateLine = function() return Frame() end
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") and k ~= "ScrollContainer" and k ~= "OnMapChanged" and k ~= "GreetingPanel" and k ~= "ScrollBox" then return function() end end end })
    made[#made + 1] = f
    return f
end
CreateFrame = Frame
UIParent, GameTooltip = Frame(), Frame()
local cleared = 0
LibStub = function() return { RemoveAllWorldMapIcons = function() cleared = cleared + 1 end, RemoveAllMinimapIcons = function() end } end
WorldMapFrame = Frame()
local db = {}
local refreshed = 0
local addon = { GetDB = function() return db end, Print = function() end, MapServicesRefresh = function() refreshed = refreshed + 1 end }
local flags = { [1] = { specialFlags = 1 }, [2] = {}, [3] = { zoneOrSort = -22 } }
local ns = { L = function(s) return s end, addon = addon, api = {}, dataset = {}, data = { Field = function(_, id, f) return flags[id] and flags[id][f] end } }
assert(loadfile("ForeverLazy/QuestMap.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

test("the button appears when the map opens, once, and reads Hide marks", function()
    for _, fn in ipairs(WorldMapFrame.hooks.OnShow) do pcall(fn) end
    local b = addon.MapMarkButton
    assert(b and b.text == "Hide marks", b and b.text)
    for _, fn in ipairs(WorldMapFrame.hooks.OnShow) do pcall(fn) end
    assert(addon.MapMarkButton == b)
end)
test("pressing it hides everything without touching the settings, pressing again shows it", function()
    local b = addon.MapMarkButton
    db.questMapAreas = false
    cleared, refreshed = 0, 0
    b.scripts.OnClick(b)
    assert(db.mapMarksHidden == true and b.text == "Show marks" and cleared > 0 and refreshed == 1)
    assert(db.questMapAreas == false and db.questMap == nil)
    b.scripts.OnClick(b)
    assert(db.mapMarksHidden == nil and b.text == "Hide marks" and db.questMapAreas == false and addon.MapMarksShown())
end)
test("/lazy questmap marks does the same", function()
    addon:HandleExtraCommand("questmap", "marks"); assert(db.mapMarksHidden == true)
    addon:HandleExtraCommand("questmap", "marks"); assert(db.mapMarksHidden == nil)
end)

local function Icon()
    local i = { texture = "game", colour = { 1, 1, 1 }, grey = false }
    i.SetTexture = function(self, t) self.texture = t end
    i.SetDesaturated = function(self, v) self.grey = v end
    i.SetVertexColor = function(self, r, g, b) self.colour = { r, g, b } end
    return i
end
local buttons = {}
local function Entry(id, available)
    local b = { Icon = Icon() }
    b.GetElementData = function() return { info = { questID = id }, availableQuestButton = available or nil, activeQuestButton = (not available) or nil } end
    buttons[#buttons + 1] = b
    return b
end
GossipFrame = Frame()
GossipFrame.GreetingPanel = { ScrollBox = { ForEachFrame = function(_, fn) for _, b in ipairs(buttons) do fn(b) end end } }
local done = {}
C_QuestLog = { IsComplete = function(id) return done[id] == true end }
local again, plain, event = Entry(1, true), Entry(2, true), Entry(3, false)

test("dialog icons are left alone until ticked", function()
    addon.QuestDialogPaint()
    assert(again.Icon.texture == "game" and again.Icon.grey == false)
end)
test("ticked: a repeatable quest is blue, an ordinary one is the game's, an unfinished one is the game's", function()
    db.dialogIcons = true
    addon.QuestDialogPaint()
    assert(again.Icon.grey == true and again.Icon.colour[3] == 1 and again.Icon.colour[1] < 0.5)
    assert(plain.Icon.texture == "game" and plain.Icon.grey == false)
    assert(event.Icon.texture == "game", "a quest still in progress was changed")
    done[3] = true; addon.QuestDialogPaint()
    assert(event.Icon.texture:find("ActiveQuestIcon", 1, true) and event.Icon.grey == true)
end)
test("a button reused for another quest loses the colour", function()
    again.GetElementData = plain.GetElementData
    addon.QuestDialogPaint()
    assert(again.Icon.grey == false and again.Icon.colour[1] == 1)
end)
test("when Questie colours these itself, and when unticked, the colours come off", function()
    QuestieLoader, Questie = {}, { db = { profile = { enableQuestFrameIcons = true } } }
    addon.QuestDialogPaint()
    assert(event.Icon.grey == false)
    QuestieLoader, Questie = nil, nil
    addon.QuestDialogPaint(); assert(event.Icon.grey == true)
    db.dialogIcons = nil; addon.QuestDialogPaint(); assert(event.Icon.grey == false)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
