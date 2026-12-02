-- Guard directions on the compass, and the quest pictures on party announcements (no game needed): lua tests/guardicons.lua
local now = 100
GetTime = function() return now end
local filters = {}
ChatFrame_AddMessageEventFilter = function(event, fn) filters[event] = fn end
local function Frame() return setmetatable({}, { __index = function() return function() end end }) end
CreateFrame = Frame
local db = {}
local addon = { GetDB = function() return db end, Print = function() end }
local ns = { L = function(s) return s end, addon = addon, data = {} }
assert(loadfile("ForeverLazy/CompassExtras.lua"))("ForeverLazy", ns)
assert(loadfile("ForeverLazy/QuestSounds.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local function Icon(asked, name) return (addon.CompassServiceIcon(asked, name) or "none"):match("[^\\]+$") end

test("what I asked the guard for decides the picture", function()
    local cases = { { "Tailoring", "Trade_Tailoring" }, { "Blacksmithing", "Trade_BlackSmithing" }, { "The bank", "Banker" },
        { "The inn", "Innkeeper" }, { "Auction House", "Auctioneer" }, { "Gryphon Master", "FlightMaster" }, { "Mage", "Class" },
        { "Warlock", "Class" }, { "Weapons Trainer", "INV_Sword_04" }, { "Stable Master", "StableMaster" }, { "First Aid", "Spell_Holy_SealOfSacrifice" },
        { "Profession Trainer", "Profession" } }
    for _, c in ipairs(cases) do assert(Icon(c[1]) == c[2], c[1] .. " gave " .. Icon(c[1])) end
end)
test("with nothing picked, the flag's name decides; an unknown place gets none", function()
    assert(Icon(nil, "Stormwind Bank") == "Banker")
    assert(Icon(nil, "Duncan's Tailoring") == "Trade_Tailoring")
    assert(Icon(nil, "The Beginning") == "none", "'inn' inside a word")
end)
test("the line I picked in the guard's window is remembered for a moment", function()
    addon.CompassNoteChoices({ { gossipOptionID = 7, name = "Tailoring", orderIndex = 0 } })
    addon.CompassNoteChoice("id7")
    assert(addon.CompassAskedFor() == "Tailoring")
    now = now + 600
    assert(addon.CompassAskedFor() == nil)
end)
test("party announcements show a quest picture in place of the tag; other chat is left alone", function()
    local f = assert(filters.CHAT_MSG_PARTY)
    local function Shown(msg) local _, out = f(nil, "CHAT_MSG_PARTY", msg, "Bob"); return out end
    assert(Shown("[Forever Lazy] Completed quest Kobolds") == "|TInterface\\GossipFrame\\ActiveQuestIcon:0|t Completed quest Kobolds")
    assert(Shown("[Forever Lazy] Accepted quest Kobolds"):find("AvailableQuestIcon", 1, true))
    assert(Shown("[Forever Lazy] Abandoned quest Kobolds"):find("Pass-Up", 1, true))
    assert(Shown("[Forever Lazy] Kobolds: Kobolds slain: 10/10"):find("IncompleteQuestIcon", 1, true))
    assert(Shown("hello") == nil)
end)
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
