-- BoxerUI dock timer (no game needed): lua tests/boxerui_transport.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local texts = {}
local function Frame(name)
    local f = { name = name, shown = false, lines = nil }
    return setmetatable(f, { __index = function(t, k) return function(self, ...)
        if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
        if k == "Show" then self.shown = true end
        if k == "Hide" then self.shown = false end
        if k == "IsShown" then return self.shown end
        if k == "SetText" then self.text = (...); texts[#texts + 1] = (...) end
        if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
        return self end end })
end
local created = {}
CreateFrame = function(kind, name) local f = Frame(name); created[#created + 1] = f; return f end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_AddOns = { IsAddOnLoaded = function() return false end }
UnitFactionGroup = function() return "Alliance" end
local mapID, px, py = 1453, 0.218, 0.568   -- Stormwind harbour, at the dock
C_Map = { GetBestMapForUnit = function() return mapID end, GetPlayerMapPosition = function() return { x = px, y = py } end }
local server = 1700000000
GetServerTime = function() return server end

local ns = {}
for _, f in ipairs({ "Core", "TransportData", "Transport" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
local B = ns.B
local function Win() for _, f in ipairs(created) do if rawget(f, "name") == "BoxerUIDockTimer" then return f end end end

test("the clock text is minutes and seconds", function()
    assert(B.TransportClock(65) == "1:05" and B.TransportClock(0) == "0:00")
end)

test("a vessel is either at the dock or away, and the time is inside its loop", function()
    for s = 0, 400, 13 do
        local state, secs, q = B.TransportTime(1453, "Auberdine, Darkshore", server + s)
        assert(state == "dock" or state == "away")
        assert(secs >= 0 and secs <= 246.64 and q == 4, tostring(secs))
    end
end)

test("the countdown goes down one second per second until the vessel changes state", function()
    local s1, t1 = B.TransportTime(1453, "Auberdine, Darkshore", server)
    local s2, t2 = B.TransportTime(1453, "Auberdine, Darkshore", server + 1)
    if s1 == s2 then assert(math.abs((t1 - t2) - 1) < 1e-6) end
end)

test("a landmark it does not know gives nothing", function()
    assert(B.TransportTime(1, "Nowhere") == nil)
end)

test("every dock has times for each of its destinations", function()
    for _, d in ipairs(B.DOCKS) do
        for i = 5, #d do assert(B.TransportTime(d[1], d[i]), d[1] .. ":" .. d[i]) end
    end
end)

test("off to start with: no window", function()
    assert(not B.TransportOn() and not Win())
end)

test("on at the dock: the window appears and lists the route", function()
    B.SetTransport(true)
    local w = Win()
    assert(w and w.shown)
    local found
    for _, t in ipairs(texts) do if type(t) == "string" and t:find("Auberdine") then found = t end end
    assert(found and found:find("To Auberdine"), tostring(found))
end)

test("walking away hides it, and it comes back at a dock", function()
    px, py = 0.6, 0.2
    B.DockCheck()
    assert(not Win().shown)
    px, py = 0.218, 0.568
    B.DockCheck()
    assert(Win().shown)
end)

test("an Alliance player is not shown a Horde-only zeppelin tower", function()
    mapID, px, py = 1434, 0.314, 0.299
    B.DockCheck()
    assert(not Win().shown)
end)

test("off again: it goes", function()
    mapID, px, py = 1453, 0.218, 0.568
    B.DockCheck(); assert(Win().shown)
    B.SetTransport(false)
    assert(not Win().shown)
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
