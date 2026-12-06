-- The compass's flash and ding on reaching a spot (no game needed): lua tests/arrive.lua
local now = 100
GetTime = function() return now end
local sounds = {}
PlaySound = function(id) sounds[#sounds + 1] = id end
local function Thing()
    local t = { shown = false, scripts = {} }
    return setmetatable(t, { __index = function(_, k)
        if not k:find("^%u") then return nil end
        if k == "Show" then return function(s) s.shown = true end end
        if k == "Hide" then return function(s) s.shown = false end end
        if k == "IsShown" then return function(s) return s.shown end end
        if k == "SetScript" then return function(s, n, f) s.scripts[n] = f end end
        if k == "CreateTexture" then return function() return Thing() end end
        if k == "GetHeight" then return function() return 24 end end
        return function() end
    end })
end
CreateFrame = function() return Thing() end
local db = {}
local addon = { GetDB = function() return db end, Print = function() end }
local ns = { L = function(s) return s end, addon = addon, data = {}, api = {} }
assert(loadfile("ForeverLazy/CompassExtras.lua"))("ForeverLazy", ns)
assert(loadfile("ForeverLazyCompass/Pins.lua"))("ForeverLazyCompass", ns)
db.pins = {}

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local bar = Thing(); bar.shown = true
test("switched off: no sound, no flash", function()
    assert(addon.CompassArrived(bar) == false and #sounds == 0 and not bar.flash)
end)
test("switched on, it dings and flashes, and the flash goes away by itself", function()
    db.compassArrive = true
    assert(addon.CompassArrived(bar) == true and #sounds == 1 and bar.flash.shown)
    bar.flash.scripts.OnUpdate(bar.flash, 2)
    assert(not bar.flash.shown)
end)
test("a hidden bar stays quiet", function()
    local hidden = Thing()
    assert(addon.CompassArrived(hidden) == false and #sounds == 1)
end)
test("walking up to a pin counts once; again only after going away", function()
    db.pins = { { instance = 0, x = 0, y = 0 } }
    local R = addon.Pins.Reached
    assert(not R(0, 100, 0))
    assert(R(0, 10, 0))
    assert(not R(0, 5, 0))
    assert(not R(0, 20, 0))
    assert(not R(0, 10, 0), "not far enough away to count again")
    assert(not R(0, 50, 0))
    assert(R(0, 0, 0))
end)
test("a pin dropped where I stand says nothing", function()
    db.pins = { { instance = 0, x = 0, y = 0 } }
    assert(not addon.Pins.Reached(0, 0, 0))
end)
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)