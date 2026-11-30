-- Which colour a quest's ! gets, from the real quest data (no game needed): lua tests/questflavor.lua
unpack = unpack or table.unpack
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
local ns = { L = function(s) return s end, addon = { GetDB = function() return {} end, Print = function() end }, api = {} }
for _, f in ipairs({ "Data.lua", "data/Quests.lua", "data/Extra1.lua", "data/Extra2.lua" }) do assert(loadfile("ForeverLazy/" .. f))("ForeverLazy", ns) end
assert(loadfile("ForeverLazy/QuestMap.lua"))("ForeverLazy", ns)
local Flavor = ns.addon.QuestMapFlavor
local count, one = {}, {}
for id in pairs(ns.dataset.quests) do
    local f = Flavor(id) or "ordinary"
    count[f] = (count[f] or 0) + 1
    if not one[f] or id < one[f] then one[f] = id end
end
local failed = 0
for _, f in ipairs({ "ordinary", "again", "pvp", "event" }) do
    print(string.format("%-9s %5d quests, for example %s %s", f, count[f] or 0, tostring(one[f]), tostring(one[f] and ns.data.Field("quests", one[f], "name"))))
    if not count[f] then failed = failed + 1; print("FAIL  no quest of kind " .. f) end
end
if (count.ordinary or 0) < (count.again or 0) + (count.pvp or 0) + (count.event or 0) then failed = failed + 1; print("FAIL  most quests should be ordinary") end
if Flavor(7) then failed = failed + 1; print("FAIL  Kobold Camp Cleanup is an ordinary quest") end
print(string.format("\n%d failed", failed))
os.exit(failed == 0 and 0 or 1)
