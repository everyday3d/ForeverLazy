-- Shift-click splitting (no game needed): lua tests/bagsplit.lua
local src = io.open("ForeverLazy/BagWindow.lua", "rb"):read("*a")
local code = src:match("%-%- SPLIT BEGIN(.-)%-%- SPLIT END")
assert(code, "the splitting code is not between the SPLIT markers")
local SplitStack, FreeSlot = assert(load(code .. "\nreturn SplitStack, FreeSlot"))()
local bags, cursor, family
C_Container = {
    GetContainerItemInfo = function(b, s) return bags[b] and bags[b][s] end,
    GetContainerNumSlots = function(b) return bags[b] and 4 or 0 end,
    GetContainerNumFreeSlots = function(b) return 0, family[b] or 0 end,
    SplitContainerItem = function(b, s, n) local i = bags[b][s]; i.stackCount = i.stackCount - n; cursor = { stackCount = n } end,
    PickupContainerItem = function(b, s) bags[b][s], cursor = cursor, nil end,
}
CursorHasItem = function() return cursor ~= nil end
local function fresh() cursor, family = nil, {}; bags = { [0] = { { stackCount = 20 } }, [1] = {} } end
local passed, failed = 0, 0
local function test(name, fn) fresh(); local ok, err = pcall(fn); if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end end
test("the new stack goes into the next empty slot", function()
    assert(SplitStack(0, 1, 5)); assert(bags[0][1].stackCount == 15 and bags[0][2].stackCount == 5 and not cursor)
end)
test("the whole stack or nothing cannot be split off", function()
    assert(not SplitStack(0, 1, 20)); assert(not SplitStack(0, 1, 0)); assert(bags[0][1].stackCount == 20)
end)
test("a full bag sends it to the next ordinary bag, not a quiver", function()
    for s = 2, 4 do bags[0][s] = { stackCount = 1 } end
    bags[2] = {}; family[1] = 1
    local b = FreeSlot(0); assert(b == 2, tostring(b))
end)
test("its own special bag is fine", function()
    bags[1][1] = { stackCount = 10 }; family[1] = 1
    local b, s = FreeSlot(1); assert(b == 1 and s == 2)
end)
test("no room: nothing is split", function()
    bags[1] = nil; for s = 2, 4 do bags[0][s] = { stackCount = 1 } end
    local ok, why = SplitStack(0, 1, 5); assert(not ok and why:find("empty slot")); assert(bags[0][1].stackCount == 20 and not cursor)
end)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end