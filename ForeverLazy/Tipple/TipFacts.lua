-- What an item sells for, what it makes, where it comes from and which quests want it, out of lib-tipple.
local ADDON, ns = ...
local addon = ns.tipple
local Lib = ns.LibTipple

local SHOW, MORE = 3, 8          -- how many of each, and with Shift held

local function Level(s)
    if not s.minLevel then return "" end
    if s.maxLevel and s.maxLevel ~= s.minLevel then return string.format(" (%d-%d)", s.minLevel, s.maxLevel) end
    return string.format(" (%d)", s.minLevel)
end

local function Section(out, title, list, kind, right)
    if #list == 0 then return end
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    -- where it comes from is one short line until Shift is held, so the tooltip stays small
    if not shift and (kind == "drops" or kind == "objects" or kind == "vendors") then
        out[#out + 1] = { title, "Shift: " .. #list, r = 0.20, g = 0.84, b = 0.75 }
        return
    end
    local n = shift and MORE or SHOW
    out[#out + 1] = { title, r = 0.20, g = 0.84, b = 0.75 }
    for i = 1, math.min(n, #list) do
        local s = list[i]
        out[#out + 1] = { "  " .. s.name .. (kind == "drops" and Level(s) or ""), right(s, kind), r = 0.85, g = 0.87, b = 0.92 }
    end
    if #list > n then out[#out + 1] = { "  and " .. (#list - n) .. " more", r = 0.6, g = 0.63, b = 0.7 } end
end

local function Zone(s, kind) return Lib:Where(s, kind) or " " end
local function Chance(s, kind)
    local zone = Lib:Where(s, kind)
    local chance = s.chance and s.chance > 0 and (s.chance < 1 and "<1%" or string.format("%.0f%%", s.chance))
    if chance and zone then return chance .. "  " .. zone end
    return chance or zone or " "
end

local ROLE = { starts = "starts it", needs = "needed", ["used in"] = "used in it" }

local function Coins(copper)
    local get = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    if get then
        local ok, text = pcall(get, copper)
        if ok and text then return text end
    end
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

-- what a vendor pays for one; the game says it itself while a vendor is open
local function Price(itemId)
    if _G.MerchantFrame and _G.MerchantFrame:IsShown() then return nil end
    local price = GetItemInfo and select(11, GetItemInfo(itemId))
    if not price or (_G.issecretvalue and _G.issecretvalue(price)) or price <= 0 then return nil end
    return { "Vendor pays", Coins(price), r = 0.85, g = 0.87, b = 0.92 }
end

-- only what this character can craft, unless the other characters' recipes are ticked too
local function Shown(list)
    if addon.IsOn("craftAlts") then return list end
    local mine = {}
    for _, r in ipairs(list) do if Lib:Knows(r) then mine[#mine + 1] = r end end
    return mine
end

local function Who(r)
    if not addon.IsOn("craftAlts") then return r.profession end
    return r.profession .. ": " .. table.concat(r.who, ", ")
end

local function Reagents(r)
    local parts = {}
    for _, m in ipairs(r.reagents or {}) do
        local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(m.id)) or (GetItemInfo and GetItemInfo(m.id))
            or Lib:ItemName(m.id) or ("item " .. m.id)
        parts[#parts + 1] = m.count .. " " .. name
    end
    return table.concat(parts, ", ")
end

function addon.FactLines(itemId)
    if addon.Quiet() then return nil end
    local sources, quests = addon.IsOn("factSources", true), addon.IsOn("factQuests", true)
    local recipes = addon.IsOn("factRecipes", true)
    local out = {}
    if addon.IsOn("sellPrice", true) then out[#out + 1] = Price(itemId) end
    local item = (sources or quests or recipes) and Lib:Item(itemId)
    if item then
        if recipes then
            Section(out, "Used to make", Shown(item.usedIn), "recipes", Who)
            local made = Shown(item.madeBy)[1]
            if made then
                out[#out + 1] = { "Made with " .. made.profession, addon.IsOn("craftAlts") and table.concat(made.who, ", ") or " ", r = 0.20, g = 0.84, b = 0.75 }
                out[#out + 1] = { "  " .. Reagents(made), r = 0.85, g = 0.87, b = 0.92, wrap = true }
            end
        end
        if sources then
            Section(out, "Dropped by", item.drops, "drops", Chance)
            Section(out, "Found in", item.objects, "objects", Zone)
            Section(out, "Sold by", item.vendors, "vendors", Zone)
        end
        if quests then
            Section(out, "Quests", item.quests, "quests", function(q) return ROLE[q.role] end)
        end
    end
    return #out > 0 and out or nil
end
Lib:AddItemLines("Tipple", addon.FactLines)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["TipFacts.lua"] = true end end
