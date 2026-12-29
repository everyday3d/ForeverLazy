-- Alike Items on the bank window: what goes and where it goes.
local fails = 0
local function check(ok, what) if not ok then fails = fails + 1; print("FAIL " .. what) end end
local src = io.open("BoxerUI/Modules/Bagtastic/LootTools.lua"):read("*a"):gsub("\r\n", "\n")
local from = src:find("function addon.AlikeMoves", 1, true)
local to = src:find("local function Slots", 1, true)
local addon = {}
assert(load("local addon = ...\n" .. src:sub(from, to - 1)))(addon)

local function I(bag, slot, id, count, max) return { bag = bag, slot = slot, id = id, count = count, max = max or 20, name = "i" .. tostring(id) } end
local mine = { I(0, 1, 5, 10), I(0, 2, 5, 8), I(0, 3, 9, 1), I(0, 4, 7, 1, 1), I(0, 5, 6, 3) }
local bank = { I(-1, 1, 5, 15), { bag = -1, slot = 2, family = 32 }, { bag = -1, slot = 3 }, I(-1, 4, 7, 1, 1), I(-1, 5, 6, 20) }
local moves = addon.AlikeMoves(mine, bank, function(n) return n == "i6" end)
check(#moves == 2, "only alike stacks go: not strangers, single things or kept ones")
check(moves[1].from.slot == 1 and moves[1].to.slot == 1, "the stack with room is filled first")
check(moves[2].from.slot == 2 and moves[2].to.slot == 3, "then an ordinary empty slot, never a special bag's")
check(#addon.AlikeMoves(mine, { I(-1, 1, 5, 20) }) == 0, "a full bank takes nothing")

print(fails == 0 and "bagalike: all passed" or ("bagalike: " .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
