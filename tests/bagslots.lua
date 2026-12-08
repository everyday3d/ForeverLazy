-- The row of bag slots in the bag window (no game needed): lua tests/bagslots.lua
local src = io.open("ForeverLazy/BagWindow.lua", "rb"):read("*a")
local block = assert(src:match("%-%- BAGSLOTS BEGIN(.-)%-%- BAGSLOTS END"))
local held, put, lifted, tip
local make = assert(load([[local CursorItem, L = ...
]] .. block .. [[
return BagSlotID, BagTake, BagLift, BagTip]]))
local BagSlotID, BagTake, BagLift, BagTip = make(function() return held end, function(s) return s end)
C_Container = { ContainerIDToInventoryID = function(b) return 30 + b end,
    GetContainerNumSlots = function() return 16 end, GetContainerNumFreeSlots = function() return 3, 0 end }
PutItemInBag = function(i) put = i end
PutItemInBackpack = function() put = "backpack" end
PickupBagFromSlot = function(i) lifted = i end
local worn = { [31] = "bag.tga" }
GetInventoryItemTexture = function(_, i) return worn[i] end
GameTooltip = { SetOwner = function() tip = {} end, SetText = function(_, s) tip[#tip + 1] = s end,
    SetInventoryItem = function(_, _, i) tip[#tip + 1] = "item " .. i end, AddLine = function(_, s) tip[#tip + 1] = s end, Show = function() end }

assert(BagSlotID(1) == 31 and BagSlotID(0) == nil, "bag slots come from C_Container")
assert(BagTake(1) == false and put == nil, "empty hand: nothing is put anywhere")
held = 4500
assert(BagTake(2) and put == 32, "a bag in hand goes into that slot")
assert(BagTake(0) and put == "backpack")
BagLift(1); assert(lifted == nil, "no lifting while holding something")
held = nil
BagLift(1); assert(lifted == 31)
BagTip({ bag = 1 }); local all = table.concat(tip, "|")
assert(all:find("item 31") and all:find("3 of 16 slots free") and all:find("swap"), all)
BagTip({ bag = 2 }); all = table.concat(tip, "|")
assert(all:find("Empty bag slot") and all:find("put it on") and not all:find("slots free"), all)
print("1 passed, 0 failed")