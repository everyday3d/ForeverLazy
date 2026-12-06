-- Search: type part of a name, see what matches, hover for the details, click one to point the arrow at it. Four kinds:
--   quests      where to pick it up, where to hand it in, or the next thing to do for it
--   creatures   anyone in the world, mobs and townspeople: the nearest place they are
--   objects     things on the ground (chests, plants, ore, books ...)
--   items       the nearest place to get one: a vendor who sells it, a creature that drops it, or a thing that holds it
--   /lazy find <text>     open the search (also in the options)     shift-click a quest: put its link in chat
--   /lazy find creature|object|item <text>
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local function LookClose(b) return addon.Look and addon.Look.SkinClose(b) or b end
local function LookPanel(f) if addon.Look then addon.Look.Panel(f) end end
local api = ns.api
local data = ns.data
local Print = addon.Print

local function DB() return addon.GetDB() end
local ROWS = 12

local win

--------------------------------------------------------------------------------
-- Pointing the arrow
--------------------------------------------------------------------------------
local function PointAt(id, name)
    local db = DB()
    local by
    if addon.QuestInLog(id) then
        local ok, done = pcall(C_QuestLog.IsComplete, id)
        if not (ok and done) then
            if addon.FocusQuest then addon:FocusQuest(id, name) end
            return
        end
        by = data.Field("quests", id, "finishedBy")
    else
        by = data.Field("quests", id, "startedBy")
    end
    if type(by) ~= "table" then Print(L("no place known for ") .. tostring(name)) return end
    local list = {}
    if api.AddNpcs then pcall(api.AddNpcs, list, by[1]) end
    if api.AddObjects then pcall(api.AddObjects, list, by[2]) end
    if #list == 0 then Print(L("no place known for ") .. tostring(name)) return end
    local hbd = api.hbd
    local px, py, pinst; if hbd then px, py, pinst = hbd:GetPlayerWorldPosition() end
    local best, bd
    for _, s in ipairs(list) do
        local d = (px and s.instance == pinst) and api.D2(s.x, s.y, px, py) or 1e18
        if not bd or d < bd then best, bd = s, d end
    end
    for i = #db.waypoints, 1, -1 do
        if db.waypoints[i].questMapPin then table.remove(db.waypoints, i) end
    end
    addon:AddWaypointZone(best.uiMapId, best.zx, best.zy, tostring(name))
    if db.waypoints[1] then db.waypoints[1].questMapPin = true; db.waypoints[1].area = best.area end
    if addon.RefreshOptions then addon.RefreshOptions() end
end

addon.QuestPointAt = PointAt

--------------------------------------------------------------------------------
-- Creatures, objects and items (no window needed: tests/thingsearch.lua)
--------------------------------------------------------------------------------
local MAX_RESULTS = 400
local MAX_SOURCES = 40          -- creatures or objects looked at for one way of getting an item

-- every name of one kind, each once, with all the ids that carry it. Read from the records' text without taking them apart,
-- which is quick enough to do the first time I search
local indexes = {}
local function Index(kind)
    if indexes[kind] then return indexes[kind] end
    local list, byName = {}, {}
    for id, text in pairs(ns.dataset[kind] or {}) do
        local name = text:match('^{"(.-)",') or text:match('^{"(.-)"}')
        if name and name ~= "" then
            if name:find("\\", 1, true) then name = name:gsub('\\(.)', "%1") end
            local e = byName[name]
            if not e then
                e = { thing = true, kind = kind, name = name, lname = name:lower(), ids = {} }
                byName[name] = e
                list[#list + 1] = e
            end
            e.ids[#e.ids + 1] = id
        end
    end
    for _, e in ipairs(list) do table.sort(e.ids) end
    indexes[kind] = list
    return list
end

-- what matches q, best first: the whole name, then names that start with it, then a word in the name, then anywhere
local function Find(kind, q)
    q = (q or ""):lower()
    local out = {}
    if #q < 2 then return out end
    for _, e in ipairs(Index(kind)) do
        local at = e.lname:find(q, 1, true)
        if at then
            e.rank = e.lname == q and 0 or at == 1 and 1 or e.lname:find(" " .. q, 1, true) and 2 or 3
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.name < b.name end)
    for i = #out, MAX_RESULTS + 1, -1 do out[i] = nil end
    return out
end

local function Friendly(npcId)
    local QDB = api.GetQuestie and api.GetQuestie()
    if not (QDB and QDB.IsFriendlyToPlayer) then return true end
    return QDB.IsFriendlyToPlayer(data.Field("npcs", npcId, "friendlyToFaction"))
end

-- the ways to get an item: { { how = "Sold by", store = "npcs", ids = { ... } }, ... } (vendors of the other side left out)
local WAYS = { { field = "vendors", how = "Sold by", store = "npcs", friendly = true },
               { field = "npcDrops", how = "Drops from", store = "npcs" },
               { field = "objectDrops", how = "Found in", store = "objects" } }
local function Ways(e)
    local out = {}
    for _, way in ipairs(WAYS) do
        local ids, seen = {}, {}
        for _, itemId in ipairs(e.ids) do
            local from = data.Field("items", itemId, way.field)
            for _, id in pairs(type(from) == "table" and from or {}) do
                if #ids < MAX_SOURCES and not seen[id] and (not way.friendly or Friendly(id)) then seen[id] = true; ids[#ids + 1] = id end
            end
        end
        if #ids > 0 then out[#out + 1] = { how = way.how, store = way.store, ids = ids } end
    end
    return out
end

-- every known place for a result: { spot = { instance, x, y, uiMapId, zx, zy, area }, what = "words for the arrow" }
local function Places(e)
    local out = {}
    local function Add(store, ids, how)
        local fn = store == "npcs" and api.AddNpcs or api.AddObjects
        if not fn then return end
        for n, id in ipairs(ids) do
            if n > MAX_SOURCES then break end
            local spots = {}
            pcall(fn, spots, { id })
            local who = how and data.Field(store, id, "name")
            for _, s in ipairs(spots) do
                out[#out + 1] = { spot = s, what = how and (e.name .. " - " .. how:lower() .. " " .. tostring(who or "?")) or e.name }
            end
        end
    end
    if e.kind == "items" then
        for _, way in ipairs(Ways(e)) do Add(way.store, way.ids, way.how) end
    else
        Add(e.kind, e.ids)
    end
    return out
end

-- the nearest of them on my continent, else any (a vendor before a drop at the same distance: they are listed first)
local function Best(places, px, py, pinst)
    local best, bd
    for _, p in ipairs(places) do
        local s = p.spot
        local d = (px and s.instance == pinst) and ((s.x - px) ^ 2 + (s.y - py) ^ 2) or 1e18
        if not bd or d < bd then best, bd = p, d end
    end
    return best
end

local function Levels(e)
    local lo, hi
    for _, id in ipairs(e.ids) do
        local a, b = tonumber(data.Field("npcs", id, "minLevel")), tonumber(data.Field("npcs", id, "maxLevel"))
        if a and a > 0 then
            lo = lo and math.min(lo, a) or a
            hi = math.max(hi or 0, b or a)
        end
    end
    if not lo then return nil end
    return lo == hi and tostring(lo) or (lo .. "-" .. hi)
end

local function MapName(id)
    local m = id and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    return m and m.name or nil
end

-- the tooltip's lines under the name
local function Details(e)
    local out = {}
    if e.kind == "npcs" then
        local sub = data.Field("npcs", e.ids[1], "subName")
        if sub and sub ~= "" then out[#out + 1] = sub end
        local lv = Levels(e)
        if lv then out[#out + 1] = "Level " .. lv end
    elseif e.kind == "items" then
        for _, way in ipairs(Ways(e)) do
            local names, seen = {}, {}
            for _, id in ipairs(way.ids) do
                local n = data.Field(way.store, id, "name")
                if n and not seen[n] then seen[n] = true; names[#names + 1] = n end
                if #names >= 4 then break end
            end
            if #names > 0 then out[#out + 1] = way.how .. ": " .. table.concat(names, ", ") .. (#way.ids > #names and " ..." or "") end
        end
    end
    local zones, seen = {}, {}
    for _, p in ipairs(Places(e)) do
        local z = MapName(p.spot.uiMapId)
        if z and not seen[z] then seen[z] = true; zones[#zones + 1] = z end
    end
    if #zones > 0 then
        local more = #zones > 4
        while #zones > 4 do table.remove(zones) end
        out[#out + 1] = "In: " .. table.concat(zones, ", ") .. (more and " ..." or "")
    else
        out[#out + 1] = "No place known"
    end
    return out
end
addon.ThingSearch = { Index = Index, Find = Find, Ways = Ways, Places = Places, Best = Best, Details = Details }

local function PointAtThing(e)
    local hbd = api.hbd
    local px, py, pinst; if hbd then px, py, pinst = hbd:GetPlayerWorldPosition() end
    local best = Best(Places(e), px, py, pinst)
    if not best then Print(L("no place known for ") .. tostring(e.name)) return end
    local db = DB()
    for i = #db.waypoints, 1, -1 do
        if db.waypoints[i].questMapPin then table.remove(db.waypoints, i) end
    end
    local s = best.spot
    addon:AddWaypointZone(s.uiMapId, s.zx, s.zy, best.what)
    if db.waypoints[1] then db.waypoints[1].questMapPin = true; db.waypoints[1].area = s.area end
    if addon.RefreshOptions then addon.RefreshOptions() end
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------
local results, offset = {}, 0
local MODES = { { key = "quests", label = "Quests" }, { key = "npcs", label = "Creatures" }, { key = "objects", label = "Objects" }, { key = "items", label = "Items" } }
local mode = "quests"

local function Status(e)
    if addon.QuestCompleted(e.id) then return "|cff888888done|r" end
    if addon.QuestInLog(e.id) then return "|cffffd100in log|r" end
    if not e.mine then return "|cff666666other race/class|r" end
    return "|cff55ff55open|r"
end

local function Render()
    if not win then return end
    for i = 1, ROWS do
        local row = win.rows[i]
        local e = results[offset + i]
        if e and e.thing then
            local lv = e.kind == "npcs" and Levels(e)
            row.fs:SetText(lv and string.format("|cffcccccc[%s]|r %s", lv, e.name) or e.name)
            row.st:SetText("")
            row.entry = e
            row:Show()
        elseif e then
            local zone = (e.zone and e.zone > 0) and (addon.AreaLabel(e.zone) or (C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(e.zone))) or nil
            row.fs:SetText(string.format("|cffcccccc[%d]|r %s  |cff888888%s|r", e.level or 0, e.name, zone and (" - " .. zone) or ""))
            row.st:SetText(Status(e))
            row.entry = e
            row:Show()
        else
            row.entry = nil
            row:Hide()
        end
    end
    local _, done, frac = addon.QuestIndex()
    if mode ~= "quests" then done = true end
    local text
    if #results == 0 then text = mode == "quests" and "no quests match" or "nothing matches" else text = string.format("%d match%s", #results, #results == 1 and "" or "es") end
    if #results > ROWS then text = text .. string.format("  (showing %d-%d, scroll for more)", offset + 1, math.min(#results, offset + ROWS)) end
    if not done then text = text .. string.format("  |cff888888(still reading the quest list: %d%%)|r", math.floor(frac * 100)) end
    win.count:SetText(text)
end

local function Search()
    if not win then return end
    local q = (win.edit:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    results, offset = {}, 0
    if mode ~= "quests" then
        results = Find(mode, q)
        Render()
        return
    end
    local index = addon.QuestIndex()
    if #q >= 2 then
        local lvl = tonumber(q)
        for _, e in ipairs(index) do
            if e.lname:find(q, 1, true) or (lvl and e.level == lvl and false) then results[#results + 1] = e end
            if #results >= 400 then break end
        end
        -- quests I can take first, then by level
        table.sort(results, function(a, b)
            if a.mine ~= b.mine then return a.mine end
            if a.level ~= b.level then return a.level < b.level end
            return a.name < b.name
        end)
    end
    Render()
end

local function SetMode(key)
    mode = key
    if not win then return end
    for _, b in ipairs(win.modes or {}) do b:SetEnabled(b.key ~= mode) end          -- the one in use is greyed
    win.hint:SetText(mode == "quests" and L("click: point the compass   shift-click: link") or L("click: point the compass"))
    Search()
end

local function ChatLink(e)
    return string.format("|cffffff00|Hquest:%d:%d|h[%s]|h|r", e.id, e.level or 0, e.name)
end

local function Build()
    local f = CreateFrame("Frame", "ForeverLazy_QuestSearch", UIParent)
    f:SetSize(520, 52 + ROWS * 22 + 44)
    f:SetPoint("CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    LookPanel(f)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetText(L("Find"))
    f.modes = {}
    for i, m in ipairs(MODES) do
        local b = LookSkin(CreateFrame("Button", nil, f, "UIPanelButtonTemplate"))
        b:SetSize(86, 20)
        b:SetPoint("TOPLEFT", 90 + (i - 1) * 90, -10)
        b:SetText(L(m.label))
        b.key = m.key
        b:SetScript("OnClick", function() SetMode(m.key) end)
        f.modes[i] = b
    end
    local close = LookClose(CreateFrame("Button", nil, f, "UIPanelCloseButton"))
    close:SetPoint("TOPRIGHT", 2, 2)
    local edit = CreateFrame("EditBox", "ForeverLazy_QuestSearchBox", f, "InputBoxTemplate")
    edit:SetSize(300, 22)
    edit:SetPoint("TOPLEFT", 22, -38)
    edit:SetAutoFocus(false)
    edit:SetScript("OnTextChanged", function() Search() end)
    edit:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    f.edit = edit
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.hint:SetPoint("LEFT", edit, "RIGHT", 10, 0)
    f.hint:SetText(L("click: point the compass   shift-click: link"))
    f.count = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.count:SetPoint("BOTTOMLEFT", 16, 14)
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(490, 20)
        r:SetPoint("TOPLEFT", 14, -66 - (i - 1) * 22)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
        r.fs = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        r.fs:SetPoint("LEFT", 4, 0); r.fs:SetWidth(390); r.fs:SetJustifyH("LEFT"); r.fs:SetWordWrap(false)
        r.st = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.st:SetPoint("RIGHT", -4, 0); r.st:SetJustifyH("RIGHT")
        r:SetScript("OnEnter", function(self)
            local e = self.entry
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(e.name, 1, 0.82, 0)
            for _, l in ipairs(e.thing and Details(e) or addon.QuestInfoLines(e.id)) do GameTooltip:AddLine(l, 1, 1, 1, e.thing) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            local e = self.entry
            if not e then return end
            if e.thing then
                PointAtThing(e)
            elseif IsShiftKeyDown() then
                if ChatEdit_InsertLink then ChatEdit_InsertLink(ChatLink(e)) end
            else
                PointAt(e.id, e.name)
            end
        end)
        r:Hide()
        f.rows[i] = r
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        local maxOff = math.max(0, #results - ROWS)
        offset = math.max(0, math.min(maxOff, offset - delta * 3))
        Render()
    end)
    -- the list is still being read when the window opens: keep the results fresh until it is done
    local acc = 0
    f:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc < 0.7 then return end
        acc = 0
        local _, done = addon.QuestIndex()
        if not done and (f.edit:GetText() or "") ~= "" then
            local keep = offset
            Search(); offset = keep; Render()
        elseif not f.settled then
            f.settled = done
            if done then Search() end
        end
    end)
    do local n = "ForeverLazy_QuestSearch"; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end
    f:Hide()
    return f
end

function addon.QuestSearchOpen(text, kind)
    win = win or Build()
    win:Show()
    addon.QuestIndex()
    SetMode(kind or "quests")
    if text and text ~= "" then win.edit:SetText(text); Search() end
    win.edit:SetFocus()
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    local c = (cmd or ""):lower()
    if c == "find" or c == "search" or c == "qfind" then
        local text = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local word, after = text:match("^(%a+)%s*(.*)$")
        local kinds = { creature = "npcs", npc = "npcs", mob = "npcs", object = "objects", item = "items" }
        local kind = word and kinds[word:lower()]
        addon.QuestSearchOpen(kind and after or text, kind)
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["QuestSearch.lua"] = true end end
