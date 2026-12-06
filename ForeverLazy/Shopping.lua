-- Quest items I can only get at the auction house. When I am in a town with an auctioneer and a quest of mine needs something that
-- no vendor sells and no creature drops, a card says so and offers to show me the auctioneer.
--   /lazy shop      the card, any time (and the list when you press See the list)
-- Off until it is ticked (options, Bags and items, Item help).
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local api = ns.api
local data = ns.data
local Print = addon.Print

local function DB() return addon.GetDB() end

local function Empty(t) return type(t) ~= "table" or next(t) == nil end

-- The quest items I still need that cannot be bought or farmed.
--   quests: { { id, title, objectives = { { type, text, numFulfilled, numRequired, finished }, ... } }, ... }
--   Field(store, id, key): the game's data
-- returns { { id (item), name, need, quest }, ... } in log order, one line for each item
function addon.ShoppingList(quests, Field)
    local out, seen = {}, {}
    for _, q in ipairs(quests) do
        local o = Field("quests", q.id, "objectives")
        local items = type(o) == "table" and o[3] or nil
        for _, e in ipairs(items or {}) do
            local id = e and e[1]
            local name = id and Field("items", id, "name")
            if id and name and not seen[id] then
                for _, obj in ipairs(q.objectives or {}) do
                    local need = (tonumber(obj.numRequired) or 0) - (tonumber(obj.numFulfilled) or 0)
                    if obj.type == "item" and not obj.finished and need > 0 and tostring(obj.text or ""):lower():find(name:lower(), 1, true) then
                        if Empty(Field("items", id, "vendors")) and Empty(Field("items", id, "npcDrops")) and Empty(Field("items", id, "objectDrops")) then
                            seen[id] = true
                            out[#out + 1] = { id = id, name = name, need = need, quest = q.title }
                        end
                        break
                    end
                end
            end
        end
    end
    return out
end

-- the same list from the game's own quest log
local function ReadLog()
    local quests = {}
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.GetQuestObjectives) then return quests end
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
        local ok, info = pcall(C_QuestLog.GetInfo, i)
        if ok and type(info) == "table" and not info.isHeader and info.questID then
            local okO, objs = pcall(C_QuestLog.GetQuestObjectives, info.questID)
            quests[#quests + 1] = { id = info.questID, title = info.title or ("quest " .. info.questID), objectives = okO and objs or {} }
        end
    end
    return quests
end

local function Field(store, id, key)
    local ok, v = pcall(data.Field, store, id, key)
    if ok then return v end
end

function addon.ShoppingNow() return addon.ShoppingList(ReadLog(), Field) end

local function Icon(id)
    local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    return (f and f(id)) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function Lines(list)
    local lines = {}
    for _, it in ipairs(list) do
        lines[#lines + 1] = string.format("%d %s for %s", it.need, it.name, it.quest)
    end
    return lines
end

local function ZoneOf(spawn)
    local info = spawn and spawn.uiMapId and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(spawn.uiMapId)
    return info and info.name or (GetZoneText and GetZoneText()) or "town"
end

local shownAt = {}        -- a list's key -> when its card came up
local lookAgainAt = 0    -- the auctioneer is far or not known yet: do not work it out again for a minute
local function Key(list)
    local parts = {}
    for _, it in ipairs(list) do parts[#parts + 1] = it.id .. ":" .. it.need end
    return table.concat(parts, ",")
end

local function Show(list, auctioneer)
    local n = #list
    local words
    if n == 1 then
        words = string.format(L("%d %s for %s. No vendor sells these, and farming them is slow or not possible."), list[1].need, list[1].name, list[1].quest)
    else
        local lines = Lines(list)
        if #lines > 4 then lines = { lines[1], lines[2], lines[3], lines[4], string.format(L("...and %d more"), #lines - 4) } end
        words = table.concat(lines, "\n") .. "\n" .. L("No vendor sells these, and farming them is slow or not possible.")
    end
    local items = {}
    for i, it in ipairs(list) do if i <= 6 then items[#items + 1] = { Icon(it.id), it.need } end end
    addon.Card({
        key = "shopping", icon = "Interface\\Icons\\INV_Hammer_15",
        title = n == 1 and string.format(L("1 quest item to buy in %s"), ZoneOf(auctioneer and auctioneer.spawn))
            or string.format(L("%d quest items to buy in %s"), n, ZoneOf(auctioneer and auctioneer.spawn)),
        sub = L("AUCTION HOUSE"), text = words, items = items,
        primary = { L("Show me the auctioneer"), function() addon:HandleExtraCommand("ah", "") end },
        quiet = {
            { L("See the list"), function()
                local report = Lines(list)
                report[#report + 1] = ""
                report[#report + 1] = L("No vendor sells these and no creature drops them, so the auction house is the way. Crafters sell some of them too.")
                if addon.ReportWindow then addon.ReportWindow(L("Quest items to buy"), report) end
            end },
            { L("Later") },
            { L("Turn these off"), function()
                local db = DB()
                if db then db.shopPrompt = nil end
                if addon.RefreshOptions then addon.RefreshOptions() end
                Print(L("shopping: off. It is in the options under Bags and items."))
            end },
        },
    })
    shownAt[Key(list)] = GetTime()
end

-- Is it a good moment, and is there a card to show? force: from /lazy shop, whatever the moment
local function Check(force)
    local db = DB()
    if not db or (not force and db.shopPrompt ~= true) then return end
    if not force then
        if (InCombatLockdown and InCombatLockdown()) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return end
        if (UnitOnTaxi and UnitOnTaxi("player")) or (IsInInstance and IsInInstance()) then return end
        if not (IsResting and IsResting()) then return end                      -- towns and inns only
        if addon.CardShowing("shopping") then return end
    end
    local list = addon.ShoppingNow()
    if #list == 0 then
        if force then Print(L("shopping: nothing in your quest log needs the auction house")) end
        return
    end
    local key = Key(list)
    if not force and ((shownAt[key] and GetTime() - shownAt[key] < 900) or GetTime() < lookAgainAt) then return end
    local ah = api.FindService and api.FindService("ah")
    if not force and not (ah and ah.d and ah.d < 600) then lookAgainAt = GetTime() + 60; return end
    Show(list, ah)
end

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(20, function() pcall(Check, false) end)
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "shop" then
        local ok, err = pcall(Check, true)
        if not ok then Print("shopping: " .. tostring(err)) end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Shopping.lua"] = true end end
