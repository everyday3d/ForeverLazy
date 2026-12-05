-- /lazy lag (no game needed): lua tests/perf.lua
unpack = unpack or table.unpack
local clock = 0
debugprofilestop = function() return clock end
GetTime = function() return 600 end
local scripts = {}
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function(_, w, fn) scripts[w] = fn end } end
local shown
local addon = { Print = function() end, version = "x", ReportWindow = function(_, lines) shown = table.concat(lines, "\n") end,
    PlanRoute = function(self, a) clock = clock + 40; return self, a, nil, 4 end }
assert(loadfile("ForeverLazy/Perf.lua"))("ForeverLazy", { L = function(s) return s end, addon = addon })

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

test("timed jobs keep their arguments and every answer", function()
    scripts.OnEvent()
    local a, b, c, d = addon:PlanRoute("yes")
    assert(a == addon and b == "yes" and c == nil and d == 4)
end)
test("a job that fails still fails, and counting carries on", function()
    assert(not pcall(addon.Timed, "broken", function() error("no") end))
    addon.Timed("small", function() clock = clock + 2 end)
end)
test("the report names the slowest first and says when a stutter was mine", function()
    scripts.OnUpdate(nil, 0.25)          -- a long frame with 42 ms of my work in it
    scripts.OnUpdate(nil, 0.3)           -- and one with none of mine
    addon:HandleExtraCommand("lag", "")
    assert(shown:find("Stutters %(a frame over 100 ms%): 2, the worst 300 ms. Forever Lazy was busy in 1 of them."), shown)
    assert(shown:find("planning the route: worst 40.0 ms"), shown)
    assert(shown:find("planning the route") < shown:find("small:"), shown)
    addon:HandleExtraCommand("lag", "reset")
    addon:HandleExtraCommand("lag", "")
    assert(shown:find("Nothing timed yet"))
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
