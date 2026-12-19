-- Keep or sell, and my own notes (no game needed): lua tests/tipplenotes.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local quality, price, quiet, alts, said = 1, 5, false, false, {}
local items = {
    [1] = { quests = { {} }, usedIn = { { mine = true } } },
    [2] = { quests = {}, usedIn = { { mine = false } } },
}
_G.LibTipple = { Item = function(_, id) return items[id] end, Knows = function(_, r) return r.mine end, AddItemLines = function() end }
_G.GetItemInfo = function() return "x", nil, quality, nil, nil, nil, nil, nil, nil, nil, price end
_G.UnitExists = function(u) return u == "target" end
_G.UnitName = function() return "Bob" end
_G.UnitFullName = function() return "Bob", "Builder" end
_G.UnitIsPlayer = function() return true end

local addon = { Quiet = function() return quiet end, Print = function(m) said[#said + 1] = m end,
                IsOn = function(key) if key == "craftAlts" then return alts end return true end }
assert(loadfile("Tipple/Notes.lua"))("Tipple", { addon = addon })
local function verdict(id) local v = addon.KeepOrSell(id); return v and v[1] end

test("keep when a quest or my recipe uses it", function()
    assert(verdict(1) == "Keep: a quest and a recipe use it")
    assert(verdict(2) == nil, "another character's recipe does not count")
    alts = true
    assert(verdict(2) == "Keep: a recipe uses it")
    alts = false
end)

test("safe to sell only for a grey item with a price", function()
    assert(verdict(9) == nil)
    quality = 0
    assert(verdict(9) == "Safe to sell")
    price = 0
    assert(verdict(9) == nil)
    quality, price = 1, 5
end)

test("a note on my target, and on an item from its link", function()
    addon:HandleExtraCommand("note", "great tank")
    assert(addon.NoteLine("player:Bob-Builder")[1] == "Note: great tank")
    addon:HandleExtraCommand("note", "|cffffffff|Hitem:2589::::|h[Linen Cloth]|h|r save for bandages")
    assert(addon.NoteLine("item:2589")[1] == "Note: save for bandages")
    said = {}
    addon:HandleExtraCommand("notes", "")
    assert(#said == 2 and said[1]:find("Bob-Builder", 1, true) and said[2]:find("Linen Cloth", 1, true))
    addon:HandleExtraCommand("note", "clear")
    assert(addon.NoteLine("player:Bob-Builder") == nil)
end)

test("standing aside says nothing", function()
    quiet = true
    assert(verdict(1) == nil and addon.NoteLine("item:2589") == nil)
    quiet = false
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)