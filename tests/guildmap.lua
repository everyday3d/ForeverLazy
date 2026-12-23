-- guild members on the map (no game needed): lua tests/guildmap.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local db, sent, pinned = {}, {}, 0
local pins = {
    RemoveAllWorldMapIcons = function() pinned = 0 end, RemoveAllMinimapIcons = function() end,
    AddWorldMapIconWorld = function() pinned = pinned + 1 end, AddMinimapIconWorld = function() end,
}
local hbd = { GetWorldCoordinatesFromZone = function(_, x, y) return x * 100, y * 100, 1 end }
LibStub = function(name) return name == "HereBeDragons-2.0" and hbd or pins end
local function Frame()
    return setmetatable({}, { __index = function() return function() return Frame() end end })
end
UIParent = Frame()
C_ChatInfo = { SendAddonMessage = function(prefix, msg, channel) sent[#sent + 1] = { prefix, msg, channel } end,
               RegisterAddonMessagePrefix = function() end }
C_Map = { GetBestMapForUnit = function() return 1429 end,
          GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.25 end } end }
IsInGuild = function() return true end
UnitClass = function() return "Druid", "DRUID" end
UnitName = function() return "Me" end
GetTime = function() return 100 end

local ns = { addon = { GetDB = function() return db end } }
assert(loadfile("ForeverLazy/GuildMap.lua"))("TrueNorth", ns)
local G = ns.addon.GuildMap
CreateFrame = Frame          -- (only the pins need it: the events are not wired in the test)

test("off to start with: nothing is sent and nothing heard is kept", function()
    G.Refresh(); G.Tell(100)
    G.Heard("P:1429:0.1000:0.2000:MAGE", "Pal-Realm", 100)
    assert(#sent == 0 and next(G.Members()) == nil)
end)

test("on: I ask who is there and send where I am, to the guild only", function()
    db.guildMap = true
    G.Refresh()
    assert(sent[1][2] == "?" and sent[2][2] == "P:1429:0.5000:0.2500:DRUID", sent[2] and sent[2][2])
    assert(sent[2][3] == "GUILD")
    assert(sent[3][1] == "OpenMapLoc" and sent[3][2] == "L1\t1429\t0.5000\t0.2500\tDRUID\t0" and sent[3][3] == "GUILD", sent[3] and sent[3][2])
end)

test("standing still is not repeated until the heartbeat", function()
    local n = #sent
    G.Tell(110); assert(#sent == n)
    G.Tell(150); assert(#sent == n + 2)
end)

test("a guild member appears on the map; my own echo and junk do not", function()
    G.Heard("P:1429:0.1000:0.2000:MAGE", "Pal-Realm", 100)
    G.Heard("P:1429:0.1000:0.2000:MAGE", "Me-Realm", 100)
    G.Heard("P:1429:5:0.2000:MAGE", "Bad-Realm", 100)
    G.Heard("hello", "Bad-Realm", 100)
    assert(G.Members().Pal and not G.Members().Me and not G.Members().Bad)
    assert(pinned == 1)
end)

test("my own message coming back under another name is known as mine", function()
    G.Heard("P:1429:0.5000:0.2500:DRUID", "Me Surname-Realm", 100)
    assert(not G.Members()["Me Surname"])
    G.HeardOpenMap("L1\t1429\t0.6000\t0.4000\tDRUID\t20", "Me Surname-Realm", 100)
    assert(not G.Members()["Me Surname"])
end)

test("they go when they switch off, or fall silent", function()
    G.Heard("X", "Pal-Realm", 101); assert(not G.Members().Pal and pinned == 0)
    G.Heard("P:1429:0.1000:0.2000:MAGE", "Pal-Realm", 100)
    assert(not G.Prune(150)); assert(G.Prune(200) and not G.Members().Pal)
end)

test("OpenMap guild members show too, without beating our own", function()
    G.HeardOpenMap("L1\t1429\t0.3000\t0.4000\tROGUE\t20", "Omar-Realm", 100)
    assert(G.Members().Omar.om and G.Members().Omar.class == "ROGUE" and pinned >= 1)
    assert(not G.Prune(160)); G.Prune(300); assert(not G.Members().Omar)
    G.Heard("P:1429:0.1000:0.2000:MAGE", "Pal-Realm", 100)
    G.HeardOpenMap("L0", "Pal-Realm", 101); assert(G.Members().Pal and not G.Members().Pal.om)
    G.HeardOpenMap("H1\t1\tx", "Junk-Realm", 101); assert(not G.Members().Junk)
end)

test("switching off says so and clears the dots", function()
    G.Heard("P:1429:0.1000:0.2000:MAGE", "Pal-Realm", 100)
    db.guildMap = false
    G.Refresh()
    assert(sent[#sent - 1][2] == "X" and sent[#sent][2] == "L0" and next(G.Members()) == nil and pinned == 0)
    assert(_G.ForeverGuildMapOwner == nil)
end)

test("only one of the addons does it", function()
    _G.ForeverGuildMapOwner = "BoxerUI"
    db.guildMap = true
    local n = #sent
    G.Refresh(); G.Tell(500, true)
    assert(#sent == n)
end)

test("it switches itself off when it keeps erroring", function()
    _G.ForeverGuildMapOwner = nil
    db.guildMap = true
    G.Refresh()
    local real = hbd.GetWorldCoordinatesFromZone
    hbd.GetWorldCoordinatesFromZone = function() error("boom") end
    G.Heard("P:1429:0.1000:0.2000:MAGE", "Pal-Realm", 100); assert(db.guildMap == true)
    G.Draw(); G.Draw()
    assert(db.guildMap == false and next(G.Members()) == nil and G.lastError:find("boom"))
    assert(sent[#sent][2] == "L0" and _G.ForeverGuildMapOwner == nil)
    hbd.GetWorldCoordinatesFromZone = real
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
