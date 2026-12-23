-- movable game windows
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local db, combat, ctrl = {}, false, false
local function Frame(protected)
    local f = { scripts = {}, scale = 1, left = 100, top = 500, shown = true }
    f.SetScript = function(_, k, fn) f.scripts[k] = fn end
    f.HookScript = function(_, k, fn) f.scripts["hook" .. k] = fn end
    f.GetObjectType = function() return "Frame" end
    f.IsProtected = function() return protected == true end
    f.SetScale = function(_, s) f.scale = s end
    f.GetScale = function() return f.scale end
    f.GetLeft = function() return f.left end
    f.GetTop = function() return f.top end
    f.GetFrameLevel = function() return 1 end
    f.SetShown = function(_, v) f.shown = v end
    f.SetPoint = function(_, p, rel, rp, x, y) f.point = { p, x, y } end
    return setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
end
local made = {}
CreateFrame = function() local f = Frame(); made[#made + 1] = f; return f end
hooksecurefunc = function(obj, name, fn) local old = obj[name]; obj[name] = function(...) old(...); fn(...) end end
InCombatLockdown = function() return combat end
IsControlKeyDown = function() return ctrl end
UIParent = {}
local B = { DB = function() return db end, Print = function() end }
assert(loadfile("BoxerUI/MoveWindows.lua"))("BoxerUI", { B = B })
CharacterFrame, BankFrame = Frame(), Frame(true)
B.MoveStart()
local handle, bankHandle = made[2], made[3]

test("a dragged window stays where it was left", function()
    handle.scripts.OnDragStart(handle)
    CharacterFrame.left, CharacterFrame.top = 300, 700
    handle.scripts.OnDragStop(handle)
    CharacterFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)      -- the game puts it back where it wants it
    assert(CharacterFrame.point[2] == 300 and CharacterFrame.point[3] == 700, "not put back where it was left")
end)
test("ctrl and the wheel resize, a plain wheel does not", function()
    handle.scripts.OnMouseWheel(handle, 1); assert(CharacterFrame.scale == 1)
    ctrl = true; handle.scripts.OnMouseWheel(handle, 1); ctrl = false
    assert(math.abs(CharacterFrame.scale - 1.05) < 0.001)
    assert(math.abs(CharacterFrame.point[2] * 1.05 - 300) < 0.001, "the corner moved")
end)
test("right click lets the game place it again", function()
    handle.scripts.OnMouseUp(handle, "RightButton")
    assert(CharacterFrame.scale == 1 and db.windowSpots.CharacterFrame == nil)
end)
test("a protected window is left alone in a fight", function()
    db.windowSpots.BankFrame = { x = 10, y = 20 }
    combat = true; BankFrame.point = nil; bankHandle.scripts.OnDragStart(bankHandle)
    BankFrame.scripts.hookOnShow(); assert(BankFrame.point == nil); combat = false
    BankFrame.scripts.hookOnShow(); assert(BankFrame.point[2] == 10)
end)
test("off means off, and OneForAll's own mover wins", function()
    B.SetMove(false); assert(not handle.shown)
    B.SetMove(true); assert(handle.shown)
    OneForAllDB = { moveWindows = true }; B.SetMove(true); assert(not handle.shown); OneForAllDB = nil
end)
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
