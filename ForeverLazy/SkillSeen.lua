-- Learn by play: the Skill-Up Planner's recipe finder knows a lot from the shipped data, but not every recipe's source.
-- This file fills the gaps from what you see in the game, and keeps it:
--   open a vendor        every recipe he sells is remembered with where he stands
--   see a quest offer    a recipe in its rewards is remembered with the quest and who gives it
--   open a trainer       the trainer is remembered for that profession
--   loot a recipe        the Hive (Hive.lua) already counts what dropped it
-- The window shows these lines as "seen by you".
local ADDON, ns = ...
local addon = ns.addon
local SU = ns.SkillUp
if not (addon and SU) then return end
if addon.skillQuiet then return end          -- Skillbench is installed, so it has the planner
local api = ns.api

local function Root()
    local root = addon.GetRoot()
    root.recipeSeen = root.recipeSeen or { vendors = {}, quests = {}, trainers = {} }
    return root.recipeSeen
end

-- every recipe item of every profession, by item id (built the first time it is needed)
local isRecipe
local function RecipeItems()
    if isRecipe then return isRecipe end
    isRecipe = {}
    local data = SU.Data()
    for _, list in pairs(data and data.recipes or {}) do
        for _, r in ipairs(list) do if r.ri then isRecipe[r.ri] = true end end
    end
    return isRecipe
end

local function ItemId(link)
    return link and tonumber(tostring(link):match("item:(%d+)"))
end

local function Here()
    local zx, zy, map = nil, nil, nil
    if api and api.hbd and api.hbd.GetPlayerZonePosition then zx, zy, map = api.hbd:GetPlayerZonePosition() end
    return map, zx, zy
end

local function MapName(map)
    if not map then return nil end
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name
end

local function NpcId(unit)
    local guid = UnitGUID and UnitGUID(unit)
    if issecretvalue and issecretvalue(guid) then return nil end
    return guid and tonumber((select(6, strsplit("-", guid))))
end

-- a vendor's window
local function Merchant()
    local set = RecipeItems()
    local npc = NpcId("npc")
    local name = UnitName and UnitName("npc")
    local map, zx, zy = Here()
    if not (npc and name and map and GetMerchantNumItems) then return end
    local seen = Root().vendors
    for i = 1, GetMerchantNumItems() do
        local id = ItemId(GetMerchantItemLink(i))
        if id and set[id] then
            seen[id] = seen[id] or {}
            seen[id][npc] = { name = name, map = map, zx = zx, zy = zy, when = time and time() or 0 }
        end
    end
end

-- a quest offer or hand-in: what is promised as a reward
local function QuestRewards()
    local set = RecipeItems()
    local title = GetTitleText and GetTitleText()
    if not (title and title ~= "" and GetNumQuestRewards and GetNumQuestChoices) then return end
    local giver = UnitName and UnitName("npc")
    local map, zx, zy = Here()
    local function Take(kind, count)
        for i = 1, count do
            local id = ItemId(GetQuestItemLink and GetQuestItemLink(kind, i))
            if id and set[id] then
                local seen = Root().quests
                seen[id] = seen[id] or {}
                seen[id][title] = { giver = giver, map = map, zx = zx, zy = zy }
            end
        end
    end
    Take("choice", GetNumQuestChoices() or 0)
    Take("reward", GetNumQuestRewards() or 0)
end

-- a trainer's window: which profession he teaches, and where he is
local function Trainer()
    local npc = NpcId("npc")
    local name = UnitName and UnitName("npc")
    local map, zx, zy = Here()
    if not (npc and name and map) then return end
    local prof
    local line = GetTrainerServiceSkillLine and GetTrainerServiceSkillLine(1)
    for _, p in ipairs(SU.Professions()) do
        if line and tostring(line):find(p, 1, true) then prof = p end
    end
    if not prof then return end
    local t = Root().trainers
    t[prof] = t[prof] or {}
    t[prof][npc] = { name = name, map = map, zx = zx, zy = zy }
end

-- what I have seen about one recipe item: { vendors = { {name, zone, map, zx, zy} }, quests = { {title, giver, zone} }, drops = hive }
function addon.RecipeSeen(itemId)
    local seen = Root()
    local out = { vendors = {}, quests = {} }
    for npc, v in pairs(seen.vendors[itemId] or {}) do
        out.vendors[#out.vendors + 1] = { npc = npc, name = v.name, zone = MapName(v.map), map = v.map, zx = v.zx, zy = v.zy }
    end
    table.sort(out.vendors, function(a, b) return (a.name or "") < (b.name or "") end)
    for title, q in pairs(seen.quests[itemId] or {}) do
        out.quests[#out.quests + 1] = { title = title, giver = q.giver, zone = MapName(q.map), map = q.map, zx = q.zx, zy = q.zy }
    end
    table.sort(out.quests, function(a, b) return a.title < b.title end)
    out.drop = addon.HiveBest and addon.HiveBest(itemId) or nil
    return out
end

function addon.TrainersSeen(profession)
    local out = {}
    for npc, t in pairs(Root().trainers[profession] or {}) do
        out[#out + 1] = { npc = npc, name = t.name, zone = MapName(t.map), map = t.map, zx = t.zx, zy = t.zy }
    end
    table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
    return out
end

local f = CreateFrame("Frame")
f:RegisterEvent("MERCHANT_SHOW")
f:RegisterEvent("MERCHANT_UPDATE")
f:RegisterEvent("QUEST_DETAIL")
f:RegisterEvent("QUEST_COMPLETE")
f:RegisterEvent("TRAINER_SHOW")
f:SetScript("OnEvent", function(_, event)
    local fn = (event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE") and Merchant
        or (event == "QUEST_DETAIL" or event == "QUEST_COMPLETE") and QuestRewards or Trainer
    pcall(fn)
end)

do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["SkillSeen.lua"] = true end end
