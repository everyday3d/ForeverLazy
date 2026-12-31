-- One bag window for everything, with the useful parts of Bagnon:
--   * all your bags in one window (columns you can change), free slots and money
--   * a search box that dims what does not match, coloured borders for quality and quest items
--   * the bank in the same window when you are at the bank
--   * look inside any of your other characters' bags, bank and mail (from what Forever Lazy saved when you played them)
-- It takes over the bag keys and buttons when Bagnon is NOT running (or when you say so). With Bagnon running it stays out of the way
-- and opens only with  /lazy bags.
--   /lazy bags                 open or close the window
--   /lazy bags replace on|off  take over the bag keys and buttons (default: off, the game already has a one-bag view; /lazy bags opens this window anyway)
--   /lazy bags cols <n>        slots per row     /lazy bags scale <n>     size     /lazy bags reset   move it back
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
-- money with the little coin icons. The game's own function is used when it is there; some clients (and some setups) have none,
-- so the icons are written out here and the amount is never shown as a bare number of copper.
function addon.CoinText(copper)
    copper = math.floor(tonumber(copper) or 0)
    if GetCoinTextureString then
        local ok, text = pcall(GetCoinTextureString, copper, 16)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        local ok, text = pcall(C_CurrencyInfo.GetCoinTextureString, copper, 16)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local function Icon(name) return " |TInterface\\MoneyFrame\\UI-" .. name .. "Icon:16:16:2:0|t" end
    local out = {}
    if g > 0 then out[#out + 1] = g .. Icon("Gold") end
    if g > 0 or s > 0 then out[#out + 1] = s .. Icon("Silver") end
    out[#out + 1] = c .. Icon("Copper")
    return table.concat(out, " ")
end
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local function LookClose(b) return addon.Look and addon.Look.SkinClose(b) or b end
if addon.bagsQuiet then return end          -- Bagtastic beside Forever Lazy: these bags stay out of the way
local Print = addon.Print

local function DB() return addon.GetDB() end

local atBank = false                 -- shared by both windows
local function ByCat() local db = addon.GetDB(); return not (db and db.bagsByCategory == false) end
-- the row of text tabs at the top (All, Quest, Equipment...): off by default, the sections in the window already name the kinds
local function TabsOn() local db = addon.GetDB(); return db and db.bagsTabs == true end
-- the named category list down the left: on in Bagtastic unless switched off, a choice in Forever Lazy. tests/bagsidebar.lua
local function SideOn()
    local db = addon.GetDB()
    if not db then return false end
    if db.bagsSide == nil then return ADDON == "Bagtastic" and db.bagsTabs ~= true end
    return db.bagsSide == true
end
local SIDE_W, SIDE_ROW = 176, 22
local SIDE_ICONS = {
    all = "INV_Misc_Bag_08", new = "INV_Misc_Note_01", travel = "INV_Misc_Rune_01", quest = "INV_Misc_Book_09", library = "INV_Misc_Book_11",
    open = "INV_Box_01", shard = "INV_Misc_Gem_Amethyst_02", trinket = "INV_Jewelry_Talisman_07", weapon = "INV_Sword_04",
    armor = "INV_Chest_Chain", elixir = "INV_Potion_32", scroll = "INV_Scroll_01", cloth = "INV_Fabric_Linen_01",
    leather = "INV_Misc_LeatherScrap_03", metal = "INV_Ore_Copper_01", meat = "INV_Misc_Food_14", herb = "INV_Misc_Herb_01",
    enchant = "INV_Enchant_DustStrange", element = "INV_Elemental_Primal_Fire", parts = "INV_Misc_Gear_02",
    food = "INV_Drink_07", potion = "INV_Potion_54", bandage = "INV_Misc_Bandage_Frostweave_Heavy", use = "INV_Potion_93",
    trade = "INV_Misc_Bag_09", reagent = "INV_Misc_Dust_02", recipe = "INV_Scroll_03", gem = "INV_Misc_Gem_01",
    ammo = "INV_Ammo_Arrow_01", bags = "INV_Misc_Bag_10", key = "INV_Misc_Key_03", misc = "INV_Misc_Gear_01",
    junk = "INV_Misc_Bone_01", custom = "INV_Misc_Note_06",
}
local NUMBAGS = NUM_BAG_SLOTS or 4

-- the library books handed in at the Stormwind mage tower (to Garion Wendell or Jennea Cannon): the game does not mark them
-- as quest items until their quest is taken, so they are listed here: { item, hand-in quest, name }
local LIBRARY = {
    { 215824, 79953, "A Ludite's Guide to Caring for Your Demonic Pet" },
    { 220352, 81955, "A Mind of Metal" },
    { 228135, 84398, "A Study of the Light" },
    { 215816, 79949, "A Web of Lies: Debunking Myths and Legends" },
    { 209847, 78145, "Arcanic Systems Manual" },
    { 203754, 79091, "Archmage Antonidas: The Unabridged Autobiography" },
    { 203755, 79092, "Archmage Theocritus' Research Journal" },
    { 210177, 79096, "Ataeric: On Arcane Curiosities" },
    { 213165, 79535, "Basilisks: Should Petrification be Feared?" },
    { 208800, 79097, "Baxtan: On Destructive Magics" },
    { 209845, 78142, "Bewitchments and Glamours" },
    { 220353, 81956, "Conjurer's Codex" },
    { 209849, 78147, "Crimes Against Anatomy" },
    { 215815, 79948, "Defensive Magics 101" },
    { 215817, 79950, "Demons and You" },
    { 220348, 81952, "Everyday Etiquette" },
    { 209851, 78149, "Fury of the Land" },
    { 215683, 79947, "Geomancy: The Stone-Cold Truth" },
    { 209848, 78146, "Goaz Scrolls" },
    { 228136, 84399, "Ka-Boom!" },
    { 220346, 81949, "Legends of the Tidesages" },
    { 228133, 84396, "Magma or Lava?" },
    { 215820, 79951, "Mummies: A Guide to the Unsavory Undead" },
    { 209843, 78124, "Nar'thalas Almanac" },
    { 228141, 84402, "Necromancy 101" },
    { 228134, 84397, "Northern Kalimdor - A Comprehensive Guide" },
    { 208860, 79093, "Rumi of Gnomeregan: The Collected Works" },
    { 209850, 78148, "Runes of the Sorcerer-Kings" },
    { 215822, 79952, "RwlRwlRwlRwl!" },
    { 220345, 81947, "Sanguine Sorcery" },
    { 228140, 84401, "Scourge: Undead Menace or Misunderstood?" },
    { 209846, 78143, "Secrets of the Dreamers" },
    { 220349, 81953, "Stonewrought Design" },
    { 208185, 79095, "The Apothecary's Metaphysical Primer" },
    { 209844, 78127, "The Dalaran Digest" },
    { 228138, 84400, "The Knight and the Lady" },
    { 207972, 79094, "The Lessons of Ta'zo" },
    { 220347, 81951, "The Liminal and the Arcane" },
    { 228132, 84395, "Undead Potatoes" },
    { 220350, 81954, "Venomous Journeys" },
}
local BOOKS = {}
for _, e in ipairs(LIBRARY) do BOOKS[e[1]] = true end

--------------------------------------------------------------------------------
-- My own categories and folded headings (both windows use them). tests/bagcats.lua
--------------------------------------------------------------------------------
local function Trim(s) return (tostring(s or ""):gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function Redraw() if addon.BankWindowRefresh then addon.BankWindowRefresh() end end

local function CustomList()
    local db = DB()
    return db and db.bagsCats or {}
end
local function FindCat(name)
    local want = Trim(name):lower()
    for i, n in ipairs(CustomList()) do if n:lower() == want then return i, n end end
end
-- returns the category's name as stored (an existing one is simply found again)
function addon.BagCatAdd(name)
    local db = DB()
    name = Trim(name)
    if not db or name == "" or #name > 48 then return nil end
    local _, have = FindCat(name)
    if have then return have end
    db.bagsCats = db.bagsCats or {}
    table.insert(db.bagsCats, name)
    Redraw()
    return name
end
function addon.BagCatDelete(name)
    local db = DB()
    local i, have = FindCat(name)
    if not (db and i) then return false end
    table.remove(db.bagsCats, i)
    for id, n in pairs(db.bagsCatItems or {}) do if n == have then db.bagsCatItems[id] = nil end end
    if db.bagsFolded then db.bagsFolded["custom:" .. have] = nil; db.bagsFolded["bank:custom:" .. have] = nil end
    Redraw()
    return true
end
-- name = nil takes the item out of my categories again
function addon.BagCatPut(itemID, name)
    local db = DB()
    if not (db and itemID) then return end
    local _, have = FindCat(name or "")
    db.bagsCatItems = db.bagsCatItems or {}
    db.bagsCatItems[itemID] = have
    if db.bagsKind then db.bagsKind[itemID] = nil end          -- the newest drop decides
    Redraw()
end
-- dragged onto one of the built-in kinds (Potions, Misc and so on); key = nil puts it back where it belongs by itself
function addon.BagKindPut(itemID, key)
    local db = DB()
    if not (db and itemID) then return end
    if db.bagsCatItems then db.bagsCatItems[itemID] = nil end
    db.bagsKind = db.bagsKind or {}
    db.bagsKind[itemID] = key
    Redraw()
end
function addon.BagKindOf(itemID)
    local db = DB()
    return db and itemID and db.bagsKind and db.bagsKind[itemID] or nil
end
-- what I am holding was dropped on a section (its heading, or its line in the list on the left)
function addon.BagDrop(itemID, key)
    local custom = key:match("^custom:(.+)$")
    if custom then addon.BagCatPut(itemID, custom)
    elseif key == "library" then Print(L("only library books go there"))
    elseif key == "free" or key == "new" or key == "all" then addon.BagKindPut(itemID, nil)
    else
        if GetItemInfo and key ~= "junk" and select(3, GetItemInfo(itemID)) == 0 then Print(L("grey items always stay under Junk")) end
        addon.BagKindPut(itemID, key)
    end
end
function addon.BagCatOf(itemID)
    local db = DB()
    local name = db and itemID and db.bagsCatItems and db.bagsCatItems[itemID]
    if name and FindCat(name) then return name end
end
function addon.BagCatNames() return CustomList() end

local function Folded(key)
    local db = DB()
    return db ~= nil and db.bagsFolded ~= nil and db.bagsFolded[key] == true
end
function addon.BagFold(key)
    local db = DB()
    if not db then return end
    db.bagsFolded = db.bagsFolded or {}
    db.bagsFolded[key] = (not db.bagsFolded[key]) or nil
    Redraw()
end

local function CursorItem()
    if not GetCursorInfo then return nil end
    local kind, id = GetCursorInfo()
    if kind == "item" then return id end
end

-- BAGSLOTS BEGIN
-- The bags I have on: where each one sits on my character (this game keeps that function in C_Container), and putting one on or off.
local function BagSlotID(bag)
    if not bag or bag < 1 then return nil end
    local f = (C_Container and C_Container.ContainerIDToInventoryID) or ContainerIDToInventoryID
    if not f then return nil end
    local ok, v = pcall(f, bag)
    return ok and v or nil
end
local function BagFits(bag)
    local slots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local free = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    local ok, n = pcall(slots or error, bag)
    local ok2, f = pcall(free or error, bag)
    return ok and tonumber(n) or 0, ok2 and tonumber(f) or 0
end
-- what I am holding goes into this bag slot: a new bag is put on (swapping the old one out), anything else goes inside
local function BagTake(bag)
    if not CursorItem() then return false end
    if bag == 0 then
        if PutItemInBackpack then PutItemInBackpack() end
    else
        local inv = BagSlotID(bag)
        if inv and PutItemInBag then PutItemInBag(inv) end
    end
    return true
end
local function BagLift(bag)
    local inv = BagSlotID(bag)
    if inv and PickupBagFromSlot and not CursorItem() then PickupBagFromSlot(inv) end
end
local function BagTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local inv = BagSlotID(self.bag)
    local worn = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
    if worn then GameTooltip:SetInventoryItem("player", inv)
    else GameTooltip:SetText(self.bag == 0 and L("Backpack") or L("Empty bag slot")) end
    if self.bag == 0 or worn then
        local n, free = BagFits(self.bag)
        GameTooltip:AddLine(string.format(L("%d of %d slots free"), free, n), 1, 0.82, 0)
        GameTooltip:AddLine(L("Click to show or hide what is in it"), 1, 1, 1)
    end
    if self.bag > 0 then
        GameTooltip:AddLine(worn and L("Drop a new bag here to swap it") or L("Drop a bag here to put it on"), 0.5, 1, 0.5)
        if worn then GameTooltip:AddLine(L("Drag it off to take it out (empty it first)"), 0.7, 0.7, 0.7) end
    end
    GameTooltip:Show()
end
-- BAGSLOTS END

-- a small box to name a new category in; an item I was holding goes straight into it
local nameBox
local function AskName(itemID)
    if not nameBox then
        local f = CreateFrame("Frame", "ForeverBagtasticCatName", UIParent, "BackdropTemplate")
        f:SetSize(260, 74)
        f:SetPoint("CENTER", 0, 120)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.04, 0.06, 0.97)
        if addon.Look then addon.Look.Backdrop(f, 0.97) end
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", 0, -10)
        title:SetText(L("Name your new category, then press Enter"))
        f.edit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        if addon.Look and addon.Look.SkinEdit then addon.Look.SkinEdit(f.edit) end; f.edit:SetSize(220, 20)
        f.edit:SetPoint("BOTTOM", 2, 16)
        f.edit:SetMaxLetters(24)
        f.edit:SetAutoFocus(true)
        f.edit:SetScript("OnEnterPressed", function(self)
            local name = addon.BagCatAdd(self:GetText())
            if name and f.item then addon.BagCatPut(f.item, name) end
            f:Hide()
        end)
        f.edit:SetScript("OnEscapePressed", function() f:Hide() end)
        if UISpecialFrames then do local n = "ForeverBagtasticCatName"; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end end
        nameBox = f
    end
    nameBox.item = itemID
    nameBox.edit:SetText("")
    nameBox:Show()
    nameBox.edit:SetFocus()
end

-- stacks split by hand (by our box, the game's splitter or anything else): auto sort waits until the window is closed
local splitHold = false
if hooksecurefunc and C_Container and C_Container.SplitContainerItem then
    hooksecurefunc(C_Container, "SplitContainerItem", function() splitHold = true end)
end

--------------------------------------------------------------------------------
-- Smart search: a name, or what the thing is ("epic", "food", "boe", "ring", "quest"). Several words must all fit.
--------------------------------------------------------------------------------
local QUALITY_WORDS = { [0] = "poor junk gray grey", "common white", "uncommon green", "rare blue", "epic purple", "legendary orange" }
local SLOT_WORDS = {
    INVTYPE_HEAD = "head helm", INVTYPE_NECK = "neck necklace amulet", INVTYPE_SHOULDER = "shoulder", INVTYPE_BODY = "shirt",
    INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest robe", INVTYPE_WAIST = "waist belt", INVTYPE_LEGS = "legs pants",
    INVTYPE_FEET = "feet boots", INVTYPE_WRIST = "wrist bracers", INVTYPE_HAND = "hands gloves", INVTYPE_FINGER = "finger ring",
    INVTYPE_TRINKET = "trinket", INVTYPE_CLOAK = "back cloak", INVTYPE_SHIELD = "shield offhand", INVTYPE_HOLDABLE = "offhand",
    INVTYPE_WEAPON = "weapon onehand", INVTYPE_2HWEAPON = "weapon twohand", INVTYPE_WEAPONMAINHAND = "weapon mainhand",
    INVTYPE_WEAPONOFFHAND = "weapon offhand", INVTYPE_RANGED = "weapon ranged", INVTYPE_RANGEDRIGHT = "weapon ranged",
    INVTYPE_THROWN = "weapon thrown", INVTYPE_TABARD = "tabard", INVTYPE_BAG = "bag",
}

-- everything that can be said about one item, in small letters
local function Tags(info, category)
    local out = { category or "" }
    local ref = info.itemID or info.hyperlink
    local quality, kind, sub, loc, bind, _
    if ref and GetItemInfo then _, _, quality, _, _, kind, sub, _, loc, _, _, _, _, bind = GetItemInfo(ref) end
    quality = info.quality or quality
    out[#out + 1] = quality and QUALITY_WORDS[quality] or ""
    out[#out + 1] = kind or ""
    out[#out + 1] = sub or ""
    if loc and loc ~= "" then
        out[#out + 1] = SLOT_WORDS[loc] or ""
        out[#out + 1] = type(_G[loc]) == "string" and _G[loc] or ""
    end
    if info.isBound then out[#out + 1] = "soulbound bound"
    elseif bind == 2 then out[#out + 1] = "boe" end
    return table.concat(out, " "):lower()
end

-- does what was typed fit? The whole of it inside the name, or each word inside the name or starting a tag
function addon.BagSearchHit(search, name, tags)
    name = (name or ""):lower()
    if name:find(search, 1, true) then return true end
    local all = " " .. (tags or ""):gsub("%p", " ")
    local any
    for word in search:gmatch("%S+") do
        any = true
        if not (name:find(word, 1, true) or (#word >= 3 and all:find(" " .. word, 1, true))) then return false end
    end
    return any or false
end
-- Everything below (up to the end of "Open, close") is ONE bag window. At the bank there are two of them side by side:
-- the main one shows my bags, the second (isBank) shows the bank, so things can be moved from one to the other.
local function NewWindow(id, isBank)
local GN = (id == 1) and "" or tostring(id)          -- keeps the global frame names apart
local SZ, GAP = 37, 3
local catFilter = nil       -- nil = everything, otherwise a key of CATS
local CategoryOf             -- defined further down
-- the categories: each one is a tab and a section, and only exists while you carry something of that kind
local CATS = {
    { key = "all",     text = "All" },
    { key = "new",     text = "New" },          -- must stay the first section
    { key = "travel",  text = "Travel" },
    { key = "quest",   text = "Quest" },
    { key = "library", text = "Library books" },
    { key = "open",    text = "Open me" },
    { key = "shard",   text = "Soul Shards" },
    { key = "trinket", text = "Trinkets" },
    { key = "weapon",  text = "Weapons" },
    { key = "armor",   text = "Armor" },
    { key = "food",    text = "Food & drink" },
    { key = "potion",  text = "Potions" },
    { key = "elixir",  text = "Elixirs & flasks" },
    { key = "scroll",  text = "Scrolls" },
    { key = "bandage", text = "Bandages" },
    { key = "use",     text = "Consumables" },
    { key = "cloth",   text = "Cloth" },
    { key = "leather", text = "Leather" },
    { key = "metal",   text = "Metal & stone" },
    { key = "meat",    text = "Meat & cooking" },
    { key = "herb",    text = "Herbs" },
    { key = "enchant", text = "Enchanting" },
    { key = "element", text = "Elemental" },
    { key = "parts",   text = "Parts & explosives" },
    { key = "trade",   text = "Trade goods" },
    { key = "reagent", text = "Reagents" },
    { key = "recipe",  text = "Recipes" },
    { key = "gem",     text = "Gems" },
    { key = "ammo",    text = "Ammo" },
    { key = "bags",    text = "Bags" },
    { key = "key",     text = "Keys" },
    { key = "misc",    text = "Misc" },
    { key = "junk",    text = "Junk" },
}
local function CatWords(key)
    if not key then return "" end
    for _, c in ipairs(CATS) do if c.key == key then return c.text .. " " .. L(c.text) end end
    return (key:gsub("^custom:", ""))
end
local function CatMatch(info, bag, slot)
    if not catFilter or catFilter == "all" then return true end
    if not info then return false end
    return CategoryOf({ info = info, bag = bag, slot = slot }) == catFilter
end
local frame, buttons, bagFrames, offButtons = nil, {}, {}, {}
-- A fight only stops the window being drawn when the game has really locked it (it protects a frame that holds secure buttons).
-- Where it has not, the bags open, lay out and size in combat as they do any other time.
local function Locked()
    if not (InCombatLockdown and InCombatLockdown()) then return false end
    return not (frame and frame.IsProtected) or (frame:IsProtected() and true or false)
end
local view = { char = nil, place = "bags" }     -- char nil = me
local searchText = ""
local btnCount = 0
local dirty, layoutNeeded = true, true

--------------------------------------------------------------------------------
-- Which bags
--------------------------------------------------------------------------------
local function BagList()
    local list = {}
    for b = 0, NUMBAGS do list[#list + 1] = b end
    local reagent = NUM_REAGENTBAG_SLOTS or 0
    for b = NUMBAGS + 1, NUMBAGS + reagent do list[#list + 1] = b end
    return list
end
local function BankList()
    if addon.BankContainerIds then return addon.BankContainerIds() end          -- Inventory.lua: the bank's real containers
    local list = { -1 }
    local first = NUMBAGS + (NUM_REAGENTBAG_SLOTS or 0) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do list[#list + 1] = b end
    return list
end

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function SlotInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" then return info end
        return nil
    end
    if GetContainerItemInfo then
        local icon, count, locked, quality, _, lootable, link = GetContainerItemInfo(bag, slot)
        if icon then return { iconFileID = icon, stackCount = count, isLocked = locked, quality = quality, hyperlink = link, hasLoot = lootable } end
    end
    return nil
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------
local Refresh

local function Cols() return math.max(4, math.min(24, (DB() and DB().bagsCols) or 10)) end

local function SavePos()
    local db = DB()
    if not (db and frame) or isBank then return end
    local p, _, rp, x, y = frame:GetPoint(1)
    db.bagsPos = { p, rp, x, y }
end

local function Button(text, w, onClick, tip)
    local b = LookSkin(CreateFrame("Button", nil, frame, "UIPanelButtonTemplate"))
    b:SetSize(w, 20)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(tip); GameTooltip:Show() end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

local function CharList()
    local out = {}
    local root = addon.GetRoot and addon.GetRoot()
    local inv = root and root.inv or {}
    local me = (UnitName("player") or "?")
    local mine = addon.InventoryKey and addon.InventoryKey()          -- (asked first: it may move my own filing)
    -- a name filed with no realm ("Tank-") is a second copy only when the same name also has one with a realm. Some
    -- servers give no realm name at all, and then it is the only copy
    local withRealm = {}
    for k, c in pairs(inv) do
        if type(c) == "table" and c.name and k:sub(-1) ~= "-" then withRealm[c.full or c.name] = true end
    end
    for k, c in pairs(inv) do
        if type(c) == "table" and not (k:sub(-1) == "-" and withRealm[c.full or c.name]) then
            local isMe; if mine then isMe = k == mine else isMe = c.name == me end
            out[#out + 1] = { key = k, name = c.full or c.name or k, class = c.class, me = isMe }
        end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        return a.name < b.name
    end)
    return out
end

-- lowest quality that gets a coloured border: -1 = none, 0 = grey and up, 1 = white and up, 2 = green and up (default), 3 = blue and up
local function BorderMin()
    local v = DB() and DB().bagsBorderMin
    if v == nil then return 2 end
    return v
end
local BORDER_NAMES = { [-1] = "none", [0] = "all items", [1] = "common and up", [2] = "uncommon and up", [3] = "rare and up" }

local BORDER_TINTS = { [-1] = { 0.6, 0.64, 0.7 }, [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0.25, 0.6, 1 } }

-- the settings panel's own pieces
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local PANEL_W = 256
local function Accent() return BoxerUIAccent or { 0.31, 0.82, 0.77 } end
local function Round(f, r, g, b, a, er, eg, eb, ea)
    if not f.SetBackdrop and Mixin and BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) end
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(r, g, b, a)
    f:SetBackdropBorderColor(er, eg, eb, ea)
    if EverydayRound then EverydayRound(f, 12) end
end

local function SettingsPanel(owner)
    local panel = CreateFrame("Frame", nil, owner, "BackdropTemplate")
    local c = Accent()
    panel:SetPoint("TOPRIGHT", owner, "TOPLEFT", -4, 0)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    Round(panel, 0.04, 0.05, 0.09, 0.97, c[1], c[2], c[3], 0.7)
    panel:Hide()
    -- it always goes away with the bag window, and is its own top layer so it never hides behind it
    panel:SetFrameStrata("DIALOG")
    owner:HookScript("OnHide", function() panel:Hide() end)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -11)
    title:SetText("Bag settings")
    local stripe = panel:CreateTexture(nil, "ARTWORK")
    stripe:SetColorTexture(c[1], c[2], c[3], 0.8)
    stripe:SetPoint("TOPLEFT", 14, -31); stripe:SetSize(PANEL_W - 28, 2)

    local y, rows = 40, {}
    local function Changed()
        for _, r in ipairs(rows) do r.update() end
        if panel.after then panel.after() end
    end
    local function Line(name, icon, click)
        local b = CreateFrame("Button", nil, panel)
        b.tile = true                                   -- BoxerUI's own skin leaves it alone
        b:SetSize(PANEL_W - 16, 26)
        b:SetPoint("TOPLEFT", 8, -y)
        y = y + 28
        Round(b, 1, 1, 1, 0.05, 1, 1, 1, 0.08)
        local over = b:CreateTexture(nil, "HIGHLIGHT")
        over:SetColorTexture(c[1], c[2], c[3], 0.14)
        over:SetPoint("TOPLEFT", 2, -2); over:SetPoint("BOTTOMRIGHT", -2, 2)
        local pic = b:CreateTexture(nil, "ARTWORK")
        pic:SetSize(18, 18); pic:SetPoint("LEFT", 6, 0)
        pic:SetTexture("Interface\\Icons\\" .. icon)
        pic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local words = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        words:SetPoint("LEFT", pic, "RIGHT", 8, 0)
        words:SetText(name)
        b:SetScript("OnClick", function() click(); Changed() end)
        return b
    end

    function panel:Head(text)
        local s = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s:SetPoint("TOPLEFT", 14, -(y + 3))
        s:SetText(text)
        s:SetTextColor(c[1], c[2], c[3])
        y = y + 19
    end

    -- on or off: a pill with a round knob that slides
    function panel:Switch(name, icon, get, click)
        local b = Line(name, icon, click)
        local parts = {}
        local function Piece(tex, w, h, point, x)
            local t = b:CreateTexture(nil, "ARTWORK")
            t:SetTexture(tex); t:SetSize(w, h); t:SetPoint(point, b, "RIGHT", x, 0)
            parts[#parts + 1] = t
            return t
        end
        Piece(CIRCLE, 16, 16, "LEFT", -42)
        Piece(CIRCLE, 16, 16, "RIGHT", -8)
        Piece("Interface\\Buttons\\WHITE8X8", 18, 16, "LEFT", -34)
        local knob = b:CreateTexture(nil, "OVERLAY")
        knob:SetTexture(CIRCLE); knob:SetSize(12, 12)
        b.update = function()
            local on = get() and true or false
            for _, t in ipairs(parts) do
                if on then t:SetVertexColor(c[1] * 0.85, c[2] * 0.85, c[3] * 0.85) else t:SetVertexColor(0.24, 0.26, 0.33) end
            end
            knob:ClearAllPoints()
            knob:SetPoint("CENTER", b, "RIGHT", on and -16 or -34, 0)
            knob:SetVertexColor(on and 1 or 0.72, on and 1 or 0.74, on and 1 or 0.8)
        end
        b.update()
        rows[#rows + 1] = b
    end

    -- one of several: the current one on a chip at the right; a click moves to the next
    function panel:Choice(name, icon, get, click)
        local b = Line(name, icon, click)
        local chip = CreateFrame("Frame", nil, b)
        chip:SetSize(104, 18)
        chip:SetPoint("RIGHT", -5, 0)
        Round(chip, c[1], c[2], c[3], 0.18, c[1], c[2], c[3], 0.55)
        local value = chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        value:SetPoint("CENTER")
        b.update = function()
            local text, tint = get()
            value:SetText(text)
            if tint then value:SetTextColor(tint[1], tint[2], tint[3]) else value:SetTextColor(1, 1, 1) end
        end
        b.update()
        rows[#rows + 1] = b
    end

    function panel:Action(text, click)
        local b = CreateFrame("Button", nil, panel)
        b.tile = true
        b:SetSize(PANEL_W - 16, 24)
        b:SetPoint("TOPLEFT", 8, -y)
        y = y + 28
        Round(b, c[1], c[2], c[3], 0.22, c[1], c[2], c[3], 0.6)
        local over = b:CreateTexture(nil, "HIGHLIGHT")
        over:SetColorTexture(c[1], c[2], c[3], 0.18)
        over:SetPoint("TOPLEFT", 2, -2); over:SetPoint("BOTTOMRIGHT", -2, 2)
        local s = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        s:SetPoint("CENTER"); s:SetText(text)
        b:SetScript("OnClick", click)
    end

    function panel:Finish(note)
        local s = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        s:SetPoint("TOPLEFT", 14, -(y + 2))
        s:SetWidth(PANEL_W - 28)
        s:SetJustifyH("LEFT")
        s:SetText(note)
        panel:SetSize(PANEL_W, y + 34)
    end

    function panel:Update()
        for _, r in ipairs(rows) do r.update() end
    end
    return panel
end
local function BuildNow()
    frame = CreateFrame("Frame", "ForeverBagtasticFrame" .. GN, UIParent, "BackdropTemplate")
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos() end)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    frame:SetBackdropColor(0.04, 0.04, 0.06, (DB() and DB().bagsAlpha) or 0.92)
    frame:SetBackdropBorderColor(0.6, 0.6, 0.7, 1)
    if addon.Look then addon.Look.Backdrop(frame, (DB() and DB().bagsAlpha) or 0.92) end
    local pos = DB() and DB().bagsPos
    if isBank then
        frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -80, 110)      -- placed beside the bag window each time the bank opens
    elseif pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -80, 110) end
    frame:SetScale((DB() and DB().bagsScale) or 1)
    if UISpecialFrames then do local n = "ForeverBagtasticFrame" .. GN; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end end
    frame:Hide()
    frame:HookScript("OnHide", function() splitHold = false end)
    -- closing my bags counts as having looked at what was new
    if not isBank then frame:HookScript("OnHide", function() if addon.AllItemsSeen then addon.AllItemsSeen() end end) end

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 10, -9)

    local close = LookClose(CreateFrame("Button", nil, frame, "UIPanelCloseButton"))
    close:SetPoint("TOPRIGHT", 2, 2)

    -- who and where
    frame.who = Button("Character", 80, function()
        GameTooltip:Hide()
        local menu = frame.charMenu
        if menu and menu:IsShown() then menu:Hide(); return end
        if not menu then
            menu = CreateFrame("Frame", nil, frame, "BackdropTemplate")
            menu.rows = {}
            menu:SetFrameStrata("FULLSCREEN_DIALOG")          -- over the map and anything else that is open
            menu:SetFrameLevel(200)
            menu:SetToplevel(true)
            menu:SetClampedToScreen(true)
            menu:EnableMouse(true)
            menu:SetPoint("TOPLEFT", frame.who, "BOTTOMLEFT", 0, -4)
            Round(menu, 0.04, 0.05, 0.09, 0.98, 0.31, 0.82, 0.77, 0.7)
            menu.note = menu:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            menu.note:SetWidth(196); menu.note:SetJustifyH("LEFT")
            menu.note:SetText(L("Log into another character once and it shows here."))
            frame:HookScript("OnHide", function() menu:Hide() end)
            frame.charMenu = menu
        end
        local list = CharList()
        for i, c in ipairs(list) do
            local row = menu.rows[i]
            if not row then
                row = CreateFrame("Button", nil, menu)
                row.tile = true
                row:SetSize(204, 24)
                row:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 26)
                Round(row, 1, 1, 1, 0.05, 1, 1, 1, 0.08)
                local over = row:CreateTexture(nil, "HIGHLIGHT")
                over:SetColorTexture(0.31, 0.82, 0.77, 0.16)
                over:SetPoint("TOPLEFT", 3, -3); over:SetPoint("BOTTOMRIGHT", -3, 3)
                row.words = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                row.words:SetPoint("LEFT", 10, 0)
                menu.rows[i] = row
            end
            local showing = (c.me and view.char == nil) or view.char == c.key
            row.words:SetText(c.name .. (c.me and " (you)" or ""))
            local tint = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
            if tint then row.words:SetTextColor(tint.r, tint.g, tint.b) else row.words:SetTextColor(1, 1, 1) end
            if row.SetBackdropColor then
                if showing then row:SetBackdropColor(0.31, 0.82, 0.77, 0.3) else row:SetBackdropColor(1, 1, 1, 0.05) end
            end
            row:SetScript("OnClick", function()
                if c.me then view.char = nil else view.char = c.key end
                menu:Hide()
                layoutNeeded = true
                Refresh()
            end)
            row:Show()
        end
        for i = #list + 1, #menu.rows do menu.rows[i]:Hide() end
        local high = 16 + #list * 26
        local alone = #list < 2
        menu.note:SetShown(alone)
        if alone then
            menu.note:ClearAllPoints(); menu.note:SetPoint("TOPLEFT", 12, -high + 4)
            high = high + 30
        end
        menu:SetSize(220, high)
        menu:Show()
    end, "See another character's bags (from what was saved when you played them)")
    frame.who:SetPoint("TOPLEFT", 10, -28)

    -- where I am looking: three tabs, the one showing lit up
    frame.places = {}
    local after = frame.who
    for i, p in ipairs({
        { "bags", "Bags", 50, "What I am carrying" },
        { "bank", "Bank", 50, "The bank: live at a banker, as last seen anywhere else" },
        { "mail", "Mail", 46, "What was waiting in the mailbox when I last looked" },
    }) do
        local key = p[1]
        local tab = Button(p[2], p[3], function()
            view.place = key
            layoutNeeded = true
            Refresh()
        end, p[4])
        tab.tile = true                 -- its colours say which one is showing: BoxerUI's skin leaves it alone
        tab:SetPoint("LEFT", after, "RIGHT", i == 1 and 4 or 2, 0)
        tab.place = key
        frame.places[i] = tab
        after = tab
    end

    frame.sort = Button("Sort", 44, function()
        if view.char then return end
        if InCombatLockdown() then return end
        local f = (C_Container and C_Container.SortBags) or SortBags
        if view.place == "bank" then f = (C_Container and C_Container.SortBankBags) or SortBankBags or f end
        if f then pcall(f) end
    end, "Tidy the items up")
    frame.sort:SetPoint("LEFT", after, "RIGHT", 4, 0)

    -- settings: a glass panel beside the window, with a switch for each on/off thing and a chip for each choice
    local panel = SettingsPanel(frame)
    frame.panel = panel
    panel:Head("Sorting")
    panel:Switch("Auto sort", "INV_Misc_Gear_01", function() return DB().bagsAutoSort ~= false end,
        function() if DB().bagsAutoSort == false then DB().bagsAutoSort = nil else DB().bagsAutoSort = false end end)
    panel:Choice("Layout", "INV_Misc_Note_01", function() return ByCat() and "by category" or "bag order" end,
        function() DB().bagsByCategory = ByCat() and false or nil end)
    -- new style: the category list down the left. Old style: the window as it was, with tabs on top if wanted
    panel:Choice("Style", "INV_Misc_Spyglass_03", function() return SideOn() and "new" or "old" end,
        function() DB().bagsSide = not SideOn(); catFilter = nil end)
    panel:Switch("Old style tabs on top", "INV_Misc_Book_09", TabsOn, function()
        local tabs = not TabsOn()
        DB().bagsTabs = tabs or nil
        if tabs then DB().bagsSide = false end          -- tabs belong to the old style
        catFilter = nil
    end)
    panel:Action("Add a category...", function() panel:Hide(); AskName() end)
    panel:Head("Looks")
    panel:Choice("Item size", "INV_Misc_Spyglass_02", function() return tostring(SZ) end,
        function() local v = (DB().bagsItemSize or 37) + 5; if v > 47 then v = 27 end; DB().bagsItemSize = v end)
    panel:Choice("Background", "INV_Fabric_Silk_01", function() return math.floor(((DB().bagsAlpha or 0.92) * 100) + 0.5) .. "%" end,
        function() local v = (DB().bagsAlpha or 0.92); v = (v >= 0.99) and 0.4 or (v < 0.6 and 0.7 or (v < 0.9 and 0.92 or 1)); DB().bagsAlpha = v; frame:SetBackdropColor(0.04, 0.04, 0.06, v) end)
    panel:Choice("Border colours", "INV_Misc_Gem_Emerald_02", function()
        local v = BorderMin()
        return BORDER_NAMES[v], BORDER_TINTS[v]
    end, function() local v = BorderMin() + 1; if v > 3 then v = -1 end; DB().bagsBorderMin = v end)
    panel:Switch("Quest item border", "INV_Misc_Coin_02", function() return DB().bagsQuestBorder ~= false end,
        function() if DB().bagsQuestBorder == false then DB().bagsQuestBorder = nil else DB().bagsQuestBorder = false end end)
    panel:Switch("Item level on gear", "INV_Chest_Plate04", function() return DB().bagsItemLevel ~= false end,
        function() if DB().bagsItemLevel == false then DB().bagsItemLevel = nil else DB().bagsItemLevel = false end end)
    panel:Switch("New item glow", "Spell_Holy_HolyBolt", function() return DB().bagsNewGlow == true end,
        function() DB().bagsNewGlow = DB().bagsNewGlow ~= true end)
    panel:Switch("New section", "INV_Box_01", function() return DB().bagsNewSection ~= false end,
        function() if DB().bagsNewSection == false then DB().bagsNewSection = nil else DB().bagsNewSection = false end end)
    panel:Head("The game's bags")
    panel:Switch("Replace game bags", "INV_Misc_Bag_08", function() return DB().bagsReplace == true end, function()
        if DB().bagsReplace == true then DB().bagsReplace = nil else DB().bagsReplace = true end
        if addon.BagSyncWrappers then addon.BagSyncWrappers(true) end
    end)
    panel:Finish(L("off = the game's own bags (/lazy bags opens this window)"))
    panel.after = function() layoutNeeded = true; Refresh() end
    frame.gear = Button("...", 24, function()
        GameTooltip:Hide()      -- it would sit on top of the panel
        if panel:IsShown() then panel:Hide() else panel:Update(); panel:Show() end
    end, "Settings: auto sort, border colours, replacing the game's bags")
    frame.gear:SetPoint("LEFT", frame.sort, "RIGHT", 4, 0)
    -- quest items left over from quests I have finished: the list of them, to delete
    frame.leftover = Button("Leftovers", 78, function()
        GameTooltip:Hide()
        if addon.ShowLeftovers then addon.ShowLeftovers() end
    end, "Leftover quest items: see the ones you no longer need, and delete them")
    frame.leftover:SetPoint("LEFT", frame.gear, "RIGHT", 4, 0)
    if isBank then
        -- the bank window is just the bank: no character / place / settings buttons
        frame.who:Hide(); frame.gear:Hide(); frame.leftover:Hide(); for _, tab in ipairs(frame.places) do tab:Hide() end
        frame.sort:ClearAllPoints(); frame.sort:SetPoint("TOPLEFT", 10, -28)
        -- closing it (Esc or the X) leaves the bank, like the game's own bank window does
        frame:HookScript("OnHide", function() if atBank and CloseBankFrame then pcall(CloseBankFrame) end end)
        -- along the bottom: put in what the bank already has a stack of, and the finished quest items lying in here
        frame.bankLeft = Button("Leftovers", 78, function()
            GameTooltip:Hide()
            if addon.ShowLeftovers then addon.ShowLeftovers(true) end
        end, "Leftover quest items in your bank: see them, and delete them")
        frame.bankLeft:SetPoint("BOTTOMRIGHT", -10, 5)
        frame.alike = Button("Alike Items", 88, function()
            if addon.MoveAlike then addon.MoveAlike() end
        end)
        frame.alike:SetPoint("RIGHT", frame.bankLeft, "LEFT", -4, 0)
        -- pointing at it lights up, in my bags, what would go
        frame.alike:SetScript("OnEnter", function(self)
            local moves = addon.AlikePlan and addon.AlikePlan() or {}
            if addon.BagGlow then addon.BagGlow(moves) end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(#moves == 0 and "Nothing in your bags matches what is in here"
                or ("Put away the " .. #moves .. " stacks lit up in your bags"))
            GameTooltip:Show()
        end)
        frame.alike:SetScript("OnLeave", function() GameTooltip:Hide(); if addon.BagGlow then addon.BagGlow({}) end end)
    end

    frame.less = Button("-", 22, function() DB().bagsCols = math.max(4, Cols() - 1); layoutNeeded = true; Refresh() end, "Fewer slots per row")
    frame.more = Button("+", 22, function() DB().bagsCols = math.min(24, Cols() + 1); layoutNeeded = true; Refresh() end, "More slots per row")
    frame.more:SetPoint("TOPRIGHT", -28, -28)
    frame.less:SetPoint("RIGHT", frame.more, "LEFT", -2, 0)

    frame.search = CreateFrame("EditBox", "ForeverBagtasticSearch" .. GN, frame, "InputBoxTemplate")
    if addon.Look and addon.Look.SkinEdit then addon.Look.SkinEdit(frame.search) end; frame.search:SetSize(120, 18)
    frame.search:SetAutoFocus(false)
    frame.search:SetPoint("RIGHT", frame.less, "LEFT", -8, 0)
    frame.search:SetScript("OnTextChanged", function(self)
        searchText = (self:GetText() or ""):lower()
        layoutNeeded = true
        if frame.scroll then frame.scroll:SetVerticalScroll(0) end
        Refresh(true)
    end)
    frame.search:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Search"))
        GameTooltip:AddLine(L("A name, or what it is: epic, food, boe, ring, quest"), 1, 1, 1)
        GameTooltip:AddLine(L("Put words together: rare ring"), 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    frame.search:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    frame.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- the category buttons (like Bagnon's sidebar): show only one kind of item
    frame.cats = {}
    local prevCat
    -- plain text tabs with an underline under the chosen one (no chunky buttons)
    local function PaintTabs()
        for _, t in ipairs(frame.cats) do
            local on = t.key == (catFilter or "all")
            t.label:SetTextColor(on and 1 or 0.65, on and 0.82 or 0.65, on and 0.2 or 0.7)
            t.line:SetShown(on)
        end
    end
    for _, c in ipairs(CATS) do
        local b = CreateFrame("Button", nil, frame)
        b.key = c.key
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.label:SetPoint("CENTER")
        b.label:SetText(c.text)
        b:SetSize(b.label:GetStringWidth() + 4, 16)
        b.line = b:CreateTexture(nil, "ARTWORK")
        b.line:SetColorTexture(1, 0.82, 0.2, 0.9)
        b.line:SetHeight(1)
        b.line:SetPoint("BOTTOMLEFT", 0, 0)
        b.line:SetPoint("BOTTOMRIGHT", 0, 0)
        b:SetScript("OnClick", function()
            catFilter = (c.key == "all") and nil or c.key
            PaintTabs()
            Refresh(true)
        end)
        b:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1) end)
        b:SetScript("OnLeave", PaintTabs)
        if prevCat then b:SetPoint("LEFT", prevCat, "RIGHT", 10, 0) else b:SetPoint("TOPLEFT", 12, -54) end
        frame.cats[#frame.cats + 1] = b
        prevCat = b
    end
    PaintTabs()

    -- the named list down the left: click one to see only that kind; drop an item on one of mine to file it there
    local side = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    side:SetPoint("TOPLEFT", 8, -52)
    side:SetWidth(SIDE_W - 8)
    Round(side, 0.04, 0.05, 0.09, 0.9, 0.31, 0.82, 0.77, 0.28)          -- the window's own glass, solid enough to read over a busy world
    side:Hide()
    frame.side, frame.sideRows = side, {}
    local function PickSide(row)
        local held = CursorItem()
        if held then
            addon.BagDrop(held, row.key)
            if ClearCursor then ClearCursor() end
            return
        end
        catFilter = (row.key ~= "all") and row.key or nil
        layoutNeeded = true
        frame.scroll:SetVerticalScroll(0)
        if Locked() then Print(L("the bags re-arrange when the fight is over")) end
        Refresh()
    end
    frame.SideRow = function(i)
        local row = frame.sideRows[i]
        if row then return row end
        row = CreateFrame("Button", nil, side)
        row:SetSize(SIDE_W - 14, SIDE_ROW)
        row:SetPoint("TOPLEFT", 3, -3 - (i - 1) * SIDE_ROW)
        row.back = row:CreateTexture(nil, "BACKGROUND")
        row.back:SetAllPoints()
        row.back:SetColorTexture(0.2, 0.84, 0.75, 0.22)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", 4, 0)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.count:SetPoint("RIGHT", -4, 0)
        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.count:SetTextColor(0.65, 0.74, 0.80)
        row.label:SetShadowColor(0, 0, 0, 1)
        row.label:SetShadowOffset(1, -1)
        row.label:SetPoint("LEFT", 25, 0)
        row.label:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row:SetScript("OnClick", PickSide)
        row:SetScript("OnReceiveDrag", PickSide)
        frame.sideRows[i] = row
        return row
    end
    -- picking Library books: every book there is, ticked once handed in (by this character)
    local function HandedIn(quest)
        local f = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
        if not f then return false end
        local ok, done = pcall(f, quest)
        return ok and done == true
    end
    local function Done(quest, theirs)
        if theirs == nil then return HandedIn(quest) end
        return theirs and theirs[quest] == true or false
    end
    local function BooksDone(theirs)
        if theirs == false then return "?" end
        local n = 0
        for _, e in ipairs(LIBRARY) do if Done(e[2], theirs) then n = n + 1 end end
        return n
    end
    -- kept with my other things, so my reading list can be looked at from another character
    frame.SaveBooks = function()
        local root = addon.GetRoot and addon.GetRoot()
        local me = root and root.inv and addon.InventoryKey and root.inv[addon.InventoryKey()]
        if not me then return end
        local done = {}
        for _, e in ipairs(LIBRARY) do if HandedIn(e[2]) then done[e[2]] = true end end
        me.books = done
    end
    local bookRows, bookTitle = {}, nil
    frame.HideBooks = function()
        for _, row in ipairs(bookRows) do row:Hide() end
        if bookTitle then bookTitle:Hide() end
    end
    -- under the books I carry; returns the new height and width of what is in the window
    frame.DrawBooks = function(y, width, carried, theirs)
        local ROW = 18
        local across = (width >= 520) and 2 or 1          -- the window keeps its size: the list fits it, and scrolls
        local COL = math.floor(width / across)
        if not bookTitle then
            bookTitle = frame.body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        end
        bookTitle:ClearAllPoints()
        bookTitle:SetPoint("TOPLEFT", 2, -(y + 2))
        bookTitle:SetText(string.format(L("%s / %d completed"), BooksDone(theirs), #LIBRARY) .. (theirs == false and ("  -  " .. L("log into them once to save their reading list")) or ""))
        bookTitle:Show()
        y = y + 22
        local half = math.ceil(#LIBRARY / across)
        for i, e in ipairs(LIBRARY) do
            local row = bookRows[i]
            if not row then
                row = CreateFrame("Button", nil, frame.body)

                -- a gold glow that breathes behind a book waiting to be handed in
                row.glow = row:CreateTexture(nil, "BACKGROUND")
                row.glow:SetAllPoints()
                row.glow:SetColorTexture(1, 0.78, 0.15, 0.4)
                if row.glow.CreateAnimationGroup then
                    row.pulse = row.glow:CreateAnimationGroup()
                    local fade = row.pulse:CreateAnimation("Alpha")
                    fade:SetFromAlpha(1); fade:SetToAlpha(0.15); fade:SetDuration(0.7)
                    row.pulse:SetLooping("BOUNCE")
                end
                row.tick = row:CreateTexture(nil, "ARTWORK")
                row.tick:SetSize(14, 14)
                row.tick:SetPoint("LEFT", 0, 0)
                row.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
                row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.label:SetPoint("LEFT", 18, 0)
                row.label:SetPoint("RIGHT", 0, 0)
                row.label:SetJustifyH("LEFT")
                row.label:SetWordWrap(false)
                row:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(self.title)
                    GameTooltip:AddLine(self.state, 1, 1, 1)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                bookRows[i] = row
            end
            row:SetSize(COL - 8, ROW)
            local done, have = Done(e[2], theirs), carried[e[1]]
            row.book, row.title = e[1], e[3]
            row.state = done and L("Handed in") or have and (theirs == nil and L("In your bags: take it to the librarian") or L("In their bags, not handed in yet")) or (theirs == false and L("Not known yet") or L("Not found yet"))
            row.tick:SetShown(done)
            local waiting = have and not done and true or false
            row.glow:SetShown(waiting)
            if row.pulse then if waiting then row.pulse:Play() else row.pulse:Stop() end end
            row.label:SetText(e[3])
            if done then row.label:SetTextColor(0.45, 0.9, 0.45)
            elseif have then row.label:SetTextColor(1, 0.82, 0.2)
            else row.label:SetTextColor(0.72, 0.76, 0.82) end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", (i > half) and COL or 0, -(y + ((i - 1) % half) * ROW))
            row:Show()
        end
        return y + half * ROW + 4
    end

    -- draws the list: All, New, my own categories, then every other kind I am carrying. Returns how tall it is.
    frame.DrawSide = function(have, total, saved, theirs)
        local n = 0
        local function Add(key, text, count, icon)
            n = n + 1
            local row = frame.SideRow(n)
            row.key = key
            row.icon:SetTexture("Interface\\Icons\\" .. (SIDE_ICONS[icon or key] or SIDE_ICONS.misc))
            row.label:SetText(text)
            row.count:SetText(tostring(count))
            local on = key == (catFilter or "all")
            row.back:SetShown(on)
            row:Show()
        end
        Add("all", L("All"), total)
        if have.new then Add("new", L("New"), have.new) end
        for _, name in ipairs(addon.BagCatNames()) do Add("custom:" .. name, name, have["custom:" .. name] or 0, "custom") end
        for _, c in ipairs(CATS) do
            if c.key == "library" and (not saved or theirs ~= nil) then Add(c.key, L(c.text), BooksDone(theirs) .. "/" .. #LIBRARY)          -- the checklist goes with the bags
            elseif c.key ~= "all" and c.key ~= "new" and have[c.key] then Add(c.key, L(c.text), have[c.key]) end
        end
        for i = n + 1, #frame.sideRows do frame.sideRows[i]:Hide() end
        local h = n * SIDE_ROW + 6
        side:SetHeight(h)
        return h
    end

    -- one button per bag slot: shows the bag I have on, click hides what is in it, drop a bag on it to swap
    frame.bagBtns = {}
    for i, bag in ipairs(BagList()) do
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(20, 20)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.bag = bag
        b:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 100 + (i - 1) * 22, 5)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", function(self)
            local h = DB().bagsHidden or {}
            if BagTake(self.bag) then h[self.bag] = nil
            else h[self.bag] = (not h[self.bag]) or nil end
            DB().bagsHidden = h
            layoutNeeded = true
            Refresh()
        end)
        b:SetScript("OnReceiveDrag", function(self)
            if BagTake(self.bag) then
                if DB().bagsHidden then DB().bagsHidden[self.bag] = nil end
                layoutNeeded = true
                Refresh()
            end
        end)
        b:SetScript("OnDragStart", function(self) BagLift(self.bag) end)
        b:SetScript("OnEnter", BagTip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        frame.bagBtns[#frame.bagBtns + 1] = b
    end

    -- the items live in a scroll frame so a full bag never makes a giant window (mouse wheel to scroll)
    frame.scroll = CreateFrame("ScrollFrame", nil, frame)
    frame.scroll:SetPoint("TOPLEFT", 10, -76)
    frame.scroll:EnableMouseWheel(true)
    frame.body = CreateFrame("Frame", nil, frame.scroll)
    frame.body:SetSize(10, 10)
    frame.scroll:SetScrollChild(frame.body)
    frame.thumb = frame.scroll:CreateTexture(nil, "OVERLAY")
    frame.thumb:SetColorTexture(0.7, 0.7, 0.8, 0.5)
    frame.thumb:SetWidth(4)
    frame.thumb:Hide()
    local function ScrollMax() return math.max(0, frame.body:GetHeight() - frame.scroll:GetHeight()) end
    frame.UpdateThumb = function()
        local sc = frame.scroll
        local max = ScrollMax()
        if max <= 0 then frame.thumb:Hide(); return end
        local h = sc:GetHeight()
        local th = math.max(20, h * h / (h + max))
        frame.thumb:ClearAllPoints()
        frame.thumb:SetHeight(th)
        frame.thumb:SetPoint("TOPRIGHT", sc, "TOPRIGHT", 0, -(h - th) * (sc:GetVerticalScroll() / max))
        frame.thumb:Show()
    end
    frame.scroll:SetScript("OnMouseWheel", function(self, delta)
        local v = math.max(0, math.min(ScrollMax(), self:GetVerticalScroll() - delta * (SZ + GAP) * 1.5))
        self:SetVerticalScroll(v)
        frame.UpdateThumb()
    end)

    frame.free = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.money = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    -- point at the money: what every character holds, and the lot together
    local purse = CreateFrame("Frame", nil, frame)
    purse:SetAllPoints(frame.money)
    purse:EnableMouse(true)
    purse:SetScript("OnEnter", function(self)
        if not addon.MoneyRows then return end
        local rows, total = addon.MoneyRows()
        GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
        GameTooltip:AddLine("Money")
        for _, r in ipairs(rows) do
            local c = RAID_CLASS_COLORS and r.class and RAID_CLASS_COLORS[r.class]
            GameTooltip:AddDoubleLine(r.name, r.money and addon.CoinText(r.money) or "|cff888888log in to see|r", c and c.r or 1, c and c.g or 1, c and c.b or 1, 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("All together", addon.CoinText(total), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddLine("Only the amounts shown are added up.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    purse:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return frame
end

-- built once; if building fails the real error is kept and shown every time (so it is never half a window)
local buildError
local function Build()
    if frame then
        if frame.flBuilt then return frame end
        error(buildError or "the bag window could not be built", 0)
    end
    local ok, err = pcall(BuildNow)
    if not ok then
        buildError = tostring(err)
        error(buildError, 0)
    end
    frame.flBuilt = true
    return frame
end

--------------------------------------------------------------------------------
-- Item buttons (real, secure ones for what I am carrying)
--------------------------------------------------------------------------------
local function NewItemButton(parent)
    btnCount = btnCount + 1
    local ok, b = pcall(CreateFrame, "ItemButton", "ForeverLazyBagBtn" .. GN .. "x" .. btnCount, parent, "ContainerFrameItemButtonTemplate")
    if not ok or not b then
        ok, b = pcall(CreateFrame, "Button", "ForeverLazyBagBtn" .. GN .. "x" .. btnCount, parent, "ContainerFrameItemButtonTemplate")
    end
    if not ok or not b then return nil end
    b:SetSize(SZ, SZ)
    -- the game's own item button draws its own quality border, new-item glow and overlays; we draw ours, so hide those
    local name = b:GetName()
    for _, key in ipairs({ "IconBorder", "IconOverlay", "IconOverlay2", "NewItemTexture", "BattlepayItemTexture", "ItemContextOverlay",
                           "JunkIcon", "UpgradeIcon", "flash", "Flash", "IconQuestTexture", "SearchOverlay", "ExtendedSlot" }) do
        local r = b[key] or (name and _G[name .. key])
        if r and r.Hide then
            r:Hide()
            if r.SetAlpha then r:SetAlpha(0) end
            -- the game shows them again when it updates an item; keep them hidden
            if hooksecurefunc and r.Show then pcall(hooksecurefunc, r, "Show", function(self) self:Hide() end) end
        end
    end
    b.flBorder = b:CreateTexture(nil, "OVERLAY")
    b.flBorder:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.flBorder:SetBlendMode("ADD")
    b.flBorder:SetPoint("CENTER")
    b.flBorder:SetSize(SZ * 1.7, SZ * 1.7)
    b.flBorder:Hide()
    b.flCool = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.flCool:SetAllPoints()
    return b
end

-- ARM BEGIN
-- Right-click uses the item in this exact bag slot (a secure action, so it works for sleeping bags, food, recipes, scrolls...). It is
-- set whenever the window is drawn AND again just before every right-click, so nothing that clears it can leave a slot dead. The
-- game does not allow changing it in a fight; it was set before the fight and is set again after.
local function ArmUse(b, bag, slot)
    if not (b and b.SetAttribute and b.GetAttribute) or (InCombatLockdown and InCombatLockdown() and (not b.IsProtected or b:IsProtected())) then return end
    local want = bag .. " " .. slot
    if b:GetAttribute("type2") ~= "item" or b:GetAttribute("item2") ~= want then
        pcall(b.RegisterForClicks, b, "AnyUp")
        b:SetAttribute("type2", "item")
        b:SetAttribute("item2", want)
    end
end
local function GuardUse(b)
    if b.flGuard or not b.HookScript then return end
    b.flGuard = true
    b:HookScript("PreClick", function(self, button)
        if button == "RightButton" and self.flBag then ArmUse(self, self.flBag, self.flSlot) end
    end)
end
-- ARM END

-- SPLIT BEGIN
-- Shift-click a stack: a small box of our own says how many, and the new stack goes straight into an empty slot (the game's
-- own splitter leaves it on the cursor for you to find a place). After any split, auto sort waits until the window is closed,
-- or it would put the stacks straight back together.
local splitBox

local function SlotCount(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then return 0 end
    return info.stackCount or 0, info.isLocked, info.hyperlink
end

-- an empty slot that will take it: in its own bag first, then any ordinary bag of the same side (bags, or bank)
local function FreeSlot(bag)
    local list = { bag }
    local others = (bag >= 0 and bag <= 4) and { 0, 1, 2, 3, 4 } or { -1, 5, 6, 7, 8, 9, 10, 11 }
    for _, other in ipairs(others) do if other ~= bag then list[#list + 1] = other end end
    for i, b in ipairs(list) do
        local _, family = C_Container.GetContainerNumFreeSlots(b)
        if i == 1 or (family or 0) == 0 then
            for slot = 1, C_Container.GetContainerNumSlots(b) or 0 do
                if not C_Container.GetContainerItemInfo(b, slot) then return b, slot end
            end
        end
    end
end

-- true when n of the stack now sit in a slot of their own; else false and why
local function SplitStack(bag, slot, n)
    local count, locked = SlotCount(bag, slot)
    if locked or (CursorHasItem and CursorHasItem()) then return false, "That stack is busy." end
    if n < 1 or n >= count then return false, "Pick fewer than the whole stack." end
    local toBag, toSlot = FreeSlot(bag)
    if not toBag then return false, "No empty slot for the new stack." end
    C_Container.SplitContainerItem(bag, slot, n)
    C_Container.PickupContainerItem(toBag, toSlot)
    return true
end

local function BuildSplitBox()
    local box = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    box:SetSize(226, 108)
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:SetClampedToScreen(true)
    box:EnableMouse(true)
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    box:SetBackdropColor(0.04, 0.04, 0.06, 0.96)
    box:SetBackdropBorderColor(0.31, 0.82, 0.77, 0.9)
    box.title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.title:SetPoint("TOPLEFT", 10, -9)
    box.title:SetWidth(190)
    box.title:SetJustifyH("LEFT")
    box.title:SetWordWrap(false)
    local function Btn(text, w, x, y, onClick)
        local b = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
        b:SetSize(w, 22)
        b:SetPoint("TOPLEFT", x, y)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end
    local function Do(n)
        local ok, why = SplitStack(box.bag, box.slot, n)
        if ok then box:Hide() else box.note:SetText(why) end
    end
    local function Pick(n)
        box.n = math.max(1, math.min((box.count or 2) - 1, n))
        box.amount:SetText(box.n)
    end
    box.Pick = Pick
    Btn("x", 20, 200, -4, function() box:Hide() end)
    box.quick = { Btn("1", 46, 10, -28, function() Do(1) end), Btn("5", 46, 62, -28, function() Do(5) end),
                  Btn("10", 46, 114, -28, function() Do(10) end), Btn("Half", 50, 166, -28, function() Do(math.floor(box.count / 2)) end) }
    Btn("-", 26, 10, -56, function() Pick(box.n - 1) end)
    box.amount = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    box.amount:SetPoint("TOPLEFT", 40, -59)
    box.amount:SetWidth(46)
    Btn("+", 26, 90, -56, function() Pick(box.n + 1) end)
    Btn("Split", 90, 126, -56, function() Do(box.n) end)
    box.note = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.note:SetPoint("BOTTOMLEFT", 10, 9)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta) Pick(box.n + delta) end)
    box:SetScript("OnUpdate", function() if box.from and not box.from:IsVisible() then box:Hide() end end)
    box:Hide()
    return box
end

local function ShowSplit(b)
    local count, locked, link = SlotCount(b.flBag, b.flSlot)
    if count < 2 or locked then return end
    splitBox = splitBox or BuildSplitBox()
    local box = splitBox
    box.from, box.bag, box.slot, box.count = b, b.flBag, b.flSlot, count
    box.title:SetText("Split " .. (link or "stack") .. " x" .. count)
    box.note:SetText("The new stack goes into an empty slot.")
    for i, n in ipairs({ 1, 5, 10 }) do box.quick[i]:SetEnabled(n < count) end
    box.Pick(math.floor(count / 2))
    box:ClearAllPoints()
    box:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 6)
    box:Show()
end

local function GuardSplit(b)
    if b.flSplit or not b.HookScript then return end
    b.flSplit = true
    b:HookScript("PostClick", function(self, button)
        if button ~= "LeftButton" or not self.flBag then return end
        if not (IsModifiedClick and IsModifiedClick("SPLITSTACK")) then return end
        -- with a chat box open, Shift-click links the item instead
        if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return end
        if CursorHasItem and CursorHasItem() then return end
        local count = SlotCount(self.flBag, self.flSlot)
        if count < 2 then return end
        if StackSplitFrame and StackSplitFrame:IsShown() then StackSplitFrame:Hide() end
        ShowSplit(self)
    end)
end
-- SPLIT END

local function BagFrame(bag, parent)
    local bf = bagFrames[bag]
    if not bf then
        bf = CreateFrame("Frame", nil, parent)
        bf:SetAllPoints(parent)
        bf:SetID(bag)
        bagFrames[bag] = bf
        buttons[bag] = {}
    end
    return bf
end

local function QualityColor(q)
    local min = BorderMin()
    if q and min >= 0 and q >= min and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] then
        local c = ITEM_QUALITY_COLORS[q]
        return c.r, c.g, c.b
    end
end

local function Matches(info, bag, slot)
    if not CatMatch(info, bag, slot) then return false end
    if searchText == "" then return true end
    if not info then return false end
    local name = info.itemName
    if not name and info.hyperlink then name = GetItemInfo(info.hyperlink) end
    if not name and info.itemID then name = GetItemInfo(info.itemID) end
    if name and name:lower():find(searchText, 1, true) then return true end
    return addon.BagSearchHit(searchText, name, Tags(info, CatWords(CategoryOf({ info = info, bag = bag, slot = slot }))))
end

local function UpdateButton(b, bag, slot)
    local info = SlotInfo(bag, slot)
    if SetItemButtonTexture then SetItemButtonTexture(b, info and info.iconFileID or nil) end
    if SetItemButtonCount then SetItemButtonCount(b, info and info.stackCount or 0) end
    if SetItemButtonDesaturated then SetItemButtonDesaturated(b, info and info.isLocked and true or false) end
    local r, g, bl = QualityColor(info and info.quality)
    local quest = false
    if info and C_Container and C_Container.GetContainerItemQuestInfo then
        local ok, qi = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
        quest = ok and type(qi) == "table" and (qi.isQuestItem or (qi.questID and qi.questID > 0)) and true or false
    end
    if quest and not (DB() and DB().bagsQuestBorder == false) then r, g, bl = 1, 0.82, 0 end
    if r then b.flBorder:SetVertexColor(r, g, bl, 0.9); b.flBorder:Show() else b.flBorder:Hide() end
    b:SetAlpha(Matches(info, bag, slot) and 1 or 0.25)
    -- item level on gear
    if not b.flLevel then
        b.flLevel = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.flLevel:SetPoint("TOPLEFT", 2, -2)
    end
    local lvlText = ""
    if info and info.hyperlink and not (DB() and DB().bagsItemLevel == false) then
        local classId = info.itemID and GetItemInfoInstant and select(6, GetItemInfoInstant(info.itemID))
        if classId == 2 or classId == 4 then
            local lvl = GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(info.hyperlink)
            if lvl and lvl > 1 then lvlText = tostring(lvl) end
        end
    end
    b.flLevel:SetText(lvlText)
    -- Polestar offers its own marks to other bag windows (it only draws on the button)
    local star = _G.Polestar and _G.Polestar.API
    if star and star.PaintBagButton then pcall(star.PaintBagButton, b, bag, slot, info and info.hyperlink) end
    local mark = addon.GearMark or EverydayGearMark          -- a green ^ on an upgrade (GearAdvisor.lua, or Gear.lua in BoxerUI)
    if mark then pcall(mark, b, info and info.hyperlink) end
    if r then b.flLevel:SetTextColor(r, g, bl) else b.flLevel:SetTextColor(1, 1, 1) end
    -- a pulsing blue glow on what has come in since I last looked; pointing at it is looking
    local new = info and addon.ItemIsNew and addon.ItemIsNew(info.itemID)
    b.flItem = info and info.itemID or nil
    if new and not b.flNew then
        b.flNew = b:CreateTexture(nil, "OVERLAY", nil, 2)
        b.flNew:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.flNew:SetBlendMode("ADD")
        b.flNew:SetVertexColor(0.3, 0.9, 1, 1)
        b.flNew:SetPoint("CENTER")
        if b.flNew.CreateAnimationGroup then
            local pulse = b.flNew:CreateAnimationGroup()
            local fade = pulse:CreateAnimation("Alpha")
            fade:SetFromAlpha(1); fade:SetToAlpha(0.25); fade:SetDuration(0.7)
            pulse:SetLooping("BOUNCE")
            pulse:Play()
        end
        b:HookScript("OnEnter", function(self)
            if self.flNew and self.flNew:IsShown() then
                if addon.ItemSeen then addon.ItemSeen(self.flItem) end
                self.flNew:Hide()
            end
        end)
    end
    if b.flNew then
        b.flNew:SetSize(SZ * 1.9, SZ * 1.9)
        b.flNew:SetShown(new and true or false)
    end
    if b.flCool and C_Container and C_Container.GetContainerItemCooldown then
        local ok, s, d = pcall(C_Container.GetContainerItemCooldown, bag, slot)
        if ok and s and d and d > 0 then b.flCool:SetCooldown(s, d) else b.flCool:Clear() end
    end
end

--------------------------------------------------------------------------------
-- Another character's items (just icons and counts: only what was saved)
--------------------------------------------------------------------------------
local function OffButton(i)
    local b = offButtons[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame.body)
    b:SetSize(SZ, SZ)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.flBorder = b:CreateTexture(nil, "OVERLAY")
    b.flBorder:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.flBorder:SetBlendMode("ADD")
    b.flBorder:SetPoint("CENTER")
    b.flBorder:SetSize(SZ * 1.7, SZ * 1.7)
    b.flBorder:Hide()
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.itemId)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if IsModifiedClick and IsModifiedClick("CHATLINK") then
            local _, link = GetItemInfo(self.itemId)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        end
    end)
    offButtons[i] = b
    return b
end

local function ShowOther()
    local root = addon.GetRoot and addon.GetRoot()
    -- no name picked means me
    local c = root and root.inv and root.inv[view.char or (addon.InventoryKey and addon.InventoryKey())]
    local items = c and c[view.place] or {}
    local list = {}
    for id, n in pairs(items) do
        if type(id) == "number" and type(n) == "number" and n > 0 then
            local name = GetItemInfo(id) or ""
            list[#list + 1] = { id = id, n = n, name = name:lower() }
        end
    end
    table.sort(list, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
    local cols = Cols()
    local shown, entries = 0, {}
    for i, e in ipairs(list) do
        local b = OffButton(i)
        b.itemId = e.id
        b.icon:SetTexture(GetItemIcon and GetItemIcon(e.id) or (select(10, GetItemInfo(e.id))))
        b.count:SetText(e.n > 1 and e.n or "")
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame.body, "TOPLEFT", ((i - 1) % cols) * (SZ + GAP), -math.floor((i - 1) / cols) * (SZ + GAP))
        local name, link, quality = GetItemInfo(e.id)
        local ok = searchText == ""
        if not ok then
            local info = { itemID = e.id, itemName = name, quality = quality }
            ok = addon.BagSearchHit(searchText, e.name, Tags(info, CatWords(CategoryOf({ info = info, bag = -100, slot = i }))))
        end
        b:SetAlpha(ok and 1 or 0.25)
        local hit = ok
        local low = (DB and DB() and DB().bagsBorderMin) or 2
        local tint = quality and low >= 0 and quality >= low and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if tint then b.flBorder:SetVertexColor(tint.r, tint.g, tint.b, 0.9); b.flBorder:Show() else b.flBorder:Hide() end
        b:Show()
        shown = i
        -- (a bag number no bag has: nothing saved counts as new, or is asked about as if it were in my bags)
        entries[i] = { b = b, bag = -100, slot = i, idx = i, hit = hit, info = { itemID = e.id, itemName = name, hyperlink = link, quality = quality } }
    end
    for i = shown + 1, #offButtons do offButtons[i]:Hide() end
    return shown, entries
end

--------------------------------------------------------------------------------
-- Layout by category: labelled sections instead of bag order
--------------------------------------------------------------------------------
local warned = false
local SECTIONS = {}
for _, c in ipairs(CATS) do if c.key ~= "all" then SECTIONS[#SECTIONS + 1] = c end end
local headers = {}
local HideHeaders, LayoutCategories

-- Some items are only marked "Consumable" or "Trade Goods" by type: then what the item itself says decides. Kept per item.
local said = {}
local scanTip
local function TipText(e)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink and e.info.hyperlink then
        local ok, data = pcall(C_TooltipInfo.GetHyperlink, e.info.hyperlink)
        for _, l in ipairs(ok and type(data) == "table" and data.lines or {}) do lines[#lines + 1] = l.leftText end
    elseif e.info.hyperlink then
        if scanTip == nil then
            local ok, tip = pcall(CreateFrame, "GameTooltip", "ForeverLazyBagScan" .. GN, nil, "GameTooltipTemplate")
            scanTip = ok and tip or false
        end
        if scanTip and scanTip.SetOwner then
            scanTip:SetOwner(UIParent, "ANCHOR_NONE")
            pcall(scanTip.SetHyperlink, scanTip, e.info.hyperlink)
            for i = 2, (scanTip.NumLines and scanTip:NumLines()) or 0 do
                local fs = _G["ForeverLazyBagScan" .. GN .. "TextLeft" .. i]
                lines[#lines + 1] = fs and fs:GetText() or nil
            end
        end
    end
    return table.concat(lines, "\n"):lower()
end
local function ItemName(e)
    return tostring(e.info.itemName or (e.info.hyperlink and GetItemInfo and GetItemInfo(e.info.hyperlink)) or ""):lower()
end
local function ReadConsumable(e)
    local name, tip = ItemName(e), TipText(e)
    if tip:find("while eating", 1, true) or tip:find("while drinking", 1, true) then return "food" end
    if name:find("bandage", 1, true) then return "bandage" end
    if name:find("^scroll of") then return "scroll" end
    if name:find("elixir", 1, true) or name:find("flask of", 1, true) then return "elixir" end
    if name:find("potion", 1, true) then return "potion" end
    return nil, tip ~= ""
end
local function ReadTradeGood(e)
    local name = ItemName(e)
    if name:find("cloth$") or name:find("^bolt of") then return "cloth" end
    if name:find("leather$") or name:find("hide$") then return "leather" end
    if name:find(" ore$") or name:find(" bar$") or name:find(" stone$") then return "metal" end
    return nil, name ~= ""
end
local function FromWords(e, read, fallback)
    local id = e.info.itemID
    if id and said[id] then return said[id] end
    local key, sure = read(e)
    if id and (key or sure) then said[id] = key or fallback end
    return key or fallback
end
local CONSUMABLE = { [1] = "potion", [2] = "elixir", [3] = "elixir", [4] = "scroll", [5] = "food", [7] = "bandage" }
local TRADE = { [1] = "parts", [2] = "parts", [3] = "parts", [5] = "cloth", [6] = "leather", [7] = "metal", [8] = "meat",
                [9] = "herb", [10] = "element", [12] = "enchant" }

CategoryOf = function(e)
    local info = e.info
    if info and info.quality == 0 then return "junk" end          -- grey things are always junk, new or filed or not
    local own = info and addon.BagCatOf(info.itemID)
    if own then return "custom:" .. own end          -- where I put it beats everything
    local kind = info and addon.BagKindOf(info.itemID)
    if kind then return kind end
    if info and addon.ItemIsRecent and e.bag >= 0 and e.bag <= NUMBAGS + (NUM_REAGENTBAG_SLOTS or 0) and addon.ItemIsRecent(info.itemID) then return "new" end
    if info and (info.itemID == 6948 or info.itemName == "Hearthstone") then return "travel" end
    if BOOKS[info.itemID] then return "library" end
    if C_Container and C_Container.GetContainerItemQuestInfo then
        local ok, qi = pcall(C_Container.GetContainerItemQuestInfo, e.bag, e.slot)
        if ok and type(qi) == "table" and (qi.isQuestItem or (qi.questID and qi.questID > 0)) then return "quest" end
    end
    if info.hasLoot then return "open" end            -- clams, lockboxes, loot bags
    if info.itemID == 6265 then return "shard" end
    local classId, subId, equipLoc
    local ref = info.itemID or info.hyperlink
    if ref then
        local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if instant then
            local ok, _, _, _, loc, _, c, s = pcall(instant, ref)
            if ok then classId, subId, equipLoc = c, s, loc end
        end
        if not classId and GetItemInfo then
            local ok, _, _, _, _, _, _, _, _, _, _, _, c, s = pcall(GetItemInfo, ref)
            if ok then classId, subId = c, s end
        end
    end
    if not classId and not warned then
        warned = true
        Print(L("bag sections: could not read the item type of ") .. tostring(info.hyperlink or info.itemID) .. " (id " .. tostring(info.itemID) .. ")")
    end
    if equipLoc == "INVTYPE_TRINKET" then return "trinket" end
    if classId == 12 then return "quest" end
    if classId == 2 then return "weapon" end
    if classId == 4 then return "armor" end
    if classId == 0 then return CONSUMABLE[subId] or FromWords(e, ReadConsumable, "use") end
    if classId == 7 then return TRADE[subId] or FromWords(e, ReadTradeGood, "trade") end
    if classId == 5 then return "reagent" end
    if classId == 9 then return "recipe" end
    if classId == 3 then return "gem" end
    if classId == 6 then return "ammo" end
    if classId == 1 or classId == 11 then return "bags" end
    if classId == 13 then return "key" end
    return "misc"
end

-- a heading: click to fold or open it; drop an item on one of mine to file it there, on any other to take it out again
local function HeaderClick(h, button)
    if h.search then return end          -- a search heading: nothing to fold, nothing to file there
    local held = CursorItem()
    if held then
        if h.custom and GetItemInfo and select(3, GetItemInfo(held)) == 0 then Print(L("grey items always stay under Junk")) end
        addon.BagDrop(held, h.custom and ("custom:" .. h.custom) or h.kind)
        if ClearCursor then ClearCursor() end
    elseif button == "RightButton" then
        if not h.custom then return end
        if h.asked == h.custom and GetTime() - h.askedAt < 5 then
            h.asked = nil
            addon.BagCatDelete(h.custom)
        else
            h.asked, h.askedAt = h.custom, GetTime()
            Print(L("right-click the heading again to delete the category ") .. h.custom)
        end
    else
        addon.BagFold(h.foldKey)
        if Locked() then Print(L("the heading folds when the fight is over")) end
    end
end
local function Header(i)
    local h = headers[i]
    if not h then
        h = CreateFrame("Button", nil, frame.body)
        h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h.text:SetPoint("LEFT", 2, 0)
        if h.RegisterForClicks then h:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        h:SetScript("OnClick", HeaderClick)
        h:SetScript("OnReceiveDrag", function(self) HeaderClick(self, "LeftButton") end)
        h:SetScript("OnEnter", function(self)
            if self.search then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L("Click to fold or open"))
            GameTooltip:AddLine(L("Drag an item here to put it in this category"), 1, 1, 1)
            if self.kind == "free" then GameTooltip:AddLine(L("(here: back to where it belongs by itself)"), 0.7, 0.7, 0.7) end
            if self.custom then
                GameTooltip:AddLine(L("Right-click twice to delete the category"), 0.7, 0.7, 0.7)
            end
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        headers[i] = h
    end
    return h
end
local addButton
local function AddButton()
    if not addButton then
        addButton = CreateFrame("Button", nil, frame.body)
        addButton:SetSize(120, 18)
        addButton.text = addButton:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        addButton.text:SetPoint("LEFT", 2, 0)
        addButton.text:SetText(L("+ New category"))
        local function Click()
            local held = CursorItem()
            if held and ClearCursor then ClearCursor() end
            AskName(held)
        end
        addButton:SetScript("OnClick", Click)
        addButton:SetScript("OnReceiveDrag", Click)
        addButton:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
        addButton:SetScript("OnLeave", function(self) self.text:SetTextColor(0.5, 0.5, 0.5) end)
    end
    return addButton
end
HideHeaders = function(from)
    for i = from + 1, #headers do headers[i]:Hide() end
    if from == 0 and addButton then addButton:Hide() end
end

-- places every slot button in its section, returns the height used (out of combat only)
LayoutCategories = function(entries, cols, saved)      -- saved: a looked-back-at view, nothing can be filed there
    local groups, free = {}, {}
    for _, e in ipairs(entries) do
        if e.info then
            local c = CategoryOf(e)
            groups[c] = groups[c] or {}
            table.insert(groups[c], e)
        else
            free[#free + 1] = e
        end
    end
    local function Name(e)
        local n = e.info.itemName or (e.info.hyperlink and GetItemInfo(e.info.hyperlink)) or ""
        return tostring(n):lower()
    end
    local function Place(e, n, y)
        local b = e.b
        b:SetSize(SZ, SZ)
        b.flBorder:SetSize(SZ * 1.7, SZ * 1.7)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame.body, "TOPLEFT", ((n - 1) % cols) * (SZ + GAP), -(y + math.floor((n - 1) / cols) * (SZ + GAP)))
        b:Show()
    end
    local y, hdr = 0, 0
    local function Section(key, label, list, limit, custom)
        local count = math.min(#list, limit or #list)
        if count == 0 and not custom then return end
        hdr = hdr + 1
        local h = Header(hdr)
        h.foldKey, h.custom, h.kind, h.search = (isBank and "bank:" or "") .. key, custom, key, nil
        -- searching (or a category tab) opens everything, so nothing that matches stays tucked away
        local folded = Folded(h.foldKey) and searchText == "" and not catFilter
        h.text:SetText("|TInterface\\Buttons\\UI-" .. (folded and "Plus" or "Minus") .. "Button-Up:12|t " .. label)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 0, -y)
        h:SetSize(cols * (SZ + GAP), 18)          -- the whole line takes a dropped item
        h:Show()
        y = y + 18
        if folded then
            for n = 1, #list do list[n].b:Hide() end
            y = y + 4
            return
        end
        for n = 1, count do Place(list[n], n, y) end
        for n = count + 1, #list do list[n].b:Hide() end
        y = y + math.ceil(count / cols) * (SZ + GAP) + 6
    end
    local function Sorted(g)
        table.sort(g, function(a, b)
            local qa, qb = a.info.quality or 0, b.info.quality or 0
            if qa ~= qb then return qa > qb end
            local na, nb = Name(a), Name(b)
            if na ~= nb then return na < nb end
            return (a.bag * 1000 + a.slot) < (b.bag * 1000 + b.slot)
        end)
        return g
    end
    -- one kind picked from the list on the left: that section and nothing else
    if catFilter and SideOn() and not isBank then
        for _, e in ipairs(entries) do e.b:Hide() end
        local name = catFilter:match("^custom:(.+)$")
        local text = name
        for _, s in ipairs(SECTIONS) do if s.key == catFilter then text = s.text end end
        local list = groups[catFilter] or {}
        Section(catFilter, tostring(text) .. " (" .. #list .. ")", Sorted(list), nil, name)
        HideHeaders(hdr)
        if addButton then addButton:Hide() end
        return y
    end
    -- empty slots first: one row is enough to drop things into
    Section("free", "Free (" .. #free .. ")", free, cols)
    local function Kind(s)
        local g = groups[s.key]
        if g then Section(s.key, s.text .. " (" .. #g .. ")", Sorted(g)) end
    end
    -- then what is new, then my own categories (empty ones show too, so there is somewhere to drop things), then the rest
    Kind(SECTIONS[1])
    for _, name in ipairs(addon.BagCatNames()) do
        local g = groups["custom:" .. name] or {}
        if #g > 0 or not (isBank or saved) then
            local label = name .. " (" .. #g .. ")" .. (#g == 0 and "  |cff808080drag an item here|r" or "")
            Section("custom:" .. name, label, Sorted(g), nil, name)
        end
    end
    for i = 2, #SECTIONS do Kind(SECTIONS[i]) end
    HideHeaders(hdr)
    if saved and addButton then addButton:Hide() end
    if not isBank and not saved then
        local add = AddButton()
        add:ClearAllPoints()
        add:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 0, -y)
        add:Show()
        y = y + 20
    end
    return y
end

-- SEARCH LAYOUT: while something is typed, what it finds moves to the top and everything else follows, dimmed. Clearing
-- the box puts every slot back. Out of combat only, like every other move of these buttons.
function addon.BagSearchLayout(entries, cols, only)          -- only: the one kind picked from the list on the left
    local found, rest = {}, {}
    for _, e in ipairs(entries) do
        if only and not (e.info and CategoryOf(e) == only) then
            e.b:Hide()
        else
            local hit = e.hit
            if hit == nil then hit = Matches(e.info, e.bag, e.slot) end
            local list = (e.info and hit) and found or rest
            list[#list + 1] = e
        end
    end
    local y, hdr = 0, 0
    local function Section(label, list)
        hdr = hdr + 1
        local h = Header(hdr)
        h.search, h.custom, h.kind, h.foldKey = true, nil, nil, nil
        h.text:SetText(label)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 0, -y)
        h:SetSize(cols * (SZ + GAP), 18)
        h:Show()
        y = y + 18
        for n, e in ipairs(list) do
            local b = e.b
            b:SetSize(SZ, SZ)
            b.flBorder:SetSize(SZ * 1.7, SZ * 1.7)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", frame.body, "TOPLEFT", ((n - 1) % cols) * (SZ + GAP), -(y + math.floor((n - 1) / cols) * (SZ + GAP)))
            b:Show()
        end
        y = y + math.ceil(#list / cols) * (SZ + GAP) + 6
    end
    Section(#found > 0 and (L("Found") .. " (" .. #found .. ")") or L("Nothing found"), found)
    if #rest > 0 then Section("|cff808080" .. L("Everything else") .. "|r", rest) end
    HideHeaders(hdr)
    if addButton then addButton:Hide() end
    return y
end
-- SEARCH LAYOUT END

--------------------------------------------------------------------------------
-- Draw
--------------------------------------------------------------------------------
Refresh = function(contentOnly)
    if not frame or not frame:IsShown() then dirty = true; return end
    local cols = Cols()
    local newSz = (DB() and DB().bagsItemSize) or 37
    if newSz ~= SZ then SZ = newSz; layoutNeeded = true end
    local mine = view.char == nil
    local sideHeight = 0                -- 0 = no list on the left
    frame.HideBooks()
    local hiddenBags = (DB() and DB().bagsHidden) or {}
    for _, bb in ipairs(frame.bagBtns) do
        local inv = BagSlotID(bb.bag)
        local worn = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
        local tex = worn or (bb.bag == 0 and "Interface\\Icons\\INV_Misc_Bag_08") or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
        bb.tex:SetTexture(tex)
        if worn or bb.bag == 0 then bb.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93) else bb.tex:SetTexCoord(0, 1, 0, 1) end
        bb.tex:SetDesaturated(hiddenBags[bb.bag] and true or false)
        bb:SetAlpha(hiddenBags[bb.bag] and 0.5 or 1)
        bb:SetShown(mine and view.place == "bags")
    end
    local who = mine and (UnitName("player") or "?") or nil
    if not mine then
        local root = addon.GetRoot()
        local c = root and root.inv and root.inv[view.char]
        who = c and (c.full or c.name) or view.char
    end
    frame.title:SetText(isBank and (who .. "'s bank") or (who .. (mine and "" or " (saved)")))
    for _, tab in ipairs(frame.places) do
        local on = tab.place == view.place
        if tab.SetBackdropColor then
            if on then tab:SetBackdropColor(0.31, 0.82, 0.77, 0.45) else tab:SetBackdropColor(0.085, 0.105, 0.16, 1) end
        end
        local words = tab.GetFontString and tab:GetFontString()
        if words and words.SetTextColor then
            if on then words:SetTextColor(1, 0.86, 0.4) else words:SetTextColor(0.93, 0.94, 0.97) end
        end
    end

    local slotsTotal, free = 0, 0
    local apiFree, apiOk = 0, true          -- the game's own count of free slots, used for the number shown
    if mine and (view.place == "bags" or (view.place == "bank" and atBank)) then
        -- live, secure buttons
        if frame.blank then frame.blank:Hide() end
        for i = 1, #offButtons do offButtons[i]:Hide() end
        local bags = {}
        for _, bag in ipairs(view.place == "bank" and BankList() or BagList()) do
            if not (view.place == "bags" and hiddenBags[bag]) then bags[#bags + 1] = bag end
        end
        local combat = Locked()
        local canLayout = not combat
        -- hide the bag frames of the other place (out of combat only: they hold secure buttons)
        local want = {}
        for _, b in ipairs(bags) do want[b] = true end
        if canLayout then
            for bag, bf in pairs(bagFrames) do bf:SetShown(want[bag] and true or false) end
        end
        local byCat = ByCat()
        local idx = 0
        local entries = {}
        for _, bag in ipairs(bags) do
            local n = NumSlots(bag)
            local nf
            if C_Container and C_Container.GetContainerNumFreeSlots then
                local okF, f = pcall(C_Container.GetContainerNumFreeSlots, bag)
                if okF and type(f) == "number" then nf = f end
            elseif GetContainerNumFreeSlots then
                local okF, f = pcall(GetContainerNumFreeSlots, bag)
                if okF and type(f) == "number" then nf = f end
            end
            if nf then apiFree = apiFree + nf else apiOk = false end
            local bf = BagFrame(bag, frame.body)
            for slot = 1, n do
                idx = idx + 1
                local b = buttons[bag][slot]
                if not b and canLayout then
                    b = NewItemButton(bf)
                    if b then
                        b:SetID(slot); buttons[bag][slot] = b
                    end
                end
                if b then
                    b.flBag, b.flSlot = bag, slot
                    GuardUse(b)
                    GuardSplit(b)
                    ArmUse(b, bag, slot)
                end
                local info = SlotInfo(bag, slot)
                if b then
                    entries[#entries + 1] = { b = b, bag = bag, slot = slot, info = info, idx = idx }
                    if canLayout and not byCat and (layoutNeeded or not b:IsShown()) then
                        b:SetSize(SZ, SZ)
                        b.flBorder:SetSize(SZ * 1.7, SZ * 1.7)
                        b:ClearAllPoints()
                        b:SetPoint("TOPLEFT", frame.body, "TOPLEFT", ((idx - 1) % cols) * (SZ + GAP), -math.floor((idx - 1) / cols) * (SZ + GAP))
                        b:Show()
                    end
                    UpdateButton(b, bag, slot)
                end
                slotsTotal = slotsTotal + 1
                if not (info and (info.iconFileID or info.itemID or info.hyperlink)) then free = free + 1 end
            end
            -- buttons left over from a bigger bag
            if canLayout then
                for slot = n + 1, #buttons[bag] do if buttons[bag][slot] then buttons[bag][slot]:Hide() end end
            end
        end
        -- a category tab only exists while you carry something of that kind
        local have = {}
        local total = 0
        for _, e in ipairs(entries) do if e.info then local k = CategoryOf(e); have[k] = (have[k] or 0) + 1; total = total + 1 end end
        local listed = SideOn() and not isBank
        local mineCat = catFilter and catFilter:match("^custom:(.+)$")          -- my own stay pickable when empty
        if catFilter and not have[catFilter] and not (listed and (catFilter == "library" or (mineCat and FindCat(mineCat)))) then
            catFilter = nil
            for _, e in ipairs(entries) do UpdateButton(e.b, e.bag, e.slot) end
        end
        if not TabsOn() and not listed and catFilter then
            catFilter = nil                                           -- a filter nobody can see must not hide items
            for _, e in ipairs(entries) do UpdateButton(e.b, e.bag, e.slot) end
        end
        local prevTab
        for _, tb in ipairs(frame.cats) do
            local show = TabsOn() and not listed and (tb.key == "all" or have[tb.key])
            tb:SetShown(show and true or false)
            if show then
                tb:ClearAllPoints()
                if prevTab then tb:SetPoint("LEFT", prevTab, "RIGHT", 10, 0) else tb:SetPoint("TOPLEFT", 12, -54) end
                prevTab = tb
            end
            local on = tb.key == (catFilter or "all")
            tb.label:SetTextColor(on and 1 or 0.65, on and 0.82 or 0.65, on and 0.2 or 0.7)
            tb.line:SetShown(on)
        end
        frame.SaveBooks()
        sideHeight = listed and frame.DrawSide(have, total) or 0
        local bodyHeight
        if searchText ~= "" and canLayout then
            bodyHeight = addon.BagSearchLayout(entries, cols, listed and catFilter or nil)
        elseif (byCat or (listed and catFilter)) and canLayout then
            bodyHeight = LayoutCategories(entries, cols)
        else
            if not byCat then HideHeaders(0) end
            bodyHeight = math.ceil(math.max(idx, 1) / cols) * (SZ + GAP)
        end
        if canLayout then layoutNeeded = false end
        local bodyWidth = cols * (SZ + GAP)
        if listed and catFilter == "library" and canLayout then
            local carried = {}
            for _, e in ipairs(entries) do if e.info and e.info.itemID then carried[e.info.itemID] = true end end
            bodyHeight = frame.DrawBooks(bodyHeight or 0, bodyWidth, carried)
        end
        frame.body:SetSize(bodyWidth, math.max(bodyHeight or 0, SZ))
        -- the game's count when it gave one for every bag (it also covers slots the buttons do not show)
        if apiOk and slotsTotal > 0 then free = math.min(apiFree, slotsTotal) end
        frame.free:SetText(string.format("%d / %d free", free, slotsTotal))
        frame.sort:Show()
    else
        -- another character, or the bank when I am not at it: the saved list
        if not Locked() then for _, bf in pairs(bagFrames) do bf:Hide() end; HideHeaders(0) end
        local shown, entries = ShowOther()
        local rows = math.ceil(math.max(shown, 1) / cols)
        -- the same category list and sections as my own bags
        local have = {}
        for _, e in ipairs(entries) do local k = CategoryOf(e); have[k] = (have[k] or 0) + 1 end
        local listed = SideOn() and not isBank
        local theirs          -- their reading list: only in their Bags view
        if view.place == "bags" and not mine then
            local r = addon.GetRoot and addon.GetRoot()
            local them = r and r.inv and r.inv[view.char]
            theirs = them and them.books or false
            -- BoxerUI's quest planner already writes down every finished quest, for each character you log in on
            local kept = not theirs and them and BoxerUIDB and BoxerUIDB.doneBy and BoxerUIDB.doneBy[(them.name or "") .. "-" .. (them.realm or "")]
            if kept and kept.done then theirs = kept.done end
        end
        if catFilter and (not (listed or TabsOn()) or not (have[catFilter] or (catFilter == "library" and listed and theirs ~= nil))) then catFilter = nil end
        for _, tb in ipairs(frame.cats) do tb:Hide() end
        sideHeight = listed and frame.DrawSide(have, shown, true, theirs) or 0
        local height = rows * (SZ + GAP)
        if shown > 0 and searchText ~= "" and not Locked() then
            height = addon.BagSearchLayout(entries, cols, listed and catFilter or nil)
        elseif shown > 0 and (ByCat() or (listed and catFilter)) then
            height = LayoutCategories(entries, cols, true)
        end
        if listed and catFilter == "library" and theirs ~= nil then
            local carried = {}
            for _, e in ipairs(entries) do if e.info and e.info.itemID then carried[e.info.itemID] = true end end
            height = frame.DrawBooks(shown > 0 and height or 0, cols * (SZ + GAP), carried, theirs)
        end
        frame.body:SetSize(cols * (SZ + GAP), math.max(height or 0, SZ))
        local n = 0
        local root = addon.GetRoot()
        local c = root and root.inv and root.inv[mine and (addon.InventoryKey and addon.InventoryKey()) or view.char]
        frame.free:SetText(mine and "bank as last seen" or "as last saved")
        -- nothing saved: say why, in the middle of the window, instead of leaving it bare
        if not frame.blank then
            frame.blank = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            frame.blank:SetPoint("CENTER", 0, -8)
            frame.blank:SetWidth(380)
        end
        frame.blank:SetText(view.place == "bank" and L("No bank saved for this character yet. Open your bank at a banker once and it is kept here.")
            or view.place == "mail" and L("No mail saved for this character yet.") or L("Nothing saved for this character yet."))
        frame.blank:SetShown(shown == 0)
        frame.sort:Hide()
    end

    frame.side:SetShown(sideHeight > 0)
    if not Locked() then
        -- at most about 60% of the screen tall; anything more scrolls
        local sideW = sideHeight > 0 and SIDE_W or 0
        local top = (TabsOn() and sideW == 0) and 76 or 54                         -- room above the items: the title bar, and the tab row when it is on
        local maxH = math.max(120, math.floor((UIParent:GetHeight() * 0.6) / (frame:GetScale() or 1)) - (top + 28))
        local viewH = math.min(frame.body:GetHeight(), maxH)
        if sideW > 0 then
            if not catFilter then frame.allH = math.max(viewH, sideHeight)
            else viewH = math.min(math.max(frame.allH or 0, sideHeight), maxH) end
        end
        frame.scroll:ClearAllPoints()
        frame.scroll:SetPoint("TOPLEFT", 10 + sideW, -top)
        frame.scroll:SetSize(frame.body:GetWidth() + 6, viewH)
        local wide, high = math.max(frame.body:GetWidth() + 26 + sideW, isBank and 360 or 590), math.max(viewH, sideHeight) + top + 28
        -- a saved view (bank, mail, another character) stays the size my bags were: the same window, not a new little one
        if mine and view.place == "bags" then frame.liveW, frame.liveH = wide, high
        elseif not isBank then wide, high = math.max(wide, frame.liveW or 0), math.max(high, frame.liveH or 0) end
        frame:SetSize(wide, high)
        if frame.scroll:GetVerticalScroll() > math.max(0, frame.body:GetHeight() - viewH) then
            frame.scroll:SetVerticalScroll(math.max(0, frame.body:GetHeight() - viewH))
        end
        frame.UpdateThumb()
    end
    frame.free:ClearAllPoints()
    frame.free:SetPoint("BOTTOMLEFT", 10, 9)
    frame.money:ClearAllPoints()
    frame.money:SetPoint("BOTTOMRIGHT", -10, 7)
    local copper = GetMoney and GetMoney() or 0
    frame.money:SetText(mine and not isBank and addon.CoinText(copper) or "")          -- my bags beside it show the money
    if frame.alike then
        local live = mine and atBank and view.place == "bank"
        frame.alike:SetShown(live and true or false); frame.bankLeft:SetShown(live and true or false)
    end
    if addon.DecorateBagWindow and not isBank then addon.DecorateBagWindow(frame) end          -- Bagtastic: the update arrow
    dirty = false
end

--------------------------------------------------------------------------------
-- Open, close, keys
--------------------------------------------------------------------------------
local function Open(place)
    Build()
    if place then view.place = place end
    layoutNeeded = true
    frame:Show()
    Refresh()
end
local function Close()
    if frame then
        if frame.panel then frame.panel:Hide() end
        frame:Hide()
    end
end
local function ToggleNow()
    Build()
    if frame:IsShown() then Close() else view.char = nil; if view.place ~= "bank" or not atBank then view.place = "bags" end; Open() end
end
return {
    Build = Build, Open = Open, Close = Close, ToggleNow = ToggleNow, Refresh = function(c) return Refresh(c) end,
    Frame = function() return frame end,
    View = function() return view end,
    NeedLayout = function() layoutNeeded = true end,
    SetDirty = function() dirty = true end,
    Searching = function() return searchText ~= "" end,
    Shown = function() return frame and frame:IsShown() end,
    Glow = function(moves)
        local lit = {}
        for _, m in ipairs(moves) do lit[m.from.bag .. ":" .. m.from.slot] = true end
        for bag, slots in pairs(buttons) do
            for slot, b in pairs(slots) do
                local on = lit[bag .. ":" .. slot]
                if on and not b.flAlike then
                    b.flAlike = b:CreateTexture(nil, "OVERLAY")
                    b.flAlike:SetTexture("Interface\\Buttons\\CheckButtonHilight")
                    b.flAlike:SetBlendMode("ADD")
                    b.flAlike:SetAllPoints()
                end
                if b.flAlike then b.flAlike:SetShown(on and true or false) end
            end
        end
    end,
}
end   -- NewWindow

local main = NewWindow(1, false)
local bankWin = NewWindow(2, true)
addon.BagGlow = function(moves) main.Glow(moves) end
addon.BankWindowFrame = function() if bankWin.Shown() then return bankWin.Frame() end end          -- BankSlots.lua hangs its row under it

-- any error is shown in chat (not everyone has Lua errors switched on)
local function Toggle()
    local ok, err = pcall(main.ToggleNow)
    if not ok then Print(L("the bag window hit an error: ") .. tostring(err)) end
end
addon.ToggleBags = Toggle

local function BagnonRunning()
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not isLoaded then return false end
    local ok, v = pcall(isLoaded, "Bagnon")
    return ok and v and true or false
end

local function Takeover()
    local db = DB()
    if not db then return false end
    -- off unless you turn it on: the game already has a one-bag view of its own
    return db.bagsReplace == true
end

-- the game's own bag functions: when we are in charge our window opens too, and the game's own is put away again.
-- They are HOOKED, never replaced: replacing one (CloseAllBags and the rest) made every piece of the game's code that read it run
-- as tainted code, and opening the talents then left its action buttons with errors until a /reload
local orig = {}
local function HideGameBags()
    local function away(f)
        if f and f.IsShown and f:IsShown() and f.Hide then
            if securecallfunction then securecallfunction(f.Hide, f) else f:Hide() end
        end
    end
    for i = 1, 13 do away(_G["ContainerFrame" .. i]) end
    away(_G.ContainerFrameCombinedBags)
end
-- The game's bag functions call each other (ToggleAllBags opens and closes through the others), and putting its windows away
-- makes it call the close functions. So what the hooks hear is gathered for a moment and acted on once: a toggle if there was
-- one, else the last open or close
local heard, flushing, scheduled = {}, false, false
local function Flush()
    scheduled = false
    local list = heard
    heard = {}
    if #list == 0 or not Takeover() then return end
    local pick
    for _, h in ipairs(list) do if h.toggle then pick = h; break end end
    pick = pick or list[#list]
    local ok, err = pcall(pick.fn, unpack(pick.args))
    if not ok then Print(L("the bag window hit an error: ") .. tostring(err)) end
    flushing = true
    pcall(HideGameBags)
    flushing = false
end
local function Wrap(name, fn)
    if type(_G[name]) ~= "function" or not hooksecurefunc then return end
    local toggle = name:find("^Toggle") ~= nil
    hooksecurefunc(name, function(...)
        if flushing or not Takeover() then return end
        heard[#heard + 1] = { fn = fn, toggle = toggle, args = { ... } }
        if scheduled then return end
        scheduled = true
        if C_Timer and C_Timer.After then C_Timer.After(0, Flush) else Flush() end
    end)
end
-- The hooks act a moment after the game has opened its own bags, long enough for them to be drawn. So its windows are made
-- see-through the instant they show (and put back the next time they show with ours switched off). Only how strongly they
-- are drawn changes: nothing of the game's is replaced or written to.
local cloaked, faded = {}, {}
local function Cloak(f)
    if not (f and f.HookScript and f.SetAlpha) or cloaked[f] then return end
    cloaked[f] = true
    f:HookScript("OnShow", function(self)
        if Takeover() then faded[self] = true; self:SetAlpha(0)
        elseif faded[self] then faded[self] = nil; self:SetAlpha(1) end
    end)
end
local wrapped = false
local function InitWrappers()
    wrapped = true
    for i = 1, 13 do Cloak(_G["ContainerFrame" .. i]) end
    Cloak(_G.ContainerFrameCombinedBags)
    Wrap("ToggleAllBags", function() Toggle() end)
    Wrap("ToggleBackpack", function() Toggle() end)
    Wrap("ToggleBag", function(id) if id == nil or id <= NUMBAGS + (NUM_REAGENTBAG_SLOTS or 0) then Toggle() end end)
    local function OpenMain() main.Build(); if not main.Shown() then main.View().char = nil; main.Open("bags") end end
    Wrap("OpenAllBags", OpenMain)
    Wrap("OpenBackpack", OpenMain)
    Wrap("OpenBag", OpenMain)
    Wrap("CloseAllBags", function() main.Close() end)
    Wrap("CloseBackpack", function() main.Close() end)
    Wrap("CloseBag", function() main.Close() end)
end
-- The game's bag functions are only replaced while Replace game bags is ON. When it is off nothing of the game's is touched
-- (so its own one-bag system works as it always does); turning it off puts the originals back.
-- when ours is off the game's own Combine Bags (one bag with everything) should be on; turn it on for the player
local function EnableGameCombine()
    if InCombatLockdown() then return end
    local okG, cur = pcall(GetCVar, "combinedBags")
    if not okG or cur == nil then return end                        -- this client has no such setting
    if cur == "1" or cur == 1 or cur == true then return end
    if pcall(SetCVar, "combinedBags", "1") then Print(L("the game's Combine Bags is on now (one bag with everything), since the Forever Lazy bag window is off")) end
end

local function SyncWrappers(justSwitchedOff)
    local want = Takeover()
    if not want and (justSwitchedOff or (DB() and not DB().combineBagsSet)) then
        if DB() then DB().combineBagsSet = true end                  -- at login only once; after that only when I switch ours off
        EnableGameCombine()
    end
    if want and not wrapped then
        InitWrappers()
    elseif not want and wrapped then
        for name, o in pairs(orig) do _G[name] = o; orig[name] = nil end
        wrapped = false
        pcall(function() main.Close(); bankWin.Close() end)
        if BankFrame then BankFrame:SetAlpha(1) end
    end
end
addon.BagSyncWrappers = SyncWrappers
SyncWrappers()

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
local pending
local function Soon()
    main.SetDirty(); bankWin.SetDirty()
    if pending then return end
    pending = true
    C_Timer.After(0.05, function()
        pending = false
        if main.Shown() then main.Refresh() end
        if bankWin.Shown() then bankWin.Refresh() end
    end)
end
addon.BankWindowRefresh = function() main.NeedLayout(); bankWin.NeedLayout(); Soon() end          -- BankSlots.lua asks for a redraw after a purchase

-- auto sort: a moment after the bags settle, tidy them (never in combat, never while carrying something, never while searching)
local sortPending, lastSort = false, 0
local function AutoSort()
    sortPending = false
    local db = DB()
    if not db or db.bagsAutoSort == false or ByCat() or not Takeover() then return end
    if splitHold then return end                              -- stacks split by hand: left alone until the window closes
    if InCombatLockdown() or (CursorHasItem and CursorHasItem()) or main.Searching() then return end
    if GetTime() - lastSort < 3 then return end
    local f = (C_Container and C_Container.SortBags) or SortBags
    if f then lastSort = GetTime(); pcall(f) end
end
local function QueueSort()
    if sortPending then return end
    local db = DB()
    if not db or db.bagsAutoSort == false then return end
    sortPending = true
    C_Timer.After(1.5, AutoSort)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "BAG_UPDATE", "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_MONEY", "BANKFRAME_OPENED",
                     "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_LOGIN",
                     "BANK_TAB_SETTINGS_UPDATED", "BANK_TABS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
-- BANKSIDE BEGIN
-- At the bank my bags are open with the bank right beside them: on their left, or on their right when there is no room there.
-- Run again a moment after the bank opens, because the game's own opening of the bags can end up putting ours away.
local function BankBeside()
    if not (atBank and Takeover()) then return end
    if not main.Shown() then main.View().char = nil; main.Open("bags") end
    local m, bf = main.Frame(), bankWin.Frame()
    if not (m and bf) then return end
    local left = m.GetLeft and m:GetLeft()
    bf:ClearAllPoints()
    if left and left < (bf:GetWidth() or 0) + 12 then
        bf:SetPoint("BOTTOMLEFT", m, "BOTTOMRIGHT", 12, 0)
    else
        bf:SetPoint("BOTTOMRIGHT", m, "BOTTOMLEFT", -12, 0)
    end
end
-- BANKSIDE END

ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        SyncWrappers()
        if Takeover() then Print(L("bag window is in charge of the bag keys (B)")) end
    elseif event == "BANKFRAME_OPENED" then
        atBank = true
        if Takeover() then
            -- two windows side by side: my bags, and the bank to their left (so things can go from one to the other)
            main.Build(); bankWin.Build()
            main.View().char = nil; bankWin.View().char = nil
            -- the game's own bank window is hidden from view (it still has to be "open" for the bank to work)
            if BankFrame then BankFrame:SetAlpha(0) end
            main.Open("bags")
            local bf = bankWin.Frame()
            bf:ClearAllPoints()
            bf:SetPoint("BOTTOMRIGHT", main.Frame(), "BOTTOMLEFT", -12, 0)
            bankWin.Open("bank")
            BankBeside()
            if C_Timer and C_Timer.After then C_Timer.After(0, BankBeside); C_Timer.After(0.3, BankBeside) end
        end
    elseif event == "BANKFRAME_CLOSED" then
        atBank = false
        if addon.StopAlike then addon.StopAlike() end
        if addon.HideBankLeftovers then addon.HideBankLeftovers() end
        if addon.BagGlow then addon.BagGlow({}) end
        if BankFrame then BankFrame:SetAlpha(1) end
        bankWin.Close()
        if main.Shown() and main.View().place == "bank" and not main.View().char then main.View().place = "bags"; main.NeedLayout(); main.Refresh() end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "BANK_TAB_SETTINGS_UPDATED" or event == "BANK_TABS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED" then
        -- (a bought bank tab gives the bank more containers: lay it out again)
        main.NeedLayout(); bankWin.NeedLayout()
        Soon()
    elseif event == "BAG_UPDATE_DELAYED" then
        Soon()
        QueueSort()
    else
        Soon()
    end
end)

--------------------------------------------------------------------------------
-- /lazy bags
--------------------------------------------------------------------------------
local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "bags" then
        local a, b = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
        local db = DB()
        if a == "" then Toggle()
        elseif a == "replace" then
            if b == "on" then db.bagsReplace = true else db.bagsReplace = nil end
            SyncWrappers(true)
            Print(L("bag window takes over the bag keys: ") .. (Takeover() and "YES" or "no") .. (Takeover() and "" or "  (off by default: /lazy bags replace on)"))
        elseif a == "debug" then
            -- what is going on with the game's own bags, as a popup you can copy
            local dbg = {}
            dbg[#dbg + 1] = "replace setting: " .. tostring(db.bagsReplace) .. "  takeover: " .. tostring(Takeover()) .. "  wrapped: " .. tostring(wrapped)
            for _, n in ipairs({ "ToggleAllBags", "ToggleBackpack", "ToggleBag", "OpenAllBags", "OpenBackpack", "OpenBag", "CloseAllBags" }) do
                local ok, info = pcall(function()
                    local f = _G[n]
                    if type(f) ~= "function" then return "missing" end
                    return (issecurevariable and issecurevariable(n)) and "game's own (secure)" or "REPLACED by an addon"
                end)
                dbg[#dbg + 1] = n .. ": " .. tostring(ok and info or "?")
            end
            local cf = {}
            for i = 1, 13 do
                local f = _G["ContainerFrame" .. i]
                if f then cf[#cf + 1] = i .. (f:IsShown() and "=open" or "=closed") end
            end
            dbg[#dbg + 1] = "ContainerFrames: " .. (#cf > 0 and table.concat(cf, " ") or "none found")
            dbg[#dbg + 1] = "ContainerFrameCombinedBags: " .. tostring(_G.ContainerFrameCombinedBags ~= nil and (_G.ContainerFrameCombinedBags:IsShown() and "open" or "closed") or "not in this client")
            local nb, ns = 0, 0
            for bg = 0, 4 do
                local okN, cnt = pcall(function() return (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bg)) or (GetContainerNumSlots and GetContainerNumSlots(bg)) or 0 end)
                if okN and type(cnt) == "number" and cnt > 0 then nb = nb + 1; ns = ns + cnt end
            end
            dbg[#dbg + 1] = "bags carried: " .. nb .. " (slots " .. ns .. ")"
            if addon.ShowTextPopup then addon.ShowTextPopup(L("Bag debug"), table.concat(dbg, "\n")) else Print(table.concat(dbg, "\n")) end
        elseif a == "cols" and tonumber(b) then
            db.bagsCols = math.max(4, math.min(24, tonumber(b)))
            main.NeedLayout(); bankWin.NeedLayout()
            if main.Frame() then main.Refresh() end
            if bankWin.Frame() then bankWin.Refresh() end
        elseif a == "scale" and tonumber(b) then
            db.bagsScale = math.max(0.5, math.min(2, tonumber(b))); main.Build(); main.Frame():SetScale(db.bagsScale)
            bankWin.Build(); bankWin.Frame():SetScale(db.bagsScale)
        elseif a == "cat" then
            local text = (rest or ""):match("^%s*%S+%s*(.-)%s*$") or ""
            local verb, name = text:match("^(%S*)%s*(.*)$")
            verb = (verb or ""):lower()
            if verb == "add" and name ~= "" then
                local made = addon.BagCatAdd(name)
                Print(made and (L("category added: ") .. made .. L(". Drag items onto its heading.")) or L("that name is too long"))
            elseif (verb == "delete" or verb == "remove") and name ~= "" then
                Print(addon.BagCatDelete(name) and (L("category deleted: ") .. name) or (L("no category called ") .. name))
            else
                local list = addon.BagCatNames()
                Print(L("your categories: ") .. (#list > 0 and table.concat(list, ", ") or "none yet") .. L("   (/lazy bags cat add <name>, /lazy bags cat delete <name>)"))
            end
        elseif a == "reset" then
            db.bagsPos = nil; main.Build(); main.Frame():ClearAllPoints(); main.Frame():SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -80, 110)
        else
            Print(L("/lazy bags  (open)   /lazy bags replace on|off   /lazy bags cols <n>   /lazy bags scale <n>   /lazy bags reset   /lazy bags cat"))
        end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["BagWindow.lua"] = true end end
