-- Three small helps with items, each off until I tick it:
--   questItemWarn  warn when I am about to destroy an item that starts a quest or that a quest in my log needs, and say so
--                  in its tooltip
--   keyTips        remember what a locked chest or door asked for, and say in its tooltip whether I have it
--   combineTips    on a piece that combines into something, list the pieces and how many I have
--   /lazy locks        what has been learned about locks
--   /lazy combine      what the game says about the usable things in my bags
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local data = ns.data
local DS = ns.dataset
local Print = addon.Print

local function DB() return addon.GetDB() end
local function On(key) local db = DB(); return db and db[key] == true end

--------------------------------------------------------------------------------
-- Which items start a quest (built once, a few quests at a time)
--------------------------------------------------------------------------------
local starts                 -- item id -> { quest ids }
local building, nextId, ids = false, 1, nil
local PER_TICK = 250

local function Compile(text)
    local fn = (loadstring or load)("return " .. text)
    if not fn then return nil end
    local ok, r = pcall(fn)
    return ok and type(r) == "table" and r or nil
end

local function FieldNumber(name)
    for i, n in ipairs(DS.fields and DS.fields.quests or {}) do if n == name then return i end end
end

-- one slice of the work; true when the list is complete
function addon.StarterStep(count)
    if starts and not building then return true end
    if not ids then
        ids, starts, building, nextId = {}, {}, true, 1
        for id in pairs(DS.quests or {}) do ids[#ids + 1] = id end
        table.sort(ids)
    end
    local by = FieldNumber("startedBy")
    local last = math.min(#ids, nextId + (count or PER_TICK) - 1)
    for i = nextId, last do
        local qid = ids[i]
        local rec = by and Compile(DS.quests[qid])
        local items = rec and rec[by] and rec[by][3]
        for _, item in ipairs(items or {}) do
            starts[item] = starts[item] or {}
            table.insert(starts[item], qid)
        end
    end
    nextId = last + 1
    if nextId > #ids then building, ids = false, nil; return true end
    return false
end

local ticking = false
local function BuildStarters()
    if ticking or (starts and not building) or not (C_Timer and C_Timer.After) then return end
    ticking = true
    local function tick()
        if addon.StarterStep() then ticking = false else C_Timer.After(0.02, tick) end
    end
    C_Timer.After(0.02, tick)
end

local function QuestName(id) return data.Field("quests", id, "name") or ("quest " .. id) end

local function Finished(id)
    return C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) and true or false
end

local function LogIds()
    local out = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        for i = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
            local q = C_QuestLog.GetInfo(i)
            if q and not q.isHeader and q.questID then out[#out + 1] = q.questID end
        end
    end
    return out
end

local function Needs(questId, itemId)
    if data.Field("quests", questId, "sourceItemId") == itemId then return true end
    local obj = data.Field("quests", questId, "objectives")
    for _, o in ipairs(obj and obj[3] or {}) do
        if o[1] == itemId then return true end
    end
    return false
end

-- what a destroyed item would cost me: a list of lines, empty when nothing
function addon.ItemQuestLines(itemId)
    local out, inLog = {}, {}
    local log = LogIds()
    for _, qid in ipairs(log) do
        inLog[qid] = true
        if Needs(qid, itemId) then out[#out + 1] = string.format(L("Your quest %s needs this"), QuestName(qid)) end
    end
    for _, qid in ipairs(starts and starts[itemId] or {}) do
        if not inLog[qid] and not Finished(qid) then
            out[#out + 1] = string.format(L("Starts the quest %s"), QuestName(qid))
        end
    end
    return out
end

local banner
local function Banner(lines)
    if not banner then
        banner = CreateFrame("Frame", "ForeverLazyDestroyWarning", UIParent, "BackdropTemplate")
        banner:SetFrameStrata("FULLSCREEN_DIALOG")
        banner:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                             insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        banner:SetBackdropColor(0.25, 0.02, 0.02, 0.96)
        banner:SetBackdropBorderColor(1, 0.3, 0.2, 1)
        if addon.Look then addon.Look.Backdrop(banner, 0.96) end
        banner.text = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        banner.text:SetPoint("CENTER")
        banner.text:SetWidth(390)
        -- gone as soon as the item is no longer on the cursor (destroyed or put back)
        banner:SetScript("OnUpdate", function(self)
            if not (GetCursorInfo and GetCursorInfo()) then self:Hide() end
        end)
    end
    banner:ClearAllPoints()
    if _G.StaticPopup1 and _G.StaticPopup1:IsShown() then banner:SetPoint("BOTTOM", _G.StaticPopup1, "TOP", 0, 6)
    else banner:SetPoint("TOP", UIParent, "TOP", 0, -90) end
    banner.text:SetText(L("Careful!") .. "\n" .. table.concat(lines, "\n"))
    banner:SetSize(420, 44 + #lines * 20)
    banner:Show()
end

local function Destroying()
    if not (On("questItemWarn") and GetCursorInfo) then return end
    local kind, id = GetCursorInfo()
    if kind ~= "item" or not id then return end
    while not addon.StarterStep(1000) do end
    local lines = addon.ItemQuestLines(id)
    if #lines == 0 then return end
    Print("|cffff4040" .. L("Careful!") .. "|r " .. table.concat(lines, "; "))
    -- a moment later, so the game's own question is on screen to sit above
    if C_Timer and C_Timer.After then C_Timer.After(0, function() if GetCursorInfo() then Banner(lines) end end)
    else Banner(lines) end
end

--------------------------------------------------------------------------------
-- Pieces that combine
--------------------------------------------------------------------------------
local function Strip(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", " "):gsub("\n", " ")) end

-- "Reagents: Top Half, Bottom Half (2)" -> { { name, need }, ... }, or nil when the line is something else
function addon.ParseReagents(line)
    if type(line) ~= "string" then return nil end
    if issecretvalue and issecretvalue(line) then return nil end      -- a hidden line cannot be read
    local head = _G.SPELL_REAGENTS or "Reagents: "
    local text = Strip(line)
    head = Strip(head):gsub("%s+$", "")
    if text:sub(1, #head) ~= head then return nil end
    local out = {}
    for part in text:sub(#head + 1):gmatch("[^,]+") do
        local name, n = part:match("^%s*(.-)%s*%((%d+)%)%s*$")
        if not name then name = part:match("^%s*(.-)%s*$") end
        if name and name ~= "" then out[#out + 1] = { name = name, need = tonumber(n) or 1 } end
    end
    return #out > 0 and out or nil
end

-- only a real "pieces" list: this item is one of them, and it takes more than this one thing
function addon.IsPieces(list, itemName)
    if not (list and itemName) then return false end
    local mine = false
    for _, r in ipairs(list) do if r.name == itemName then mine = true end end
    return mine and (#list > 1 or list[1].need > 1)
end

local function SpellLines(spellId)
    local get = C_TooltipInfo and C_TooltipInfo.GetSpellByID
    if not get then return {} end
    local ok, info = pcall(get, spellId)
    local out = {}
    for _, line in ipairs(ok and info and info.lines or {}) do
        if line.leftText then out[#out + 1] = line.leftText end
    end
    return out
end

local function ItemSpell(itemId)
    local get = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not get then return nil end
    local ok, name, spellId = pcall(get, itemId)
    if ok then return name, spellId end
end

local function Pieces(itemId)
    local itemName = GetItemInfo and GetItemInfo(itemId)
    local spell, spellId = ItemSpell(itemId)
    if not (itemName and spellId) then return nil end
    for _, text in ipairs(SpellLines(spellId)) do
        local list = addon.ParseReagents(text)
        if addon.IsPieces(list, itemName) then return list, spell end
    end
end

local function Count(name)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(get, name)
    return ok and n or 0
end

local function ItemTip(tt, itemId)
    local added = false
    if On("questItemWarn") then
        BuildStarters()
        for _, line in ipairs(addon.ItemQuestLines(itemId)) do
            tt:AddLine(line, 1, 0.55, 0.2, true)
            added = true
        end
    end
    if On("combineTips") then
        local list, spell = Pieces(itemId)
        if list then
            tt:AddLine(string.format(L("Combine (%s):"), spell or "?"), 1, 0.82, 0)
            for _, r in ipairs(list) do
                local have = Count(r.name)
                local c = have >= r.need and "|cff40ff40" or "|cffff6060"
                tt:AddLine(string.format("  %s  %s%d/%d|r", r.name, c, have, r.need), 1, 1, 1)
            end
            added = true
        end
    end
    if added and tt.Show then tt:Show() end
end

--------------------------------------------------------------------------------
-- Locks: the game says what it wants when I try, so remember it
--------------------------------------------------------------------------------
-- gathering and the like say "Requires ..." too, and need no reminder
local SKILLS = { Mining = true, Herbalism = true, Fishing = true, Skinning = true, Engineering = true }

-- the thing named in "Requires %s", or nil
function addon.LockNeed(message)
    local fmt = _G.ERR_USE_LOCKED_WITH_ITEM_S or "Requires %s"
    if type(message) ~= "string" then return nil end
    local pat = "^" .. fmt:gsub("%%s", "\1"):gsub("(%W)", function(c) return c == "\1" and c or "%" .. c end):gsub("\1", "(.+)") .. "$"
    local what = message:match(pat)
    if not what or SKILLS[what] or what:match("^Level ") or what:match("%d") then return nil end
    return what
end

local pointed, pointedAt          -- the last world object under the mouse

local function ObjectTitle(tt)
    if (tt.GetItem and tt:GetItem()) or (tt.GetUnit and tt:GetUnit()) then return nil end
    if tt.GetOwner and tt:GetOwner() ~= UIParent then return nil end
    local fs = _G.GameTooltipTextLeft1
    return fs and fs:GetText()
end

local function ObjectTip(tt)
    if tt ~= GameTooltip then return end
    local name = ObjectTitle(tt)
    if not name or name == "" then return end
    pointed, pointedAt = name, GetTime()
    if not On("keyTips") then return end
    local need = DB().locks and DB().locks[name]
    if not need or tt.flLock == name then return end
    tt.flLock = name
    if need == "Lockpicking" then tt:AddLine(L("Needs: Lockpicking"), 1, 0.82, 0)
    elseif Count(need) > 0 then tt:AddLine(string.format(L("Needs: %s (you have it)"), need), 0.25, 1, 0.25)
    else tt:AddLine(string.format(L("Needs: %s (you do not have it)"), need), 1, 0.4, 0.4) end
    tt:Show()
end

local function Locked(message)
    if not On("keyTips") then return end
    local need = addon.LockNeed(message)
    if not (need and pointed and GetTime() - pointedAt < 4) then return end
    local db = DB()
    db.locks = db.locks or {}
    if db.locks[pointed] ~= need then
        db.locks[pointed] = need
        Print(string.format(L("remembered: %s needs %s"), pointed, need))
    end
end

--------------------------------------------------------------------------------
-- Hooks, events and commands
--------------------------------------------------------------------------------
local function Hook()
    local hooked = false
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        hooked = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, d)
            if (tt == GameTooltip or tt == ItemRefTooltip) and d and d.id then pcall(ItemTip, tt, d.id) end
        end)
    end
    if not hooked then
        for _, name in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
            local tt = _G[name]
            if tt and tt.HookScript then
                pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    local id = link and tonumber(link:match("item:(%d+)"))
                    if id then pcall(ItemTip, self, id) end
                end)
            end
        end
    end
    if GameTooltip and GameTooltip.HookScript then
        pcall(GameTooltip.HookScript, GameTooltip, "OnShow", function(self) pcall(ObjectTip, self) end)
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipCleared", function(self) self.flLock = nil end)
        pcall(GameTooltip.HookScript, GameTooltip, "OnHide", function(self) self.flLock = nil end)
    end
    local T = Enum and Enum.TooltipDataType
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and T and T.Object then
        pcall(TooltipDataProcessor.AddTooltipPostCall, T.Object, function(tt) pcall(ObjectTip, tt) end)
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "DELETE_ITEM_CONFIRM", "UI_ERROR_MESSAGE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, _, message)
    if event == "PLAYER_LOGIN" then
        Hook()
        if On("questItemWarn") then BuildStarters() end
    elseif event == "DELETE_ITEM_CONFIRM" then
        pcall(Destroying)
    else
        pcall(Locked, message)
    end
end)

local function SayLocks()
    local n = 0
    for name, need in pairs(DB().locks or {}) do n = n + 1; Print(string.format("%s: %s", name, need)) end
    if n == 0 then Print(L("no locks learned yet: tick the key tooltips, then try a locked chest or door")) end
end

local function SayCombine()
    local n = 0
    for bag = 0, 4 do
        for slot = 1, (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0) do
            local id = C_Container.GetContainerItemID and C_Container.GetContainerItemID(bag, slot)
            local spell, spellId
            if id then spell, spellId = ItemSpell(id) end
            if spellId then
                local found
                for _, text in ipairs(SpellLines(spellId)) do
                    if addon.ParseReagents(text) then found = Strip(text) end
                end
                n = n + 1
                Print(string.format("%s: %s (%d) %s", tostring(GetItemInfo(id)), spell, spellId, found or L("no pieces listed")))
            end
        end
    end
    if n == 0 then Print(L("nothing usable in your bags")) end
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    local c = (cmd or ""):lower()
    if c == "locks" then SayLocks(); return true end
    if c == "combine" then SayCombine(); return true end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["ItemHelp.lua"] = true end end
