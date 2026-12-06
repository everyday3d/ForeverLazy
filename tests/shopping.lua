-- Quest items to buy at the auction house (no game needed): lua tests/shopping.lua
local addon = setmetatable({ loaded = {} }, { __index = function() return function() end end })
addon.Print = function() end
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
C_Timer = nil
local ns = { L = function(s) return s end, addon = addon, api = {}, data = {} }
assert(loadfile("ForeverLazy/Shopping.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

local STEW, ORE, FANG = 111, 222, 333
local db = {
    quests = { [1] = { objectives = { nil, nil, { { STEW } } } }, [2] = { objectives = { nil, nil, { { ORE } } } }, [3] = { objectives = { nil, nil, { { FANG } } } } },
    items = {
        [STEW] = { name = "Briny Seafood Stew" },
        [ORE] = { name = "Copper Ore", vendors = { 5 } },
        [FANG] = { name = "Wolf Fang", npcDrops = { 7 } },
    },
}
local function Field(store, id, key) local r = db[store] and db[store][id]; return r and r[key] end
local function Quest(id, title, text, have, need, kind, finished)
    return { id = id, title = title, objectives = { { type = kind or "item", text = text, numFulfilled = have, numRequired = need, finished = finished or false } } }
end

test("an item no vendor sells and nothing drops is on the list, with how many are missing", function()
    local list = addon.ShoppingList({ Quest(1, "Not My Circus", "Briny Seafood Stew: 0/10", 0, 10) }, Field)
    assert(#list == 1 and list[1].id == STEW and list[1].need == 10 and list[1].quest == "Not My Circus")
end)
test("what I already hold is taken off", function()
    local list = addon.ShoppingList({ Quest(1, "Q", "Briny Seafood Stew: 7/10", 7, 10) }, Field)
    assert(list[1].need == 3)
end)
test("an item a vendor sells, or a creature drops, is not on the list", function()
    local list = addon.ShoppingList({ Quest(2, "Q", "Copper Ore: 0/5", 0, 5), Quest(3, "Q", "Wolf Fang: 0/5", 0, 5) }, Field)
    assert(#list == 0)
end)
test("a finished objective, or one that is not about an item, is left out", function()
    assert(#addon.ShoppingList({ Quest(1, "Q", "Briny Seafood Stew: 10/10", 10, 10, "item", true) }, Field) == 0)
    assert(#addon.ShoppingList({ Quest(1, "Q", "Briny Seafood Stew slain: 0/10", 0, 10, "monster") }, Field) == 0)
end)
test("an item two quests ask for is listed once", function()
    db.quests[4] = db.quests[1]
    local list = addon.ShoppingList({ Quest(1, "A", "Briny Seafood Stew: 0/10", 0, 10), Quest(4, "B", "Briny Seafood Stew: 0/4", 0, 4) }, Field)
    assert(#list == 1)
end)
test("a quest the data does not know gives nothing, without an error", function()
    assert(#addon.ShoppingList({ Quest(99, "Q", "Whatever: 0/1", 0, 1) }, Field) == 0)
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
