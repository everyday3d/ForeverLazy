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
    -- auto loot on (or the key that flips it held down): the game says so in the event, else read the setting
    local auto = autoLoot
    if auto == nil then auto = (GetCVar and GetCVar("autoLootDefault") == "1") end
    if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then auto = not auto end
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

-- destroy what that line showed, and only that: the slot is read again first
function addon.TossItem(e)
    if GetCursorInfo and GetCursorInfo() then Print(L("toss: put down what you are holding first")); return false end
    local still = false
    for _, s in ipairs(Tossable()) do
        if s.bag == e.bag and s.slot == e.slot and s.id == e.id and s.count == e.count then still = true end
    end
    if not still then Print(L("toss: that has moved or changed, so nothing was destroyed")); return false end
    C_Container.PickupContainerItem(e.bag, e.slot)
    local kind, id = GetCursorInfo()
    if kind ~= "item" or id ~= e.id then ClearCursor(); return false end
    DeleteCursorItem()
    Print(string.format(L("destroyed %s x%d (%s at a vendor)"), e.link or e.name, e.count, Money(e.value)))
    return true
end

local toss
local function TossRefresh()
    if not (toss and toss:IsShown()) then return end
    local list = Tossable()
    for i, row in ipairs(toss.rows) do
        local e = list[i]
        row.entry = e
        row.armed = nil
        row.go:SetText(L("Destroy"))
        if e then
            row.icon:SetTexture(e.icon)
            row.name:SetText((e.quality == 0 and "|cff9d9d9d" or "|cffffffff") .. e.name .. "|r" .. (e.count > 1 and (" x" .. e.count) or ""))
            row.value:SetText(Money(e.value))
            row:Show()
        else
            row:Hide()
        end
    end
    toss.none:SetShown(#list == 0)
    toss:SetHeight(86 + math.max(#list, 1) * 26)
end

local function BuildToss()
    local f = CreateFrame("Frame", "ForeverLazyTossFrame", UIParent, "BackdropTemplate")
    f:SetSize(380, 242)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.04, 0.04, 0.06, 0.95)
    f:SetBackdropBorderColor(0.6, 0.6, 0.7, 1)
    if addon.Look then addon.Look.Backdrop(f, 0.95) end
    if UISpecialFrames then do local n = "ForeverLazyTossFrame"; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end end
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText(L("Bags full? Toss this"))
    local close = LookClose(CreateFrame("Button", nil, f, "UIPanelCloseButton"))
    close:SetPoint("TOPRIGHT", 2, 2)
    f.rows = {}
    for i = 1, TOSS_ROWS do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(356, 24)
        row:SetPoint("TOPLEFT", 12, -34 - (i - 1) * 26)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT")
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0); row.name:SetWidth(170); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
        row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.value:SetPoint("RIGHT", row, "RIGHT", -86, 0)
        row.go = LookSkin(CreateFrame("Button", nil, row, "UIPanelButtonTemplate"))
        row.go:SetSize(78, 20); row.go:SetPoint("RIGHT")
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
    f.none = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.none:SetPoint("TOPLEFT", 14, -40)
    f.none:SetText(L("Nothing here is safe to throw away."))
    local note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 12, 10)
    note:SetWidth(356); note:SetJustifyH("LEFT")
    note:SetText(L("Grey things first, then cheap food and trade goods. Never quest items or your keep list. Destroying cannot be undone."))
    f:Hide()
    return f
end

function addon.ShowToss()
    toss = toss or BuildToss()
    toss:Show()
    TossRefresh()
end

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
