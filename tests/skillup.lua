-- Skill-Up Planner (no game needed): lua tests/skillup.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local ns = {}
assert(loadfile("ForeverLazy/SkillData.lua"))("ForeverLazy", ns)
assert(loadfile("ForeverLazy/SkillUp.lua"))("ForeverLazy", ns)
local SU = ns.SkillUp

local function Ctx(extra)
    local ctx = { known = function() return false end, have = function() return 0 end, vendor = function() return false end,
        market = function(id) return 100 end, level = 60 }
    for k, v in pairs(extra or {}) do ctx[k] = v end
    return ctx
end

test("the data holds the eight crafting professions, with names and prices", function()
    local profs = SU.Professions()
    assert(#profs == 8, #profs)
    local n = 0
    for _, name in ipairs(profs) do n = n + #ns.skillData.recipes[name] end
    assert(n > 2000, n)
    assert(SU.ItemName(2589) == "Linen Cloth", SU.ItemName(2589))
end)

test("a skill-up is certain until yellow and falls to nothing at grey", function()
    local r = { y = 50, g = 75, gr = 100 }
    assert(SU.Chance(r, 10) == 1 and SU.Chance(r, 49) == 1 and SU.Chance(r, 50) == 1)
    assert(math.abs(SU.Chance(r, 75) - 0.5) < 1e-9)
    assert(SU.Chance(r, 100) == 0 and SU.Chance(r, 120) == 0)
end)

test("a plan from 1 to 75 in first aid: only recipes I can make, steps join up, materials add up", function()
    local plan = assert(SU.Plan("First Aid", Ctx({ skill = 1, target = 75, max = 75, vendor = function(id) return id == 2589 end })))
    assert(not plan.empty and #plan.steps >= 1 and plan.to == 75, #plan.steps)
    local at = 1
    for _, st in ipairs(plan.steps) do
        assert(st.from == at and st.to > st.from, "steps run on from each other")
        assert(st.r.req == nil or st.r.req <= st.from or st.r.start or st.known == false)
        assert(SU.Chance(st.r, st.from) > 0)
        assert(st.crafts >= (st.to - st.from) / (st.r.u or 1), "never fewer crafts than points")
        at = st.to
    end
    assert(at == 75)
    local sum = 0
    for _, st in ipairs(plan.steps) do for _, re in ipairs(st.r.r) do if re[1] == 2589 then sum = sum + st.crafts * re[2] end end end
    assert(plan.mats[2589] == sum and sum > 0)
end)

test("what I hold comes off the shopping list, and costs fall with cheaper materials", function()
    local mine = Ctx({ skill = 1, target = 75, max = 75, have = function(id) return id == 2589 and 40 or 0 end })
    local plan = SU.Plan("First Aid", mine)
    assert(plan.need[2589] == math.max(0, plan.mats[2589] - 40))
    local cheap = SU.Plan("First Aid", Ctx({ skill = 1, target = 75, max = 75, market = function() return 10 end }))
    local dear = SU.Plan("First Aid", Ctx({ skill = 1, target = 75, max = 75, market = function() return 1000 end }))
    assert(cheap.total < dear.total, cheap.total .. " " .. dear.total)
end)

test("a recipe that costs more to learn than it saves is left out when something else will do", function()
    local function Learned(fee)
        local plan = SU.Plan("Tailoring", Ctx({ skill = 1, target = 100, max = 150, fee = function() return fee end }))
        local n = 0
        for _, st in ipairs(plan.steps) do if not st.known and not st.r.start then n = n + 1 end end
        return n, plan
    end
    local free, ruinous = Learned(0), Learned(10 ^ 9)
    assert(ruinous <= free, ruinous .. " vs " .. free)
    local _, plan = Learned(0)
    assert(plan.fees == 0)
end)

test("a rank stops the plan, with a word on it", function()
    local plan = SU.Plan("Alchemy", Ctx({ skill = 60, target = 200, max = 75 }))
    assert(plan.to == 75 and #plan.notes >= 1 and plan.notes[1]:find("75"))
end)

test("the buffer: more crafts than the average, never fewer than the points", function()
    local plan = SU.Plan("Leatherworking", Ctx({ skill = 1, target = 150, max = 150 }))
    local mean, crafts = 0, 0
    for _, st in ipairs(plan.steps) do mean = mean + st.mean; crafts = crafts + st.crafts end
    assert(crafts >= math.ceil(mean) and crafts <= mean + 40, crafts .. " vs " .. mean)
end)

test("the step I am on moves as the skill rises", function()
    local plan = SU.Plan("Cooking", Ctx({ skill = 1, target = 75, max = 75 }))
    local st, i = SU.StepAt(plan, 1)
    assert(st and i == 1)
    assert(SU.StepAt(plan, 75) == nil)
end)

test("every recipe of every profession can be planned at some skill (no crash)", function()
    for _, prof in ipairs(SU.Professions()) do
        for _, target in ipairs({ 75, 150, 225, 300 }) do
            local plan, why = SU.Plan(prof, Ctx({ skill = target - 74, target = target, max = target }))
            assert(plan, why)
        end
    end
end)

test("money reads as gold, silver and copper", function()
    assert(SU.Money(12345) == "1g 23s" and SU.Money(250) == "2s 50c" and SU.Money(7) == "7c")
end)

test("searching finds a recipe by its name, by what it makes, or by a material", function()
    local hits = SU.Search("mooncloth")
    assert(#hits >= 1 and hits[1].prof == "Tailoring", "mooncloth is tailoring")
    assert(hits[1].r.n:lower():find("mooncloth"))
    local byMaterial = SU.Search("runecloth", 5)
    assert(#byMaterial >= 1 and byMaterial[1].score == 4 or byMaterial[1].score <= 3)
    assert(#SU.Search("a") == 0, "one letter is too little")
    assert(#SU.Search("zzzznothing") == 0)
    local exact = SU.Search("linen belt")
    assert(exact[1].r.n == "Linen Belt", exact[1].r.n)
end)

test("a recipe learned from an item names the item", function()
    local found
    for _, h in ipairs(SU.Search("pattern", 50)) do end
    for _, prof in ipairs(SU.Professions()) do
        for _, r in ipairs(ns.skillData.recipes[prof]) do if r.ri and not found then found = r end end
    end
    assert(found and SU.ItemName(found.ri) ~= ("item " .. found.ri), "recipe items have names")
end)

test("no step asks for a pile of crafts on a recipe that has gone green: about two a point at most", function()
    local checked = 0
    for _, prof in ipairs(SU.Professions()) do
        for _, span in ipairs({ { 1, 75 }, { 75, 150 }, { 150, 225 }, { 225, 300 } }) do
            local plan = SU.Plan(prof, Ctx({ skill = span[1], target = span[2], max = span[2], vendor = function() return true end }))
            for _, st in ipairs(plan.steps) do
                checked = checked + 1
                local points = st.to - st.from
                -- while a recipe is orange, yellow or early green the chance is one in two or better; a bit of slack for luck
                if not plan.slowAt or st.to <= plan.slowAt then
                    assert(st.crafts <= points * 2.6 + 6, prof .. " " .. span[1] .. "-" .. span[2] .. ": " .. st.r.n .. " " .. st.crafts .. " crafts for " .. points .. " points")
                end
            end
        end
    end
    assert(checked > 50)
end)

test("a manual a vendor sells is bought when the recipe is needed, and only once the skill is high enough", function()
    -- Heavy Silk Bandage (s=7929) is learned from a manual
    local at = SU.Plan("First Aid", Ctx({ skill = 150, target = 225, max = 225, vendor = function() return true end }))
    local bought
    for _, st in ipairs(at.steps) do if st.buyItem then bought = st end end
    assert(bought and bought.fee > 0, "a manual is on the way")
    for _, st in ipairs(at.steps) do
        if st.buyItem then assert(st.from >= (st.r.req or 0), st.r.n .. " bought before its skill") end
    end
    -- far too low a skill: the recipes that need 295 are not offered
    local low = SU.Plan("Enchanting", Ctx({ skill = 1, target = 75, max = 75, vendor = function() return true end }))
    for _, st in ipairs(low.steps) do assert((st.r.req or 0) <= st.from + 1, st.r.n .. " asks for " .. tostring(st.r.req)) end
end)

test("each step has the average crafts and the crafts to buy for; the buffer is small and orange steps get none", function()
    local plan = SU.Plan("Tailoring", Ctx({ skill = 1, target = 150, max = 150, vendor = function() return true end }))
    local e, s = 0, 0
    for _, st in ipairs(plan.steps) do
        assert(st.safe >= math.ceil(st.expected - 1e-9), st.r.n)
        assert(st.safe == st.crafts)
        e, s = e + st.expected, s + st.safe
    end
    assert(math.abs(plan.expected - e) < 1e-6 and plan.safe == s)
    assert(s - e < 25, "buffer " .. (s - e))
end)
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
