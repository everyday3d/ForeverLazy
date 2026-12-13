-- lib-tipple: Tipple's library of things. Two jobs, both open to any addon through the global LibTipple.
--
-- 1. Lines on tooltips, without hooking them yourself:
--      LibTipple:AddItemLines("MyAddon", function(itemId, tooltip) return { { "a line", r = 1, g = 1, b = 1 } } end)
--      LibTipple:AddUnitLines("MyAddon", function(npcId, unit, tooltip) return { { "left", "right" } } end)
--      LibTipple:Remove("MyAddon")
--    A line is { left, right (or nil), r =, g =, b =, wrap = }. Return nil for nothing. An error only loses your own lines.
--
-- 2. Facts about things:
--      LibTipple:Item(itemId)   { name, drops = {...}, objects = {...}, vendors = {...}, quests = {...} } or nil
--      (and usedIn, madeBy: the recipes your characters know, see Recipes.lua)
--      LibTipple:Npc(npcId)     { name, minLevel, maxLevel, rank, title, zone } or nil
local ADDON, ns = ...
local DS = ns.dataset

local Lib = { VERSION = 1 }
ns.LibTipple = Lib          -- not a global: the standalone Tipple has its own

local function Secret(v) return _G.issecretvalue and _G.issecretvalue(v) or false end

--------------------------------------------------------------------------------
-- Records
--------------------------------------------------------------------------------
local parsed = { quests = {}, npcs = {}, objects = {}, items = {} }
local index = {}           -- kind -> field name -> position

local function Record(kind, id)
    local hit = parsed[kind][id]
    if hit ~= nil then return hit or nil end
    local text = DS[kind][id]
    local value = false
    if text then
        local fn = (loadstring or load)("return " .. text)
        local ok, r = pcall(fn or error)
        if ok and type(r) == "table" then value = r end
    end
    parsed[kind][id] = value
    return value or nil
end

local function Field(kind, id, name)
    local r = Record(kind, id)
    if not r then return nil end
    if not index[kind] then
        index[kind] = {}
        for i, n in ipairs(DS.fields[kind] or {}) do index[kind][n] = i end
    end
    local at = index[kind][name]
    return at and r[at]
end

-- the zone a creature or object is mostly found in, by the game's own name for it
local function ZoneOf(kind, id)
    local spawns = Field(kind, id, "spawns")
    local best, most = nil, 0
    for area, points in pairs(spawns or {}) do
        if #points > most or (#points == most and best and area < best) then best, most = area, #points end
    end
    if not best then return nil end
    local map = DS.zones and DS.zones.areaToMap and DS.zones.areaToMap[best]
    local info = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or nil
end

function Lib:ItemName(id) return Field("items", id, "name") end

function Lib:Npc(id)
    local name = Field("npcs", id, "name")
    if not name then return nil end
    return { id = id, name = name, minLevel = Field("npcs", id, "minLevel"), maxLevel = Field("npcs", id, "maxLevel"),
             rank = Field("npcs", id, "rank"), title = Field("npcs", id, "subName"), zone = ZoneOf("npcs", id) }
end

--------------------------------------------------------------------------------
-- Which quests want which item (built once, a slice at a time)
--------------------------------------------------------------------------------
local uses                 -- item id -> { { quest id, role } }
local queue, at = nil, 1

-- one slice of the work; true when the list is complete
function Lib:Step(count)
    if uses and not queue then return true end
    if not queue then
        uses, queue, at = {}, {}, 1
        local hidden = {}
        for _, id in ipairs(DS.hidden or {}) do hidden[id] = true end
        for id in pairs(DS.quests) do if not hidden[id] then queue[#queue + 1] = id end end
        table.sort(queue)
    end
    local function Add(item, quest, role)
        if type(item) ~= "number" or item == 0 then return end
        local list = uses[item] or {}
        uses[item] = list
        for _, u in ipairs(list) do if u[1] == quest then return end end
        list[#list + 1] = { quest, role }
    end
    local last = math.min(#queue, at + (count or 200) - 1)
    for i = at, last do
        local id = queue[i]
        local started = Field("quests", id, "startedBy")
        for _, item in ipairs(started and started[3] or {}) do Add(item, id, "starts") end
        local objectives = Field("quests", id, "objectives")
        for _, o in ipairs(objectives and objectives[3] or {}) do Add(o[1], id, "needs") end
        Add(Field("quests", id, "sourceItemId"), id, "used in")
        parsed.quests[id] = nil          -- only the index is kept
    end
    at = last + 1
    if at > #queue then queue = nil; return true end
    return false
end

-- is mine in a "may take this" bit mask? 0 or nothing means everyone
local function InMask(mask, number)
    if not mask or mask == 0 or not number then return true end
    return math.floor(mask / 2 ^ (number - 1)) % 2 == 1
end

local function ForMe(quest)
    local race = UnitRace and select(3, UnitRace("player"))
    local class = UnitClass and select(3, UnitClass("player"))
    return InMask(Field("quests", quest, "requiredRaces"), race) and InMask(Field("quests", quest, "requiredClasses"), class)
end

local function Done(quest)
    return C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(quest) and true or false
end

--------------------------------------------------------------------------------
-- Items
--------------------------------------------------------------------------------
-- the creature is friendly to my side, or nobody said
local function Sells(npc)
    local side = Field("npcs", npc, "friendlyToFaction")
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    if not side or not mine then return true end
    return side:find(mine:sub(1, 1), 1, true) ~= nil
end

local sources = {}         -- item id -> { drops, objects, vendors }: the part that never changes
local function Sources(id)
    if sources[id] then return sources[id] end
    local out = { drops = {}, objects = {}, vendors = {} }
    local chances = DS.drops and DS.drops[id]
    for _, npc in ipairs(Field("items", id, "npcDrops") or {}) do
        local name = Field("npcs", npc, "name")
        if name then
            out.drops[#out.drops + 1] = { id = npc, name = name, chance = chances and chances[npc],
                minLevel = Field("npcs", npc, "minLevel"), maxLevel = Field("npcs", npc, "maxLevel") }
        end
    end
    table.sort(out.drops, function(a, b)
        local x, y = a.chance or -1, b.chance or -1
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    for _, object in ipairs(Field("items", id, "objectDrops") or {}) do
        local name = Field("objects", object, "name")
        if name then out.objects[#out.objects + 1] = { id = object, name = name } end
    end
    for _, npc in ipairs(Field("items", id, "vendors") or {}) do
        local name = Field("npcs", npc, "name")
        if name then out.vendors[#out.vendors + 1] = { id = npc, name = name } end
    end
    sources[id] = out
    return out
end

-- where a source is, worked out only for the few that are shown
function Lib:Where(source, kind)
    return ZoneOf(kind == "objects" and "objects" or "npcs", source.id)
end

function Lib:Item(id)
    local usedIn, madeBy = {}, {}
    if self.Recipes then usedIn, madeBy = self:Recipes(id) end
    if not DS.items[id] and #usedIn == 0 and #madeBy == 0 then return nil end
    local s = Sources(id)
    local out = { id = id, name = Field("items", id, "name"), drops = s.drops, objects = s.objects, vendors = {}, quests = {},
                  usedIn = usedIn, madeBy = madeBy }
    for _, v in ipairs(s.vendors) do if Sells(v.id) then out.vendors[#out.vendors + 1] = v end end
    self:Step(100000)
    for _, u in ipairs(uses[id] or {}) do
        local quest, role = u[1], u[2]
        if not Done(quest) and ForMe(quest) then
            out.quests[#out.quests + 1] = { id = quest, role = role, name = Field("quests", quest, "name"),
                level = Field("quests", quest, "questLevel") }
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- Lines on tooltips
--------------------------------------------------------------------------------
local providers = { item = {}, unit = {} }

local function Register(kind, key, fn)
    assert(type(key) == "string" and type(fn) == "function", "LibTipple: give a name and a function")
    local list = providers[kind]
    for _, p in ipairs(list) do if p.key == key then p.fn = fn; return end end
    list[#list + 1] = { key = key, fn = fn }
end
function Lib:AddItemLines(key, fn) Register("item", key, fn) end
function Lib:AddUnitLines(key, fn) Register("unit", key, fn) end
function Lib:Remove(key)
    for _, list in pairs(providers) do
        for i = #list, 1, -1 do if list[i].key == key then table.remove(list, i) end end
    end
end

local function Draw(tip, kind, ...)
    local added = false
    for _, p in ipairs(providers[kind]) do
        local ok, lines = pcall(p.fn, ...)
        for _, l in ipairs(ok and type(lines) == "table" and lines or {}) do
            if l[2] then tip:AddDoubleLine(l[1], l[2], l.r or 1, l.g or 1, l.b or 1, 1, 1, 1)
            else tip:AddLine(l[1], l.r or 1, l.g or 1, l.b or 1, l.wrap) end
            added = true
        end
    end
    if added and tip.Show then tip:Show() end
end

function Lib:OnItem(tip, id)
    if not id or Secret(id) or not tip or tip.libTipple == id then return end
    tip.libTipple = id
    Draw(tip, "item", id, tip)
end

function Lib:OnUnit(tip)
    if not tip or not tip.GetUnit then return end
    local _, unit = tip:GetUnit()
    if Secret(unit) then unit = nil end
    unit = unit or "mouseover"
    local guid = UnitExists(unit) and UnitGUID(unit)
    if not guid or Secret(guid) then return end
    local kind, npc = tostring(guid):match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then return end
    Draw(tip, "unit", tonumber(npc), unit, tip)
end

local hooked = false
local function Hook()
    if hooked then return end
    hooked = true
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
        local tip = _G[name]
        if tip and tip.HookScript then pcall(tip.HookScript, tip, "OnTooltipCleared", function(self) self.libTipple = nil end) end
    end
    local types = Enum and Enum.TooltipDataType
    local function Mine(tip) return tip == GameTooltip or tip == ItemRefTooltip end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and types then
        pcall(TooltipDataProcessor.AddTooltipPostCall, types.Item, function(tip, data)
            if Mine(tip) then pcall(Lib.OnItem, Lib, tip, data and data.id) end
        end)
        pcall(TooltipDataProcessor.AddTooltipPostCall, types.Unit, function(tip)
            if Mine(tip) then pcall(Lib.OnUnit, Lib, tip) end
        end)
    else
        for _, name in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
            local tip = _G[name]
            if tip and tip.HookScript then
                pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    pcall(Lib.OnItem, Lib, self, link and tonumber(link:match("item:(%d+)")))
                end)
                pcall(tip.HookScript, tip, "OnTooltipSetUnit", function(self) pcall(Lib.OnUnit, Lib, self) end)
            end
        end
    end
end

local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    Hook()
    -- the quest list is made quietly after logging in, so the first tooltip does not stall
    if C_Timer and C_Timer.After then
        local function tick() if not Lib:Step(200) then C_Timer.After(0.05, tick) end end
        C_Timer.After(6, tick)
    end
end)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["TipLib.lua"] = true end end
