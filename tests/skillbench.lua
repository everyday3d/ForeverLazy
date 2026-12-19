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
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
