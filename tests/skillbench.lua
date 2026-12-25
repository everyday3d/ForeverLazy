-- Skillbench, the standalone tradeskill addon, without the game: lua tests/skillbench.lua
-- Needs the shared files copied in first (tools\sync_skillbench.ps1).
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local printed = {}
SlashCmdList = {}
local function Frame() local f = setmetatable({}, { __index = function(t, k) return function(...) if k == "SetText" and tostring(select(2, ...)):find("^%d+ to %d+$") then LAST = select(2, ...) end if k:find("Height") or k:find("Width") or k:find("Level") then return 100 end return t end end }); return f end
CreateFrame = function() return Frame() end
UIParent = Frame(); UnitLevel = function() return 40 end; GameFontNormal = { GetFont = function() return "x", 12, "" end }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) printed[#printed + 1] = s end }
GetNumSkillLines = function() return 2 end
GetSkillLineInfo = function(i) if i == 1 then return "Tailoring", false, 0, 1, 0, 0, 75 else return "Professions", true end end
GetItemCount = function() return 0 end

local function Boot(quiet)
    local ns = {}
    IsAddOnLoaded = function(n) return quiet and n == "ForeverLazy" end
    for _, f in ipairs { "Core.lua", "Look.lua", "SkillData.lua", "SkillUp.lua", "SkillSeen.lua", "SkillUpUI.lua" } do
        assert(loadfile("Skillbench/" .. f))("Skillbench", ns)
    end
    return ns
end

local ns = Boot(false)
test("it loads on its own and is not quiet", function()
    assert(ns.addon and not ns.addon.skillQuiet and ns.skillData and ns.SkillUp)
end)

test("/skillbench takes the planner's words", function()
    printed = {}
    SlashCmdList.SKILLBENCH("tailoring 75")
    SlashCmdList.SKILLBENCH("find mooncloth")
    assert(#printed == 0, "no complaint for good commands: " .. tostring(printed[1]))
end)

test("it names its own command, not Forever Lazy's", function()
    printed = {}
    SlashCmdList.SKILLBENCH("where 9")
    assert(printed[1] and printed[1]:find("/skillbench") and not printed[1]:find("/lazy"), tostring(printed[1]))
end)

test("an unknown profession is told what there is", function()
    printed = {}
    SlashCmdList.SKILLBENCH("nonsense")
    assert(printed[1] and printed[1]:find("Tailoring"), tostring(printed[1]))
end)

test("beside Forever Lazy, Skillbench is still the planner", function()
    local q = Boot(true)
    assert(q.skillData and q.SkillUp and not q.addon.skillQuiet)
    printed = {}
    SlashCmdList.SKILLBENCH("tailoring")
    assert(#printed == 0, tostring(printed[1]))
end)

test("Forever Lazy's own copy steps aside for Skillbench and hands /lazy skillup over", function()
    local ns2 = { addon = { skillQuiet = true, Print = function() end } }
    SlashCmdList = { SKILLBENCH = function(arg) SlashCmdList.got = arg end }
    for _, f in ipairs { "SkillData.lua", "SkillUp.lua", "SkillSeen.lua", "SkillUpUI.lua" } do
        assert(loadfile("ForeverLazy/" .. f))("ForeverLazy", ns2)
    end
    assert(ns2.skillData == nil, "no data loaded for the old planner")
    assert(ns2.addon:HandleExtraCommand("skillup", "tailoring 150") == true)
    assert(SlashCmdList.got == "tailoring 150", tostring(SlashCmdList.got))
    assert(ns2.addon:HandleExtraCommand("other", "") == nil)
end)
test("this client's skill list (C_SkillInfo) is read: the plan starts from my real skill", function()
    GetNumSkillLines, GetSkillLineInfo = nil, nil
    local lines = {
        { name = "Professions", isHeader = true, isCollapsed = false },
        { name = "Tailoring", rank = 120, maxRank = 150 },
        { name = "Cooking", rank = 30, maxRank = 75 },
    }
    C_SkillInfo = { GetNumSkillLines = function() return #lines end, GetSkillLineInfo = function(i) return lines[i] end }
    Boot(false)
    LAST = nil
    SlashCmdList.SKILLBENCH("tailoring")
    assert(LAST and LAST == "120 to 150", tostring(LAST))
    C_SkillInfo = nil
end)

test("with no skills found, all eight crafts can still be picked and planned from skill 1", function()
    C_SkillInfo = { GetNumSkillLines = function() return 0 end, GetSkillLineInfo = function() end }
    Boot(false)
    LAST = nil
    SlashCmdList.SKILLBENCH("alchemy 75")
    assert(LAST and LAST == "1 to 75", tostring(LAST))
    C_SkillInfo = nil
end)
test("Craft queues the step, and stops the moment the step's skill is reached", function()
    local skill, made, stopped = 60, nil, false
    C_SkillInfo = { GetNumSkillLines = function() return 1 end, GetSkillLineInfo = function() return { name = "Tailoring", rank = skill, maxRank = 150 } end }
    C_TradeSkillUI = {
        IsTradeSkillReady = function() return true end,
        GetRecipeInfo = function() return { learned = true, numAvailable = 40 } end,
        CraftRecipe = function(spell, n) made = { spell, n } end,
        StopRecipeRepeat = function() stopped = true end,
    }
    local n2 = Boot(false)
    local st = { r = { s = 7, n = "Bolt", i = 1 }, to = 75, safe = 20, expected = 14 }
    n2.SkillUp.CraftStep(st, "Tailoring")
    assert(made and made[1] == 7 and made[2] == 20)
    local event = n2.SkillUp.WatchEvent
    skill = 70; event(nil, "SKILL_LINES_CHANGED"); assert(not stopped)
    skill = 75; event(nil, "SKILL_LINES_CHANGED"); assert(stopped, "kept crafting past the step")
    C_TradeSkillUI, C_SkillInfo = nil, nil
end)
test("on the profession window the button is a side tab under the last one showing", function()
    local function Tab(shown) return { Icon = {}, IsShown = function() return shown end } end
    ProfessionsFrame = { ProfessionsOverviewTab = Tab(true), Professions1Tab = Tab(true), Professions2Tab = Tab(false),
        HookScript = function() end, GetFrameLevel = function() return 1 end }
    local n2 = Boot(false)
    local b = n2.SkillUp.CraftButtons.ProfessionsFrame
    assert(b and b.place and b.icon, "no side tab")
    ProfessionsFrame = nil
end)
test("it says what is missing, down to what the part is made from", function()
    local n2 = Boot(false)
    n2.skillData = { recipes = { Leatherworking = { { s = 1, n = "Light Leather", i = 10, r = { { 11, 3 } } } } },
        items = { [10] = { n = "Light Leather" }, [11] = { n = "Scraps" }, [12] = { n = "Thread" } } }
    GetItemCount = function(id) return id == 11 and 2 or (id == 12 and 6 or 0) end
    local short = n2.SkillUp.Missing({ r = { { 10, 3 }, { 12, 2 } } }, "Leatherworking")
    assert(#short == 1 and short[1] == "3 x Light Leather (make it: 9 Scraps, you have 2)", tostring(short[1]))
    GetItemCount = function() return 0 end
end)
test("a part I can make gets its own craft, only as many as wanted and as I have for", function()
    local made
    C_TradeSkillUI = { GetRecipeInfo = function() return { learned = true, numAvailable = 50 } end, CraftRecipe = function(spell, n) made = { spell, n } end }
    local n2 = Boot(false)
    n2.skillData = { recipes = { Leatherworking = { { s = 5, n = "Light Leather", i = 10, req = 1, r = { { 11, 3 } } } } }, items = {} }
    GetItemCount = function(id) return id == 11 and 14 or 0 end
    local part = n2.SkillUp.Part(10, "Leatherworking", 30)
    assert(part and part.n == 4, "as many as the scraps allow")
    assert(n2.SkillUp.Part(10, "Leatherworking", 2).n == 2 and not n2.SkillUp.Part(10, "Leatherworking", 0))
    assert(not n2.SkillUp.Part(12, "Leatherworking", 3), "no recipe, no button")
    n2.SkillUp.CraftPart(part)
    assert(made and made[1] == 5 and made[2] == 4)
    GetItemCount = function() return 0 end
    C_TradeSkillUI = nil
end)
test("a recipe the game numbers differently is found by its name", function()
    local made
    C_TradeSkillUI = {
        GetRecipeInfo = function(id) if id == 99 then return { learned = true, name = "Gloves", numAvailable = 3 } end end,
        GetAllRecipeIDs = function() return { 98, 99 } end,
        CraftRecipe = function(spell, n) made = { spell, n } end,
    }
    local n2 = Boot(false)
    n2.SkillUp.CraftStep({ r = { s = 7, n = "Gloves", i = 1, r = {} }, to = 75, safe = 5, expected = 4 }, "Leatherworking")
    assert(made and made[1] == 99 and made[2] == 3, "not crafted")
    C_TradeSkillUI = nil
end)
test("the planner covers the profession window without complaint", function()
    local n2 = Boot(false)
    SlashCmdList.SKILLBENCH("tailoring")
    n2.SkillUp.CoverWindow({ IsShown = function() return true end, GetFrameLevel = function() return 1 end, HookScript = function() end })
end)
test("All recipes: groups fold, a recipe opens to show where it comes from and what it needs", function()
    local n2 = Boot(false)
    n2.skillData = { recipes = { Tailoring = {
        { s = 2, n = "Robe", i = 20, req = 100, ri = 900, cat = "Chest", r = { { 11, 2 } } },
        { s = 1, n = "Shirt", i = 10, req = 1, cat = "Chest", r = { { 11, 1 } } },
        { s = 3, n = "Bag", i = 30, req = 45, cat = "Bags", r = {} },
    } }, items = { [11] = { n = "Linen" }, [900] = { n = "Pattern: Robe" } } }
    IsPlayerSpell = function(s) return s == 1 end
    local items, total, known = n2.SkillUp.BrowseItems("Tailoring", 50)
    assert(#items == 2 and total == 3 and known == 1 and items[1].text:find("Bags"), "folded groups only")
    items[2].click()
    n2.SkillUp.BrowseOpen("Tailoring", "Chest", 2)
    items = n2.SkillUp.BrowseItems("Tailoring", 50)
    assert(items[3].text:find("Shirt") and items[3].right == "you know it", tostring(items[3].right))
    assert(items[4].text:find("Robe") and items[4].right == "skill 100, from a recipe")
    assert(items[5].kind == "note" and items[5].text:find("Pattern: Robe", 1, true) and items[5].text:find("2 x Linen", 1, true), items[5].text)
    IsPlayerSpell = nil
end)
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
