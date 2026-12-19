-- Learn by play (SkillSeen.lua) without the game: lua tests/skillseen.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local ns = { api = {} }
local root = {}
ns.addon = { GetRoot = function() return root end }
local scripts
CreateFrame = function() local f = {}; function f:RegisterEvent() end; function f:SetScript(_, fn) scripts = fn end; return f end
ns.api.hbd = { GetPlayerZonePosition = function() return 0.5, 0.4, 1429 end }
C_Map = { GetMapInfo = function() return { name = "Elwynn Forest" } end }
local guid, name = "Creature-0-0-0-0-1234-0", "Vendor Vic"
UnitGUID = function() return guid end
UnitName = function() return name end
strsplit = function(sep, s) local t = {}; for p in s:gmatch("[^-]+") do t[#t + 1] = p end; return table.unpack(t) end
time = function() return 100 end
assert(loadfile("ForeverLazy/SkillData.lua"))("x", ns)
assert(loadfile("ForeverLazy/SkillUp.lua"))("x", ns)

-- a recipe item that is taught from an item
local ri
for _, list in pairs(ns.skillData.recipes) do for _, r in ipairs(list) do if r.ri and not ri then ri = r.ri end end end
assert(ri)

local items = { "|cff|Hitem:" .. ri .. ":0|h[x]|h|r", "|cff|Hitem:2589:0|h[Linen]|h|r" }
GetMerchantNumItems = function() return #items end
GetMerchantItemLink = function(i) return items[i] end
GetTitleText = function() return "The Tailor's Task" end
GetNumQuestChoices = function() return 1 end
GetNumQuestRewards = function() return 0 end
GetQuestItemLink = function() return "|Hitem:" .. ri .. "|h" end
GetTrainerServiceSkillLine = function() return "Tailoring" end

assert(loadfile("ForeverLazy/SkillSeen.lua"))("x", ns)
local addon = ns.addon

test("nothing is known before anything is seen", function()
    local s = addon.RecipeSeen(ri)
    assert(#s.vendors == 0 and #s.quests == 0 and s.drop == nil)
end)

test("a vendor window remembers the recipe items he sells, and only those", function()
    scripts(nil, "MERCHANT_SHOW")
    local s = addon.RecipeSeen(ri)
    assert(#s.vendors == 1 and s.vendors[1].name == "Vendor Vic" and s.vendors[1].zone == "Elwynn Forest", #s.vendors)
    assert(s.vendors[1].zx == 0.5 and s.vendors[1].map == 1429)
    assert(root.recipeSeen.vendors[2589] == nil, "a plain material is not a recipe")
end)

test("seeing the same vendor twice does not make two", function()
    scripts(nil, "MERCHANT_UPDATE"); scripts(nil, "MERCHANT_SHOW")
    assert(#addon.RecipeSeen(ri).vendors == 1)
end)

test("a quest offer remembers the quest that rewards the recipe", function()
    name = "Quest Giver Quinn"
    scripts(nil, "QUEST_DETAIL")
    local s = addon.RecipeSeen(ri)
    assert(#s.quests == 1 and s.quests[1].title == "The Tailor's Task" and s.quests[1].giver == "Quest Giver Quinn")
end)

test("a trainer is remembered for his profession", function()
    name = "Trainer Tess"; guid = "Creature-0-0-0-0-77-0"
    scripts(nil, "TRAINER_SHOW")
    local t = addon.TrainersSeen("Tailoring")
    assert(#t == 1 and t[1].name == "Trainer Tess" and t[1].zone == "Elwynn Forest")
    assert(#addon.TrainersSeen("Alchemy") == 0)
end)

test("what was seen is kept in the saved data", function()
    assert(root.recipeSeen and root.recipeSeen.vendors[ri] and root.recipeSeen.quests[ri] and root.recipeSeen.trainers.Tailoring)
end)

test("a broken game call never raises an error", function()
    GetMerchantNumItems = function() error("boom") end
    assert(pcall(scripts, nil, "MERCHANT_SHOW"))
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
