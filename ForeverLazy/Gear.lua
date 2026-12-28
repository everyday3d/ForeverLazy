-- Gear scoring: how much better is an item than what I wear in its slot, for my class and spec?
--   /lazy gear               which spec and weights I am scored with
--   /lazy gear stats [item]  the stat names the game gives for an item (a link, the item under the mouse, or my worn gear)
-- Stat priorities per spec come from the WoW Forever pre-raid priority list (WoWSims stat weights), turned into weights:
-- the first stat counts 1.0, the next 0.8, 0.65, 0.5 and so on. Hit counts only until the hit cap is reached. Spell
-- penetration is capped low on purpose: it tops the raid lists but does nothing for levelling.
-- addon.GearGain(link, slots, equipLoc, ilvl) -> gain, note   (nil when the item gives nothing to compare)
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local Print = addon.Print

local function DB() return addon.GetDB() end

--------------------------------------------------------------------------------
-- The game's stat names, as short keys
--------------------------------------------------------------------------------
local STAT_KEYS = {
    ITEM_MOD_STRENGTH_SHORT = "STR", ITEM_MOD_AGILITY_SHORT = "AGI", ITEM_MOD_STAMINA_SHORT = "STA",
    ITEM_MOD_INTELLECT_SHORT = "INT", ITEM_MOD_SPIRIT_SHORT = "SPI",
    ITEM_MOD_ATTACK_POWER_SHORT = "AP", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RAP", ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "FAP",
    ITEM_MOD_SPELL_POWER_SHORT = "SP", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "SP",
    ITEM_MOD_HEALING_DONE_SHORT = "HEAL", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "HEAL",
    ITEM_MOD_CRIT_RATING_SHORT = "CRIT", ITEM_MOD_CRIT_MELEE_RATING_SHORT = "CRIT", ITEM_MOD_CRIT_RANGED_RATING_SHORT = "CRIT",
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = "CRIT",
    ITEM_MOD_HIT_RATING_SHORT = "HIT", ITEM_MOD_HIT_MELEE_RATING_SHORT = "HIT", ITEM_MOD_HIT_RANGED_RATING_SHORT = "HIT",
    ITEM_MOD_HIT_SPELL_RATING_SHORT = "HIT",
    ITEM_MOD_HASTE_RATING_SHORT = "HASTE", ITEM_MOD_HASTE_MELEE_RATING_SHORT = "HASTE", ITEM_MOD_HASTE_RANGED_RATING_SHORT = "HASTE",
    ITEM_MOD_HASTE_SPELL_RATING_SHORT = "HASTE",
    ITEM_MOD_EXPERTISE_RATING_SHORT = "EXPERTISE", ITEM_MOD_SPELL_PENETRATION_SHORT = "SPELLPEN",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "DEF", ITEM_MOD_DODGE_RATING_SHORT = "DODGE", ITEM_MOD_PARRY_RATING_SHORT = "PARRY",
    ITEM_MOD_BLOCK_RATING_SHORT = "BLOCK", ITEM_MOD_BLOCK_VALUE_SHORT = "BLOCKVAL",
    ITEM_MOD_MANA_REGENERATION_SHORT = "MP5", ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "DPS", RESISTANCE0_NAME = "ARMOR",
}
addon.GearStatKeys = STAT_KEYS

--------------------------------------------------------------------------------
-- What each kind of character needs besides its priority list
--------------------------------------------------------------------------------
local BASE = {
    melee  = { AP = 0.5, FAP = 0.5, STA = 0.3, STR = 0.7, AGI = 0.5, DPS = 4, ARMOR = 0.015 },
    ranged = { AP = 0.4, RAP = 0.5, STA = 0.3, AGI = 0.4, INT = 0.15, DPS = 6, ARMOR = 0.01 },
    caster = { SP = 0.6, INT = 0.4, SPI = 0.2, STA = 0.3, MP5 = 0.4, DPS = 2, ARMOR = 0.005 },
    healer = { HEAL = 0.8, SP = 0.5, INT = 0.5, SPI = 0.3, STA = 0.25, MP5 = 0.6, DPS = 1, ARMOR = 0.005 },
    tank   = { STA = 0.5, ARMOR = 0.04, STR = 0.2, AGI = 0.3, DPS = 3, BLOCKVAL = 0.3 },
}
local RANK = { 1.0, 0.8, 0.65, 0.5, 0.4, 0.3, 0.25 }
-- these never count much for levelling, wherever the raid lists put them
local CEILING = { SPELLPEN = 0.15, EXPERTISE = 0.7 }

-- the hit cap each kind of character wants (percent)
local CAP = { melee = 8, ranged = 8, tank = 8, caster = 17 }

local LABEL = { melee = "melee", ranged = "ranged", caster = "caster", healer = "healer", tank = "tank" }

--------------------------------------------------------------------------------
-- The specs: class -> talent tree number -> { name, kind, priority list }
--------------------------------------------------------------------------------
local SPECS = {
    WARRIOR = {
        { "Arms", "melee", { "HIT", "CRIT", "STR", "AGI", "EXPERTISE", "HASTE" } },
        { "Fury", "melee", { "EXPERTISE", "CRIT", "STR", "HASTE", "AGI", "HIT" } },
        { "Protection", "tank", { "DEF", "EXPERTISE", "STA", "BLOCKVAL", "AGI", "STR" } },
    },
    PALADIN = {
        { "Holy", "healer", { "HEAL", "MP5", "CRIT", "HASTE", "INT", "SPI" } },
        { "Protection", "tank", { "DEF", "BLOCK", "STA", "DODGE", "PARRY", "AGI" } },
        { "Retribution", "melee", { "HIT", "EXPERTISE", "CRIT", "STR", "SP", "AGI" } },
    },
    HUNTER = {
        { "Beast Mastery", "ranged", { "HIT", "CRIT", "AGI", "HASTE" } },
        { "Marksmanship", "ranged", { "CRIT", "HIT", "AGI", "HASTE" } },
        { "Survival", "ranged", { "CRIT", "HIT", "AGI", "HASTE" } },
    },
    ROGUE = {
        { "Assassination", "melee", { "HIT", "EXPERTISE", "AGI", "CRIT", "HASTE", "STR" } },
        { "Combat", "melee", { "EXPERTISE", "HIT", "AGI", "HASTE", "CRIT", "STR" } },
        { "Subtlety", "melee", { "EXPERTISE", "HIT", "AGI", "CRIT", "HASTE", "STR" } },
    },
    PRIEST = {
        { "Discipline", "healer", { "HEAL", "CRIT", "MP5", "INT", "SPI", "HASTE" } },
        { "Holy", "healer", { "HEAL", "MP5", "HASTE", "INT", "SPI", "CRIT" } },
        { "Shadow", "caster", { "HIT", "SP", "CRIT", "HASTE", "SPI" } },
    },
    SHAMAN = {
        { "Elemental", "caster", { "HASTE", "HIT", "SP", "CRIT", "INT" } },
        { "Enhancement", "melee", { "HIT", "EXPERTISE", "HASTE", "CRIT", "STR", "AGI" } },
        { "Restoration", "healer", { "HEAL", "MP5", "HASTE", "CRIT", "INT", "SPI" } },
    },
    MAGE = {
        { "Arcane", "caster", { "HASTE", "HIT", "SP", "INT", "CRIT" } },
        { "Fire", "caster", { "HIT", "SP", "CRIT", "HASTE", "INT" } },
        { "Frost", "caster", { "HIT", "HASTE", "SP", "CRIT", "INT" } },
    },
    WARLOCK = {
        { "Affliction", "caster", { "SP", "CRIT", "HIT", "INT", "HASTE" } },
        { "Demonology", "caster", { "HIT", "SP", "CRIT", "HASTE", "INT" } },
        { "Destruction", "caster", { "HIT", "SP", "CRIT", "INT", "HASTE" } },
    },
    DRUID = {
        { "Balance", "caster", { "HIT", "SP", "HASTE", "CRIT", "INT" } },
        { "Feral", "melee", { "AGI", "STR", "HIT", "CRIT", "EXPERTISE", "HASTE" } },
        { "Restoration", "healer", { "HEAL", "MP5", "SPI", "INT", "HASTE", "CRIT" } },
    },
}
-- the same, for a spec I pick by hand in Options (the old role list)
local ROLE_SPEC = {
    str_melee = { "Strength melee", "melee", { "STR", "HIT", "CRIT", "AGI" } },
    agi_melee = { "Agility melee", "melee", { "AGI", "HIT", "CRIT", "STR" } },
    hunter    = { "Hunter", "ranged", { "HIT", "CRIT", "AGI" } },
    caster    = { "Caster", "caster", { "HIT", "SP", "CRIT", "INT" } },
    healer    = { "Healer", "healer", { "HEAL", "MP5", "INT", "SPI" } },
    tank      = { "Tank", "tank", { "DEF", "STA", "BLOCK", "DODGE", "PARRY", "AGI" } },
}
-- before any talent point is spent (and for a class that has no tree named here)
local DEFAULT_TREE = { WARRIOR = 1, PALADIN = 3, HUNTER = 2, ROGUE = 2, PRIEST = 3, SHAMAN = 2, MAGE = 3, WARLOCK = 1, DRUID = 2 }

-- WOWSIMS BEGIN
-- Stat weights from the WoWSims team's World of Warcraft Forever simulator, https://github.com/wowsims/forever
-- (their pre-raid sets where there are several). Specs they give no weights for keep the priority lists above.
--
-- MIT License. Copyright (c) 2022 wowsims team
-- Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
-- documentation files (the "Software"), to deal in the Software without restriction, including without limitation the
-- rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
-- permit persons to whom the Software is furnished to do so, subject to the following conditions: The above copyright
-- notice and this permission notice shall be included in all copies or substantial portions of the Software.
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO
-- THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
-- TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
-- SOFTWARE.
-- "per" is the stat counted as 1.0 (the others are scaled to it, which changes no percentage).
local TURRET = { per = "AGI", AGI = 1, INT = 0.81, SPI = 0.21, AP = 0.34, RAP = 0.34, HIT = 1.32, CRIT = 0.87, HASTE = 0.84, MP5 = 0.66, DPS = 2.63 }
local TURRET_NOPET = {}
for k, v in pairs(TURRET) do TURRET_NOPET[k] = v end
TURRET_NOPET.HASTE = 0.68
local WOWSIMS = {
    WARRIOR = {
        { per = "STR", STR = 2.2, AGI = 1.76, AP = 1, HIT = 5.03, HASTE = 1.29, CRIT = 2.32, EXPERTISE = 1.57, DPS = 16.71 },
        { per = "STR", STR = 2.2, AGI = 1.7, AP = 1, HIT = 1.69, HASTE = 1.76, CRIT = 2.26, EXPERTISE = 2.35, DPS = 12.59 },
        { per = "STA", STA = 1.15, STR = 0.62, AGI = 0.56, AP = 0.27, HIT = 0.04, CRIT = 0.44, HASTE = 0.27, EXPERTISE = 2.16,
          DEF = 0.32, BLOCK = 0, BLOCKVAL = 0.74, DODGE = 0.09, PARRY = 0.11, ARMOR = 0.07, DPS = 1.39 },
    },
    PALADIN = {
        [3] = { per = "STR", STR = 2.4, AGI = 1.79, INT = 1.11, SP = 1.46, AP = 1, HIT = 6.726, CRIT = 2.458, HASTE = 2.067,
                EXPERTISE = 5.341, MP5 = 0.03, DPS = 14.25 },
    },
    HUNTER = { TURRET, TURRET, TURRET_NOPET },
    ROGUE = {
        { per = "AGI", STA = 0.01, AGI = 2.06, STR = 1.1, CRIT = 2.02, HASTE = 1.93, HIT = 2.8, EXPERTISE = 2.77, AP = 1, DPS = 8.44 },
        { per = "AGI", STA = 0.01, AGI = 1.96, STR = 1.1, CRIT = 1.7, HASTE = 1.72, HIT = 2.42, EXPERTISE = 2.55, AP = 1, DPS = 10.57 },
        { per = "AGI", STA = 0.01, AGI = 1.93, STR = 1.1, CRIT = 1.63, HASTE = 1.43, HIT = 2.12, EXPERTISE = 2.42, AP = 1, DPS = 10.47 },
    },
    PRIEST = {
        { per = "HEAL", HEAL = 1, SP = 1, CRIT = 0.7, HASTE = 0.15, INT = 0.2, SPI = 0.15, MP5 = 0.4 },
        { per = "HEAL", HEAL = 1, SP = 1, CRIT = 0.3, HASTE = 0.5, INT = 0.35, SPI = 0.3, MP5 = 0.6 },
        { per = "SP", INT = 0.26, SP = 1, HIT = 1.2, CRIT = 0.99, HASTE = -0.09, MP5 = 0.01, SPELLPEN = 2.49 },
    },
    SHAMAN = {
        { per = "SP", INT = 0.19, SPI = 0.02, SP = 1, HIT = 1.18, CRIT = 0.61, HASTE = 1.23, MP5 = 0.04, SPELLPEN = 1.81 },
        { per = "STR", STR = 2.2, AGI = 1.54, INT = 2.21, SPI = 0.28, AP = 1, HIT = 7.7, CRIT = 2.91, HASTE = 2.52,
          EXPERTISE = 5.02, SP = 1.38, SPELLPEN = 3.09, DPS = 14.44 },
    },
    DRUID = {
        { per = "SP", INT = 0.23, SPI = 0.02, SP = 1, HIT = 1.15, CRIT = 0.72, HASTE = 1, MP5 = 0.08 },
        { per = "AGI", STR = 0.598, AGI = 0.677, INT = 0.051, SPI = 0.021, AP = 0.245, FAP = 0.245, HIT = 0.575, CRIT = 0.53,
          HASTE = 0.207, EXPERTISE = 0.55, MP5 = 0.072, DPS = 2.168 },
    },
}
-- Mage, warlock, paladin healing and tanking, and the shaman and druid healers: from GearSimForever
-- (https://github.com/BeepBeepPhew/GearSimForever, Profiles.lua, single target), GNU GPL v3, the same licence as this.
-- Its healer shaman and druid numbers are set by hand, the rest came from the WoWSims simulator. Its hit, crit, haste,
-- dodge, parry and block are per 1%, so they are divided by the rating one percent costs (from WoWSims).
local PER = { HIT = 10, CRIT = 14, HASTE = 10, DODGE = 12, PARRY = 15, BLOCK = 5 }
local function GSF(per, set)
    set.per = per
    for stat, rating in pairs(PER) do if set[stat] then set[stat] = set[stat] / rating end end
    return set
end
-- healers: spell power on an item heals too, so it counts as healing does
WOWSIMS.MAGE = {
    GSF("SP", { SP = 1, HIT = 14.0, CRIT = 9.9, HASTE = 7.1, INT = 1.26, SPI = 0.69, MP5 = 0.75 }),
    GSF("SP", { SP = 1, HIT = 15.7, CRIT = 13.2, HASTE = 4.0, INT = 0.62, SPI = 0.12, MP5 = 0.34 }),
    GSF("SP", { SP = 1, HIT = 12.6, CRIT = 9.4, HASTE = 12.0, INT = 0.27, SPI = 0.12, MP5 = 0.22 }),
}
WOWSIMS.WARLOCK = {
    GSF("SP", { SP = 1, HIT = 9.5, CRIT = 10.5, HASTE = 1.5, INT = 0.27, SPI = 0.1, MP5 = 0.16, STA = 0.15 }),
    GSF("SP", { SP = 1, HIT = 13.7, CRIT = 12.7, HASTE = 11.3, INT = 0.48, SPI = 0.19, MP5 = 0.42, STA = 0.25 }),
    GSF("SP", { SP = 1, HIT = 11.0, CRIT = 9.8, HASTE = 5.7, INT = 0.32, SPI = 0.17, MP5 = 0.3, STA = 0.1 }),
}
WOWSIMS.PALADIN[1] = GSF("HEAL", { HEAL = 1, SP = 1, CRIT = 9.5, HASTE = 4.5, MP5 = 0.9, INT = 0.65, SPI = 0.2 })
WOWSIMS.PALADIN[2] = GSF("STA", { STA = 2.4, DEF = 2.5, ARMOR = 0.12, DODGE = 17.0, PARRY = 18.0, BLOCK = 15.0, BLOCKVAL = 1.25,
    STR = 1.45, SP = 1.4, AGI = 1.2, AP = 0.6, HIT = 18.0, CRIT = 20.0, HASTE = 14.5, DPS = 3.5, INT = 0.35, MP5 = 0.5 })
WOWSIMS.SHAMAN[3] = GSF("HEAL", { HEAL = 1, SP = 1, HASTE = 5.5, CRIT = 5.5, MP5 = 0.95, INT = 0.45, SPI = 0.2 })
WOWSIMS.DRUID[3] = GSF("HEAL", { HEAL = 1, SP = 1, HASTE = 5.0, CRIT = 4.5, MP5 = 0.75, SPI = 0.55, INT = 0.4 })
local function FromSims(set)
    local w = {}
    local one = set[set.per]
    for stat, v in pairs(set) do
        if stat ~= "per" then w[stat] = v / one end
    end
    -- they are raid numbers: a little stamina and armour still breaks a tie while levelling, and spell penetration,
    -- which does nothing out in the world, stays low
    if not w.STA or w.STA < 0.05 then w.STA = 0.05 end
    if not w.ARMOR then w.ARMOR = 0.002 end
    if w.SPELLPEN then w.SPELLPEN = math.min(w.SPELLPEN, CEILING.SPELLPEN) end
    return w
end
addon.GearSimWeights = function(class, tree) local set = WOWSIMS[class] and WOWSIMS[class][tree]; return set and FromSims(set) or nil end
-- WOWSIMS END

-- turn a priority list into weights
local function Weights(kind, priority)
    local w = {}
    for stat, v in pairs(BASE[kind]) do w[stat] = v end
    for i, stat in ipairs(priority) do
        local r = RANK[i] or 0.2
        if CEILING[stat] then r = math.min(r, CEILING[stat]) end
        if not w[stat] or r > w[stat] then w[stat] = r end
    end
    return w
end

local cacheKey, cached
-- my spec: { name, kind, weights, cap, forced }
function addon.GearSpec()
    local db = DB()
    local pick = db and db.rewardRole
    local class = select(2, UnitClass("player"))
    local tree
    if not (pick and pick ~= "auto" and ROLE_SPEC[pick]) and SPECS[class] and GetNumTalentTabs and GetTalentTabInfo then
        local bestPts = 0
        for i = 1, (GetNumTalentTabs() or 0) do
            local ok, _, _, pts = pcall(GetTalentTabInfo, i)
            pts = ok and tonumber(pts) or 0
            if pts > bestPts then tree, bestPts = i, pts end
        end
    end
    local key = tostring(pick) .. "|" .. tostring(class) .. "|" .. tostring(tree)
    if key == cacheKey and cached then return cached end
    local def, forced
    if pick and pick ~= "auto" and ROLE_SPEC[pick] then def, forced = ROLE_SPEC[pick], true
    else
        local list = SPECS[class]
        def = list and (list[tree or DEFAULT_TREE[class] or 1])
        if not def then def = ROLE_SPEC.str_melee end
    end
    local name, kind, priority = def[1], def[2], def[3]
    local sims = not forced and addon.GearSimWeights(class, tree or DEFAULT_TREE[class] or 1) or nil          -- a role I picked by hand stays as picked
    cached = { name = name, kind = kind, priority = priority, weights = sims or Weights(kind, priority), sims = sims ~= nil,
               cap = CAP[kind] or 8, forced = forced, class = class }
    cacheKey = key
    return cached
end

--------------------------------------------------------------------------------
-- Scoring
--------------------------------------------------------------------------------
-- how much hit I still need: 1 while below the cap, close to 0 once I am at it
local function HitFactor(spec)
    if spec.other then return 1 end
    if not (GetCombatRating and GetCombatRatingBonus) then return 1 end
    local id = (spec.kind == "caster" or spec.kind == "healer") and _G.CR_HIT_SPELL or (spec.kind == "ranged" and _G.CR_HIT_RANGED or _G.CR_HIT_MELEE)
    if not id then return 1 end
    local ok, pct = pcall(GetCombatRatingBonus, id)
    if not ok or type(pct) ~= "number" then return 1 end
    local mod = 0
    if spec.kind == "caster" or spec.kind == "healer" then
        if GetSpellHitModifier then mod = tonumber(GetSpellHitModifier()) or 0 end
    elseif GetHitModifier then mod = tonumber(GetHitModifier()) or 0 end
    local have = pct + mod
    if have >= spec.cap then return 0.1 end
    return 1
end

--------------------------------------------------------------------------------
-- Reading an item's stats: the game's own table when it gives one, else the words on the item's tooltip
--------------------------------------------------------------------------------
-- tooltip line patterns (English): { pattern, key }; the first number in the pattern is the amount
local PATTERNS = {
    { "^%+(%d+) Strength", "STR" }, { "^%+(%d+) Agility", "AGI" }, { "^%+(%d+) Stamina", "STA" },
    { "^%+(%d+) Intellect", "INT" }, { "^%+(%d+) Spirit", "SPI" },
    { "^(%d+) Armor", "ARMOR" }, { "%((%d+%.?%d*) damage per second%)", "DPS" },
    { "^%+(%d+) Spell Damage", "SP" }, { "^%+(%d+) Healing", "HEAL" },
    { "^%+(%d+) Attack Power", "AP" }, { "^%+(%d+) Haste", "HASTE" }, { "^%+(%d+) Critical Strike", "CRIT" }, { "^%+(%d+) Hit", "HIT" },
    { "attack power by (%d+) in Cat", "FAP" },
    { "ranged attack power by (%d+)", "RAP" },
    { "[Ii]ncreases attack power by (%d+)", "AP" },
    { "magical spells and effects by up to (%d+)", "SP" },
    { "damage done by %a+ spells and effects by up to (%d+)", "SP" },
    { "healing done by spells and effects by up to (%d+)", "HEAL" }, { "healing done by up to (%d+)", "HEAL" },
    { "hit rating by (%d+)", "HIT" }, { "chance to hit by (%d+)", "HIT" },
    { "critical strike rating by (%d+)", "CRIT" }, { "critical strike chance by (%d+)", "CRIT" },
    { "spell critical strike rating by (%d+)", "CRIT" }, { "haste rating by (%d+)", "HASTE" },
    { "expertise rating by (%d+)", "EXPERTISE" }, { "spell penetration by (%d+)", "SPELLPEN" },
    { "defense rating by (%d+)", "DEF" }, { "dodge rating by (%d+)", "DODGE" }, { "parry rating by (%d+)", "PARRY" },
    { "block rating by (%d+)", "BLOCK" }, { "block value of your shield by (%d+)", "BLOCKVAL" },
    { "(%d+) mana per 5 sec", "MP5" },
}

-- lines of text -> { KEY = amount }
function addon.GearParseLines(lines)
    local out, any, unmatched = {}, false, {}
    for _, raw in ipairs(lines or {}) do
        local line = tostring(raw):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local found
        for _, pat in ipairs(PATTERNS) do
            local n = line:match(pat[1])
            if n then
                out[pat[2]] = (out[pat[2]] or 0) + tonumber(n)
                any, found = true, true
                break
            end
        end
        -- a line that looks like a stat but no pattern knew it: shown by /lazy gear stats so the patterns can be completed
        if not found and (line:find("^%+%d") or line:find("^Equip:") or line:find("^Use:") or line:find("^Chance on")) then unmatched[#unmatched + 1] = line end
    end
    return any and out or nil, unmatched
end

local scanTip
local function ScanLines(link)
    if not (CreateFrame and link) then return nil end
    if not scanTip then
        local ok, tip = pcall(CreateFrame, "GameTooltip", "ForeverLazyGearScan", nil, "GameTooltipTemplate")
        if not ok or not tip then return nil end
        scanTip = tip
    end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:ClearLines()
    if not pcall(scanTip.SetHyperlink, scanTip, link) then return nil end
    local lines = {}
    for i = 1, (scanTip:NumLines() or 0) do
        local fs = _G["ForeverLazyGearScanTextLeft" .. i]
        local text = fs and fs.GetText and fs:GetText()
        if text then lines[#lines + 1] = text end
    end
    return lines
end

local warnedLanguage
local statCache = {}
function addon.GearClearStatCache() statCache = {} end
-- { KEY = amount }, where it came from ("table" or "tooltip"), and the game's stat names we do not score
function addon.GearItemStats(link)
    if not link then return nil end
    local hit = statCache[link]
    if hit then return hit.stats, hit.source, hit.unknown end
    local raw
    if GetItemStats then local ok, s = pcall(GetItemStats, link); if ok and type(s) == "table" and next(s) then raw = s end end
    if not raw and C_Item and C_Item.GetItemStats then
        local ok, s = pcall(C_Item.GetItemStats, link)
        if ok and type(s) == "table" and next(s) then raw = s end
    end
    local stats, source, unknown
    if raw then
        stats, source, unknown = {}, "table", {}
        for name, v in pairs(raw) do
            local key = STAT_KEYS[name]
            if key then stats[key] = (stats[key] or 0) + (tonumber(v) or 0) else unknown[#unknown + 1] = name end
        end
    else
        local lines = ScanLines(link)
        local un
        stats, un = addon.GearParseLines(lines)
        if not stats and not warnedLanguage and GetLocale and GetLocale() ~= "enUS" then
            warnedLanguage = true
            Print(L("gear advisor: item stats can only be read from the tooltip in English, so on this game language it compares item levels when the game gives no stat table"))
        end
        source = "tooltip"
        unknown = {}
        for _, l in ipairs(un or {}) do unknown[#unknown + 1] = "line not understood: " .. l end
    end
    if stats then statCache[link] = { stats = stats, source = source, unknown = unknown } end    -- only kept once there is something (item data may still be loading)
    return stats, source, unknown
end

-- the stat points of an item for a spec (nil when no stats can be read)
function addon.GearScore(link, spec)
    local stats = addon.GearItemStats(link)
    if not stats then return nil end
    spec = spec or addon.GearSpec()
    local w = spec.weights
    local hitFactor = HitFactor(spec)
    local score = 0
    for key, v in pairs(stats) do
        local weight = w[key]
        if weight then
            if key == "HIT" then weight = weight * hitFactor end
            score = score + v * weight
        end
    end
    return score
end
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 },
}
addon.GearSlots = SLOTS

local function WornLevel(slots)
    local lowest
    for _, slot in ipairs(slots) do
        local link = GetInventoryItemLink("player", slot)
        local lvl = 0
        if link then lvl = select(4, GetItemInfo(link)) or 0 end
        if not lowest or lvl < lowest then lowest = lvl end
    end
    return lowest or 0
end

-- how much better is this item than what I wear in its slot, for my spec? (nil when it is not gear that can be compared)
function addon.GearGain(link, slots, equipLoc, ilvl)
    if not link then return nil end
    if not (slots and equipLoc) then
        local _, _, _, il, _, _, _, _, loc = GetItemInfo(link)
        equipLoc = equipLoc or loc
        ilvl = ilvl or il
        slots = slots or SLOTS[equipLoc or ""]
    end
    if not slots then return nil end
    local spec = addon.GearSpec()
    if spec.kind == "tank" and equipLoc == "INVTYPE_2HWEAPON" then return nil end          -- a tank wants a one-hander and shield
    local mine = addon.GearScore(link, spec)
    if not mine then
        local gain = (ilvl or 0) - WornLevel(slots)                                          -- no stat data on this client
        return gain, gain > 0 and string.format("likely upgrade (item level +%d)", gain) or nil
    end
    local worn, wornLink
    if equipLoc == "INVTYPE_2HWEAPON" then
        -- a two-hander takes the place of the main hand AND the off hand
        local a = GetInventoryItemLink("player", 16)
        local b = GetInventoryItemLink("player", 17)
        worn = (a and addon.GearScore(a, spec) or 0) + (b and addon.GearScore(b, spec) or 0)
        wornLink = a
    else
        for _, slot in ipairs(slots) do
            local l = GetInventoryItemLink("player", slot)
            local s = l and addon.GearScore(l, spec) or 0
            if not worn or s < worn then worn, wornLink = s, l end
        end
    end
    local gain = mine - (worn or 0)
    return gain, gain > 0 and string.format("best for your %s %s%s (+%.0f stat points over what you wear)", spec.name, LABEL[spec.kind] or spec.kind,
        spec.forced and ", as you set it" or "", gain) or nil, wornLink, worn or 0
end

--------------------------------------------------------------------------------
-- /lazy gear
--------------------------------------------------------------------------------
-- the stats of one item, as text (a name the scorer does not know is marked)
local function StatsText(link)
    local name = GetItemInfo and GetItemInfo(link) or tostring(link)
    local stats, source, unknown = addon.GearItemStats(link)
    if not stats then return tostring(name) .. ": no stats could be read (the game's table is empty and no stat words were found on its tooltip)" end
    local keys = {}
    for k in pairs(stats) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = string.format("%s = %s", k, tostring(stats[k])) end
    for _, k in ipairs(unknown or {}) do parts[#parts + 1] = (k:find("^line not understood") and k or string.format("%s   <-- NOT SCORED", k)) end
    return tostring(name) .. "   [read from the " .. tostring(source) .. "]\n    " .. table.concat(parts, "\n    ")
end
-- the answer goes into a window you can select and copy from (Ctrl-A, Ctrl-C), not into chat
local function ShowPopup(title, lines)
    local text = table.concat(lines, "\n")
    if addon.ShowTextPopup then addon.ShowTextPopup(title, text)
    else for _, l in ipairs(lines) do Print(l) end end
end
local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "gear" then
        local a = ((rest or ""):gsub("^%s+", ""):gsub("%s+$", ""))
        if a:lower():find("^stats") then
            local arg = a:sub(6):gsub("^%s+", "")
            local link = arg:match("|H(item:[^|]+)|h") and arg:match("(|c%x+|H.-|h.-|h|r)") or nil
            local lines = {}
            local spec = addon.GearSpec()
            lines[#lines + 1] = string.format("Scoring as: %s (%s)%s", spec.name, spec.kind, spec.forced and ", set by hand" or ", from your talents")
            lines[#lines + 1] = "Stat order: " .. table.concat(spec.priority, " > ")
            lines[#lines + 1] = ""
            if link then
                lines[#lines + 1] = StatsText(link)
            else
                local _, tipLink = GameTooltip and GameTooltip.GetItem and GameTooltip:GetItem()
                if tipLink then
                    lines[#lines + 1] = StatsText(tipLink)
                else
                    lines[#lines + 1] = "The stats read from the gear you wear (a name marked NOT SCORED is missing from the scorer):"
                    lines[#lines + 1] = ""
                    for slot = 1, 18 do
                        local l = GetInventoryItemLink("player", slot)
                        if l then lines[#lines + 1] = StatsText(l) end
                    end
                end
            end
            ShowPopup("Forever Lazy: gear stats", lines)
            return true
        end        local spec = addon.GearSpec()
        local top = {}
        for i, s in ipairs(spec.priority) do top[#top + 1] = s end
        Print(string.format(L("gear: scoring as %s %s%s. Stat order: %s. Hit cap %d%%."), spec.name, LABEL[spec.kind] or spec.kind,
            spec.forced and " (set by hand in Options)" or " (from your talents)", table.concat(top, " > "), spec.cap))
        Print(L("  /lazy gear stats shows the stat names the game gives for your gear (to check nothing is missed)."))
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Gear.lua"] = true end end

-- ALTS BEGIN  (tests/altgear.lua)
-- Gear that can still change hands: is it an upgrade for another of my characters, and by how much?
-- Each character writes down its spec and what it wears when it is played.
-- what each class can put on (the classic rules). Armour: 1 cloth, 2 leather, 3 mail, 4 plate, 6 shield: the level needed
local ARMOR_AT = {
    WARRIOR = { [1] = 1, [2] = 1, [3] = 1, [4] = 40, [6] = 1 }, PALADIN = { [1] = 1, [2] = 1, [3] = 1, [4] = 40, [6] = 1, [7] = 1 },
    HUNTER = { [1] = 1, [2] = 1, [3] = 40 }, SHAMAN = { [1] = 1, [2] = 1, [3] = 40, [6] = 1, [9] = 1 },
    ROGUE = { [1] = 1, [2] = 1 }, DRUID = { [1] = 1, [2] = 1, [8] = 1 },
    MAGE = { [1] = 1 }, PRIEST = { [1] = 1 }, WARLOCK = { [1] = 1 },
}
local function Set(...) local s = {} for _, v in ipairs({ ... }) do s[v] = true end return s end
-- weapon kinds: 0/1 axes, 2 bow, 3 gun, 4/5 maces, 6 polearm, 7/8 swords, 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand
local WEAPONS = {
    WARRIOR = Set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18), PALADIN = Set(0, 1, 4, 5, 6, 7, 8),
    HUNTER = Set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18), ROGUE = Set(2, 3, 4, 7, 13, 15, 16, 18),
    SHAMAN = Set(0, 1, 4, 5, 10, 13, 15), DRUID = Set(4, 5, 10, 13, 15),
    MAGE = Set(7, 10, 15, 19), PRIEST = Set(4, 10, 15, 19), WARLOCK = Set(7, 10, 15, 19),
}
local TWO_HANDS = Set("WARRIOR", "ROGUE", "HUNTER")          -- who can fight with a weapon in each hand

-- one list for the whole account, whatever settings profile a character uses
local function Shelf() return (addon.GetRoot and addon.GetRoot()) or BoxerUIDB end

local function MyKey()
    local first, second = UnitName("player"), nil
    if UnitFullName then local ok, _, r = pcall(UnitFullName, "player"); if ok and type(r) == "string" and r ~= "" then second = r end end
    return second and (first .. " " .. second) or first
end

local function Remember()
    local db = Shelf()
    if not db or not GetInventoryItemLink then return end
    local me = MyKey()
    if not me then return end
    local worn, any = {}, false
    for slot = 1, 18 do
        local link = GetInventoryItemLink("player", slot)
        if link then worn[slot] = link; any = true end
    end
    if not any then return end          -- not loaded yet (or bare): keep what was saved
    local spec = addon.GearSpec()
    db.altGear = db.altGear or {}
    db.altGear[me] = { class = select(2, UnitClass("player")), level = UnitLevel("player"),
        faction = UnitFactionGroup and UnitFactionGroup("player") or nil, worn = worn,
        spec = { name = spec.name, kind = spec.kind, weights = spec.weights, cap = spec.cap, other = true } }
end

local function Usable(c, equipLoc, classID, subID)
    if classID == 2 then
        if not (WEAPONS[c.class] and WEAPONS[c.class][subID]) then return false end
        if equipLoc == "INVTYPE_WEAPONOFFHAND" and not TWO_HANDS[c.class] then return false end
    elseif classID == 4 and subID and subID > 0 and equipLoc ~= "INVTYPE_CLOAK" then
        local at = ARMOR_AT[c.class] and ARMOR_AT[c.class][subID]
        if not at or (c.level or 1) < at then return false end
    end
    return true
end

-- the gain for one character: gain, what it is measured against, empty slot. nil when it cannot be worked out
local function GainFor(c, mine, equipLoc, slots)
    local spec = c.spec
    if not spec or not spec.weights then return nil end
    if spec.kind == "tank" and equipLoc == "INVTYPE_2HWEAPON" then return nil end
    local function Worn(slot)
        local link = c.worn and c.worn[slot]
        if not link then return 0, true end
        local s = addon.GearScore(link, spec)
        if not s and not (GetItemInfo and GetItemInfo(link)) then return nil end          -- the game has not sent it yet
        return s or 0, false
    end
    local against, empty
    if equipLoc == "INVTYPE_2HWEAPON" then
        local a, ea = Worn(16)
        local b, eb = Worn(17)
        if not a or not b then return nil end
        against, empty = a + b, ea and eb
    else
        for _, slot in ipairs(slots) do
            if not (equipLoc == "INVTYPE_WEAPON" and slot == 17 and not TWO_HANDS[c.class]) then
                local s, e = Worn(slot)
                if not s then return nil end
                if not against or s < against then against, empty = s, e end
            end
        end
    end
    if not against then return nil end
    return mine(spec) - against, against, empty
end

local function ForClass(tt)          -- "Classes: Mage, Priest" on the tooltip
    local name = tt.GetName and tt:GetName()
    if not name then return nil, false end
    local head = (ITEM_CLASSES_ALLOWED or "Classes: %s"):gsub("%%s", ""):gsub("[%(%)%.%+%-%*%?%[%^%$%%]", "%%%0")
    local classes, bound
    for i = 1, (tt.NumLines and tt:NumLines() or 0) do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and not (issecretvalue and issecretvalue(text)) then
            if text == (ITEM_SOULBOUND or "Soulbound") then bound = true end
            local rest = text:match("^" .. head .. "(.+)$")
            if rest then classes = rest end
        end
    end
    return classes, bound
end

local function AddAlts(tt, link)
    local db = DB()
    if not db or db.gearAdvisor == false or db.altUpgrades == false or not link or not tt or not tt.AddDoubleLine then return end
    if tt.everydayAlt == link then return end          -- only once, however many of my addons are listening
    local shelf = Shelf()
    if not (GetItemInfo and GetItemInfoInstant and shelf and shelf.altGear) then return end
    local _, _, _, _, minLevel, _, _, _, equipLoc, _, _, classID, subID, bind = GetItemInfo(link)
    local slots = equipLoc and SLOTS[equipLoc]
    if not slots or bind == 1 or bind == 4 then return end          -- bound when picked up: nobody else can have it
    local classes, bound = ForClass(tt)
    if bound then return end
    if not addon.GearItemStats(link) then return end
    local function Mine(spec) return addon.GearScore(link, spec) or 0 end
    local me, faction = MyKey(), UnitFactionGroup and UnitFactionGroup("player") or nil
    local names = LOCALIZED_CLASS_NAMES_MALE or {}
    local rows = {}
    for who, c in pairs(shelf.altGear) do
        local classOk = not classes or classes:find(names[c.class] or "\0", 1, true) ~= nil
        if who ~= me and classOk and (not faction or not c.faction or c.faction == faction) and Usable(c, equipLoc, classID, subID) then
            local gain, against, empty = GainFor(c, Mine, equipLoc, slots)
            if gain and gain >= 2 and gain >= against * 0.03 then
                rows[#rows + 1] = { name = who, class = c.class, gain = gain, pct = against > 0 and gain / against * 100 or nil, empty = empty,
                    later = (minLevel or 0) > (c.level or 1) and minLevel or nil }
            end
        end
    end
    if #rows == 0 then return end
    table.sort(rows, function(a, b)
        local x, y = a.pct or 1000, b.pct or 1000
        if x ~= y then return x > y end
        return a.name < b.name
    end)
    tt.everydayAlt = link
    tt:AddLine(" ")
    tt:AddLine("Upgrade for your other characters:", 0.31, 0.82, 0.77)
    for _, r in ipairs(rows) do
        local col = r.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[r.class]
        local text = string.format("+%.0f", r.gain) .. (r.pct and string.format(" (%.0f%%)", r.pct) or "") .. (r.empty and " (empty slot)" or "")
            .. (r.later and (" at level " .. r.later) or "")
        tt:AddDoubleLine("  " .. r.name, text, col and col.r or 1, col and col.g or 1, col and col.b or 1, 0.35, 0.95, 0.4)
    end
    if tt.Show then tt:Show() end
end
addon.AltGearTip, addon.AltGearRemember = AddAlts, Remember

if CreateFrame then
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
    local hooked, waiting
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGIN" and not hooked then
            hooked = true
            if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
                pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, data)
                    if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
                    local link = data and data.hyperlink
                    if not link and tt.GetItem then local _, l = tt:GetItem(); link = l end
                    if link then pcall(AddAlts, tt, link) end
                end)
            end
            for _, n in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
                local tt = _G[n]
                if tt and tt.HookScript then pcall(tt.HookScript, tt, "OnTooltipCleared", function(self) self.everydayAlt = nil end) end
            end
        end
        if waiting or not (C_Timer and C_Timer.After) then return end
        waiting = true
        C_Timer.After(5, function() waiting = false; pcall(Remember) end)
    end)
end
-- ALTS END

-- MINE BEGIN  (tests/altgear.lua)
-- The same for the character I am playing: a line on the tooltip, and a green ^ in the bags, on loot rolls and on quest
-- rewards. Forever Lazy's gear advisor already does the tooltip and the bags: here only what it does not.
local function Loaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return f and f(name) and true or false
end
local function AdvisorHere() return addon.GearUpgrade ~= nil or Loaded("ForeverLazy") end

-- { gain, pct, empty, later } when this would be an upgrade for me
local function MyUpgrade(link)
    local db = DB()
    if not db or db.gearAdvisor == false or not link or not GetItemInfo then return nil end
    local _, _, _, _, minLevel, _, _, _, equipLoc, _, _, classID, subID = GetItemInfo(link)
    local slots = equipLoc and SLOTS[equipLoc]
    if not slots then return nil end
    local level = UnitLevel("player") or 1
    local me = { class = select(2, UnitClass("player")), level = math.max(level, minLevel or 0), worn = {}, spec = addon.GearSpec() }
    if not Usable(me, equipLoc, classID, subID) then return nil end
    for slot = 1, 18 do
        local worn = GetInventoryItemLink("player", slot)
        if worn == link then return nil end
        me.worn[slot] = worn
    end
    if not addon.GearItemStats(link) then return nil end
    local gain, against, empty = GainFor(me, function(spec) return addon.GearScore(link, spec) or 0 end, equipLoc, slots)
    if not gain or gain < 2 or gain < against * 0.03 then return nil end
    return { gain = gain, pct = against > 0 and gain / against * 100 or nil, empty = empty, later = (minLevel or 0) > level and minLevel or nil, spec = me.spec.name }
end
addon.MyUpgrade = MyUpgrade

local function AddMine(tt, link)
    if AdvisorHere() or not link or not tt or not tt.AddLine or tt.everydayMine == link then return end
    local up = MyUpgrade(link)
    if not up then return end
    tt.everydayMine = link
    tt:AddLine(string.format("Upgrade for your %s: +%.0f", up.spec, up.gain) .. (up.pct and string.format(" (%.0f%%)", up.pct) or "")
        .. (up.empty and " (empty slot)" or "") .. (up.later and (" at level " .. up.later) or ""), 0.2, 1, 0.2)
    if tt.Show then tt:Show() end
end
addon.MyGearTip = AddMine

-- the ^ sits on a small frame of my own, so nothing is written onto the game's buttons
local marks = setmetatable({}, { __mode = "k" })
local function Mark(button, link)
    if not button or not CreateFrame then return end
    local up = link and MyUpgrade(link)
    local show = up and not up.later and (DB().gearArrows ~= false) and true or false
    local m = marks[button]
    if show and not m then
        m = CreateFrame("Frame", nil, button)
        m:SetAllPoints()
        m:SetFrameLevel((button:GetFrameLevel() or 1) + 5)
        local text = m:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
        text:SetPoint("TOPRIGHT", -1, -1)
        text:SetText("^")
        text:SetTextColor(0.2, 1, 0.2)
        marks[button] = m
    end
    if m then m:SetShown(show) end
end
-- the bag window (its own file) asks for this when Forever Lazy's advisor is not there
EverydayGearMark = function(button, link) if not AdvisorHere() then Mark(button, link) end end

local function MarkRolls()
    if not GetLootRollItemLink then return end
    for i = 1, 8 do
        local f = _G["GroupLootFrame" .. i]
        if f then Mark(f.IconFrame or f, f:IsShown() and f.rollID and GetLootRollItemLink(f.rollID) or nil) end
    end
end

local function MarkRewards()
    if not GetQuestItemLink then return end
    for i = 1, 10 do
        local b = _G["QuestInfoRewardsFrameQuestInfoItem" .. i]
        if b then
            local kind = b.type
            local link = b:IsShown() and (kind == "choice" or kind == "reward") and GetQuestItemLink(kind, b:GetID()) or nil
            Mark(b, link)
        end
    end
end
addon.MarkRewards, addon.MarkRolls = MarkRewards, MarkRolls

if CreateFrame then
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_LOGIN", "START_LOOT_ROLL", "QUEST_DETAIL", "QUEST_COMPLETE", "QUEST_ITEM_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
    local hooked
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGIN" then
            if hooked then return end
            hooked = true
            if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
                pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, data)
                    if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
                    local link = data and data.hyperlink
                    if not link and tt.GetItem then local _, l = tt:GetItem(); link = l end
                    if link then pcall(AddMine, tt, link) end
                end)
            end
            for _, n in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
                local tt = _G[n]
                if tt and tt.HookScript then pcall(tt.HookScript, tt, "OnTooltipCleared", function(self) self.everydayMine = nil end) end
            end
        elseif C_Timer and C_Timer.After then
            local fn = event == "START_LOOT_ROLL" and MarkRolls or MarkRewards
            C_Timer.After(0.2, function() pcall(fn) end)
            C_Timer.After(1.2, function() pcall(fn) end)          -- once more: item data may arrive late
        end
    end)
end
-- MINE END
