-- New, Open me, Soul Shards, my own categories and folding headings (no game needed): lua tests/bagcats.lua
local made, held = {}, nil
local function Thing()
    local t = { scripts = {}, shown = true }
    setmetatable(t, { __index = function(_, k)
        for _, verb in ipairs({ "Set", "Register", "Enable", "Clear", "Start", "Stop", "Hook", "Add" }) do
            if type(k) == "string" and k:sub(1, #verb) == verb then return function() end end
        end
    end })
    t.SetScript = function(self, n, fn) self.scripts[n] = fn end
    t.HookScript = function() end
    t.Show = function(self) self.shown = true end
    t.Hide = function(self) self.shown = false end
    t.IsShown = function(self) return self.shown end
    t.SetShown = function(self, v) self.shown = v and true or false end
    t.SetText = function(self, s) self.value = s end
    t.GetText = function(self) return self.value or "" end
    t.GetStringWidth = function() return 40 end
    t.GetWidth = function() return 400 end
    t.GetHeight = function() return 400 end
    t.GetScale = function() return 1 end
    t.GetVerticalScroll = function() return 0 end
    t.CreateFontString = function() local f = Thing(); made[#made + 1] = f; return f end
    t.CreateTexture = function() return Thing() end
    t.GetName = function() return nil end
    return t
end
CreateFrame = function() local f = Thing(); made[#made + 1] = f; return f end
UIParent = Thing()
GameTooltip = Thing()
UISpecialFrames = {}
C_Timer = { After = function(_, fn) fn() end }
InCombatLockdown = function() return false end
GetTime = function() return 100 end
UnitName = function() return "Tank" end
GetMoney = function() return 0 end
GetCursorInfo = function() if held then return "item", held end end
ClearCursor = function() held = nil end

local slots = {}          -- slot -> info
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 8 or 0 end,
    GetContainerItemInfo = function(_, s) return slots[s] end,
}
local CLASS = { [101] = 7, [102] = 0, [103] = 15, [6265] = 15, [6948] = 15 }
GetItemInfoInstant = function(id) return id, "", "", id == 104 and "INVTYPE_TRINKET" or "", 1, id == 104 and 4 or CLASS[id] or 15, 0 end
GetItemInfo = function(id) return "item " .. tostring(id) end

local db = { bagsByCategory = nil }
local recent = {}
local addon = { GetDB = function() return db end, GetRoot = function() return { inv = {} } end, Print = function(m) if tostring(m):find("error", 1, true) then print("      " .. m) end end,
    ItemIsRecent = function(id) return db.bagsNewSection ~= false and recent[id] == true end }
local ns = { L = function(s) return s end, addon = addon }
assert(loadfile("ForeverLazy/BagWindow.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local function Put(slot, id, extra)
    local info = { itemID = id, itemName = "item " .. id, quality = 1, stackCount = 1, iconFileID = 1 }
    for k, v in pairs(extra or {}) do info[k] = v end
    slots[slot] = info
end
local function Headings()
    local out = {}
    for _, f in ipairs(made) do
        if f.shown and f.scripts.OnReceiveDrag and f.foldKey then out[#out + 1] = f end
    end
    return out
end
local function Heading(word)
    for _, h in ipairs(Headings()) do
        for _, f in ipairs(made) do
            if f == h.text and (f.value or ""):find(word, 1, true) then return h end
        end
    end
end
-- h.text is the first font string made for that heading
local real = CreateFrame
CreateFrame = function(...)
    local f = real(...)
    f.CreateFontString = function() local s = Thing(); made[#made + 1] = s; return s end
    return f
end

Put(1, 101); Put(2, 102, { hasLoot = true }); Put(3, 6265); Put(4, 103); Put(5, 6948)
db.bagsCats = nil

local function Open()
    addon.ToggleBags()
    if not Heading("Free") then addon.ToggleBags() end
end

test("Open me and Soul Shards get their own headings", function()
    Open()
    assert(Heading("Open me (1)"), "open me")
    assert(Heading("Soul Shards (1)"), "shards")
    assert(Heading("Trade goods (1)") and Heading("Travel (1)"))
    assert(not Heading("New ("), "nothing is new yet")
end)
test("a trinket has its own heading, not Equipment", function()
    Put(6, 104)
    addon.BankWindowRefresh()
    assert(Heading("Trinkets (1)") and not Heading("Equipment ("))
    slots[6] = nil
    addon.BankWindowRefresh()
end)
test("what came in since the bags were closed is under New", function()
    recent[101] = true
    addon.BankWindowRefresh()
    assert(Heading("New (1)") and not Heading("Trade goods"))
    db.bagsNewSection = false
    addon.BankWindowRefresh()
    assert(Heading("Trade goods (1)") and not Heading("New ("))
    db.bagsNewSection, recent[101] = nil, nil
end)
test("my own category: shows empty, takes a dropped item, gives it back on another heading", function()
    assert(addon.BagCatAdd("  Herbs  ") == "Herbs" and addon.BagCatAdd("herbs") == "Herbs" and #addon.BagCatNames() == 1)
    assert(addon.BagCatAdd("") == nil)
    local h = assert(Heading("Herbs (0)"), "empty heading shows")
    held = 101
    h.scripts.OnReceiveDrag(h)
    assert(held == nil and addon.BagCatOf(101) == "Herbs" and Heading("Herbs (1)") and not Heading("Trade goods"))
    held = 101
    local other = Heading("Travel (1)")
    other.scripts.OnClick(other, "LeftButton")
    assert(addon.BagCatOf(101) == nil and Heading("Trade goods (1)"))
end)
test("my category beats New and the rest; deleting it frees its items", function()
    addon.BagCatPut(6948, "Herbs")
    recent[6948] = true
    addon.BankWindowRefresh()
    assert(Heading("Herbs (1)") and not Heading("New (") and not Heading("Travel"))
    local h = Heading("Herbs (1)")
    h.scripts.OnClick(h, "RightButton")
    assert(#addon.BagCatNames() == 1, "once only asks")
    h.scripts.OnClick(h, "RightButton")
    assert(#addon.BagCatNames() == 0 and addon.BagCatOf(6948) == nil and not Heading("Herbs"))
    recent[6948] = nil
end)
test("grey things are always Junk: new, filed or openable", function()
    Put(6, 104, { quality = 0, hasLoot = true })
    recent[104] = true
    addon.BagCatAdd("Herbs")
    addon.BagCatPut(104, "Herbs")
    assert(Heading("Junk (1)") and Heading("Herbs (0)") and not Heading("New (") and Heading("Open me (1)"))
    addon.BagCatDelete("Herbs")
    slots[6], recent[104] = nil, nil
end)
test("a heading folds and opens with a click, and is remembered", function()
    addon.BankWindowRefresh()
    local h = assert(Heading("Trade goods (1)"))
    h.scripts.OnClick(h, "LeftButton")
    assert(db.bagsFolded.trade == true)
    h = assert(Heading("Trade goods (1)"), "the heading stays")
    assert(h.text.value:find("PlusButton", 1, true))
    h.scripts.OnClick(h, "LeftButton")
    assert(db.bagsFolded.trade == nil)
    assert(Heading("Trade goods (1)").text.value:find("MinusButton", 1, true))
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
