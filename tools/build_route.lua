-- Build data/Route.lua: the ORDER of quests in a levelling route, nothing else.
--   lua tools/build_route.lua <Alliance Guides.lua> <Horde Guides.lua> <shared Guides.lua> <out file>
-- The inputs are the guide files of the Polestar addon (GPL-3.0): Polestar_Guides_Alliance, Polestar_Guides_Horde and
-- Polestar_Guides (new zones both sides share). They are only READ AS TEXT here, never run. From each levelling guide, in the order
-- the guides follow one another, the converter keeps the "accept" and "turnin" steps: the quest number, a class limit, a race
-- limit and an "optional" flag. Nothing else is kept: no text, no coordinates.
--   https://github.com/fitzforge/polestar
local ALLI, HORDE, SHARED, OUT = arg[1], arg[2], arg[3], arg[4]
assert(OUT, "usage: lua build_route.lua <Alliance Guides.lua> <Horde Guides.lua> <shared Guides.lua> <out file>")

local function Read(path)
    local f = assert(io.open(path, "rb")); local t = f:read("*a"); f:close(); return t
end

local function List(text)
    local out = {}
    for v in (text or ""):gmatch('"([^"]+)"') do out[#out + 1] = v end
    return out
end

-- { classes = { "A" }, races = { "B" }, factions = { "C" } }  ->  three lists (nil when the limit is not there)
local function Only(text)
    if not text then return nil end
    local o = {}
    for _, key in ipairs({ "classes", "races", "factions" }) do
        local list = text:match(key .. " = (%b{})")
        if list then o[key] = List(list) end
    end
    return o
end

-- the guides of one file, in file order: { id, faction, races, category, minLevel, maxLevel, zone, next, choices, steps = { { only, when, goals } } }
local function Parse(text)
    local guides, g, step = {}, nil, nil
    for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local id = line:match('^\t\t\tid = "(.-)",')
        if id then
            g = { id = id, steps = {} }
            guides[#guides + 1] = g
            step = nil
        elseif g then
            local tabs = #line:match("^\t*")
            if tabs == 3 then
                local key, value = line:match("^\t\t\t(%w+) = (.*),$")
                if key == "faction" then g.faction = value:match('"(.-)"')
                elseif key == "races" then g.races = List(value)
                elseif key == "category" then g.category = value:match('"(.-)"')
                elseif key == "minLevel" then g.minLevel = tonumber(value)
                elseif key == "maxLevel" then g.maxLevel = tonumber(value)
                elseif key == "zoneName" then g.zone = value:match('"(.-)"')
                elseif key == "next" then g.next = value:match('"(.-)"')
                elseif key == "nextChoices" then g.choices = List(value)
                elseif key == "factionLevels" then
                    g.levels = {}
                    for fac, lo, hi in value:gmatch("(%a+) = { min = (%d+), max = (%d+) }") do g.levels[fac] = { tonumber(lo), tonumber(hi) } end
                end
            elseif tabs == 4 and line:match("^\t\t\t\t{$") then
                step = { goals = {} }
                g.steps[#g.steps + 1] = step
            elseif tabs == 5 and step then
                local only = line:match("^\t\t\t\t\tonly = (%b{})")
                if only then step.only = Only(only) end
                local when = line:match("^\t\t\t\t\twhen = (.*),$")
                if when then step.when = when end
            elseif tabs == 6 and step then
                local kind = line:match('^\t\t\t\t\t\t{ t = "(%a+)"')
                if kind == "accept" or kind == "turnin" then
                    local quest = line:match("quest = (%d+)")
                    if quest then
                        step.goals[#step.goals + 1] = {
                            kind = kind, quest = tonumber(quest),
                            only = Only(line:match("only = (%b{})")),
                            optional = line:find("optional = true", 1, true) ~= nil,
                        }
                    end
                end
            end
        end
    end
    return guides
end

local function Has(list, value)
    for _, v in ipairs(list or {}) do if v == value then return true end end
    return false
end

local function Join(list)
    local t = {}
    for i, v in ipairs(list) do t[i] = v end
    table.sort(t)
    return table.concat(t, ",")
end

-- steps that only some characters take (a group, a profession, money to spend) are optional for the route
local function SideTask(when)
    return when ~= nil and (when:find('k = "group"', 1, true) or when:find('k = "skill"', 1, true) or when:find('k = "money"', 1, true)) ~= nil
end

local MOST_CLASSES = 7           -- a quest for this many classes or more is for everyone

-- the tokens of one guide, as segments of steps that share a race limit: { { races = {...}|nil, tokens = { ... } }, ... }
local function Segments(g, faction)
    local segments, cur = {}, nil
    for _, step in ipairs(g.steps) do
        for _, goal in ipairs(step.goals) do
            local only = goal.only or step.only or {}
            local stepOnly = step.only or {}
            local factions = only.factions or stepOnly.factions
            if not factions or Has(factions, faction) then
                local races = only.races or stepOnly.races
                if races and g.races then      -- a guide for one race: only those of the step's races that it is for
                    local both = {}
                    for _, r in ipairs(races) do if Has(g.races, r) then both[#both + 1] = r end end
                    races = #both > 0 and both or nil
                    if not races then goto skip end
                end
                races = races or g.races
                local key = races and Join(races) or ""
                if not cur or cur.key ~= key then
                    cur = { key = key, races = races, tokens = {} }
                    segments[#segments + 1] = cur
                end
                local classes = only.classes or stepOnly.classes
                local mark = (goal.optional or SideTask(step.when)) and "?" or ""
                local base = (goal.kind == "accept" and "a" or "t") .. goal.quest
                if classes and #classes > 0 and #classes < MOST_CLASSES then
                    for _, c in ipairs(classes) do
                        local name = c:sub(1, 1):upper() .. c:sub(2):lower()
                        cur.tokens[#cur.tokens + 1] = base .. "!" .. name .. mark
                    end
                else
                    cur.tokens[#cur.tokens + 1] = base .. mark
                end
            end
            ::skip::
        end
    end
    return segments
end

local function Name(g, faction)
    local lo, hi = g.minLevel, g.maxLevel
    if g.levels and g.levels[faction] then lo, hi = g.levels[faction][1], g.levels[faction][2] end
    return string.format("%s-%s %s", lo or "?", hi or "?", g.zone or g.id)
end

local function Emit(o, faction, guides)
    local byId = {}
    for _, g in ipairs(guides) do byId[g.id] = g end
    local lower = faction:lower()
    local function Following(g)
        local want = g.next
        for _, c in ipairs(g.choices or {}) do
            if c:find("/" .. lower .. "/", 1, true) then want = c end
        end
        return want and byId[want] or nil
    end
    -- the route from each race's first guide
    local starts, chains = {}, {}
    for _, g in ipairs(guides) do
        if g.id:match("^forever/" .. lower .. "/%a+/01%-") then starts[#starts + 1] = g end
    end
    for _, s in ipairs(starts) do
        local chain, seen, g = {}, {}, s
        while g and not seen[g.id] do
            seen[g.id] = true
            chain[#chain + 1] = g
            g = Following(g)
        end
        chains[#chains + 1] = chain
    end
    -- the guides every race walks, once, after the ones only its own race walks
    local common = nil
    local own, shared = {}, {}
    for _, chain in ipairs(chains) do
        local mine, i = {}, 1
        while chain[i] and chain[i].races do mine[#mine + 1] = chain[i]; i = i + 1 end
        own[#own + 1] = mine
        if not common then common = {}; for j = i, #chain do common[#common + 1] = chain[j] end end
    end
    local order = {}
    for _, mine in ipairs(own) do for _, g in ipairs(mine) do order[#order + 1] = g end end
    for _, g in ipairs(common or {}) do order[#order + 1] = g end

    o[#o + 1] = string.format("  %s = {\n", faction)
    local n, tokens, inRoute = 0, 0, {}
    for _, g in ipairs(order) do
        inRoute[g.id] = true
        local name = Name(g, faction)
        for _, seg in ipairs(Segments(g, faction)) do
            if #seg.tokens > 0 then
                local who = {}
                if seg.races then
                    for _, r in ipairs(seg.races) do who[#who + 1] = (r == "Skyborne") and (faction .. " Skyborne") or r end
                else
                    who[1] = faction
                end
                for _, only in ipairs(who) do
                    n = n + 1; tokens = tokens + #seg.tokens
                    o[#o + 1] = string.format("    { name = %q, only = %q, steps = %q },\n", name, only, table.concat(seg.tokens, " "))
                end
            end
        end
    end
    o[#o + 1] = "  },\n"
    local missed = {}
    for _, g in ipairs(guides) do
        if g.category == "Leveling" and not inRoute[g.id] then missed[#missed + 1] = g.id end
    end
    return n, tokens, missed
end

local shared = Parse(Read(SHARED))
local function Faction(path, faction)
    local guides = Parse(Read(path))
    for _, g in ipairs(shared) do
        if g.category == "Leveling" then guides[#guides + 1] = g end
    end
    return guides
end

local o = {}
o[#o + 1] = "-- The order of quests in a 1-60 levelling route, per faction. Generated by tools/build_route.lua: do not edit.\n"
o[#o + 1] = "-- Route adapted from the Polestar addon's guides (https://github.com/fitzforge/polestar, GPL-3.0). Only the quest numbers and\n"
o[#o + 1] = "-- their order are kept here; see media/CREDITS.txt.\n"
o[#o + 1] = "-- steps: a123 = accept quest 123, t123 = turn it in, !Class = only that class, ? = optional. only = who takes the guide.\n"
o[#o + 1] = "local ADDON, ns = ...\nns.dataset.route = {\n"
local a, at, am = Emit(o, "Alliance", Faction(ALLI, "Alliance"))
local h, ht, hm = Emit(o, "Horde", Faction(HORDE, "Horde"))
o[#o + 1] = "}\n"
local f = assert(io.open(OUT, "wb")); f:write(table.concat(o)); f:close()
print(string.format("Alliance: %d entries, %d steps   Horde: %d entries, %d steps   written %s", a, at, h, ht, OUT))
if #am > 0 then print("Alliance levelling guides not on the route: " .. table.concat(am, ", ")) end
if #hm > 0 then print("Horde levelling guides not on the route: " .. table.concat(hm, ", ")) end
