-- Small loot and bag helpers, off until you turn them on except the new item glow (options, or the commands):
--   New item glow and /lazy toss: further down.
--   Sell grey loot: when a vendor opens, the grey (junk) items in your bags are sold, one by one, and the total is said in chat.
--       /lazy sellgray on|off      /lazy sellgray now   (sell them at the open vendor, even with the automatic part off)
--       Items on your protect list (/lazy keep) are never sold.
--   Faster auto loot: when auto loot is on in the game, the loot window is emptied the moment it opens instead of after its delay.
--       /lazy fastloot on|off
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local function LookClose(b) return addon.Look and addon.Look.SkinClose(b) or b end
if addon.bagsQuiet then return end          -- Bagtastic beside Forever Lazy: these bags stay out of the way
local Print = addon.Print

local function DB() return addon.GetDB() end

--------------------------------------------------------------------------------
-- Grey items (pure logic: tests/loot.lua)
--------------------------------------------------------------------------------
-- slots: { { bag =, slot =, quality =, price = (copper each), count =, locked =, name = }, ... }
-- returns the ones to sell, in order, and the copper they are worth. isKept(name): on the protect list.
function addon.GraySelection(slots, isKept, limit)
    local out, value = {}, 0
    for _, s in ipairs(slots) do
        if #out >= (limit or 120) then break end
        if s.quality == 0 and (s.price or 0) > 0 and not s.locked and not (isKept and s.name and isKept(s.name)) then
            out[#out + 1] = s
            value = value + s.price * (s.count or 1)
        end
    end
    return out, value
end

local function Money(copper)
    copper = math.floor(copper or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 or g > 0 then parts[#parts + 1] = s .. "s" end
    parts[#parts + 1] = c .. "c"
    return table.concat(parts, " ")
end
addon.LootMoney = Money

local function BagIds()
    local list = {}
    for b = 0, (_G.NUM_BAG_SLOTS or 4) + (_G.NUM_REAGENTBAG_SLOTS or 0) do list[#list + 1] = b end
    return list
end

local function ReadBags()
    local slots = {}
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return slots end
    for _, bag in ipairs(BagIds()) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.quality == 0 and not info.hasNoValue then
                local name, price
                if info.hyperlink and GetItemInfo then
                    local n, _, _, _, _, _, _, _, _, _, p = GetItemInfo(info.hyperlink)
                    name, price = n, p
                end
                slots[#slots + 1] = { bag = bag, slot = slot, quality = 0, price = price or 0, count = info.stackCount or 1,
                                      locked = info.isLocked, name = name }
            end
        end
    end
    return slots
end

local selling = false
local function MerchantOpen() return _G.MerchantFrame and MerchantFrame:IsShown() end

local function SellGray(announceNone)
    if selling then return end
    if not MerchantOpen() then Print(L("sell grey: open a vendor first")); return end
    local list, value = addon.GraySelection(ReadBags(), addon.IsKeptItem)
    if #list == 0 then
        if announceNone then Print(L("sell grey: no grey items to sell")) end
        return
    end
    selling = true
    local i, sold = 0, 0
    local function Step()
        i = i + 1
        local s = list[i]
        if not s or not MerchantOpen() then
            selling = false
            if sold > 0 then Print(string.format(L("sold %d grey item%s for %s"), sold, sold == 1 and "" or "s", Money(value))) end
            return
        end
        local ok = pcall(C_Container.UseContainerItem, s.bag, s.slot)
        if ok then sold = sold + 1 end
        C_Timer.After(0.12, Step)                  -- one at a time: a flood of sales can get a player disconnected
    end
    Step()
end
addon.SellGrayNow = SellGray

--------------------------------------------------------------------------------
-- Faster auto loot
--------------------------------------------------------------------------------
local lootedAt = 0
local function FastLoot(autoLoot)
    local db = DB()
    if not (db and db.fastLoot == true) then return end
    -- with the key that flips auto loot held down, go by the setting: the event may already count the key, and flipping
    -- what it says once more looted everything with Shift held
    local on = GetCVar and GetCVar("autoLootDefault") == "1"
    local auto = autoLoot
    if auto == nil then auto = on end
    if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then auto = not on end
    if not auto then return end
    if GetTime() - lootedAt < 0.3 then return end                    -- once per window
    lootedAt = GetTime()
    for slot = (GetNumLootItems and GetNumLootItems() or 0), 1, -1 do
        pcall(LootSlot, slot)
    end
end
addon.FastLootNow = FastLoot

--------------------------------------------------------------------------------
-- New items: what has come into my bags since I last looked (tests/bagextras.lua). The bag window makes these glow
-- (bagsNewGlow, on to start with). Moving or splitting stacks is not new: only owning more of something is.
--------------------------------------------------------------------------------
local had, fresh = nil, {}          -- itemID -> how many I carried; itemID -> not looked at yet
local recent = {}                   -- itemID -> came in since the bags were last closed (the "New" section keeps it until then)
function addon.NewItemTrack(counts)
    -- nil: both the glow and the New section are switched off, so there is nothing to compare or keep
    if not counts then had, fresh, recent = nil, {}, {}; return end
    if had then
        for id, n in pairs(counts) do if n > (had[id] or 0) then fresh[id], recent[id] = true, true end end
        for id in pairs(fresh) do if not counts[id] then fresh[id] = nil end end
        for id in pairs(recent) do if not counts[id] then recent[id] = nil end end
    end
    had = counts
end
function addon.ItemIsNew(id)
    local db = DB()
    return db ~= nil and db.bagsNewGlow == true and id ~= nil and fresh[id] == true
end
function addon.ItemSeen(id) if id then fresh[id] = nil end end
function addon.AllItemsSeen() fresh, recent = {}, {} end
function addon.ItemIsRecent(id)
    local db = DB()
    return db ~= nil and db.bagsNewSection ~= false and id ~= nil and recent[id] == true
end

local function CountBags()
    local counts = {}
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return counts end
    for _, bag in ipairs(BagIds()) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1) end
        end
    end
    -- what I am wearing is mine too: taking a thing off (or a riding trinket being swapped back) is not getting something new
    if GetInventoryItemID then
        for slot = 1, 19 do
            local id = GetInventoryItemID("player", slot)
            if id then counts[id] = (counts[id] or 0) + 1 end
        end
    end
    return counts
end
addon.CountCarried = CountBags

--------------------------------------------------------------------------------
-- Toss this: the cheapest things I carry, to make room (/lazy toss; it can offer itself when the bags are full: tossPrompt,
-- off until ticked). Nothing is destroyed except by two clicks of mine on that line.
--------------------------------------------------------------------------------
local TOSS_ROWS = 6
-- slots: { { bag, slot, id, name, quality, price, count, classId, quest, locked }, ... }
-- Only grey things, and plain white food, drink, potions and trade goods. Never: quest items, things a quest in my log asks
-- for, my protect list, things no vendor buys (the hearthstone), or anything green or better. Grey first, cheapest first.
function addon.TossCandidates(slots, isKept, wanted, limit)
    local out = {}
    for _, s in ipairs(slots) do
        local plain = s.quality == 0 or (s.quality == 1 and (s.classId == 0 or s.classId == 7))
        if plain and (s.price or 0) > 0 and s.name and not s.locked and not s.quest and s.classId ~= 12
            and not (isKept and isKept(s.name)) and not (wanted and wanted(s.name)) then
            s.value = s.price * (s.count or 1)
            out[#out + 1] = s
        end
    end
    table.sort(out, function(a, b)
        if a.quality ~= b.quality then return a.quality < b.quality end
        if a.value ~= b.value then return a.value < b.value end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    for i = #out, (limit or TOSS_ROWS) + 1, -1 do out[i] = nil end
    return out
end

-- what the quests in my log ask me to bring
local function QuestWants()
    local texts = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.GetQuestObjectives then
        for i = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
            local q = C_QuestLog.GetInfo(i)
            if q and not q.isHeader and q.questID then
                local ok, objs = pcall(C_QuestLog.GetQuestObjectives, q.questID)
                for _, o in ipairs(ok and objs or {}) do
                    if o.type == "item" and o.text then texts[#texts + 1] = o.text:lower() end
                end
            end
        end
    end
    return function(name)
        local low = name:lower()
        for _, t in ipairs(texts) do if t:find(low, 1, true) then return true end end
        return false
    end
end

local function Tossable()
    local slots = {}
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return slots end
    for _, bag in ipairs(BagIds()) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and info.hyperlink and not info.hasNoValue then
                local name, _, _, _, _, _, _, _, _, icon, price, classId = GetItemInfo(info.hyperlink)
                local quest = false
                if C_Container.GetContainerItemQuestInfo then
                    local ok, qi = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
                    quest = ok and type(qi) == "table" and (qi.isQuestItem or (qi.questID and qi.questID > 0)) and true or false
                end
                slots[#slots + 1] = { bag = bag, slot = slot, id = info.itemID, name = name, quality = info.quality, price = price,
                                      count = info.stackCount or 1, classId = classId, quest = quest, locked = info.isLocked,
                                      icon = info.iconFileID or icon, link = info.hyperlink }
            end
        end
    end
    return addon.TossCandidates(slots, addon.IsKeptItem, QuestWants())
end

--------------------------------------------------------------------------------
-- Leftover quest items (/lazy leftover): quest items in my bags whose quests are all handed in and none is in my log.
-- Only the game's "quest" kind of item is ever listed, so cloth and the like that a quest once asked for never is. An item
-- that starts a quest, one I keep, and one I know no quest for all stay off the list. Tests: tests/leftover.lua
--------------------------------------------------------------------------------
local root = select(2, ...)          -- (beside the quest data: BoxerUI's TrueNorth module, or Forever Lazy's own)

local function QuestDB()
    local data = root and (root.data or (root.mods and root.mods.TrueNorth and root.mods.TrueNorth.data))
    local db = data and data.Module and data.Module("QuestieDB")
    if not db and _G.QuestieLoader then
        local ok, m = pcall(_G.QuestieLoader.ImportModule, _G.QuestieLoader, "QuestieDB")
        db = ok and m or nil
    end
    return db and db.QueryQuestSingle and db.QuestPointers and db or nil
end

local questsFor = {}          -- itemID -> the quests that use it (looked up once: there are thousands of quests)

local function FindQuests(ids)
    local want, any = {}, false
    for id in pairs(ids) do
        if not questsFor[id] then want[id], any = {}, true end
    end
    if not any then return true end
    local db = QuestDB()
    if not db then return false end
    local function Ask(quest, field)
        local ok, v = pcall(db.QueryQuestSingle, quest, field)
        if ok then return v end
    end
    local function Note(item, quest)
        local list = want[item]
        if list and list[#list] ~= quest then list[#list + 1] = quest end
    end
    for quest in pairs(db.QuestPointers) do
        Note(Ask(quest, "sourceItemId"), quest)
        for _, item in ipairs(Ask(quest, "requiredSourceItems") or {}) do Note(item, quest) end
        local objectives = Ask(quest, "objectives")
        for _, o in ipairs(objectives and objectives[3] or {}) do Note(type(o) == "table" and o[1] or o, quest) end
    end
    -- a quest for another race or class can never be handed in by me, so it does not hold its item back
    local function Mine(mask, n)
        return not mask or mask == 0 or not n or math.floor(mask / 2 ^ (n - 1)) % 2 == 1
    end
    local race = UnitRace and select(3, UnitRace("player"))
    local class = UnitClass and select(3, UnitClass("player"))
    for item, list in pairs(want) do
        local keep = {}
        for _, quest in ipairs(list) do
            if Mine(Ask(quest, "requiredRaces"), race) and Mine(Ask(quest, "requiredClasses"), class) then keep[#keep + 1] = quest end
        end
        questsFor[item] = keep
    end
    return true
end

local function HandedIn(quest)
    local f = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or _G.IsQuestFlaggedCompleted
    if not f then return false end
    local ok, done = pcall(f, quest)
    return ok and done == true
end

local function InLog(quest)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, i = pcall(C_QuestLog.GetLogIndexForQuestID, quest)
        if ok and i and i > 0 then return true end
    end
    if _G.GetQuestLogIndexByID then
        local ok, i = pcall(_G.GetQuestLogIndexByID, quest)
        if ok and i and i > 0 then return true end
    end
    return false
end

-- quests: the ids that use an item. Leftover only when there is at least one and every one is finished with
function addon.QuestsAllDone(quests, handedIn, inLog)
    if not quests or #quests == 0 then return false end
    for _, q in ipairs(quests) do
        if inLog(q) or not handedIn(q) then return false end
    end
    return true
end

-- the leftovers, one line for each bag slot; second answer false when there is no quest data to judge by
function addon.LeftoverItems(bank)
    local found, ids = {}, {}
    if bank and not addon.BankContainerIds then return found, true end
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return found, true end
    for _, bag in ipairs(bank and addon.BankContainerIds() or BagIds()) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and info.hyperlink then
                local name, _, _, _, _, _, _, _, _, icon, _, classId = GetItemInfo(info.hyperlink)
                local qi
                if C_Container.GetContainerItemQuestInfo then
                    local ok, v = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
                    qi = ok and type(v) == "table" and v or nil
                end
                local quest = classId == 12 or (qi and qi.isQuestItem)
                local starts = qi and qi.questID and qi.questID > 0 and not qi.isActive and not HandedIn(qi.questID)
                if name and quest and not starts and not (addon.IsKeptItem and addon.IsKeptItem(name)) then
                    found[#found + 1] = { bag = bag, slot = slot, id = info.itemID, name = name, quality = info.quality or 1,
                                          count = info.stackCount or 1, locked = info.isLocked, leftover = true,
                                          icon = info.iconFileID or icon, link = info.hyperlink, bank = bank or nil }
                    ids[info.itemID] = true
                end
            end
        end
    end
    if not FindQuests(ids) then return {}, false end
    local out = {}
    for _, e in ipairs(found) do
        if not e.locked and addon.QuestsAllDone(questsFor[e.id], HandedIn, InLog) then out[#out + 1] = e end
    end
    return out, true
end

-- destroy what that line showed, and only that: the slot is read again first
function addon.TossItem(e)
    if GetCursorInfo and GetCursorInfo() then Print(L("toss: put down what you are holding first")); return false end
    local still = false
    for _, s in ipairs(e.leftover and addon.LeftoverItems(e.bank) or Tossable()) do
        if s.bag == e.bag and s.slot == e.slot and s.id == e.id and s.count == e.count then still = true end
    end
    if not still then Print(L("toss: that has moved or changed, so nothing was destroyed")); return false end
    C_Container.PickupContainerItem(e.bag, e.slot)
    local kind, id = GetCursorInfo()
    if kind ~= "item" or id ~= e.id then ClearCursor(); return false end
    DeleteCursorItem()
    if e.leftover then
        Print(string.format(L("destroyed %s x%d (its quest is done)"), e.link or e.name, e.count))
    else
        Print(string.format(L("destroyed %s x%d (%s at a vendor)"), e.link or e.name, e.count, Money(e.value)))
    end
    return true
end

local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0.25, 0.6, 1 }, [4] = { 0.72, 0.35, 0.95 } }
local toss
local function TossRefresh()
    if not (toss and toss:IsShown()) then return end
    local mine, known = toss.leftover, true
    local list
    if mine then list, known = addon.LeftoverItems(toss.bank) else list = Tossable() end
    toss.title:SetText(mine and (toss.bank and L("Leftovers in your bank") or L("Leftover quest items")) or L("Bags full? Toss this"))
    toss.note:SetText(mine and L("Quest items whose quests are all handed in. Destroying cannot be undone.")
        or L("Grey things first, then cheap food and trade goods. Never quest items or your keep list. Destroying cannot be undone."))
    toss.none:SetText(not known and L("I have no quest data loaded, so I cannot tell which quests these belong to.")
        or mine and (toss.bank and L("No leftover quest items in your bank.") or L("No leftover quest items in your bags.")) or L("Nothing here is safe to throw away."))
    for i, row in ipairs(toss.rows) do
        local e = list[i]
        row.entry = e
        row.armed = nil
        row.go:SetText(L("Destroy"))
        if e then
            row.icon:SetTexture(e.icon)
            local tint = QUALITY[e.quality] or QUALITY[1]
            row.name:SetText(e.name .. (e.count > 1 and (" x" .. e.count) or ""))
            row.name:SetTextColor(tint[1], tint[2], tint[3])
            row.value:SetText(mine and L("quest done") or Money(e.value))
            row:Show()
        else
            row:Hide()
        end
    end
    local empty = #list == 0
    toss.none:SetShown(empty)
    toss.empty:SetShown(empty)
    toss.cheer:SetShown(empty and known)
    toss.cheer:SetText(mine and L("All clean!") or L("Nothing to toss"))
    toss.empty:SetTexture(known and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-Waiting")
    toss:SetHeight(48 + (empty and 112 or #list * 36) + 46)
end

local function Round(f, r, g, b, a, er, eg, eb, ea)
    if not f.SetBackdrop and Mixin and BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) end
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(r, g, b, a)
    f:SetBackdropBorderColor(er, eg, eb, ea)
    if EverydayRound then EverydayRound(f, 12) end
end

local function BuildToss()
    local f = CreateFrame("Frame", "ForeverLazyTossFrame", UIParent, "BackdropTemplate")
    local c = BoxerUIAccent or { 0.31, 0.82, 0.77 }
    f:SetSize(400, 206)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self.moved = true; self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    Round(f, 0.04, 0.05, 0.09, 0.97, c[1], c[2], c[3], 0.7)
    if UISpecialFrames then do local n = "ForeverLazyTossFrame"; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end end
    -- the title starts clear of the corner, where BoxerUI's dog peeks in
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 38, -12)
    f.title = title
    local stripe = f:CreateTexture(nil, "ARTWORK")
    stripe:SetColorTexture(c[1], c[2], c[3], 0.8)
    stripe:SetPoint("TOPLEFT", 14, -34); stripe:SetSize(372, 2)
    local close = LookClose(CreateFrame("Button", nil, f, "UIPanelCloseButton"))
    close:SetPoint("TOPRIGHT", 2, 2)
    f.rows = {}
    for i = 1, TOSS_ROWS do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(380, 34)
        row:SetPoint("TOPLEFT", 10, -44 - (i - 1) * 36)
        Round(row, 1, 1, 1, 0.05, 1, 1, 1, 0.08)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(26, 26); row.icon:SetPoint("LEFT", 5, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 1); row.name:SetWidth(246); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
        row.value = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.value:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, -1)
        row.go = CreateFrame("Button", nil, row)
        row.go.tile = true                                  -- BoxerUI's own skin leaves it alone
        row.go:SetSize(78, 22); row.go:SetPoint("RIGHT", -6, 0)
        Round(row.go, 0.45, 0.10, 0.12, 0.55, 1, 0.38, 0.38, 0.75)
        local over = row.go:CreateTexture(nil, "HIGHLIGHT")
        over:SetColorTexture(1, 0.4, 0.4, 0.2)
        over:SetPoint("TOPLEFT", 2, -2); over:SetPoint("BOTTOMRIGHT", -2, 2)
        local words = row.go:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        words:SetPoint("CENTER")
        row.go:SetFontString(words)
        row.go:SetScript("OnClick", function()
            local e = row.entry
            if not e then return end
            -- the first click only asks
            if not (row.armed and GetTime() - row.armed < 3) then
                for _, other in ipairs(f.rows) do other.armed = nil; other.go:SetText(L("Destroy")) end
                row.armed = GetTime()
                row.go:SetText(L("Sure?"))
                return
            end
            row.armed = nil
            addon.TossItem(e)
            TossRefresh()
        end)
        f.rows[i] = row
    end
    f.empty = f:CreateTexture(nil, "ARTWORK")
    f.empty:SetSize(44, 44); f.empty:SetPoint("TOP", 0, -48)
    f.cheer = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.cheer:SetPoint("TOP", 0, -98)
    f.none = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.none:SetPoint("TOP", 0, -122)
    f.none:SetWidth(360)
    local note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 14, 12)
    note:SetWidth(280); note:SetJustifyH("LEFT")
    f.note = note
    f:Hide()
    return f
end
local function Open(leftover, bank)
    toss = toss or BuildToss()
    toss.leftover, toss.bank = leftover, bank and true or nil
    local bags = _G.ForeverBagtasticFrame
    if not toss.moved then
        toss:ClearAllPoints()
        local at = bank and addon.BankWindowFrame and addon.BankWindowFrame()
        if at then toss:SetPoint("TOPRIGHT", at, "TOPLEFT", -30, 0)
        elseif bags and bags:IsShown() then toss:SetPoint("TOPRIGHT", bags, "TOPLEFT", -30, 0)
        else toss:SetPoint("CENTER", 0, 120) end
    end
    toss:Show()
    TossRefresh()
end
function addon.ShowToss() Open(false) end
function addon.ShowLeftovers(bank) Open(true, bank) end
-- leaving the banker: a list of bank items is no use any more
function addon.HideBankLeftovers() if toss and toss.bank then toss:Hide() end end

--------------------------------------------------------------------------------
-- Alike Items (a button on the bank window): what I carry that the bank already holds a stack of goes in with it.
-- One move at a time, by picking up and putting down: never "use", which would eat or wear a thing once the bank shut.
--------------------------------------------------------------------------------
-- mine: { bag, slot, id, count, name, max, locked }; bank: the same for every bank slot (no id = empty, family = the bag kind)
function addon.AlikeMoves(mine, bank, isKept)
    local held = {}
    for _, b in ipairs(bank) do if b.id then held[b.id] = true end end
    local moves, taken, room = {}, {}, {}
    for _, m in ipairs(mine) do
        if m.id and held[m.id] and (m.max or 1) > 1 and not (isKept and isKept(m.name)) then
            local to
            for i, b in ipairs(bank) do          -- a stack with room first
                if b.id == m.id and (room[i] or (b.max - b.count)) > 0 then to = i; break end
            end
            if not to then
                for i, b in ipairs(bank) do
                    if not b.id and not taken[i] and (b.family or 0) == 0 then to = i; break end
                end
            end
            if to then
                local b = bank[to]
                if b.id then room[to] = (room[to] or (b.max - b.count)) - m.count else taken[to] = true end
                moves[#moves + 1] = { from = m, to = b }
            end
        end
    end
    return moves
end

local function Slots(bags, empties)
    local out = {}
    for _, bag in ipairs(bags) do
        local family = 0
        if C_Container.GetContainerNumFreeSlots then
            local _, f = C_Container.GetContainerNumFreeSlots(bag)
            family = f or 0
        end
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local name, _, _, _, _, _, _, max = GetItemInfo(info.hyperlink or info.itemID)
                out[#out + 1] = { bag = bag, slot = slot, id = info.itemID, count = info.stackCount or 1, name = name,
                                  max = max or 1, locked = info.isLocked, family = family }
            elseif empties then
                out[#out + 1] = { bag = bag, slot = slot, family = family }
            end
        end
    end
    return out
end

function addon.AlikePlan()
    if not (C_Container and C_Container.PickupContainerItem and addon.BankContainerIds) then return {} end
    return addon.AlikeMoves(Slots(BagIds()), Slots(addon.BankContainerIds(), true), addon.IsKeptItem)
end

local moving, moved, tried, waits
local function Done(why)
    moving = false
    if why then Print(why)
    elseif moved > 0 then Print(string.format(L("put %d alike stacks in the bank"), moved))
    else Print(L("nothing in your bags matches what the bank holds")) end
end

local function Step()
    if not moving then return end
    if InCombatLockdown and InCombatLockdown() then return Done(L("alike items: stopped, you are in a fight")) end
    if GetCursorInfo() then return Done(L("alike items: stopped, put down what you are holding")) end
    local move, busy
    for _, m in ipairs(addon.AlikePlan()) do
        if m.from.locked or m.to.locked then busy = true
        elseif not tried[m.from.bag .. ":" .. m.from.slot .. ":" .. m.from.count] then move = m; break end
    end
    if not move then
        if busy and waits < 10 then waits = waits + 1; C_Timer.After(0.3, Step); return end
        return Done()
    end
    tried[move.from.bag .. ":" .. move.from.slot .. ":" .. move.from.count], waits = true, 0
    C_Container.PickupContainerItem(move.from.bag, move.from.slot)
    local kind, id = GetCursorInfo()
    if kind ~= "item" or id ~= move.from.id then ClearCursor() else
        C_Container.PickupContainerItem(move.to.bag, move.to.slot)
        if GetCursorInfo() then ClearCursor() end          -- what did not fit goes back where it was
        moved = moved + 1
    end
    C_Timer.After(0.3, Step)
end

function addon.MoveAlike()
    if moving then return end
    moving, moved, tried, waits = true, 0, {}, 0
    Step()
end
function addon.StopAlike() moving = false end

local offeredAt = -100
local function BagsFull(message)
    local db = DB()
    if not (db and db.tossPrompt == true and message ~= nil and message == _G.ERR_INV_FULL) then return end
    if (InCombatLockdown and InCombatLockdown()) or GetTime() - offeredAt < 60 then return end
    offeredAt = GetTime()
    addon.ShowToss()
end

--------------------------------------------------------------------------------
-- Events and commands
--------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "MERCHANT_SHOW", "LOOT_READY", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "UI_ERROR_MESSAGE" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local counting = false          -- not until the bags have filled in after loading, or everything would look new
ev:SetScript("OnEvent", function(_, event, autoLoot, message)
    local db = DB()
    if not db then return end
    if event == "PLAYER_ENTERING_WORLD" then
        if not counting and C_Timer and C_Timer.After then
            C_Timer.After(4, function() counting = true; addon.NewItemTrack(CountBags()) end)
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        -- (switched off, nothing is counted; switched on again, what I have then is not new)
        if counting then addon.NewItemTrack((db.bagsNewGlow == true or db.bagsNewSection ~= false) and CountBags() or nil) end
        TossRefresh()
    elseif event == "UI_ERROR_MESSAGE" then
        BagsFull(message)
    elseif event == "MERCHANT_SHOW" then
        if db.sellGray == true and C_Timer and C_Timer.After then C_Timer.After(0.4, function() pcall(SellGray, false) end) end
    elseif event == "LOOT_READY" then
        pcall(FastLoot, autoLoot)
    end
end)

local function Flag(a) if a == "on" then return true elseif a == "off" then return false end end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    local c = (cmd or ""):lower()
    local a = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
    local db = DB()
    if c == "sellgray" or c == "sellgrey" then
        if a == "now" then SellGray(true); return true end
        local f = Flag(a)
        if f ~= nil then db.sellGray = f and true or nil end
        Print(L("sell grey loot at vendors: ") .. (db.sellGray == true and "on" or "OFF") .. L("  (/lazy sellgray on|off, or /lazy sellgray now at an open vendor; items you protect with /lazy keep are never sold)"))
        if addon.RefreshOptions then addon.RefreshOptions() end
        return true
    elseif c == "leftover" or c == "leftovers" then
        addon.ShowLeftovers()
        return true
    elseif c == "toss" then
        if a == "on" or a == "off" then
            db.tossPrompt = (a == "on") or nil
            Print(L("offer to toss when my bags are full: ") .. (db.tossPrompt and "on" or "OFF"))
            if addon.RefreshOptions then addon.RefreshOptions() end
        else
            addon.ShowToss()
        end
        return true
    elseif c == "fastloot" then
        local f = Flag(a)
        if f ~= nil then db.fastLoot = f and true or nil end
        Print(L("faster auto loot: ") .. (db.fastLoot == true and "on" or "OFF") .. L("  (/lazy fastloot on|off; it works when auto loot is on in the game's options)"))
        if addon.RefreshOptions then addon.RefreshOptions() end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["LootTools.lua"] = true end end
