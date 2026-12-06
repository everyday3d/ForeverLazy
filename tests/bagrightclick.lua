-- Right-click on a bag slot always uses the item (no game needed): lua tests/bagrightclick.lua
InCombatLockdown = function() return false end
local combat = false
InCombatLockdown = function() return combat end
local src = assert(io.open("ForeverLazy/BagWindow.lua", "rb")):read("*a")
local code = src:match("%-%- ARM BEGIN(.-)%-%- ARM END")
assert(code, "the arming code is not between the ARM markers")
local chunk = assert(load(code .. "\nreturn ArmUse, GuardUse"))
local ArmUse, GuardUse = chunk()
local function Button()
    local b, attrs, pre = { }, {}, nil
    b.SetAttribute = function(_, k, v) attrs[k] = v end
    b.GetAttribute = function(_, k) return attrs[k] end
    b.RegisterForClicks = function() end
    b.HookScript = function(_, what, fn) if what == "PreClick" then pre = fn end end
    b.attrs = attrs; b.click = function(self, button) if pre then pre(self, button) end end
    return b
end
local passed, failed = 0, 0
local function test(name, fn) local ok, err = pcall(fn); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end end
test("a slot is set to use its own item", function()
    local b = Button(); ArmUse(b, 2, 7)
    assert(b.attrs.type2 == "item" and b.attrs.item2 == "2 7")
end)
test("a cleared slot is set again the next time the window is drawn", function()
    local b = Button(); ArmUse(b, 2, 7); b.attrs.type2 = nil; b.attrs.item2 = nil; ArmUse(b, 2, 7)
    assert(b.attrs.type2 == "item" and b.attrs.item2 == "2 7")
end)
test("a slot that has been given another place follows it", function()
    local b = Button(); ArmUse(b, 2, 7); ArmUse(b, 3, 1)
    assert(b.attrs.item2 == "3 1")
end)
test("a right-click sets it again just before it is used, even if it was cleared", function()
    local b = Button(); b.flBag, b.flSlot = 4, 9; GuardUse(b); GuardUse(b)
    b.click(b, "RightButton")
    assert(b.attrs.type2 == "item" and b.attrs.item2 == "4 9")
    b.attrs.type2 = nil; b.click(b, "RightButton")
    assert(b.attrs.type2 == "item")
end)
test("nothing is changed in a fight", function()
    local b = Button(); combat = true; ArmUse(b, 1, 1); combat = false
    assert(b.attrs.type2 == nil)
end)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
