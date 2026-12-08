-- The riding set: every slot, not just trinkets (no game needed): lua tests/ridingset.lua
local worn, bags, mounted, combat, db, zone, loaded
local TYPES = { [100] = "INVTYPE_FEET", [101] = "INVTYPE_FEET", [200] = "INVTYPE_HAND", [201] = "INVTYPE_HAND",
    [300] = "INVTYPE_FINGER", [301] = "INVTYPE_FINGER", [400] = "INVTYPE_2HWEAPON", [401] = "INVTYPE_WEAPON", [402] = "INVTYPE_SHIELD",
    [500] = "INVTYPE_CLOAK" }
-- an item is "id:enchant"
local function Link(it) if not it then return nil end local id, e = it:match("(%d+):?(%d*)"); return "|Hitem:" .. id .. ":" .. e .. ":0|h[Item " .. it .. "]|h" end
local function Of(link) local id, e = link:match("item:(%d+):(%d*)"); return e ~= "" and (id .. ":" .. e) or id end
local TIPS = { ["100:464"] = "Mithril Spurs", ["200:930"] = "Riding Skill +2%", ["300"] = "Equip: Increases mount speed by 4%.",
    ["500"] = "Equip: Increases mount speed by 6% in Desert areas.", ["301"] = "Binds when equipped|Equip: Increases mount speed by 9%." }
CreateFrame = function() return { SetScript = function() end } end
UnitName = function() return "Me" end
GetRealmName = function() return "R" end
IsMounted = function() return mounted end
InCombatLockdown = function() return combat end
GetRealZoneText = function() return zone end
GetSubZoneText = function() return "" end
GetZoneText = function() return zone end
C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] or false end }
GetItemInfoInstant = function(id) return id, nil, nil, TYPES[id] end
GetItemInfo = function(id) return "Item " .. id end
GetInventoryItemID = function(_, s) return worn[s] and tonumber(worn[s]:match("%d+")) end
GetInventoryItemLink = function(_, s) return Link(worn[s]) end
GetItemCount = function() return 0 end
C_TooltipInfo = { GetHyperlink = function(link)
    local lines = { { leftText = "name" } }
    for part in (TIPS[Of(link)] or ""):gmatch("[^|]+") do lines[#lines + 1] = { leftText = part } end
    return { lines = lines }
end }
local cursor
CursorHasItem = function() return cursor ~= nil end
PickupInventoryItem = function(s) cursor, worn[s] = worn[s], cursor end
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 20 or 0 end,
    GetContainerNumFreeSlots = function(b) return b == 0 and 5 or 0, 0 end,
    GetContainerItemInfo = function(_, s) local it = bags[s]; if not it then return nil end
        return { hyperlink = Link(it), itemID = tonumber(it:match("%d+")), isBound = not it:find("^301") } end,
    PickupContainerItem = function(_, s) cursor, bags[s] = bags[s], cursor end,
}
local function Load(name)
    local addon = { GetDB = function() return db end }
    assert(loadfile("ForeverLazy/Carrot.lua"))(name or "LazyRider", { addon = addon })
    return addon
end
local function Fresh(inBags, on)
    worn, bags, mounted, combat, db, zone, loaded, cursor = on or {}, inBags or {}, false, false, {}, "Elwynn Forest", {}, nil
    return Load()
end
local function ticks(a, n) for _ = 1, n or 3 do a.CarrotStep() end end
local function Has(it) for _, v in pairs(bags) do if v == it then return true end end return false end

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

test("spurs, riding gloves and a mount ring are found, worn, and mine come back", function()
    local a = Fresh({ "100:464", "200:930", "300" }, { [8] = "101", [10] = "201" })
    mounted = true; ticks(a)
    assert(worn[8] == "100:464" and worn[10] == "200:930" and worn[11] == "300", tostring(worn[8]) .. " " .. tostring(worn[10]) .. " " .. tostring(worn[11]))
    assert(worn[12] == nil, "one ring, one slot")
    mounted = false; ticks(a, 4)
    assert(worn[8] == "101" and worn[10] == "201" and worn[11] == nil and Has("300") and Has("100:464"))
    assert(next(db.rideWas["Me-R"]) == nil)
end)
test("nothing in a fight, nothing when unticked", function()
    local a = Fresh({ "100:464" }, { [8] = "101" })
    mounted, combat = true, true; ticks(a); assert(worn[8] == "101")
    combat, db.autoCarrot = false, false; ticks(a); assert(worn[8] == "101")
    db.autoCarrot = nil; ticks(a); assert(worn[8] == "100:464")
    mounted, combat = false, true; ticks(a); assert(worn[8] == "100:464")
    combat = false; ticks(a); assert(worn[8] == "101")
end)
test("an item that would ask to bind is never put on by itself", function()
    local a = Fresh({ "301" }, {})
    mounted = true; ticks(a); assert(worn[11] == nil)
end)
test("a desert item only in a desert", function()
    local a = Fresh({ "500" }, {})
    mounted = true; ticks(a); assert(worn[15] == nil)
    zone = "Tanaris"; ticks(a); assert(worn[15] == "500")
    zone = "Elwynn Forest"; ticks(a); assert(worn[15] == nil and Has("500"))
end)
test("taken off by hand, it stays off for that ride", function()
    local a = Fresh({ "100:464" }, { [8] = "101" })
    mounted = true; ticks(a)
    for s, it in pairs(bags) do if it == "101" then C_Container.PickupContainerItem(0, s); PickupInventoryItem(8); C_Container.PickupContainerItem(0, s) end end
    ticks(a); assert(worn[8] == "101")
end)
test("my own pick is worn, even with no mount speed; right-click leaves a slot alone", function()
    local a = Fresh({ "201", "100:464" }, { [10] = "200", [8] = "101" })
    assert(a.RideChoose(10, 201, Link("201")))
    assert(not a.RideChoose(8, 201, Link("201")), "gloves do not go on feet")
    a.RideClear(8)
    mounted = true; ticks(a); assert(worn[10] == "201" and worn[8] == "101")
    mounted = false; ticks(a); assert(worn[10] == "200")
    a.RideClear(8); a.RideClear(10)
    local _, words = a.RideDescribe(8); assert(words:find("found"), words)
    _, words = a.RideDescribe(10); assert(words == "-", words)
end)
test("a two-hander pushes the off hand out, and both come back", function()
    local a = Fresh({ "400" }, { [16] = "401", [17] = "402" })
    local real = PickupInventoryItem
    PickupInventoryItem = function(s)
        local into = cursor
        real(s)
        if s == 16 and into == "400" and worn[17] then bags[19], worn[17] = worn[17], nil end
    end
    a.RideChoose(16, 400, Link("400"))
    mounted = true; ticks(a); assert(worn[16] == "400" and worn[17] == nil)
    mounted = false; ticks(a, 4)
    PickupInventoryItem = real
    assert(worn[16] == "401" and worn[17] == "402", tostring(worn[16]) .. " " .. tostring(worn[17]))
end)
test("Forever Lazy goes first, then LazyRider, then the compass", function()
    local a = Fresh({ "100:464" }, {})
    mounted = true
    loaded.ForeverLazy = true; ticks(a); assert(worn[8] == nil)
    loaded.ForeverLazy, loaded.LazyRider = nil, true
    ticks(Load("ForeverLazyCompass")); assert(worn[8] == nil)
    ticks(a); assert(worn[8] == "100:464")
end)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end