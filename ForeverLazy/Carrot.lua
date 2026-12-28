-- My riding set: worn while I am mounted, and my own things back when I get off. The trinket slots hold my mount trinket
-- (Carrot on a Stick unless I choose another; mountTrinket). Every other slot wears whatever of mine adds mount speed (an item
-- or an enchant on it), or the item I choose for it (rideSet). On unless unticked (autoCarrot = false).
-- Shared with ForeverLazy Compass and LazyRider: Forever Lazy does it when installed, then LazyRider, then the compass.
-- The game does not let gear be changed in combat, so then it waits until the fight is over.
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
-- for /rider why: what was last put on, what the game said about it, and the last error in here
local lastEquip, refused, lastError
local function Equip(item, slot)
    lastEquip = { item = item, slot = slot, at = GetTime and GetTime() or 0 }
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
    if addon.Boxer and (addon.Boxer("lazyrider") or addon.Boxer("truenorth")) then return true end          -- BoxerUI does the riding set
    if ADDON == "ForeverLazy" then return false end
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not loaded then return false end
    if loaded("ForeverLazy") then return true end
    return ADDON ~= "LazyRider" and loaded("LazyRider") and true or false
end
addon.RideElsewhere = OtherDoesIt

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

-- What a trinket really does, read from its own tooltip: a mount trinket says "mount speed" or "mounted speed", and some only
-- work in some places ("Increases mount speed by 7% in Desert areas"). Items the game has not told me about yet are asked
-- again next time; the two I know are filled in so they work even before their tooltip is loaded.
local KNOWN = { [11122] = { mount = true }, [274648] = { mount = true, area = "desert areas" } }
-- The game's own area numbers for the desert places the Desert Rose works in; the game gives their names, which are matched
-- against where I stand (the same numbers RidingGear uses). The desert biome per the WoW Forever biomes guide is the fallback
local DESERT_AREAS = { 3, 4, 14, 17, 400, 405, 440, 1176, 1337, 1377, 1637, 3428, 3429, 3478, 16017, 16076, 16115 }
local DESERT_NAMES = { "tanaris", "silithus", "thousand needles", "durotar", "the barrens", "desolace", "uldaman", "zul'farrak", "ruins of ahn'qiraj" }
local desertSet
local function Deserts()
    if desertSet then return desertSet end
    local set, n = {}, 0
    if C_Map and C_Map.GetAreaInfo then
        for _, id in ipairs(DESERT_AREAS) do
            local ok, name = pcall(C_Map.GetAreaInfo, id)
            if ok and type(name) == "string" and name ~= "" then set[name:lower()] = true; n = n + 1 end
        end
    end
    if n == 0 then for _, name in ipairs(DESERT_NAMES) do set[name] = true end end
    if n > 0 then desertSet = set end
    return set
end
local seen = {}
local function Plain(text)
    return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function Info(id)
    if seen[id] then return seen[id] end
    local lines = C_TooltipInfo and C_TooltipInfo.GetItemByID and C_TooltipInfo.GetItemByID(id)
    lines = lines and lines.lines
    if not lines or #lines == 0 then return KNOWN[id] end        -- not loaded yet: ask again later
    local info = { mount = false }
    for _, line in ipairs(lines) do
        local text = line.leftText
        if type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
            local low = Plain(text):lower()
            if low:find("mount") and low:find("speed") then
                info.mount = true
                info.area = low:match("speed by [%d%.]+%%%s+in%s+(.-)%.?%s*$")
            end
        end
    end
    if KNOWN[id] then info = KNOWN[id] end
    seen[id] = info
    return info
end
local function IsMountTrinket(id) local i = Info(id); return i ~= nil and i.mount == true end

-- may it be worn right here? Some things only work in certain places
local function AreaOk(area)
    if not area then return true end
    local zone = ((GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""):lower()
    local sub = ((GetSubZoneText and GetSubZoneText()) or ""):lower()
    if area:find("desert") then
        local set = Deserts()
        local here = ((GetZoneText and GetZoneText()) or ""):lower()
        return (zone ~= "" and set[zone]) or (here ~= "" and set[here]) or (sub ~= "" and set[sub]) or false
    end
    return (zone ~= "" and area:find(zone, 1, true) ~= nil) or (sub ~= "" and area:find(sub, 1, true) ~= nil)
end
local function Usable(id) local i = Info(id); return AreaOk(i and i.area) end
-- the trinkets I wear or carry, by name; the carrot is always offered, so I can go back to it
function addon.MountTrinkets()
    local got, list = {}, {}
    local function Add(id)
        if id and not got[id] and (id == CARROT or (IsTrinket(id) and IsMountTrinket(id))) then
            got[id] = true
            local i = Info(id)
            list[#list + 1] = { id = id, name = Name(id), area = i and i.area }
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
        items[#items + 1] = { text = t.name .. (t.area and ("  |cffb0b0b0(only in " .. t.area .. ")|r") or "") .. (t.id == Wanted(db) and "  |cff6bd16b(chosen)|r" or ""), fn = function()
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
        items[#items + 1] = { text = t.name .. (t.area and ("  |cffb0b0b0(only in " .. t.area .. ")|r") or "") .. (t.id == tonumber(db.mountTrinket2) and "  |cff6bd16b(chosen)|r" or ""), fn = function()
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

-- A mount trinket can be on with nothing noted about what it replaced (it was on before I mounted, or another addon
-- put it there and was then turned off). So my own trinket is remembered while on foot, and goes back when I get off.
local rode, leftover = false, {}
local function Leftovers(db, riding, on, two)
    local me = Mine()
    if rode and not riding then
        leftover = {}
        for _, slot in ipairs(two and { SLOT_A, SLOT } or { SLOT }) do
            local id = Worn(slot)
            if id and (id == Wanted(db) or (two and id == WantedTwo(db))) then leftover[slot] = true end
        end
    end
    rode = riding
    if riding then leftover = {}; return false end
    for _, slot in ipairs({ SLOT_A, SLOT }) do
        local id = Worn(slot)
        if id and id ~= Wanted(db) and id ~= WantedTwo(db) and not IsMountTrinket(id) then
            leftover[slot] = nil
            local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
            if link then
                db.ownTrinket = db.ownTrinket or {}; db.ownTrinket[me] = db.ownTrinket[me] or {}
                db.ownTrinket[me][slot] = link
            end
        end
    end
    if not on then return false end
    for slot in pairs(leftover) do
        local link = db.ownTrinket and db.ownTrinket[me] and db.ownTrinket[me][slot]
        local id = link and tonumber(tostring(link):match("item:(%d+)"))
        -- only when nothing was noted for it: a noted swap is put back the usual way
        local one, two_ = db.carrotWas and db.carrotWas[me], db.carrotWas2 and db.carrotWas2[me]
        local noted = (one and one.slot == slot) or (two_ and two_.slot == slot)
        if not noted and id and Count(id) > 0 and Worn(slot) ~= id and CanChange() then
            Equip(link, slot)
            return true
        end
    end
    return false
end

local function TrinketStep(db, riding)    if not riding then handled[1], handled[2], tried[1], tried[2] = false, false, 0, 0 end
    local on = db.autoCarrot ~= false
    local want = Wanted(db)
    -- one change at a time: the game holds an item while it moves
    -- with two on, the first mount trinket goes in the first slot and the second one (Desert Rose and the like) in the second slot
    local two = db.mountTrinketTwo == true
    if Leftovers(db, riding, on, two) then return end
    if Step(db, 1, "carrotWas", two and SLOT_A or SLOT, want, 1, riding, on and Usable(want)) then return end
    local want2 = WantedTwo(db)
    Step(db, 2, "carrotWas2", SLOT, want2, want2 == want and 2 or 1, riding, on and two and Usable(want2))
end

--------------------------------------------------------------------------------
-- The rest of the riding set: head to feet, rings and weapons
--------------------------------------------------------------------------------
local ROWS = {
    { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 15, "Back" }, { 5, "Chest" }, { 9, "Wrists" }, { 10, "Hands" },
    { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" }, { 11, "Ring" }, { 12, "Ring 2" }, { 13, "Trinket" }, { 14, "Trinket 2" },
    { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged" },
}
local FITS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CLOAK = { 15 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local function Where(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return nil end
    local _, _, _, where = f(id)
    return where
end
local function Fits(id, slot)
    for _, s in ipairs(FITS[Where(id) or ""] or {}) do if s == slot then return true end end
    return false
end
-- an item is known by its number, its enchant and its random suffix: boots with spurs are not the same as boots without
local function ItemKey(link)
    local payload = type(link) == "string" and link:match("item:([%-%d:]*)")
    if not payload then return false end
    local parts = {}
    for part in (payload .. ":"):gmatch("([^:]*):") do parts[#parts + 1] = part ~= "0" and part or "" end
    if (parts[1] or "") == "" then return false end
    return parts[1] .. ":" .. (parts[2] or "") .. ":" .. (parts[7] or ""), tonumber(parts[1])
end
local function WornLink(slot) return GetInventoryItemLink and GetInventoryItemLink("player", slot) or nil end

-- does this very item (with its enchant) help me ride, and by how much?
local rides = {}
local function Ride(key, link)
    if rides[key] then return rides[key] end
    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
    local lines = data and data.lines
    if not lines or #lines == 0 then return nil end          -- not loaded yet
    local r = { speed = 0 }
    for _, line in ipairs(lines) do
        local text = line.leftText
        if type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
            local low = Plain(text):lower()
            if low:find("binds when equipped") then r.boe = true end
            if not low:find("^requires") then
                local mount = low:find("mount") and low:find("speed")
                if mount or low:find("mithril spurs") or low:find("riding skill") or low:find("^riding %+") then
                    r.speed = r.speed + (tonumber(low:match("(%d+)%%") or "") or 2)
                    if mount then r.area = r.area or low:match("speed by [%d%.]+%%%s+in%s+(.-)%.?%s*$") end
                end
            end
        end
    end
    rides[key] = r
    return r
end

-- everything wearable in my bags
local function Carried()
    local list = {}
    if not C_Container then return list end
    for bag = 0, 4 do
        for s = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, s)
            local link = info and info.hyperlink
            local key, id = ItemKey(link)
            if key and FITS[Where(id) or ""] then
                list[#list + 1] = { bag = bag, s = s, key = key, id = id, link = link, bound = info.isBound, locked = info.isLocked }
            end
        end
    end
    return list
end

local function Choices(db, make)
    local me = Mine()
    if make then db.rideSet = db.rideSet or {}; db.rideSet[me] = db.rideSet[me] or {} end
    return db.rideSet and db.rideSet[me] or {}
end

-- the item this slot should have on now: its key, and where it is in the list (nil when it is already on). Nothing = my own
local function Target(db, slot, carried)
    local pick = Choices(db)[slot]
    if pick == false then return nil end
    local link = WornLink(slot)
    local wornKey = ItemKey(link)
    if pick then
        if wornKey == pick.key then
            local r = Ride(pick.key, link)
            if r and not AreaOk(r.area) then return nil end
            return pick.key
        end
        for i, c in ipairs(carried) do
            if c.key == pick.key and not c.locked then
                local r = Ride(c.key, c.link)
                if r and not AreaOk(r.area) then return nil end
                return c.key, i
            end
        end
        return nil
    end
    if slot >= 16 then return nil end          -- weapons only change when I choose one
    local best, bestAt, speed = nil, nil, 0
    if wornKey then
        local r = Ride(wornKey, link)
        if r and r.speed > 0 and AreaOk(r.area) then best, speed = wornKey, r.speed end
    end
    for i, c in ipairs(carried) do
        if not c.locked and Fits(c.id, slot) then
            local r = Ride(c.key, c.link)
            -- never put on something that would ask to bind
            if r and r.speed > speed and AreaOk(r.area) and (c.bound or not r.boe) then best, bestAt, speed = c.key, i, r.speed end
        end
    end
    return best, bestAt
end

-- the bag item and the worn item change places
local function FromBag(c, slot)
    C_Container.PickupContainerItem(c.bag, c.s)
    PickupInventoryItem(slot)
    if CursorHasItem and CursorHasItem() then C_Container.PickupContainerItem(c.bag, c.s) end
end

local done, goes = {}, {}          -- worn once this ride (taken off by hand, it stays off), and attempts this ride

local function SetStep(db, riding)
    local me, on = Mine(), db.autoCarrot ~= false
    if not riding then done, goes = {}, {} end
    local list
    local function Bags() list = list or Carried(); return list end
    for _, row in ipairs(ROWS) do
        local slot = row[1]
        if slot ~= 13 and slot ~= 14 then
            local key, at
            if on and riding then key, at = Target(db, slot, Bags()) end
            local was = db.rideWas and db.rideWas[me] and db.rideWas[me][slot]
            if not key then
                -- put my own back (an off hand a two-hander pushed out waits until I get off)
                if was and not (was.side and on and riding) then
                    if ItemKey(WornLink(slot)) ~= was.put then
                        db.rideWas[me][slot] = nil          -- back to normal, or I changed it myself
                    elseif CanChange() then
                        done[slot] = nil
                        if was.had then
                            local found
                            for _, c in ipairs(Bags()) do
                                if c.key == was.had then
                                    found = true
                                    if not c.locked then FromBag(c, slot); list = nil end
                                    break
                                end
                            end
                            if not found then db.rideWas[me][slot] = nil end          -- it is gone: leave things be
                        else
                            TakeOff(slot); list = nil
                        end
                    end
                end
            elseif not at then
                done[slot] = key
            elseif done[slot] ~= key and (goes[slot] or 0) < 4 and CanChange() then
                goes[slot] = (goes[slot] or 0) + 1
                db.rideWas = db.rideWas or {}; db.rideWas[me] = db.rideWas[me] or {}
                local mine = db.rideWas[me]
                if mine[slot] then mine[slot].put = key
                else mine[slot] = { put = key, had = ItemKey(WornLink(slot)) } end
                local c = Bags()[at]
                if slot == 16 and Where(c.id) == "INVTYPE_2HWEAPON" and WornLink(17) then
                    mine[17] = { put = false, had = ItemKey(WornLink(17)), side = true }
                end
                FromBag(c, slot)
                list = nil
            end
        end
    end
end

-- a duel: my own gear goes back on as soon as one is asked for, while there is still time before the countdown ends.
-- It stays off until the duel is over (or two minutes pass, if the game never says it ended).
local duelUntil = 0
local function Now() return GetTime and GetTime() or 0 end
function addon.RideDuel(on) duelUntil = on and Now() + 120 or 0 end

function addon.CarrotStep()
    local db = addon.GetDB and addon.GetDB()
    if not db or OtherDoesIt() then return end
    local riding = IsMounted and IsMounted() and not (UnitOnTaxi and UnitOnTaxi("player")) and duelUntil <= Now() and true or false
    TrinketStep(db, riding)
    SetStep(db, riding)
end

--------------------------------------------------------------------------------
-- The riding set window: one line for each slot. Drop an item on a line to choose it; right-click to change back.
--------------------------------------------------------------------------------
local function LinkName(link) return type(link) == "string" and link:match("%[(.-)%]") or nil end

function addon.RideDescribe(slot, carried)
    local db = addon.GetDB()
    if slot == 13 or slot == 14 then
        local two = db.mountTrinketTwo == true
        if slot == 13 and not two then return nil, "left alone" end
        local id = (two and slot == 14) and WantedTwo(db) or Wanted(db)
        return id, Name(id)
    end
    local pick = Choices(db)[slot]
    if pick == false then return nil, "left alone" end
    if pick then return pick.id, (LinkName(pick.link) or Name(pick.id)) .. "  |cff6bd16b(your pick)|r" end
    if slot >= 16 then return nil, "-" end
    carried = carried or Carried()
    local key, at = Target(db, slot, carried)
    if not key then return nil, "-" end
    local link = at and carried[at].link or WornLink(slot)
    local _, id = ItemKey(link)
    return id, (LinkName(link) or Name(id)) .. "  |cffb0b0b0(found)|r"
end

local function Again(slot) handled[1], handled[2], done[slot], goes[slot] = false, false, nil, nil end

-- an item dropped on a line becomes that slot's riding item
function addon.RideChoose(slot, id, link)
    local db = addon.GetDB()
    if not (db and id and Fits(id, slot)) then return false end
    if slot == 14 then
        if db.mountTrinketTwo == true then db.mountTrinket2 = id else db.mountTrinket = id ~= CARROT and id or nil end
    elseif slot == 13 then
        if db.mountTrinketTwo ~= true then db.mountTrinket2 = Wanted(db); db.mountTrinketTwo = true end
        db.mountTrinket = id ~= CARROT and id or nil
    else
        local key = ItemKey(link)
        if not key then return false end
        Choices(db, true)[slot] = { key = key, id = id, link = link }
    end
    Again(slot)
    return true
end

-- right-click: my pick goes back to "found"; a found line is left alone, and back again
function addon.RideClear(slot)
    local db = addon.GetDB()
    if not db then return end
    if slot == 13 then
        if db.mountTrinketTwo == true then db.mountTrinket, db.mountTrinket2, db.mountTrinketTwo = db.mountTrinket2 or db.mountTrinket, nil, nil end
    elseif slot == 14 then
        if db.mountTrinketTwo == true then db.mountTrinket2 = nil else db.mountTrinket = nil end
    else
        local c = Choices(db, true)
        if c[slot] == nil then c[slot] = false else c[slot] = nil end
    end
    Again(slot)
end

local window
local function Redraw()
    if not (window and window:IsShown()) then return end
    local db = addon.GetDB()
    local carried = Carried()
    for _, line in ipairs(window.lines) do
        local id, words = addon.RideDescribe(line.slot, carried)
        local icon = id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)))
        line.icon:SetTexture(icon or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
        line.text:SetText(words)
    end
    window.on:SetChecked(db.autoCarrot ~= false)
end

function addon.RideWindow()
    if not window then
        local f = CreateFrame("Frame", ADDON .. "RideSet", UIParent, "BackdropTemplate")
        f:SetSize(340, 62 + #ROWS * 22 + 34)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.04, 0.06, 0.95)
        f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 12, -10); title:SetText("Riding set")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
        local on = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        on:SetSize(24, 24); on:SetPoint("TOPLEFT", 8, -30)
        if EverydayKit and EverydayKit.Tick then EverydayKit.Tick(on) end   -- a glass switch, not a tick box
        on:SetScript("OnClick", function(self) addon.GetDB().autoCarrot = self:GetChecked() and true or false; Redraw() end)
        local words = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        words:SetPoint("LEFT", on, "RIGHT", 2, 0); words:SetText("Change into my riding set when I mount")
        f.on, f.lines = on, {}
        for i, row in ipairs(ROWS) do
            local line = CreateFrame("Button", nil, f)
            line:SetSize(320, 21); line:SetPoint("TOPLEFT", 10, -58 - (i - 1) * 22)
            line:RegisterForClicks("AnyUp")
            line.slot = row[1]
            line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            local label = line:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            label:SetPoint("LEFT", 0, 0); label:SetText(row[2])
            line.icon = line:CreateTexture(nil, "ARTWORK")
            line.icon:SetSize(19, 19); line.icon:SetPoint("LEFT", 68, 0)
            line.text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            line.text:SetPoint("LEFT", 92, 0); line.text:SetWidth(228); line.text:SetJustifyH("LEFT"); line.text:SetWordWrap(false)
            local function Drop()
                local kind, id, link = GetCursorInfo()
                if kind ~= "item" then return false end
                if addon.RideChoose(line.slot, id, link) then ClearCursor() end
                Redraw()
                return true
            end
            line:SetScript("OnReceiveDrag", Drop)
            line:SetScript("OnClick", function(_, button)
                if Drop() then return end
                if button == "RightButton" then addon.RideClear(line.slot); Redraw() end
            end)
            f.lines[i] = line
        end
        local help = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        help:SetPoint("BOTTOM", 0, 8); help:SetWidth(320)
        help:SetText("Drop an item on a line to choose it. Right-click changes it back, or leaves that slot alone.")
        window = f
        f:Hide()
    end
    if window:IsShown() then window:Hide() else window:Show(); Redraw() end
end

--------------------------------------------------------------------------------
-- Why did nothing change? (/rider why)
--------------------------------------------------------------------------------
local function Blocked()
    if InCombatLockdown and InCombatLockdown() or UnitAffectingCombat and UnitAffectingCombat("player") then return "you are in combat" end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return "you are dead" end
    if CursorHasItem and CursorHasItem() then return "you are holding an item on the cursor" end
    if SpellIsTargeting and SpellIsTargeting() then return "a spell is waiting for a target" end
    if UnitCastingInfo and UnitCastingInfo("player") then return "you are casting" end
end

function addon.RideWhy()
    local db = addon.GetDB and addon.GetDB()
    if not db then return { "my settings have not loaded" } end
    local out = {}
    local function Line(text) out[#out + 1] = text end
    if OtherDoesIt() then Line("another of my addons looks after the riding set, so this one does nothing"); return out end
    if db.autoCarrot == false then Line("the riding set is OFF (/rider on turns it on)") end
    if not (IsMounted and IsMounted()) then Line("you are not mounted: the riding set only goes on in the saddle")
    elseif UnitOnTaxi and UnitOnTaxi("player") then Line("you are on a flight path: nothing changes there")
    elseif duelUntil > Now() then Line("a duel was asked for, so your own gear stays on")
    else Line("you are mounted") end
    local blocked = Blocked()
    if blocked then Line("gear cannot be changed right now: " .. blocked) end

    local two = db.mountTrinketTwo == true
    local wants = two and { { Wanted(db), SLOT_A }, { WantedTwo(db), SLOT } } or { { Wanted(db), SLOT } }
    for i, w in ipairs(wants) do
        local id, info, why = w[1], Info(w[1]), nil
        if WornCount(id) >= ((i == 2 and id == Wanted(db)) and 2 or 1) then why = "it is on"
        elseif Count(id) == 0 then why = "you are not carrying it"
        elseif not Usable(id) then why = "it only works in " .. tostring(info and info.area) .. ", and you are not there"
        elseif handled[i] then why = "already put on once this ride, or given up: get off and mount again"
        elseif tried[i] > 0 then why = "tried " .. tried[i] .. " times and the game has not put it on"
        else why = "not on yet" end
        Line("trinket slot " .. w[2] .. ", " .. Name(id) .. ": " .. why)
    end

    local list, found = Carried(), 0
    for _, row in ipairs(ROWS) do
        local slot = row[1]
        if slot ~= 13 and slot ~= 14 then
            local pick = Choices(db)[slot]
            local key, at = Target(db, slot, list)
            if pick == false then Line(row[2] .. ": set to be left alone")
            elseif key then
                found = found + 1
                if not at then Line(row[2] .. ": the riding item is on")
                elseif done[slot] == key then Line(row[2] .. ": put on once and taken off by hand, so it stays off this ride")
                elseif (goes[slot] or 0) >= 4 then Line(row[2] .. ": tried 4 times and the game would not put it on")
                else Line(row[2] .. ": " .. (LinkName(list[at].link) or "an item") .. " is waiting to go on") end
            elseif pick then
                found = found + 1
                Line(row[2] .. ": your pick is not in your bags, is locked, or does not work in this area")
            end
        end
    end
    if found == 0 then Line("no other mount-speed gear or enchants found (drop an item on a line in /rider to choose one)") end
    for _, c in ipairs(list) do
        local r = Ride(c.key, c.link)
        if r and r.speed > 0 and r.boe and not c.bound then Line((LinkName(c.link) or "an item") .. " is skipped: it would bind when equipped") end
    end
    if refused then Line("the game refused a swap: " .. refused) end
    if lastError then Line("error: " .. lastError) end
    return out
end

local frame = CreateFrame("Frame")
local acc, wasMounted = 0, nil
frame:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    -- getting on or off is acted on at once (a dungeon door, a duel, a mob that is already coming), not at the next half-second
    local mounted = IsMounted and IsMounted() and true or false
    if mounted ~= wasMounted then wasMounted = mounted; acc = 0.5 end
    if acc < 0.5 then return end
    acc = 0
    local ok, err = pcall(addon.CarrotStep)
    if not ok then lastError = tostring(err) end
end)
if frame.RegisterEvent then
    for _, e in ipairs({ "DUEL_REQUESTED", "DUEL_FINISHED", "PLAYER_ENTERING_WORLD", "UI_ERROR_MESSAGE" }) do pcall(frame.RegisterEvent, frame, e) end
    frame:SetScript("OnEvent", function(_, event, a, b)
        if event == "UI_ERROR_MESSAGE" then
            if lastEquip and Now() - lastEquip.at < 1.5 then refused = tostring(b or a) end
            return
        end
        if event == "DUEL_REQUESTED" then addon.RideDuel(true) elseif event == "DUEL_FINISHED" then addon.RideDuel(false) end
        acc = 0.5
    end)
end
-- a duel I ask for myself
if hooksecurefunc then pcall(hooksecurefunc, "StartDuel", function() addon.RideDuel(true); acc = 0.5 end) end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Carrot.lua"] = true end end
