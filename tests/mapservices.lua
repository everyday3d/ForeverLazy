-- Service markers on the map (no game needed): lua tests/mapservices.lua
unpack = unpack or table.unpack
local drawn = { world = {}, mini = {} }
local function Frame()
    local f = { scripts = {} }
    f.CreateTexture = function() return Frame() end
    f.SetScript = function(self, w, fn) self.scripts[w] = fn end
    f.SetTexture = function(self, t) self.texture = t end
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
    return f
end
local made = {}
CreateFrame = function() local f = Frame(); made[#made + 1] = f; return f end
UIParent = Frame()
local PINS = {
    RemoveAllWorldMapIcons = function() drawn.world = {} end, RemoveAllMinimapIcons = function() drawn.mini = {} end,
    AddWorldMapIconMap = function(_, _, f) drawn.world[#drawn.world + 1] = f end,
    AddMinimapIconMap = function(_, _, f) drawn.mini[#drawn.mini + 1] = f end,
}
LibStub = function() return PINS end
local db = { waypoints = {} }
local addon = { GetDB = function() return db end }
function addon:AddWaypointZone(map, x, y, name) table.insert(db.waypoints, 1, { map = map, name = name }) end
local npcs = {
    [1] = { name = "Innkeeper Farley", friendly = "A", at = { 1429, 0.40, 0.60, 0, 0 } },
    [2] = { name = "Innkeeper Boorand", friendly = "H", at = { 1429, 0.50, 0.60, 100, 0 } },
    [3] = { name = "Innkeeper Beside", friendly = "AH", at = { 1429, 0.4001, 0.6001, 1, 1 } },
    [4] = { name = "Innkeeper Elsewhere", friendly = "AH", at = { 1436, 0.5, 0.5, 5000, 5000 } },
}
local asked = 0
local QDB = {
    QueryNPCSingle = function(id, field) if field == "name" then return npcs[id].name elseif field == "friendlyToFaction" then return npcs[id].friendly end end,
    IsFriendlyToPlayer = function(f) return f ~= "H" end,
}
local api = {
    hbd = { GetPlayerZone = function() return 1429 end, GetPlayerWorldPosition = function() return 0, 0, 0 end },
    ServiceIds = function(key) asked = asked + 1; if key == "inn" then return { 1, 2, 3, 4 }, false, QDB end end,
    AddNpcs = function(list, ids) local a = npcs[ids[1]].at; list[#list + 1] = { uiMapId = a[1], zx = a[2], zy = a[3], x = a[4], y = a[5], instance = 0 } end,
}
local ns = { L = function(s) return s end, addon = addon, api = api }
assert(loadfile("ForeverLazy/Townsfolk.lua"))("ForeverLazy", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

test("every kind is off until ticked: nothing is looked up or drawn", function()
    addon.MapServicesRefresh()
    assert(#drawn.world == 0 and #drawn.mini == 0 and asked == 0)
    for _, k in ipairs(addon.MapServiceKinds) do assert(addon.MapServiceOn(k.key) == false, k.key) end
end)
test("a ticked kind marks the friendly ones in my zone; two side by side share a marker", function()
    addon.MapServiceSet("inn", true)
    assert(#drawn.world == 1, "world markers: " .. #drawn.world)
    local m = drawn.world[1].marker
    assert(#m.lines == 2 and m.lines[1] == "Innkeeper Farley", table.concat(m.lines, "; "))
    assert(#drawn.mini == 1, "minimap markers: " .. #drawn.mini)
    assert(drawn.world[1].tex.texture:find("Innkeeper", 1, true))
end)
test("a click points the arrow there, and the next click replaces it", function()
    local f = drawn.world[1]
    f.scripts.OnMouseUp(f, "LeftButton"); f.scripts.OnMouseUp(f, "LeftButton")
    assert(#db.waypoints == 1 and db.waypoints[1].service and db.waypoints[1].name == "Innkeepers: Innkeeper Farley", db.waypoints[1] and db.waypoints[1].name)
end)
test("unticking takes them all away", function()
    addon.MapServiceSet("inn", false)
    assert(#drawn.world == 0 and #drawn.mini == 0 and db.mapServices.inn == nil)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
