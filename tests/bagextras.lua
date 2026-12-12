-- New item glow and toss this (no game needed): lua tests/bagextras.lua
local now = 100
GetTime = function() return now end
local events
local function Frame() return setmetatable({}, { __index = function() return function() end end }) end
CreateFrame = function() local f = Frame(); f.SetScript = function(_, n, fn) if n == "OnEvent" then events = fn end end; return f end
local db = {}
local said = {}
local addon = { GetDB = function() return db end, Print = function(m) said[#said + 1] = m end }
local ns = { L = function(s) return s end, addon = addon }

local bags = {}          -- slot -> { itemID, stackCount, quality, hyperlink }
local items = {}         -- link -> name, price, classId
local cursor, destroyed = nil, {}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
    GetContainerItemInfo = function(_, s) return bags[s] end,
    PickupContainerItem = function(_, s) cursor = s end,
}
GetItemInfo = function(link)
    local i = items[link]
    return i.name, link, 1, 1, 1, "", "", 20, "", 134400, i.price, i.classId
end
GetCursorInfo = function() if cursor then return "item", bags[cursor].itemID end end
ClearCursor = function() cursor = nil end
DeleteCursorItem = function() destroyed[#destroyed + 1] = bags[cursor].itemID; bags[cursor] = nil; cursor = nil end
local function Put(slot, id, name, quality, price, classId, count)
    local link = "item:" .. id
    items[link] = { name = name, price = price, classId = classId }
    bags[slot] = { itemID = id, stackCount = count or 1, quality = quality, hyperlink = link }
end
assert(loadfile("ForeverLazy/LootTools.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

test("what I had at the start is not new; more of something is", function()
    db.bagsNewGlow = true
    addon.NewItemTrack({ [1] = 5, [2] = 1 })
    assert(not addon.ItemIsNew(1))
    addon.NewItemTrack({ [1] = 6, [2] = 1, [3] = 1 })
    assert(addon.ItemIsNew(1) and addon.ItemIsNew(3) and not addon.ItemIsNew(2))
    addon.ItemSeen(1)
    assert(not addon.ItemIsNew(1) and addon.ItemIsNew(3))
    addon.AllItemsSeen()
    assert(not addon.ItemIsNew(3))
end)
test("with the glow and the New section both off, a bag change is no error", function()
    addon.NewItemTrack({ [1] = 1 })
    addon.NewItemTrack(nil)
    addon.NewItemTrack(nil)
    db.bagsNewGlow = true
    addon.NewItemTrack({ [30] = 1 })
    assert(not addon.ItemIsNew(30), "what I hold when it is switched back on is not new")
end)
test("taking off what I wear is not a new item", function()
    local worn = { [13] = 11122 }
    _G.GetInventoryItemID = function(_, slot) return worn[slot] end
    bags = {}
    Put(1, 55, "a thing", 1, 1, 15)
    addon.NewItemTrack(nil)
    addon.NewItemTrack(addon.CountCarried())
    worn[13] = nil
    Put(2, 11122, "Carrot on a Stick", 2, 1, 4)
    addon.NewItemTrack(addon.CountCarried())
    assert(not addon.ItemIsNew(11122) and not addon.ItemIsRecent(11122))
    Put(3, 77, "loot", 1, 1, 15)
    addon.NewItemTrack(addon.CountCarried())
    assert(addon.ItemIsNew(77), "real loot still is")
    _G.GetInventoryItemID, bags = nil, {}
end)
test("the glow can be switched off", function()
    db.bagsNewGlow = false
    addon.NewItemTrack({ [9] = 1 })
    assert(not addon.ItemIsNew(9))
end)
test("the New section keeps an item after I point at it, until the bags are closed", function()
    db.bagsNewGlow = true
    addon.NewItemTrack({})
    addon.NewItemTrack({ [20] = 1 })
    addon.ItemSeen(20)
    assert(not addon.ItemIsNew(20) and addon.ItemIsRecent(20))
    db.bagsNewSection = false
    assert(not addon.ItemIsRecent(20))
    db.bagsNewSection = nil
    addon.AllItemsSeen()
    assert(not addon.ItemIsRecent(20))
end)
test("toss: grey first and cheapest first; nothing precious, kept, asked for or unsellable", function()
    local function S(name, quality, price, classId, extra)
        local s = { bag = 0, slot = #name, name = name, quality = quality, price = price, classId = classId, count = 1 }
        for k, v in pairs(extra or {}) do s[k] = v end
        return s
    end
    local out = addon.TossCandidates({
        S("Bread", 1, 1, 0), S("Broken Fang", 0, 20, 15), S("Chipped Claw", 0, 5, 15), S("Green Ring", 2, 1, 4), S("Mining Pick", 1, 2, 2),
        S("Hearthstone", 1, 0, 15), S("Quest Bit", 1, 1, 7, { quest = true }), S("Kept Thing", 0, 1, 15), S("Linen Cloth", 1, 3, 7),
    }, function(n) return n == "Kept Thing" end, function(n) return n == "Linen Cloth" end)
    local names = {}
    for _, s in ipairs(out) do names[#names + 1] = s.name end
    assert(table.concat(names, ",") == "Chipped Claw,Broken Fang,Bread", table.concat(names, ","))
end)
test("destroying takes only what the line showed", function()
    Put(1, 11, "Chipped Claw", 0, 5, 15, 3)
    local e = { bag = 0, slot = 1, id = 11, name = "Chipped Claw", count = 3, value = 15 }
    bags[1].stackCount = 4
    assert(addon.TossItem(e) == false and #destroyed == 0, "the stack changed")
    bags[1].stackCount = 3
    cursor = 1
    assert(addon.TossItem(e) == false and #destroyed == 0, "something on the cursor")
    cursor = nil
    assert(addon.TossItem(e) == true and destroyed[1] == 11)
    assert(addon.TossItem(e) == false and #destroyed == 1, "it is gone already")
end)
test("a kept item is never destroyed, even from an old line", function()
    Put(2, 12, "Old Charm", 0, 5, 15, 1)
    addon.IsKeptItem = function(n) return n == "Old Charm" end
    assert(addon.TossItem({ bag = 0, slot = 2, id = 12, name = "Old Charm", count = 1, value = 5 }) == false)
    assert(bags[2] ~= nil)
end)
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)