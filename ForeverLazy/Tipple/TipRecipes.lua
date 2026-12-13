-- lib-tipple's recipe shelf. The game only tells an addon about recipes while a profession window is open, so they are
-- read then and remembered for every character on the account.
--   LibTipple:Recipes(itemId)   usedIn, madeBy: lists of { name, profession, who = { character, ... }, output =, reagents = }
--   LibTipple:Knows(recipe)     whether the character being played is one of them
local ADDON, ns = ...
local Lib = ns.LibTipple

local function Secret(v) return _G.issecretvalue and _G.issecretvalue(v) or false end
local function IdOf(link) return link and not Secret(link) and tonumber(link:match("item:(%d+)")) or nil end

local index          -- { used = item -> recipes, made = item -> recipes }, rebuilt after anything new is read

local function MyName()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end

local function Me()
    ForeverLazyRecipesDB = ForeverLazyRecipesDB or {}
    ForeverLazyRecipesDB.recipes = ForeverLazyRecipesDB.recipes or {}
    local name = MyName()
    ForeverLazyRecipesDB.recipes[name] = ForeverLazyRecipesDB.recipes[name] or {}
    return ForeverLazyRecipesDB.recipes[name]
end

-- remember what a window showed. Kept by name and added to, since closed headings and filters hide recipes
local function Keep(profession, list)
    if not profession or profession == "" or profession == "UNKNOWN" or #list == 0 then return end
    local mine = Me()
    mine[profession] = mine[profession] or {}
    for _, r in ipairs(list) do mine[profession][r.name] = { output = r.output, reagents = r.reagents } end
    index = nil
end

local function Modern()
    local C = C_TradeSkillUI
    if not (C and C.GetAllRecipeIDs and C.GetRecipeInfo and C.GetRecipeSchematic) then return false end
    local profession
    if C.GetBaseProfessionInfo then
        local b = C.GetBaseProfessionInfo()
        profession = type(b) == "table" and (b.professionName or b.parentProfessionName) or nil
    end
    if (not profession or profession == "") and C.GetTradeSkillLine then profession = select(2, C.GetTradeSkillLine()) end
    local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
    local list = {}
    for _, id in ipairs(C.GetAllRecipeIDs() or {}) do
        local info = C.GetRecipeInfo(id)
        if info and info.name and info.learned ~= false then
            local ok, s = pcall(C.GetRecipeSchematic, id, false)
            if ok and type(s) == "table" then
                local r = { name = info.name, output = s.outputItemID, reagents = {} }
                for _, slot in ipairs(s.reagentSlotSchematics or {}) do
                    local first = slot.reagents and slot.reagents[1]
                    if first and first.itemID and (basic == nil or slot.reagentType == nil or slot.reagentType == basic) then
                        r.reagents[#r.reagents + 1] = { id = first.itemID, count = slot.quantityRequired or 1 }
                    end
                end
                list[#list + 1] = r
            end
        end
    end
    Keep(profession, list)
    return #list > 0
end

-- the older windows: the profession one, and the one enchanting uses
local function Older(api)
    if not (api.line and api.count and api.info) then return end
    local profession = api.line()
    local list = {}
    for i = 1, (api.count() or 0) do
        local name, kind = api.info(i)
        if name and kind ~= "header" then
            local r = { name = name, output = api.output and IdOf(api.output(i)), reagents = {} }
            for j = 1, (api.reagents and api.reagents(i) or 0) do
                local _, _, count = api.reagent(i, j)
                local id = api.link and IdOf(api.link(i, j))
                if id then r.reagents[#r.reagents + 1] = { id = id, count = count or 1 } end
            end
            list[#list + 1] = r
        end
    end
    Keep(profession, list)
end

function Lib:ReadRecipes(window)
    -- another player's linked recipes are not mine
    if C_TradeSkillUI and C_TradeSkillUI.IsTradeSkillLinked and C_TradeSkillUI.IsTradeSkillLinked() then return end
    if IsTradeSkillLinked and IsTradeSkillLinked() then return end
    if window == "craft" then
        Older({ line = GetCraftDisplaySkillLine, count = GetNumCrafts,
                info = GetCraftInfo and function(i) local name, _, kind = GetCraftInfo(i); return name, kind end,
                output = GetCraftItemLink, reagents = GetCraftNumReagents, reagent = GetCraftReagentInfo, link = GetCraftReagentItemLink })
    elseif not Modern() then
        Older({ line = GetTradeSkillLine, count = GetNumTradeSkills, info = GetTradeSkillInfo, output = GetTradeSkillItemLink,
                reagents = GetTradeSkillNumReagents, reagent = GetTradeSkillReagentInfo, link = GetTradeSkillReagentItemLink })
    end
end

local function Index()
    if index then return index end
    index = { used = {}, made = {} }
    local seen = {}
    local characters = {}
    for who in pairs(ForeverLazyRecipesDB and ForeverLazyRecipesDB.recipes or {}) do characters[#characters + 1] = who end
    table.sort(characters)
    local function Add(into, item, recipe)
        into[item] = into[item] or {}
        for _, r in ipairs(into[item]) do if r == recipe then return end end
        table.insert(into[item], recipe)
    end
    for _, who in ipairs(characters) do
        for profession, recipes in pairs(ForeverLazyRecipesDB.recipes[who]) do
            for name, data in pairs(recipes) do
                local key = profession .. "\1" .. name
                local recipe = seen[key]
                if not recipe then
                    recipe = { name = name, profession = profession, output = data.output, reagents = data.reagents, who = {}, keys = {} }
                    seen[key] = recipe
                    if data.output then Add(index.made, data.output, recipe) end
                    for _, reagent in ipairs(data.reagents or {}) do Add(index.used, reagent.id, recipe) end
                end
                recipe.keys[who] = true
                recipe.who[#recipe.who + 1] = who:match("^([^%-]+)") or who
            end
        end
    end
    local function ByName(a, b) return a.name < b.name end
    for _, t in pairs(index) do for _, list in pairs(t) do table.sort(list, ByName) end end
    return index
end

-- does the character I am playing know it?
function Lib:Knows(recipe) return recipe.keys[MyName()] == true end

function Lib:Recipes(id)
    local i = Index()
    return i.used[id] or {}, i.made[id] or {}
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE" }) do
    pcall(events.RegisterEvent, events, e)
end
local waiting = {}
events:SetScript("OnEvent", function(_, event)
    local window = event:find("^CRAFT") and "craft" or "trade"
    if waiting[window] or not (C_Timer and C_Timer.After) then return end
    waiting[window] = true
    C_Timer.After(0.5, function() waiting[window] = nil; pcall(Lib.ReadRecipes, Lib, window) end)
end)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["TipRecipes.lua"] = true end end
