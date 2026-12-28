-- Item tooltips that say where you have an item: in your bags, your bank, your mail, worn, and on your other
-- characters too ("Beef: 12 in bags, 38 in bank"). Each character's stock is remembered when you play it.
--   /lazy has <part of an item name>      list what each character has of matching items
-- Bank and mail are remembered from the last time you opened them.
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
if addon.bagsQuiet then return end          -- Bagtastic beside Forever Lazy: these bags stay out of the way
local api = ns.api
local Print = addon.Print

local function DB() return addon.GetDB() end

-- the realm name is sometimes empty right after logging in: use the last good one so a character never splits in two
local function RealmNow()
    local r = GetRealmName and GetRealmName() or ""
    local root = addon.GetRoot and addon.GetRoot()
    if r ~= "" then
        if root then root.lastRealm = r end
        return r
    end
    return root and root.lastRealm or ""
end

-- My full name. This server gives each character a second name ("Tank Hanks"), which the game hands over where a realm
-- would go; two characters may share a first name, so things are filed under both. Kept once the game has given it.
local second
local function MyFull()
    local first = UnitName("player") or "?"
    if not second and UnitFullName then
        local ok, _, r = pcall(UnitFullName, "player")
        local realm = GetRealmName and GetRealmName() or ""
        if ok and type(r) == "string" and r ~= "" and r ~= realm and r ~= (realm:gsub("[%s%-]", "")) then second = r end
    end
    if second then return first .. " " .. second, true end
    return first, false
end

local function Key()
    return (MyFull()) .. "-" .. RealmNow()
end

local function Store()
    local root = addon.GetRoot()
    root.inv = root.inv or {}
    return root.inv
end

local function Me()
    local inv = Store()
    local k = Key()
    local full, whole = MyFull()
    -- what was filed under my first name alone, before, moves over to my full name (a namesake's is left where it is)
    local old = (UnitName("player") or "?") .. "-" .. RealmNow()
    local was = inv[old]
    if whole and old ~= k and type(was) == "table" and (was.full == nil or was.full == full) then
        local now = inv[k] or {}
        for field, v in pairs(was) do if now[field] == nil then now[field] = v end end
        inv[k], inv[old] = now, nil
    end
    inv[k] = inv[k] or {}
    local me = inv[k]
    me.name = UnitName("player")
    me.full = whole and full or nil
    me.realm = RealmNow()
    me.class = select(2, UnitClass("player"))
    me.faction = UnitFactionGroup and UnitFactionGroup("player") or nil
    return me
end

-- the name my own things are filed under, for the bag window (moving an old filing over first)
addon.InventoryKey = function() Me(); return Key() end

-- MONEY BEGIN
-- what each character was last seen holding, for the bag window's money tooltip
local function SaveMoney()
    local copper = GetMoney and GetMoney()
    if type(copper) == "number" and not (issecretvalue and issecretvalue(copper)) then
        local me = Me()
        me.money, me.moneyTime = copper, time and time() or 0
    end
end

-- every character with a known amount (me first, then richest first), and the total of them all
function addon.MoneyRows()
    SaveMoney()
    local mine, found, total = Key(), {}, 0
    for key, c in pairs(Store()) do
        if type(c) == "table" and (c.name or type(c.money) == "number") then          -- no amount yet: still listed
            found[#found + 1] = { name = c.full or c.name or key, short = c.name or key:match("^([^%-]*)"), realm = c.realm or key:match("%-(.*)$") or "",
                full = c.full,
                class = c.class, money = c.money, me = key == mine, when = c.moneyTime or 0 }
        end
    end
    -- one character can be on file twice, once without the realm's name: count the newest of the two only
    table.sort(found, function(a, b)
        if a.me ~= b.me then return a.me end
        if (a.money == nil) ~= (b.money == nil) then return b.money == nil end
        if a.when ~= b.when then return a.when > b.when end
        return a.realm > b.realm
    end)
    local rows = {}
    for _, r in ipairs(found) do
        local twice = false
        for _, kept in ipairs(rows) do
            if kept.short == r.short and (not kept.full or not r.full or kept.full == r.full)
                and (kept.realm == r.realm or kept.realm == "" or r.realm == "") then twice = true; break end
        end
        if not twice then rows[#rows + 1] = r; total = total + (r.money or 0) end
    end
    table.sort(rows, function(a, b)
        if a.me ~= b.me then return a.me end
        if a.money ~= b.money then return (a.money or -1) > (b.money or -1) end
        return a.name < b.name
    end)
    return rows, total
end
-- MONEY END

--------------------------------------------------------------------------------
-- Reading what I have
--------------------------------------------------------------------------------
local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
end

local function ItemAt(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.itemID, info.stackCount or 1 end
        return nil
    end
    if GetContainerItemLink then
        local link = GetContainerItemLink(bag, slot)
        if link then
            local _, count = GetContainerItemInfo(bag, slot)
            return tonumber(link:match("item:(%d+)")), count or 1
        end
    end
end

local function ScanContainers(list)
    local items = {}
    for _, bag in ipairs(list) do
        for slot = 1, NumSlots(bag) do
            local id, count = ItemAt(bag, slot)
            if id then items[id] = (items[id] or 0) + count end
        end
    end
    return items
end

-- the containers I carry: the backpack, my bags and the reagent bag
local function BagIds()
    local list = {}
    for b = 0, (_G.NUM_BAG_SLOTS or 4) + (_G.NUM_REAGENTBAG_SLOTS or 0) do list[#list + 1] = b end
    return list
end

-- the bank's containers. A container I carry is never part of the bank, whatever number this client gives the bank: counting one
-- would show my bag contents as "in bank" too.
local function BankIds()
    local mine, seen, list = {}, {}, {}
    for _, b in ipairs(BagIds()) do mine[b] = true end
    local function Add(b) if type(b) == "number" and not mine[b] and not seen[b] then seen[b] = true; list[#list + 1] = b end end
    -- the game's own names for them, when it has them (the Warband bank tabs are not mine and are left out)
    local named = false
    local bi = Enum and Enum.BagIndex
    if type(bi) == "table" then
        for name, v in pairs(bi) do
            if type(name) == "string" and (name == "Bank" or name:find("^BankBag") or name:find("^CharacterBankTab")) then Add(v); named = true end
        end
    end
    if not named then
        Add(_G.BANK_CONTAINER or -1)
        local first = (_G.NUM_BAG_SLOTS or 4) + (_G.NUM_REAGENTBAG_SLOTS or 0) + 1
        for b = first, first + (_G.NUM_BANKBAGSLOTS or 7) - 1 do Add(b) end
    end
    table.sort(list)
    return list
end
-- the bag window uses the same lists, so it never shows a container that is not really the bank
addon.BagContainerIds = BagIds
addon.BankContainerIds = BankIds

local function ScanBags()
    Me().bags = ScanContainers(BagIds())
end

local function ScanBank()
    local list = BankIds()
    local me = Me()
    me.bank = ScanContainers(list)
    me.bankTime = time()
end

local function ScanWorn()
    local items = {}
    for slot = 1, 19 do
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        if id then items[id] = (items[id] or 0) + 1 end
    end
    Me().worn = items
end

local function ScanMail()
    if not (GetInboxNumItems and GetInboxItem) then return end
    local items = {}
    for i = 1, (GetInboxNumItems() or 0) do
        for j = 1, 12 do
            local ok, name, id, _, count = pcall(GetInboxItem, i, j)
            if not ok or not name then break end
            id = tonumber(id)
            if not id and GetInboxItemLink then
                local link = GetInboxItemLink(i, j)
                id = link and tonumber(link:match("item:(%d+)"))
            end
            if id then items[id] = (items[id] or 0) + (tonumber(count) or 1) end
        end
    end
    local me = Me()
    me.mail = items
    me.mailTime = time()
end

-- The guild bank: each tab is read when the bank sends it. Opening the bank asks for every tab you can see, one by one.
local function GuildStore()
    local root = addon.GetRoot()
    root.guildBank = root.guildBank or {}
    return root.guildBank
end

local function MyGuild()
    local name = GetGuildInfo and GetGuildInfo("player")
    return name
end

local queryingTab
local function ScanGuildTab(tab)
    local guild = MyGuild()
    if not guild or not tab or not GetGuildBankItemLink then return end
    local items = {}
    for slot = 1, 98 do
        local link = GetGuildBankItemLink(tab, slot)
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            local count = 1
            if GetGuildBankItemInfo then
                local _, c = GetGuildBankItemInfo(tab, slot)
                count = tonumber(c) or 1
            end
            if id then items[id] = (items[id] or 0) + count end
        end
    end
    local store = GuildStore()
    store[guild] = store[guild] or { tabs = {} }
    store[guild].tabs[tab] = items
    store[guild].t = time()
end

local function GuildCount(guild, id)
    local g = GuildStore()[guild]
    if not g then return 0 end
    local n = 0
    for _, items in pairs(g.tabs or {}) do n = n + (items[id] or 0) end
    return n
end

local function QueryAllGuildTabs()
    local n = GetNumGuildBankTabs and GetNumGuildBankTabs() or 0
    for i = 1, n do
        local _, _, viewable = GetGuildBankTabInfo(i)
        if viewable and QueryGuildBankTab then
            C_Timer.After(i * 1.2, function()
                if _G.GuildBankFrame and not GuildBankFrame:IsShown() then return end
                queryingTab = i
                pcall(QueryGuildBankTab, i)
            end)
        end
    end
    C_Timer.After((n + 1) * 1.2, function() queryingTab = nil end)
end
local bankOpen = false
local pending
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "BANKFRAME_OPENED",
                     "BANKFRAME_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_CLOSED", "GUILDBANKFRAME_OPENED", "GUILDBANKBAGSLOTS_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if not C_Timer or not C_Timer.After then return end
    if event == "PLAYER_MONEY" then pcall(SaveMoney)
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        C_Timer.After(0.6, function() if bankOpen then pcall(ScanBank) end end)
    elseif event == "BANKFRAME_CLOSED" then
        pcall(ScanBank); bankOpen = false
    elseif event == "GUILDBANKFRAME_OPENED" then
        C_Timer.After(1, function() pcall(QueryAllGuildTabs) end)
    elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
        local tab = queryingTab or (GetCurrentGuildBankTab and GetCurrentGuildBankTab())
        C_Timer.After(0.3, function() pcall(ScanGuildTab, tab) end)
    elseif event == "MAIL_INBOX_UPDATE" or event == "MAIL_CLOSED" then
        C_Timer.After(0.5, function() pcall(ScanMail) end)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        C_Timer.After(0.5, function() pcall(ScanWorn) end)
    elseif event == "PLAYER_LOGIN" then
        C_Timer.After(4, function() pcall(ScanBags); pcall(ScanWorn); pcall(SaveMoney) end)
    else
        -- bags changed: one scan a moment later, however many events came
        if pending then return end
        pending = true
        C_Timer.After(1, function()
            pending = false
            pcall(ScanBags)
            if bankOpen then pcall(ScanBank) end
        end)
    end
end)

--------------------------------------------------------------------------------
-- The tooltip
--------------------------------------------------------------------------------
local PLACES = { { "bags", "in bags" }, { "bank", "in bank" }, { "mail", "in mail" }, { "worn", "worn" } }

local function CountsFor(c, id, isMe)
    local out, total = {}, 0
    for _, p in ipairs(PLACES) do
        local n
        if isMe and p[1] == "bags" then
            n = (GetItemCount and GetItemCount(id, false)) or (c.bags and c.bags[id]) or 0
        else
            n = c[p[1]] and c[p[1]][id] or 0
        end
        if n and n > 0 then
            out[#out + 1] = string.format("%d %s", n, p[2])
            total = total + n
        end
    end
    return out, total
end

local function ClassColour(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function AddCounts(tt, id)
    local db = DB()
    if not db or db.itemTooltip == false or not id or not tt or not tt.AddDoubleLine then return end
    if tt.flInv == id then return end
    local inv = Store()
    local myKey = Key()
    Me()
    local rows, grand, places = {}, 0, 0
    local keys = {}
    for k in pairs(inv) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        if a == myKey then return true elseif b == myKey then return false end
        return (inv[a].name or a) < (inv[b].name or b)
    end)
    -- One character can have been saved more than once under different realm spellings (a half-saved copy, the server name, the
    -- name part). Those copies are the same character: list one of them. Mine wins, then the copy that has the full name.
    local keep, groupOf = {}, {}
    local function First(k) local c = inv[k]; return ((c.full or c.name or k):match("^(%S+)") or k):match("^([^%-]+)") or k end
    -- the full names known for each first name: a copy without one belongs to it when there is only the one
    local fulls = {}
    for _, k in ipairs(keys) do
        local c = inv[k]
        if c.full then
            local at = First(k) .. "|" .. tostring(c.class)
            if fulls[at] == nil then fulls[at] = c.full elseif fulls[at] ~= c.full then fulls[at] = false end
        end
    end
    for _, k in ipairs(keys) do
        local c = inv[k]
        local first = First(k) .. "|" .. tostring(c.class)
        local group = c.full and (c.full .. "|" .. tostring(c.class)) or (fulls[first] and (fulls[first] .. "|" .. tostring(c.class))) or first
        local cur = groupOf[group]
        if not cur or k == myKey or (cur ~= myKey and c.full and not inv[cur].full) then groupOf[group] = k end
    end
    for _, k in pairs(groupOf) do keep[k] = true end
    for _, k in ipairs(keys) do
        local c = inv[k]
        local ghost = not keep[k]
        if not ghost and (k == myKey or db.itemTooltipAlts ~= false) then
            local parts, total = CountsFor(c, id, k == myKey)
            if total > 0 then
                local name = (k == myKey) and "You" or (c.full or c.name or k)
                if k ~= myKey and not c.full and (c.realm or "") ~= "" and c.realm ~= RealmNow() then name = name .. "-" .. c.realm end
                rows[#rows + 1] = { name, table.concat(parts, ", "), c.class, k == myKey }
                grand = grand + total
                places = places + #parts
            end
        end
    end
    -- guild banks I have looked inside
    if db.itemTooltipAlts ~= false then
        local mine = MyGuild()
        local names = {}
        for g in pairs(GuildStore()) do names[#names + 1] = g end
        table.sort(names, function(a, b)
            if a == mine then return true elseif b == mine then return false end
            return a < b
        end)
        for _, g in ipairs(names) do
            local n = GuildCount(g, id)
            if n > 0 then
                rows[#rows + 1] = { "<" .. g .. ">", string.format("%d in guild bank", n), nil, false, true }
                grand = grand + n
                places = places + 1
            end
        end
    end
    if #rows == 0 then return end
    tt.flInv = id
    tt:AddLine(" ")
    for _, r in ipairs(rows) do
        local cr, cg, cb = ClassColour(r[3])
        if r[5] then cr, cg, cb = 0.25, 0.85, 0.75 end
        tt:AddDoubleLine(r[1], r[2], cr, cg, cb, 1, 1, 1)
    end
    if #rows > 1 or places > 1 then
        tt:AddDoubleLine("Total", tostring(grand), 1, 0.82, 0, 1, 0.82, 0)
    end
    if tt.Show then tt:Show() end
end

-- LEARN BEGIN  (tests/learn.lua)
-- On a pattern, plan or recipe: which of my characters can learn it, which are not skilled enough yet, and which know it.
-- Each character writes down its own skills and known recipes when it is played.
local function Secret(v) return issecretvalue and issecretvalue(v) or false end

local function ReadSkills()
    local found, closed = {}, false
    local S = C_SkillInfo
    if S and S.GetNumSkillLines and S.GetSkillLineInfo then
        for i = 1, S.GetNumSkillLines() do
            local line = S.GetSkillLineInfo(i)
            if line then
                if line.isHeader then closed = closed or line.isCollapsed == true
                elseif line.name then found[line.name] = line.rank or line.skillRank or 0 end
            end
        end
    elseif GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() do
            local name, header, expanded, rank = GetSkillLineInfo(i)
            if header then closed = closed or not expanded
            elseif name then found[name] = rank or 0 end
        end
    end
    if not next(found) then return end
    local me = Me()
    -- lines under a closed heading are not listed: then only add to what was saved
    if closed and me.skills then for k, v in pairs(found) do me.skills[k] = v end else me.skills = found end
end

-- what the open profession window says I know
local function ReadKnown()
    if (IsTradeSkillLinked and IsTradeSkillLinked()) or (C_TradeSkillUI and C_TradeSkillUI.IsTradeSkillLinked and C_TradeSkillUI.IsTradeSkillLinked()) then return end
    local names = {}
    local C = C_TradeSkillUI
    if C and C.GetAllRecipeIDs and C.GetRecipeInfo then
        for _, id in ipairs(C.GetAllRecipeIDs() or {}) do
            local info = C.GetRecipeInfo(id)
            if info and info.name and info.learned ~= false then names[#names + 1] = info.name end
        end
    end
    if GetNumTradeSkills and GetTradeSkillInfo then
        for i = 1, (GetNumTradeSkills() or 0) do
            local name, kind = GetTradeSkillInfo(i)
            if name and kind ~= "header" then names[#names + 1] = name end
        end
    end
    if GetNumCrafts and GetCraftInfo then
        for i = 1, (GetNumCrafts() or 0) do
            local name, _, kind = GetCraftInfo(i)
            if name and kind ~= "header" then names[#names + 1] = name end
        end
    end
    if #names == 0 then return end
    local me = Me()
    me.knows = me.knows or {}
    for _, n in ipairs(names) do me.knows[n] = true end
end

-- "Requires Blacksmithing (150)" and "Already known", read off the tooltip itself
local function TooltipNeeds(tt)
    local name = tt.GetName and tt:GetName()
    if not name then return end
    local pattern = (ITEM_MIN_SKILL or "Requires %s (%d)"):gsub("%%%d%$", "%%"):gsub("[%(%)%.%+%-%*%?%[%^%$]", "%%%0")
    pattern = "^" .. pattern:gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)") .. "$"
    local skill, need, known
    for i = 1, (tt.NumLines and tt:NumLines() or 0) do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and not Secret(text) then
            if text == (ITEM_SPELL_KNOWN or "Already known") then known = true end
            if not skill then
                local s, n = text:match(pattern)
                if s and tonumber(n) then skill, need = s, tonumber(n) end
            end
        end
    end
    return skill, need, known
end

local function KnowsIt(c, skill, recipe)
    if not recipe then return false end
    if c.knows and c.knows[recipe] then return true end
    local shelf = LibTippleDB and LibTippleDB.recipes and LibTippleDB.recipes[(c.name or "") .. "-" .. (c.realm or "")]
    return shelf and shelf[skill] and shelf[skill][recipe] ~= nil or false
end

local function AddLearn(tt, id)
    local db = DB()
    if not db or db.itemTooltip == false or db.recipeTooltip == false or not id or not tt or not tt.AddDoubleLine then return end
    if tt.everydayLearn == id then return end          -- only once, however many of my addons are listening
    if not GetItemInfoInstant or select(6, GetItemInfoInstant(id)) ~= 9 then return end          -- 9 = recipes
    local skill, need, knownHere = TooltipNeeds(tt)
    if not skill then return end
    local itemName = GetItemInfo and GetItemInfo(id)
    local recipe = itemName and (itemName:match("^[^:]+:%s*(.+)$") or itemName)
    local mine = Key()
    local me = Me()
    if knownHere and recipe then me.knows = me.knows or {}; me.knows[recipe] = true end
    local rows, seen = {}, {}
    local function Take(k, c)
        if type(c) ~= "table" then return end
        local who = c.full or c.name or k
        local rank = c.skills and c.skills[skill]
        if seen[who] or not rank then return end
        seen[who] = true
        local row = { name = who .. (k == mine and " (you)" or ""), class = c.class }
        if KnowsIt(c, skill, recipe) then row.order, row.text, row.colour = 3, "already knows it", { 0.6, 0.65, 0.7 }
        elseif rank >= need then row.order, row.text, row.colour = 1, "can learn it (" .. rank .. ")", { 0.35, 0.95, 0.4 }
        else row.order, row.text, row.colour = 2, "not yet: " .. rank .. " of " .. need, { 1, 0.75, 0.25 } end
        rows[#rows + 1] = row
    end
    local inv = Store()
    Take(mine, inv[mine])
    if db.itemTooltipAlts ~= false then
        local keys = {}
        for k in pairs(inv) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do Take(k, inv[k]) end
    end
    table.sort(rows, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.name < b.name
    end)
    tt.everydayLearn = id
    tt:AddLine(" ")
    tt:AddLine("Your characters: " .. skill .. " " .. need, 0.31, 0.82, 0.77)
    if #rows == 0 then tt:AddLine("  none of them has " .. skill .. " (as far as saved)", 0.6, 0.65, 0.7) end
    for _, r in ipairs(rows) do
        local c = r.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[r.class]
        tt:AddDoubleLine("  " .. r.name, r.text, c and c.r or 1, c and c.g or 1, c and c.b or 1, r.colour[1], r.colour[2], r.colour[3])
    end
    if tt.Show then tt:Show() end
end
addon.RecipeTip = AddLearn

local learnEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE" }) do
    pcall(learnEv.RegisterEvent, learnEv, e)
end
local learnWait = {}
learnEv:SetScript("OnEvent", function(_, event)
    if not (C_Timer and C_Timer.After) then return end
    local read = (event == "PLAYER_LOGIN" or event == "SKILL_LINES_CHANGED") and ReadSkills or ReadKnown
    if learnWait[read] then return end
    learnWait[read] = true
    C_Timer.After(event == "PLAYER_LOGIN" and 5 or 0.5, function() learnWait[read] = nil; pcall(read) end)
end)
-- LEARN END
local function Hook()
    local hooked = false
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        local ok = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, data)
            local id = data and data.id
            if id then AddCounts(tt, id); pcall(AddLearn, tt, id) end
        end)
        hooked = ok
    end
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }) do
        local tt = _G[name]
        if tt and tt.HookScript then
            pcall(tt.HookScript, tt, "OnTooltipCleared", function(self) self.flInv = nil; self.everydayLearn = nil end)
            if not hooked then
                pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    local id = link and tonumber(link:match("item:(%d+)"))
                    if id then AddCounts(self, id); pcall(AddLearn, self, id) end
                end)
            end
        end
    end
end

local hookEv = CreateFrame("Frame")
pcall(hookEv.RegisterEvent, hookEv, "PLAYER_LOGIN")
hookEv:SetScript("OnEvent", function() pcall(Hook) end)

--------------------------------------------------------------------------------
-- /lazy has <name>
--------------------------------------------------------------------------------
local function ItemName(id)
    local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if n then return n end
    n = GetItemInfo and GetItemInfo(id)
    return n
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "inventory" then
        -- /lazy inventory: which containers are counted as my bags and as my bank (to check a wrong count)
        local function Show(name, ids)
            local parts = {}
            for _, b in ipairs(ids) do parts[#parts + 1] = string.format("%d (%d slots)", b, NumSlots(b)) end
            Print(name .. ": " .. table.concat(parts, ", "))
        end
        Show(L("bags are"), BagIds())
        Show(L("bank is"), BankIds())
        return true
    end
    if (cmd or ""):lower() == "has" then
        local want = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
        if want == "" then Print(L("/lazy has <part of an item name>, for example /lazy has cured light hide")); return true end
        local inv = Store()
        Me()
        local found = 0
        local seen = {}
        for k, c in pairs(inv) do
            for _, p in ipairs(PLACES) do
                for id in pairs(c[p[1]] or {}) do
                    if not seen[id] then
                        seen[id] = true
                        local name = ItemName(id)
                        if name and name:lower():find(want, 1, true) then
                            found = found + 1
                            local bits = {}
                            for k2, c2 in pairs(inv) do
                                local parts, total = CountsFor(c2, id, k2 == Key())
                                if total > 0 then bits[#bits + 1] = string.format("%s: %s", k2 == Key() and "you" or (c2.full or c2.name or k2), table.concat(parts, ", ")) end
                            end
                            Print(string.format("%s - %s", name, table.concat(bits, "; ")))
                        end
                    end
                end
            end
        end
        if found == 0 then Print(L("none of your characters has anything like that (open your bank and mailbox once on each character so I can see them)")) end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Inventory.lua"] = true end end
