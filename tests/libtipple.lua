-- lib-tipple on the real data, and Tipple's lines out of it (no game needed): lua tests/libtipple.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

_G.CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
_G.UnitFactionGroup = function() return "Alliance" end
_G.UnitRace = function() return "Human", "Human", 1 end
_G.UnitClass = function() return "Paladin", "PALADIN", 2 end
_G.C_QuestLog = { IsQuestFlaggedCompleted = function() return false end }
_G.C_Map = { GetMapInfo = function(id) return { name = "map " .. id } end }

local ns = {}
for _, f in ipairs({ "Tipple/libs/LibTipple/Data.lua", "Tipple/libs/LibTipple/data/Items.lua", "Tipple/libs/LibTipple/data/Npcs.lua", "Tipple/libs/LibTipple/data/Objects.lua",
                     "Tipple/libs/LibTipple/data/Quests.lua", "Tipple/libs/LibTipple/data/Zones.lua", "Tipple/libs/LibTipple/data/Extra1.lua", "Tipple/libs/LibTipple/Lib.lua", "Tipple/libs/LibTipple/Recipes.lua" }) do
    assert(loadfile(f))("LibTipple", ns)
end
local Lib = _G.LibTipple

test("an item with drop chances lists its best source first", function()
    local item = Lib:Item(723)          -- Goretusk Liver
    assert(item.name and #item.drops > 1, "drops")
    for i = 2, #item.drops do assert((item.drops[i - 1].chance or -1) >= (item.drops[i].chance or -1)) end
    assert(Lib:Where(item.drops[1], "drops"), "a zone")
end)

test("quests that want an item are found, and finished ones are left out", function()
    local item = Lib:Item(723)
    assert(#item.quests > 0, "a quest wants goretusk liver")
    _G.C_QuestLog.IsQuestFlaggedCompleted = function() return true end
    assert(#Lib:Item(723).quests == 0)
    _G.C_QuestLog.IsQuestFlaggedCompleted = function() return false end
end)

test("unknown things answer nil", function()
    assert(Lib:Item(999999999) == nil and Lib:Npc(999999999) == nil)
    assert(Lib:Npc(1423).name == "Stormwind Guard")
end)

test("any addon can add lines, one of them failing loses only its own", function()
    local lines = {}
    local tip = { AddLine = function(_, t) lines[#lines + 1] = t end, AddDoubleLine = function(_, a, b) lines[#lines + 1] = a .. "=" .. b end }
    Lib:AddItemLines("broken", function() error("no") end)
    Lib:AddItemLines("mine", function(id) return { { "hello " .. id }, { "a", "b" } } end)
    Lib:OnItem(tip, 7)
    Lib:OnItem(tip, 7)          -- the same tooltip is not filled twice
    assert(#lines == 2 and lines[1] == "hello 7" and lines[2] == "a=b")
    Lib:Remove("mine"); Lib:Remove("broken")
    lines, tip.libTipple = {}, nil
    Lib:OnItem(tip, 7)
    assert(#lines == 0)
end)

test("Tipple shows the facts, and each half can be turned off", function()
    local on = {}
    local tns = { addon = { Quiet = function() return false end, IsOn = function(key) return on[key] ~= false end } }
    assert(loadfile("Tipple/Facts.lua"))("Tipple", tns)
    local function words() local s = "" for _, l in ipairs(tns.addon.FactLines(723) or {}) do s = s .. l[1] .. "\n" end return s end
    assert(words():find("Dropped by") and words():find("Quests"))
    on.factSources = false
    assert(not words():find("Dropped by") and words():find("Quests"))
    on.factQuests = false
    assert(tns.addon.FactLines(723) == nil)
end)

test("recipes are read from an open window, remembered per character, and shown with the price", function()
    _G.UnitName = function() return "Tank" end
    _G.GetRealmName = function() return "Hanks" end
    _G.GetTradeSkillLine = function() return "Cooking" end
    _G.GetNumTradeSkills = function() return 2 end
    _G.GetTradeSkillInfo = function(i) if i == 1 then return "Meats", "header" end return "Liver Pie", "optimal" end
    _G.GetTradeSkillItemLink = function() return "|Hitem:724:0|h" end
    _G.GetTradeSkillNumReagents = function() return 1 end
    _G.GetTradeSkillReagentInfo = function() return "Goretusk Liver", nil, 3 end
    _G.GetTradeSkillReagentItemLink = function() return "|Hitem:723:0|h" end
    Lib:ReadRecipes("trade")
    local used = Lib:Item(723).usedIn
    assert(#used == 1 and used[1].name == "Liver Pie" and used[1].who[1] == "Tank")
    local made = select(2, Lib:Recipes(724))
    assert(made[1].profession == "Cooking" and made[1].reagents[1].count == 3)

    _G.GetItemInfo = function() return "x", nil, nil, nil, nil, nil, nil, nil, nil, nil, 250 end
    _G.GetCoinTextureString = function(c) return c .. "c" end
    local alts = false
    local tns = { addon = { Quiet = function() return false end, IsOn = function(key) if key == "craftAlts" then return alts end return true end } }
    assert(loadfile("Tipple/Facts.lua"))("Tipple", tns)
    local function words(id) local s = "" for _, l in ipairs(tns.addon.FactLines(id) or {}) do s = s .. l[1] .. " " .. tostring(l[2]) .. "\n" end return s end
    assert(words(723):find("Vendor pays 250c") and words(723):find("Used to make") and words(723):find("Liver Pie Cooking", 1, true))
    assert(words(724):find("Made with Cooking") and words(724):find("3 x", 1, true))
    _G.UnitName = function() return "Other" end
    assert(not words(723):find("Used to make") and not words(724):find("Made with"), "another character's craft is not shown")
    alts = true
    assert(words(723):find("Liver Pie Cooking: Tank", 1, true) and words(724):find("Made with Cooking Tank", 1, true))
end)
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)