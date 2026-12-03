-- Thanking people who buff me (no game needed): lua tests/thanks.lua
local now = 1000
GetTime = function() return now end
local function Frame() return setmetatable({}, { __index = function() return function() end end }) end
local onEvent
CreateFrame = function() local f = Frame(); f.SetScript = function(self, n, fn) if n == "OnEvent" then onEvent = onEvent or fn end end; return f end
local db, said, emotes = {}, {}, {}
local addon = { GetDB = function() return db end, Print = function(m) said[#said + 1] = m end }
local ns = { L = function(s) return s end, addon = addon }
local buffs = {}
C_UnitAuras = { GetAuraDataByIndex = function(_, i) return buffs[i] end }
local units = { party1 = { name = "Pal", player = true, group = true }, nameplate1 = { name = "Stranger", player = true } }
UnitExists = function(u) return units[u] ~= nil end
UnitName = function(u) return units[u].name end
UnitIsPlayer = function(u) return units[u].player end
UnitIsUnit = function() return false end
UnitInParty = function(u) return units[u].group end
UnitAffectingCombat = function() return false end
IsInInstance = function() return false end
DoEmote = function(token, who) emotes[#emotes + 1] = token .. " " .. who end
assert(loadfile("ForeverLazy/Thanks.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function Buff(name, source, expires, duration) return { name = name, sourceUnit = source, expirationTime = expires or 3000, duration = duration or 1800 } end
local function Aura() onEvent(nil, "UNIT_AURA", "player") end

test("the rules", function()
    local ok = { duration = 1800, name = "Bob", isPlayer = true }
    assert(addon.ThankVerdict(ok, {}, 1000) == true)
    for _, change in ipairs({ { duration = 15 }, { name = false }, { isMe = true }, { isPlayer = false }, { inGroup = true },
                              { combat = true }, { instance = true } }) do
        local b = {}
        for k, v in pairs(ok) do b[k] = v end
        for k, v in pairs(change) do b[k] = v end
        assert(addon.ThankVerdict(b, {}, 1000) == false)
    end
    assert(addon.ThankVerdict(ok, { Bob = 900 }, 1000) == false)
    assert(addon.ThankVerdict(ok, { Bob = 100 }, 1000) == true)
end)
test("off until turned on", function()
    buffs = {}; Aura()
    buffs = { Buff("Fortitude", "nameplate1") }; Aura()
    assert(#emotes == 0)
end)
test("a stranger's new buff is thanked once; what I already had and my group's are not", function()
    db.autoThank = true
    buffs = { Buff("Fortitude", "nameplate1") }; Aura()          -- the first look: nothing is new
    assert(#emotes == 0)
    buffs = { Buff("Fortitude", "nameplate1"), Buff("Intellect", "party1") }; Aura()
    assert(#emotes == 0)
    buffs[#buffs + 1] = Buff("Mark of the Wild", "nameplate1"); Aura()
    assert(#emotes == 1 and emotes[1] == "THANK nameplate1", tostring(emotes[1]))
    buffs[#buffs + 1] = Buff("Thorns", "nameplate1", 3000, 600); Aura()
    assert(#emotes == 1, "the same person a moment later")
    now = now + 400
    buffs[1] = Buff("Fortitude", "nameplate1", 4000); Aura()          -- cast again
    assert(#emotes == 2)
end)
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)