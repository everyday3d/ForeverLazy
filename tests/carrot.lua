-- Carrot on a Stick while mounted (no game needed): lua tests/carrot.lua
local CARROT, TRINKET = 11122, 555
local worn, bags, mounted, combat, taxi, foreverLazy, db
CreateFrame = function() return { SetScript = function() end } end
UnitName = function() return "Me" end
GetRealmName = function() return "Realm" end
IsMounted = function() return mounted end
UnitOnTaxi = function() return taxi end
InCombatLockdown = function() return combat end
C_AddOns = { IsAddOnLoaded = function(n) return n == "ForeverLazy" and foreverLazy end }
GetItemCount = function(id) local n = bags[id] and 1 or 0; for _, w in pairs(worn) do if w == id then n = n + 1 end end return n end
GetInventoryItemID = function(_, slot) return worn[slot] end
GetInventoryItemLink = function(_, slot) return worn[slot] and ("|Hitem:" .. worn[slot] .. ":0|h[x]|h") or nil end
EquipItemByName = function(item, slot)
    local id = tonumber(item) or tonumber(item:match("item:(%d+)"))
    if worn[slot] then bags[worn[slot]] = true end
    bags[id] = nil
    worn[slot] = id
end
local held
PickupInventoryItem = function(slot) held = worn[slot]; worn[slot] = nil end
C_Container = {
    GetContainerNumFreeSlots = function() return 1, 0 end,
    GetContainerNumSlots = function() return 1 end,
    GetContainerItemInfo = function() return nil end,
    PickupContainerItem = function() bags[held] = true end,
}

local function Load(name)
    local addon = { GetDB = function() return db end }
    assert(loadfile("ForeverLazy/Carrot.lua"))(name or "ForeverLazy", { addon = addon })
    return addon
end
local function Fresh()
    worn, bags, mounted, combat, taxi, foreverLazy, db = { [14] = TRINKET }, { [CARROT] = true }, false, false, false, false, {}
    return Load()
end

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

test("a carrot that was already on when I mounted comes off when I get off", function()
    local a = Fresh()
    a.CarrotStep()                              -- on foot: my own trinket is noticed
    bags[TRINKET], bags[CARROT], worn[14] = true, nil, CARROT     -- the carrot went on without the addon knowing
    a.CarrotStep()
    assert(worn[14] == CARROT, "put on by hand on foot, it stays")
    mounted = true; a.CarrotStep(); mounted = false; a.CarrotStep(); a.CarrotStep()
    assert(worn[14] == TRINKET, "mine back after the ride: " .. tostring(worn[14]))
end)
test("on by default: worn when mounted, my trinket back after", function()
    local a = Fresh()
    mounted = true; a.CarrotStep()
    assert(worn[14] == CARROT)
    mounted = false; a.CarrotStep(); a.CarrotStep()
    assert(worn[14] == TRINKET and next(db.carrotWas) == nil)
end)
test("unticked it does nothing, and unticking in the saddle puts my trinket back", function()
    local a = Fresh()
    db.autoCarrot = false; mounted = true; a.CarrotStep()
    assert(worn[14] == TRINKET)
    db.autoCarrot = nil; a.CarrotStep(); db.autoCarrot = false; a.CarrotStep()
    assert(worn[14] == TRINKET)
end)
test("nothing changes in a fight or on a flight path; it catches up afterwards", function()
    local a = Fresh()
    combat, mounted = true, true; a.CarrotStep()
    assert(worn[14] == TRINKET)
    combat = false; a.CarrotStep()
    assert(worn[14] == CARROT)
    mounted, combat = false, true; a.CarrotStep()
    assert(worn[14] == CARROT)
    combat = false; a.CarrotStep()
    assert(worn[14] == TRINKET)
    mounted, taxi = true, true; a.CarrotStep()
    assert(worn[14] == TRINKET)
end)
test("an empty trinket slot is left empty again", function()
    local a = Fresh()
    worn[14] = nil
    mounted = true; a.CarrotStep()
    mounted = false; a.CarrotStep(); a.CarrotStep()
    assert(worn[14] == nil and bags[CARROT])
end)
test("a carrot I put on myself stays on, and one I take off stays off for that ride", function()
    local a = Fresh()
    worn[13], bags[CARROT] = CARROT, nil
    mounted = true; a.CarrotStep(); mounted = false; a.CarrotStep()
    assert(worn[13] == CARROT and worn[14] == TRINKET)
    a = Fresh()
    mounted = true; a.CarrotStep(); a.CarrotStep()
    EquipItemByName(TRINKET, 14); a.CarrotStep()
    assert(worn[14] == TRINKET)
end)
test("no carrot, nothing happens", function()
    local a = Fresh()
    bags[CARROT] = nil; mounted = true; a.CarrotStep()
    assert(worn[14] == TRINKET and db.carrotWas == nil)
end)
test("with Forever Lazy installed the compass leaves it to Forever Lazy", function()
    Fresh()
    foreverLazy, mounted = true, true
    Load("ForeverLazyCompass").CarrotStep()
    assert(worn[14] == TRINKET)
    foreverLazy = false
    Load("ForeverLazyCompass").CarrotStep()
    assert(worn[14] == CARROT)
end)

local OTHER, DESERT, zone = 777, 888, "Elwynn Forest"
GetRealZoneText = function() return zone end
GetSubZoneText = function() return "" end
local TIPS = { [CARROT] = "Equip: Increases your mounted speed by 3%.", [OTHER] = "Equip: Increases mount speed by 10%.",
    [DESERT] = "|cff1eff00Equip: Increases mount speed by 7% in Desert areas.|r", [TRINKET] = "Equip: Increases your Stamina by 5." }
C_TooltipInfo = { GetItemByID = function(id) return TIPS[id] and { lines = { { leftText = "Trinket" }, { leftText = TIPS[id] } } } or nil end }
GetItemInfoInstant = function(id) return id, nil, nil, (id == TRINKET or id == OTHER or id == DESERT) and "INVTYPE_TRINKET" or "INVTYPE_HEAD" end
GetItemInfo = function(id) return ({ [CARROT] = "Carrot on a Stick", [TRINKET] = "Old Charm", [OTHER] = "Riding Charm", [DESERT] = "The Desert Rose" })[id] end
C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 3 or 0 end
C_Container.GetContainerItemInfo = function(_, slot) local ids = {} for id in pairs(bags) do ids[#ids + 1] = id end table.sort(ids) return ids[slot] and { itemID = ids[slot] } or nil end

test("another trinket can be chosen from the ones I have, and it is the one worn", function()
    local a = Fresh()
    bags[OTHER], bags[99] = true, true
    local shown
    a.ShowMenu = function(items) shown = items end
    a.MountTrinketMenu()
    assert(#shown == 2, "the carrot and the other mount trinket, not my charm or the hat: " .. #shown)
    assert(shown[1].text:find("Carrot") and shown[1].text:find("chosen"))
    shown[2].fn()
    assert(db.mountTrinket == OTHER and a.MountTrinketName() == "Riding Charm")
    mounted = true; a.CarrotStep()
    assert(worn[14] == OTHER)
    mounted = false; a.CarrotStep(); a.CarrotStep()
    assert(worn[14] == TRINKET)
end)
test("choosing another while riding swaps it and still gives my own back", function()
    local a = Fresh()
    bags[OTHER] = true
    mounted = true; a.CarrotStep()
    local shown
    a.ShowMenu = function(items) shown = items end
    a.MountTrinketMenu()
    for _, it in ipairs(shown) do if it.text:find("Riding Charm") then it.fn() end end
    a.CarrotStep(); a.CarrotStep()
    assert(worn[14] == OTHER)
    mounted = false; a.CarrotStep()
    assert(worn[14] == TRINKET)
end)

local function ticks(a, n) for _ = 1, n do a.CarrotStep() end end

test("two mount trinkets are off to start with: only the second slot changes", function()
    local a = Fresh()
    worn[13] = 123; bags[OTHER] = true
    mounted = true; ticks(a, 4)
    assert(worn[14] == CARROT and worn[13] == 123)
end)
test("two mount trinkets when asked: both on while mounted, both of mine back after", function()
    local a = Fresh()
    worn[13] = 123; bags[OTHER] = true
    db.mountTrinketTwo, db.mountTrinket2 = true, OTHER
    mounted = true; ticks(a, 6)
    assert(worn[13] == CARROT and worn[14] == OTHER, "both on: " .. tostring(worn[13]) .. " " .. tostring(worn[14]))
    mounted = false; ticks(a, 8)
    assert(worn[14] == TRINKET and worn[13] == 123, "mine back: " .. tostring(worn[13]) .. " " .. tostring(worn[14]))
    assert(next(db.carrotWas) == nil and next(db.carrotWas2) == nil)
end)
test("the second one can be picked from a menu, and untick puts my trinket back", function()
    local a = Fresh()
    worn[13] = 123; bags[OTHER] = true
    local shown
    a.ShowMenu = function(items) shown = items end
    a.MountTrinketMenuTwo()
    assert(shown[1].text:find("same again") and shown[1].text:find("chosen"))
    for _, it in ipairs(shown) do if it.text:find("Riding Charm") then it.fn() end end
    assert(db.mountTrinket2 == OTHER and a.MountTrinketNameTwo() == "Riding Charm")
    db.mountTrinketTwo = true
    mounted = true; ticks(a, 6)
    assert(worn[14] == OTHER and worn[13] == CARROT)
    db.mountTrinketTwo = nil; ticks(a, 4)
    assert(worn[14] == TRINKET and worn[13] == CARROT, "the second goes back at once, the first stays for the ride")
end)


test("a trinket for deserts is only worn in a desert, and my own comes back outside one", function()
    local a = Fresh()
    bags[DESERT] = true
    db.mountTrinket = DESERT
    local shown
    a.ShowMenu = function(items) shown = items end
    a.MountTrinketMenu()
    local found
    for _, it in ipairs(shown) do if it.text:find("Desert Rose") and it.text:find("only in desert areas") then found = true end end
    assert(found, "listed, with where it works")
    mounted = true; zone = "Elwynn Forest"; ticks(a, 3)
    assert(worn[14] == TRINKET, "not in a desert")
    zone = "Tanaris"; ticks(a, 3)
    assert(worn[14] == DESERT, "in a desert")
    zone = "Elwynn Forest"; ticks(a, 3)
    assert(worn[14] == TRINKET, "left the desert while riding")
end)

test("a duel puts my own gear back on while I am still mounted, and the carrot returns after", function()
    local a = Fresh()
    mounted = true; a.CarrotStep()
    assert(worn[14] == CARROT)
    a.RideDuel(true); a.CarrotStep(); a.CarrotStep()
    assert(worn[14] == TRINKET, "my trinket for the duel")
    a.RideDuel(false); a.CarrotStep()
    assert(worn[14] == CARROT, "carrot again after the duel")
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
