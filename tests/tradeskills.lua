-- /lazy crafts lists my trade skill levels (no game needed): lua tests/tradeskills.lua
local source = io.open("ForeverLazy/Crafting.lua"):read("a"):gsub("\r\n", "\n")
local body = assert(source:match("\n(local TRADE_IDS = .-)\nlocal function FillTradeSkills"), "not found")
local addon = {}
assert(load("local addon = ...\n" .. body))(addon)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

test("professions and secondary skills are listed, weapon skills are not", function()
    local lines = { { name = "Professions", isHeader = true }, { name = "Alchemy", rank = 215, maxRank = 225, skillID = 171 },
        { name = "Swords", rank = 200, maxRank = 200, skillID = 43 }, { name = "First Aid", rank = 150, maxRank = 225 } }
    C_SkillInfo = { GetNumSkillLines = function() return #lines end, GetSkillLineInfo = function(i) return lines[i] end }
    local out = addon.TradeSkills()
    assert(#out == 2 and out[1].name == "Alchemy" and out[1].rank == 215 and out[1].max == 225 and out[2].name == "First Aid")
end)
test("the older skill list works too", function()
    C_SkillInfo = nil
    GetNumSkillLines = function() return 2 end
    GetSkillLineInfo = function(i) if i == 1 then return "Secondary Skills", true end return "Fishing", false, nil, 90, 0, 0, 150 end
    local out = addon.TradeSkills()
    assert(#out == 1 and out[1].rank == 90 and out[1].max == 150)
end)

test("a skill the game lists twice shows once", function()
    GetNumSkillLines = function() return 3 end
    GetSkillLineInfo = function(i) return ({ "Mining", "Fishing", "Mining" })[i], false, nil, i == 3 and 120 or 100, 0, 0, 150 end
    local out = addon.TradeSkills()
    assert(#out == 2 and out[1].name == "Mining" and out[1].rank == 120 and out[2].name == "Fishing")
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end