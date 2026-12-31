-- Smart search in the bags (no game needed): lua tests/bagsearch.lua
local src = assert(io.open("ForeverLazy/BagWindow.lua", "r")):read("*a")
local chunk = assert(src:match("(local QUALITY_WORDS.-)\n%-%- Everything below"))
local addon = {}
local items = {
    [1] = { "Band of the Hand", 3, "Armor", "Miscellaneous", "INVTYPE_FINGER", 2 },
    [2] = { "Roasted Boar Meat", 1, "Consumable", "Food & Drink", "", 0 },
}
local env = setmetatable({ addon = addon, GetItemInfo = function(id)
    local i = items[id]
    return i[1], nil, i[2], 1, 1, i[3], i[4], 1, i[5], 0, 0, 0, 0, i[6]
end }, { __index = _G })
local Tags = assert(load(chunk .. "\nreturn Tags", "search", "t", env))()
local function hit(words, id, more, cat)
    local info = { itemID = id }
    for k, v in pairs(more or {}) do info[k] = v end
    return addon.BagSearchHit(words, items[id][1], Tags(info, cat or ""))
end
local passed = 0
local function check(cond, what) assert(cond, what); passed = passed + 1 end
check(hit("boar", 2), "part of a name")
check(hit("rare", 1), "quality")
check(hit("blue ring", 1), "two words")
check(hit("boe", 1), "binds when equipped")
check(not hit("boe", 1, { isBound = true }), "bound already")
check(hit("soulbound", 1, { isBound = true }), "soulbound")
check(hit("food", 2), "what it is")
check(hit("quest", 2, nil, "Quest"), "its section")
check(not hit("epic", 1), "another quality")
check(not hit("common", 1), "not that quality")
check(not hit("rare sword", 1), "every word must fit")
check(not hit("ar", 2) == false, "two letters still search names")
print(passed .. " passed")