-- lib-tippleTalent: what talents a player took. Open to any addon through the global LibTippleTalent.
--   LibTippleTalent:Get(unit)              what is known about the player now, or nil
--   LibTippleTalent:Request(unit)          ask the game about them; true when an answer is on its way, else false and why
--   LibTippleTalent:Register(key, fn)      fn(guid, info) when an answer arrives (info is nil when none came)
--   info = { spec = "Holy (31/20/0)" or nil, total = 51, trees = { { name =, points =, talents = { { name =, rank =, max = } } } } }
-- Another player's talents have to be asked for (NotifyInspect); the answer comes a moment later (INSPECT_READY).
-- Answers to questions other addons asked are read too. Nothing is asked during a fight or while the inspect window is open.
local ADDON, ns = ...

local Lib = { VERSION = 1 }
ns.LibTippleTalent = Lib

local KEEP, GAP, WAIT = 600, 1.5, 4
local READS = { 0, 0.3, 1 }          -- the talents may arrive a moment after the answer: read again before believing "none"

local function Secret(v) return _G.issecretvalue and _G.issecretvalue(v) or false end
local function Plain(v, kind) if v == nil or Secret(v) or type(v) ~= kind then return nil end return v end

local cache = {}              -- guid -> { info =, till = }
local pending                 -- { guid =, at = }: the one question I am waiting on
local lastAsked               -- who anyone asked about last: the inspect talents are theirs
local lastSent = -100
local listeners = {}

function Lib:Register(key, fn) listeners[key] = fn end

local function Tell(guid, info)
    for _, fn in pairs(listeners) do pcall(fn, guid, info) end
end

--------------------------------------------------------------------------------
-- Reading a talent set
--------------------------------------------------------------------------------
local function SpellName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id)) or nil
end

local function TalentName(configID, node)
    local entry = (node.activeEntry and node.activeEntry.entryID) or (node.entryIDs and node.entryIDs[1])
    if not entry then return nil end
    local ok, info = pcall(C_Traits.GetEntryInfo, configID, entry)
    if not ok or not info or not info.definitionID then return nil end
    local okD, def = pcall(C_Traits.GetDefinitionInfo, info.definitionID)
    if not okD or not def then return nil end
    return Plain(def.overrideName, "string") or Plain(SpellName(def.spellID), "string")
end

-- the info for a talent set, or nil and the step that failed
function Lib:Read(configID)
    local C = C_Traits
    if not (C and C.GetConfigInfo and C.GetTreeNodes and C.GetNodeInfo and C.GetGroupDisplayInfoByTreeID) then return nil, "no talent functions" end
    if not configID then return nil, "no talent set id" end
    local ok, config = pcall(C.GetConfigInfo, configID)
    local treeID = ok and type(config) == "table" and type(config.treeIDs) == "table" and Plain(config.treeIDs[1], "number")
    if not treeID then return nil, "no talent set" end
    local okG, displays = pcall(C.GetGroupDisplayInfoByTreeID, treeID)
    if not okG or type(displays) ~= "table" then return nil, "no tree names" end
    local trees, byGroup = {}, {}
    for _, d in ipairs(displays) do
        if type(d) == "table" and Plain(d.groupID, "number") then
            local tree = { order = Plain(d.orderIndex, "number") or (#trees + 1),
                           name = Plain(d.displayName, "string") or ("Tree " .. (#trees + 1)), points = 0, talents = {} }
            trees[#trees + 1] = tree
            byGroup[d.groupID] = tree
        end
    end
    if #trees == 0 then return nil, "no tree names" end
    table.sort(trees, function(a, b) return a.order < b.order end)
    local okN, ids = pcall(C.GetTreeNodes, treeID)
    if not okN or type(ids) ~= "table" then return nil, "no talent list" end
    local nodes = {}
    for _, id in ipairs(ids) do
        local okI, node = pcall(C.GetNodeInfo, configID, id)
        if okI and type(node) == "table" then nodes[#nodes + 1] = node end
    end
    if #nodes == 0 then return nil, "no talent list" end

    -- inspect answers sometimes leave "purchased" empty and only fill "active", so that is the second try
    local field = "activeRank"
    for _, n in ipairs(nodes) do if (Plain(n.ranksPurchased, "number") or 0) > 0 then field = "ranksPurchased"; break end end

    local total = 0
    for _, n in ipairs(nodes) do
        local rank = Plain(n[field], "number") or 0
        if rank > 0 then
            for _, group in ipairs(n.groupIDs or {}) do
                local tree = byGroup[group]
                if tree then
                    tree.points, total = tree.points + rank, total + rank
                    local name = TalentName(configID, n)
                    if name then
                        tree.talents[#tree.talents + 1] = { name = name, rank = rank, max = Plain(n.maxRanks, "number") or rank,
                            y = Plain(n.posY, "number") or 0, x = Plain(n.posX, "number") or 0 }
                    end
                    break
                end
            end
        end
    end
    local best, parts = nil, {}
    for _, t in ipairs(trees) do
        table.sort(t.talents, function(a, b) if a.y ~= b.y then return a.y < b.y end return a.x < b.x end)
        parts[#parts + 1] = tostring(t.points)
        if t.points > 0 and (not best or t.points > best.points) then best = t end
    end
    return { trees = trees, total = total, spec = best and string.format("%s (%s)", best.name, table.concat(parts, "/")) or nil }
end

--------------------------------------------------------------------------------
-- Asking and remembering
--------------------------------------------------------------------------------
local function GuidOf(unit) return unit and Plain(UnitGUID(unit), "string") or nil end

function Lib:Get(unit)
    local me = unit and UnitIsUnit(unit, "player")
    if not Secret(me) and me then
        local config = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
        return (self:Read(config))
    end
    local guid = GuidOf(unit)
    local known = guid and cache[guid]
    if known and GetTime() < known.till then return known.info end
end

local function CanAsk(unit)
    if InCombatLockdown() then return false, "in a fight" end
    if not (NotifyInspect and CanInspect) then return false, "no inspect functions" end
    if _G.InspectFrame and _G.InspectFrame:IsShown() then return false, "the game's inspect window is open" end
    local player = UnitIsPlayer(unit)
    if Secret(player) or not player then return false, "not a player" end
    local ok, can = pcall(CanInspect, unit)
    if not ok or Secret(can) or not can then return false, "the game will not inspect them (too far, or the other side)" end
    return true
end

function Lib:Request(unit)
    local ok, why = CanAsk(unit)
    if not ok then return false, why end
    local guid = GuidOf(unit)
    if not guid then return false, "the game hides who this is" end
    local now = GetTime()
    if pending and now - pending.at < WAIT and pending.guid == guid then return true end
    local wait = GAP - (now - lastSent)
    if wait > 0 then
        -- too soon after the last one: ask in a moment, if that unit is still the same player
        C_Timer.After(wait + 0.05, function() if GuidOf(unit) == guid and not Lib:Get(unit) then Lib:Request(unit) end end)
        return true
    end
    lastSent = now
    local mine = { guid = guid, at = now }
    pending, lastAsked = mine, guid
    if not pcall(NotifyInspect, unit) then pending = nil; return false, "the game refused" end
    C_Timer.After(WAIT, function()
        if pending ~= mine then return end
        pending = nil
        Tell(guid, nil)
    end)
    return true
end

local function InspectConfig()
    return (Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID) or -1
end

local function Answer(guid, step, asked)
    if lastAsked ~= guid then return end          -- someone else has been asked about since: the talents are no longer theirs
    local info = Lib:Read(InspectConfig())
    if (not info or info.total == 0) and step < #READS then
        C_Timer.After(READS[step + 1] - READS[step], function() pcall(Answer, guid, step + 1, asked) end)
        return
    end
    if info then cache[guid] = { info = info, till = GetTime() + (info.total > 0 and KEEP or 30) } end
    Tell(guid, info)
    -- let the game drop the inspect data, but only when the question was mine and its own window is not using it
    if asked and ClearInspectPlayer and not (_G.InspectFrame and _G.InspectFrame:IsShown()) then pcall(ClearInspectPlayer) end
end

local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "INSPECT_READY")
events:SetScript("OnEvent", function(_, _, guid)
    guid = Plain(guid, "string")
    if not guid or guid ~= lastAsked then return end
    local asked = pending ~= nil and pending.guid == guid
    if asked then pending = nil end
    pcall(Answer, guid, 1, asked)
end)

if hooksecurefunc and NotifyInspect then
    pcall(hooksecurefunc, "NotifyInspect", function(unit)
        local ok, guid = pcall(GuidOf, unit)
        lastAsked = ok and guid or nil
    end)
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["TipTalentLib.lua"] = true end end
