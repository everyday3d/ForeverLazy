-- The category list down the left of the bags (no game needed): lua tests/bagsidebar.lua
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
assert(loadfile("ForeverLazy/BagWindow.lua"))("Bagtastic", ns)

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
local function Row(key) for _, f in ipairs(made) do if f.shown and f.key == key and f.scripts.OnClick then return f end end end
local function Click(key) local r = assert(Row(key), "no row " .. key); r.scripts.OnClick(r, "LeftButton") end
local function Showing()
    local out = {}
    for _, f in ipairs(made) do if f.shown and f.flBag then out[#out + 1] = f.flSlot end end
    table.sort(out)
    return table.concat(out, ",")
end

Put(1, 101); Put(2, 101); Put(3, 6265); Put(4, 103)
addon.ToggleBags()

test("Bagtastic has the list on by default, naming what I carry", function()
    assert(Row("all") and Row("trade") and Row("shard") and Row("misc"))
    assert(not Row("weapon"), "nothing of that kind")
end)
test("picking a kind shows that kind only, and All brings the rest back", function()
    local all = Showing()
    Click("trade")
    assert(Showing() == "1,2", Showing())
    Click("shard")
    assert(Showing() == "3", Showing())
    Click("all")
    assert(Showing() == all, Showing())
end)
test("running out of the picked kind goes back to All", function()
    Click("shard")
    slots[3] = nil
    addon.BankWindowRefresh()
    assert(not Row("shard") and Showing():find("1,2", 1, true), Showing())
end)
test("an empty category of mine stays pickable and takes a dropped item", function()
    addon.BagCatAdd("Herbs")
    Click("custom:Herbs")
    assert(Showing() == "", Showing())
    held = 103
    Click("custom:Herbs")
    assert(held == nil and addon.BagCatOf(103) == "Herbs")
    addon.BankWindowRefresh()
    assert(Showing() == "4", Showing())
end)
test("switched off, the list goes and nothing stays filtered", function()
    db.bagsSide = false
    addon.BankWindowRefresh()
    assert(Showing():find("1,2", 1, true), Showing())
end)

test("things are filed by what the game says they are", function()
    db.bagsSide = nil
    C_TooltipInfo = { GetHyperlink = function(l) return { lines = { { leftText = l == "food" and "Use: Restores 61 health. Must remain seated while eating." or "Use: something" } } } end }
    local kinds = { [201] = { 2, 7 }, [202] = { 4, 2 }, [203] = { 0, 0 }, [204] = { 0, 0 }, [205] = { 7, 9 }, [206] = { 7, 0 }, [207] = { 0, 1 } }
    GetItemInfoInstant = function(id) local k = kinds[id] or { 15, 0 }; return id, "", "", "", 1, k[1], k[2] end
    for s = 1, 8 do slots[s] = nil end
    Put(1, 201); Put(2, 202); Put(3, 203, { hyperlink = "food" }); Put(4, 204, { itemName = "Elixir of Minor Agility", hyperlink = "x" })
    Put(5, 205); Put(6, 206, { itemName = "Linen Cloth" }); Put(7, 207)
    addon.BankWindowRefresh()
    for _, key in ipairs({ "weapon", "armor", "food", "elixir", "herb", "cloth", "potion" }) do assert(Row(key), "no " .. key) end
    assert(not Row("use") and not Row("trade"))
end)

test("library books have their own category", function()
    for s = 1, 8 do slots[s] = nil end
    GetItemInfoInstant = function(id) return id, "", "", "", 1, 5, 0 end
    Put(1, 228133); Put(2, 220349)
    addon.BankWindowRefresh()
    assert(Row("library") and not Row("reagent") and not Row("quest"))
end)

test("Library books lists all 40, ticks the handed in ones and counts them", function()
    C_QuestLog = { IsQuestFlaggedCompleted = function(q) return q == 81953 or q == 84396 end }
    addon.BankWindowRefresh()
    Click("library")
    local rows, ticked, title = 0, 0, false
    for _, f in ipairs(made) do
        if f.shown and f.book then rows = rows + 1; if f.tick.shown then ticked = ticked + 1 end end
        if f.value == "2 / 40 completed" and f.shown then title = true end
    end
    assert(rows == 40 and ticked == 2 and title, rows .. " " .. ticked .. " " .. tostring(title))
    local glowing = {}
    for _, f in ipairs(made) do if f.shown and f.book and f.glow.shown then glowing[#glowing + 1] = f.book end end
    assert(#glowing == 0, "handed in books do not pulse")
    C_QuestLog = { IsQuestFlaggedCompleted = function() return false end }
    addon.BankWindowRefresh()
    for _, f in ipairs(made) do if f.shown and f.book and f.glow.shown then glowing[#glowing + 1] = f.book end end
    table.sort(glowing)
    assert(table.concat(glowing, ",") == "220349,228133", "the two I carry pulse: " .. table.concat(glowing, ","))
    for s = 1, 8 do slots[s] = nil end
    addon.BankWindowRefresh()
    assert(Row("library"), "still there with no book carried")
    Click("all")
    for _, f in ipairs(made) do assert(not (f.shown and f.book), "checklist left showing") end
end)
test("picking a kind does not resize the window", function()
    local window
    for _, f in ipairs(made) do if f.side and f.DrawBooks then window = f end end
    local size
    window.SetSize = function(_, w, h) size = w .. "x" .. h end
    Click("all")
    addon.BankWindowRefresh()
    local all = size
    for _, key in ipairs({ "library", "all" }) do
        Click(key)
        assert(size == all, key .. " " .. tostring(size) .. " not " .. tostring(all))
    end
end)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end