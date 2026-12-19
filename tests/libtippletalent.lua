-- lib-tippleTalent against a pretend talent set, and Tipple's lines out of it (no game needed): lua tests/libtippletalent.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local frames, now, asked, later = {}, 100, {}, {}
_G.CreateFrame = function()
    local f = setmetatable({ scripts = {} }, { __index = function() return function() end end })
    f.SetScript = function(self, n, fn) self.scripts[n] = fn end
    frames[#frames + 1] = f
    return f
end
_G.GetTime = function() return now end
_G.C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
_G.InCombatLockdown = function() return false end
_G.CanInspect = function() return true end
_G.NotifyInspect = function(u) asked[#asked + 1] = u end
_G.UnitGUID = function(u) return "Player-" .. u end
_G.UnitIsPlayer = function() return true end
_G.UnitIsUnit = function() return false end
local ranks = { [1] = 5, [2] = 1, [3] = 0 }
_G.C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 9 } } end,
    GetGroupDisplayInfoByTreeID = function() return { { groupID = 20, orderIndex = 2, displayName = "Protection" }, { groupID = 10, orderIndex = 1, displayName = "Holy" } } end,
    GetTreeNodes = function() return { 1, 2, 3 } end,
    GetNodeInfo = function(_, id) return { ranksPurchased = ranks[id], maxRanks = id == 2 and 1 or 5, groupIDs = { id == 2 and 20 or 10 }, entryIDs = { id }, posY = id, posX = 0 } end,
    GetEntryInfo = function(_, e) return { definitionID = e } end,
    GetDefinitionInfo = function(d) return { overrideName = "Talent" .. d } end,
}

assert(loadfile("Tipple/libs/LibTippleTalent/Talent.lua"))("LibTippleTalent", {})
local Lib = _G.LibTippleTalent

test("a talent set reads as trees, names and a spec", function()
    local info = Lib:Read(1)
    assert(info.spec == "Holy (5/1)" and info.total == 6)
    assert(info.trees[1].talents[1].name == "Talent1" and info.trees[1].talents[1].rank == 5)
    assert(#info.trees[1].talents == 1, "an untaken talent is not listed")
end)

test("asking about a player: the answer is remembered and passed on", function()
    local got
    Lib:Register("t", function(guid, info) got = { guid, info } end)
    assert(Lib:Get("party1") == nil)
    assert(Lib:Request("party1") and asked[#asked] == "party1")
    for _, f in ipairs(frames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "INSPECT_READY", "Player-party1") end end
    assert(got and got[1] == "Player-party1" and got[2].spec == "Holy (5/1)")
    assert(Lib:Get("party1").total == 6)
end)

test("Tipple shows the spec, the talents with Shift, and each can be off", function()
    local on = {}
    local tns = { addon = { Quiet = function() return on.quiet end, IsOn = function(key) return on[key] ~= false end } }
    _G.GameTooltip = { HookScript = function() end }
    assert(loadfile("Tipple/Talents.lua"))("Tipple", tns)
    local function words(shift) local s = "" for _, l in ipairs(tns.addon.TalentLines(Lib:Read(1), shift) or {}) do s = s .. l[1] .. "\n" end return s end
    assert(words(false):find("Spec: Holy (5/1)", 1, true) and words(false):find("Hold Shift"))
    assert(words(true):find("Talent1 5", 1, true) and words(true):find("Talent2", 1, true))
    on.quiet = true
    assert(words(true) == "", "standing aside")
    on.quiet = nil
    on.tipTalents = false
    assert(words(true):find("Spec:") and not words(true):find("Talent1"), "the spec without the list")
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)