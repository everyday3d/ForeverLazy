-- The guides of the levelling route and where I am in them (no game needed): lua tests/routeguides.lua
local addon = {}
-- the pure functions only: load the file with the game's pieces stubbed
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
UnitName = function() return "Me" end
local ns = { L = function(s) return s end, addon = setmetatable(addon, { __index = function() return function() end end }), data = {} }
addon.Print = function() end
addon.loaded = {}
addon.GetDB = function() return {} end
assert(loadfile("ForeverLazy/RouteHints.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

local route = { Alliance = {
    { name = "1-11 Elwynn Forest", only = "Human", steps = "a1 t1 a2 t2" },
    { name = "11-18 Westfall", only = "Alliance", steps = "a3 t3 a4 t4 a5!Warlock t5!Warlock" },
    { name = "11-18 Westfall", only = "Dwarf", steps = "a9 t9" },
    { name = "18-20 Darkshore", only = "Alliance", steps = "a6 t6" },
} }

test("the steps know their guide, and only mine are listed", function()
    local st = addon.RouteSteps(route, "Alliance", "Human", "Human")
    assert(#st == 12 and st[1].guide == "1-11 Elwynn Forest" and st[5].guide == "11-18 Westfall" and st[12].guide == "18-20 Darkshore")
    local dwarf = addon.RouteSteps(route, "Alliance", "Dwarf", "Dwarf")
    assert(#dwarf == 10)
end)
test("the guides come in order with their levels and step numbers", function()
    local g = addon.RouteGuides(addon.RouteSteps(route, "Alliance", "Human", "Human"))
    assert(#g == 3 and g[2].zone == "Westfall" and g[2].lo == 11 and g[2].hi == 18 and g[2].first == 5 and g[2].last == 10 and g[2].count == 6)
end)

local function Ctx(done, inLog, level, class)
    return { class = class or "", level = level,
        done = function(id) return done[id] or false end, inLog = function(id) return inLog[id] or false end, available = function() return true end }
end
local steps = addon.RouteSteps(route, "Alliance", "Human", "Human")

test("part way through a guide it counts what is done", function()
    local s = addon.RouteGuideState(steps, Ctx({ [1] = true, [2] = true, [3] = true }, { [4] = true }, 12), 7)
    assert(s.guide.zone == "Westfall" and not s.complete and not s.outlevelled)
    assert(s.done == 3 and s.total == 4, s.done .. "/" .. s.total)      -- a3 t3 a4 done; the Warlock steps are not mine; t4 is open
end)
test("a guide with nothing left to do is complete, and the next is offered", function()
    local d = { [1] = true, [2] = true, [3] = true, [4] = true }
    local s = addon.RouteGuideState(steps, Ctx(d, {}, 13), 8)
    assert(s.complete and s.next and s.next.zone == "Darkshore")
end)
test("a guide I have only just started is not complete", function()
    local s = addon.RouteGuideState(steps, Ctx({ [1] = true, [2] = true }, {}, 11), 5)
    assert(not s.complete)
end)
test("past the guide's top level says so", function()
    local s = addon.RouteGuideState(steps, Ctx({ [1] = true, [2] = true, [3] = true }, { [4] = true }, 19), 7)
    assert(s.outlevelled and not s.complete and s.next.zone == "Darkshore")
end)
test("the last guide has no next and is never outlevelled", function()
    local s = addon.RouteGuideState(steps, Ctx({ [6] = true }, {}, 60), 12)
    assert(s.next == nil and not s.outlevelled)
end)
test("a class limit counts only for that class", function()
    local s = addon.RouteGuideState(steps, Ctx({}, {}, 12, "warlock"), 5)
    assert(s.total == 6)
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end


