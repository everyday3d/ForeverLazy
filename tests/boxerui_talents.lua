-- talent planner: layout, rules, sharing, and the window building on a stub tree
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local db = {}
local function Frame()
    local f = { scripts = {}, shown = true }
    f.SetScript = function(_, k, fn) f.scripts[k] = fn end
    f.CreateTexture = Frame; f.CreateFontString = Frame; f.CreateLine = Frame
    f.IsShown = function() return f.shown end
    f.Show = function() f.shown = true end
    f.Hide = function() f.shown = false end
    f.SetText = function(_, t) f.text = t end
    f.GetText = function() return f.text end
    f.GetFrameLevel = function() return 1 end
    return setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
end
CreateFrame = function() return Frame() end
UIParent = {}
UnitClass = function() return "Druid", "DRUID" end

-- three trees of two columns, a gap between trees; node 2 leads to node 3
local info = {}
local function Node(id, x, y, max, edges, have)
    info[id] = { entryIDs = { id }, posX = x, posY = y, maxRanks = max, visibleEdges = edges or {}, ranksPurchased = have or 0 }
end
Node(1, 100, 100, 5, nil, 5); Node(2, 160, 100, 5, { { targetNode = 3 } }, 2); Node(3, 160, 160, 1)
Node(4, 400, 100, 5); Node(5, 460, 160, 2)
Node(6, 700, 100, 5); Node(7, 760, 220, 1)
C_ClassTalents = { GetActiveConfigID = function() return 1 end }
C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 9 } } end,
    GetTreeNodes = function() return { 1, 2, 3, 4, 5, 6, 7 } end,
    GetNodeInfo = function(_, id) return info[id] end,
    GetEntryInfo = function(_, e) return { definitionID = e } end,
    GetDefinitionInfo = function(d) return { spellID = d } end,
}
local B = { DB = function() return db end, Print = function() end }
assert(loadfile("BoxerUI/TalentPlan.lua"))("BoxerUI", { B = B })
local f = B.OpenTalents()
local tree = f.tree
local function add(order, id, times) for _ = 1, times or 1 do order = B.TalentAdd(tree, order, id) end return order end

test("the window finds three trees, rows and columns", function()
    assert(tree.byID[1].tree == 1 and tree.byID[4].tree == 2 and tree.byID[6].tree == 3)
    assert(tree.byID[3].row == 2 and tree.byID[7].row == 3 and tree.byID[2].col == 1)
end)
test("rows open at five points and a talent waits for the one before it", function()
    local o = add({}, 3); assert(#o == 0)
    o = add({}, 1, 5); o = add(o, 3); assert(#o == 5, "prerequisite ignored")
    o = add(o, 2, 5); o = add(o, 3); assert(#o == 11)
end)
test("a point that others stand on cannot be taken back", function()
    local o = add(add({}, 1, 5), 5)
    local _, ok = B.TalentRemove(tree, add(add({}, 4, 5), 5), 4)
    assert(not ok, "row 2 left standing on four points")
    o = add(add(add({}, 2, 5), 3), 1)
    local less, fine = B.TalentRemove(tree, o, 1); assert(fine and #less == 6)
end)
test("export and import give the same build, wrong class and junk are refused", function()
    local o = add(add(add({}, 2, 5), 3), 4, 2)
    local text = B.TalentExport("DRUID", o)
    assert(text == "BXT1:DRUID:2*5,3,4*2", text)
    local back = B.TalentImport(tree, "DRUID", "here: " .. text)
    assert(#back == #o); for i = 1, #o do assert(back[i] == o[i]) end
    assert(B.TalentImport(tree, "MAGE", text) == nil)
    assert(B.TalentImport(tree, "DRUID", "hello") == nil)
    local part, why = B.TalentImport(tree, "DRUID", "BXT1:DRUID:3,1"); assert(#part == 1 and why)
end)
test("copy my talents, and a click adds a point", function()
    assert(#B.TalentMine(tree) == 7)
    db.talentPlans = {}
    local first = f.buttons[1]
    first.scripts.OnClick(first, "LeftButton"); assert(#db.talentPlans.DRUID == 1)
    first.scripts.OnClick(first, "RightButton"); assert(#db.talentPlans.DRUID == 0)
end)
test("every class has raid and solo builds and every step names a talent", function()
    assert(loadfile("BoxerUI/TalentBuilds.lua"))("BoxerUI", { B = B })
    for _, c in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        local builds = B.TalentBuilds(c)
        local raid, solo = 0, 0
        for _, b in ipairs(builds) do
            local points = 0
            for _, s in ipairs(b.steps) do assert(type(s[1]) == "string", c .. " " .. b.spec); points = points + s[2] end
            if b.solo then solo = solo + 1; assert(points <= 51 and points >= 40, c .. " " .. b.spec .. " " .. points)
            else raid = raid + 1; assert(points == 51, c .. " " .. b.spec .. " raid " .. points) end
        end
        assert(raid >= 3 and solo >= 3, c)
    end
end)
test("a build loads by name, waits for its row, and is only staged, never applied", function()
    for _, n in ipairs(tree.nodes) do n.name = "t" .. n.id end
    local order, lost = B.TalentFromSteps(tree, { { "t3", 1 }, { "t2", 5 }, { "nothing", 2 } })
    assert(#order == 6 and order[6] == 3 and lost == 2)
    local bought, applied = 0, false
    C_Traits.PurchaseRank = function() bought = bought + 1; return bought <= 2 end
    C_Traits.CommitConfig = function() applied = true end
    C_ClassTalents.CommitConfig = C_Traits.CommitConfig
    local placed = B.TalentStage(tree, order)
    assert(placed == 2 and not applied, "placed " .. placed)
    f.templates.scripts.OnClick()
    f.list.buttons[1].scripts.OnClick()
    assert(not applied)
end)
test("the planner covers the talent window without complaint", function()
    f.shown = true
    B.TalentCover({ IsShown = function() return true end, GetFrameLevel = function() return 1 end, HookScript = function() end })
end)
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
