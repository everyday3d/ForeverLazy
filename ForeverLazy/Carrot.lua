-- My mount trinket (Carrot on a Stick unless I choose another): worn while I am mounted, and my own trinket back when I
-- get off. On unless unticked (autoCarrot = false); the choice is mountTrinket. Shared with ForeverLazy Compass; with both
-- installed, Forever Lazy does it and the compass leaves it alone. The game does not let trinkets be changed in combat, so
-- then it waits until the fight is over.
local ADDON, ns = ...
local addon = ns.addon

local CARROT = 11122
local SLOT = 14                     -- the second trinket
local SLOT_A = 13                   -- the first trinket: only used when I ask for two mount trinkets (mountTrinketTwo)
local handled = { false, false }    -- worn once this ride: if I take it off myself, it stays off until the next one
local tried = { 0, 0 }              -- attempts this ride, so a trinket that will not go on (a unique one) is not tried for ever

local function Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and f(id) or 0
end
local function Equip(item, slot)
    local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if f then pcall(f, item, slot) end
end
local function Worn(slot) return GetInventoryItemID and GetInventoryItemID("player", slot) or nil end

-- what I wore before, kept for each character, so a reload or a logout in the saddle does not lose it
local function Mine() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end

local function TakeOff(slot)
    if not (C_Container and PickupInventoryItem) then return end
    for bag = 0, 4 do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if (free or 0) > 0 and (family or 0) == 0 then
            for i = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                if not C_Container.GetContainerItemInfo(bag, i) then
                    PickupInventoryItem(slot)
                    C_Container.PickupContainerItem(bag, i)
                    return
                end
            end
        end
    end
end

local function OtherDoesIt()
    if ADDON == "ForeverLazy" then return false end
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return loaded ~= nil and loaded("ForeverLazy") and true or false
end

-- may gear be changed at this moment?
local function CanChange()
    if InCombatLockdown and InCombatLockdown() then return false end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
    if CursorHasItem and CursorHasItem() then return false end
    if SpellIsTargeting and SpellIsTargeting() then return false end
    if UnitCastingInfo and UnitCastingInfo("player") then return false end
    return true
end

-- the trinket to ride with
local function Wanted(db) return tonumber(db.mountTrinket) or CARROT end
-- the second one, when I ask for two: another I chose, else the same again (which needs two of them)
local function WantedTwo(db) return tonumber(db.mountTrinket2) or Wanted(db) end

local function Name(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and GetItemInfo then name = GetItemInfo(id) end
    return name or (id == CARROT and "Carrot on a Stick") or ("item " .. id)
end
local function IsTrinket(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return false end
    local _, _, _, where = f(id)
    return where == "INVTYPE_TRINKET"
end

-- the trinkets I wear or carry, by name; the carrot is always offered, so I can go back to it
function addon.MountTrinkets()
    local seen, list = {}, {}
    local function Add(id)
        if id and not seen[id] and (id == CARROT or IsTrinket(id)) then
            seen[id] = true
            list[#list + 1] = { id = id, name = Name(id) }
        end
    end
    Add(CARROT)
    Add(Worn(13)); Add(Worn(14))
    if C_Container then
        for bag = 0, 4 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                Add(info and info.itemID)
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function addon.MountTrinketName()
    local db = addon.GetDB and addon.GetDB()
    return Name(db and Wanted(db) or CARROT)
end

function addon.MountTrinketMenu(after)
    local db = addon.GetDB()
    local items = {}
    for _, t in ipairs(addon.MountTrinkets()) do
        items[#items + 1] = { text = t.name .. (t.id == Wanted(db) and "  |cff6bd16b(chosen)|r" or ""), fn = function()
            db.mountTrinket = t.id ~= CARROT and t.id or nil
            handled[1], handled[2] = false, false
            if after then after() end
        end }
    end
    addon.ShowMenu(items, "Mount trinket")
end

function addon.MountTrinketNameTwo()
    local db = addon.GetDB and addon.GetDB()
    return Name(db and WantedTwo(db) or CARROT)
end

-- the choice for the second mount trinket ("the same again" is the first entry)
function addon.MountTrinketMenuTwo(after)
    local db = addon.GetDB()
    local items = { { text = "The same again" .. (not db.mountTrinket2 and "  |cff6bd16b(chosen)|r" or ""), fn = function()
        db.mountTrinket2 = nil
        handled[2] = false
        if after then after() end
    end } }
    for _, t in ipairs(addon.MountTrinkets()) do
        items[#items + 1] = { text = t.name .. (t.id == tonumber(db.mountTrinket2) and "  |cff6bd16b(chosen)|r" or ""), fn = function()
            db.mountTrinket2 = t.id
            handled[2] = false
            if after then after() end
        end }
    end
    addon.ShowMenu(items, "Second mount trinket")
end

local function WornCount(id) return (Worn(13) == id and 1 or 0) + (Worn(14) == id and 1 or 0) end

-- One trinket slot: put the wanted one on while riding, and my own back after. `need` is how many of it must be worn (two
-- when both slots want the same one). True when it put something on or took something off this time.
local function Step(db, i, store, slot, want, need, riding, on)
    local me = Mine()
    local was = db[store] and db[store][me]
    if on and riding then
        if WornCount(want) >= need then handled[i] = true; return false end
        if handled[i] or Count(want) == 0 or not CanChange() then return false end
        tried[i] = tried[i] + 1
        if i == 2 and tried[i] > 4 then handled[i] = true; return false end
        if was and Worn(was.slot) == was.item then
            was.item = want                         -- I chose another while riding: swap it, still remembering my own
            Equip(want, was.slot)
            return true
        end
        db[store] = db[store] or {}
        db[store][me] = { slot = slot, item = want, link = GetInventoryItemLink and GetInventoryItemLink("player", slot) or false }
        Equip(want, slot)
        return true
    end
    if not was then return false end
    if Worn(was.slot) ~= was.item then db[store][me] = nil; return false end      -- back to normal, or I changed it myself
    if not CanChange() then return false end
    if was.link then
        local id = tonumber(tostring(was.link):match("item:(%d+)"))
        if id and Count(id) > 0 then Equip(was.link, was.slot) else db[store][me] = nil end    -- it is gone: leave things be
    else
        TakeOff(was.slot)
    end
    return true
end

function addon.CarrotStep()
    local db = addon.GetDB and addon.GetDB()
    if not db or OtherDoesIt() then return end
    local riding = IsMounted and IsMounted() and not (UnitOnTaxi and UnitOnTaxi("player")) and true or false
    if not riding then handled[1], handled[2], tried[1], tried[2] = false, false, 0, 0 end
    local on = db.autoCarrot ~= false
    local want = Wanted(db)
    -- one change at a time: the game holds an item while it moves
    -- with two on, the first mount trinket goes in the first slot and the second one (Desert Rose and the like) in the second slot
    local two = db.mountTrinketTwo == true
    if Step(db, 1, "carrotWas", two and SLOT_A or SLOT, want, 1, riding, on) then return end
    local want2 = WantedTwo(db)
    Step(db, 2, "carrotWas2", SLOT, want2, want2 == want and 2 or 1, riding, on and two)
end
local frame = CreateFrame("Frame")
local acc = 0
frame:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.5 then return end
    acc = 0
    pcall(addon.CarrotStep)
end)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Carrot.lua"] = true end end
