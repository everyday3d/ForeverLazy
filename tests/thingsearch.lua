-- Searching creatures, objects and items in the real data, and using the window (no game needed): lua tests/thingsearch.lua
unpack = unpack or table.unpack
local function Frame()
    local f = { scripts = {}, shown = true }
    f.CreateFontString = function() return Frame() end
    f.CreateTexture = function() return Frame() end
    f.SetScript = function(self, w, fn) self.scripts[w] = fn end
    f.SetText = function(self, t) self.text = t; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
    f.GetText = function(self) return self.text end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self) self.shown = false end
    f.SetEnabled = function(self, v) self.enabled = v end
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
    return f
end
local made = {}
CreateFrame = function() local f = Frame(); made[#made + 1] = f; return f end
UIParent, GameTooltip, UISpecialFrames = Frame(), Frame(), {}
IsShiftKeyDown = function() return false end
local db = { waypoints = {} }
local addon = { GetDB = function() return db end, Print = function() end, QuestIndex = function() return {}, true, 1 end }
function addon:AddWaypointZone(map, x, y, name) table.insert(db.waypoints, 1, { map = map, name = name }) end
local ns = { L = function(s) return s end, addon = addon, api = {} }
for _, f in ipairs({ "Data.lua", "data/Quests.lua", "data/Npcs.lua", "data/Objects.lua", "data/Items.lua" }) do assert(loadfile("ForeverLazy/" .. f))("ForeverLazy", ns) end
local function Spots(kind)
    return function(list, ids)
        for _, id in ipairs(ids) do
            for area, coords in pairs(ns.data.Field(kind, id, "spawns") or {}) do
                for _, c in ipairs(coords) do
                    if c[1] >= 0 then list[#list + 1] = { uiMapId = area, zx = c[1] / 100, zy = c[2] / 100, x = c[1], y = c[2], instance = area == 12 and 0 or 1 } end
                end
            end
        end
    end
end
ns.api.AddNpcs, ns.api.AddObjects = Spots("npcs"), Spots("objects")
ns.api.GetQuestie = function() return { IsFriendlyToPlayer = function(f) return f ~= "H" end } end
assert(loadfile("ForeverLazy/QuestSearch.lua"))("ForeverLazy", ns)
local S = addon.ThingSearch

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

test("a creature is found by name, the whole name first, and has places", function()
    local r = S.Find("npcs", "kobold vermin")
    assert(r[1] and r[1].name == "Kobold Vermin", r[1] and r[1].name)
    local places = S.Places(r[1])
    assert(#places > 5, "places: " .. #places)
    assert(S.Best(places, 48, 35, 0).spot.instance == 0)
end)
test("creatures with one name are one row", function()
    local seen = {}
    for _, e in ipairs(S.Find("npcs", "guard")) do assert(not seen[e.name], "twice: " .. e.name); seen[e.name] = true end
end)
test("objects are found", function()
    local r = S.Find("objects", "copper vein")
    assert(r[1] and r[1].name == "Copper Vein" and #S.Places(r[1]) > 20)
end)
test("an item says how to get it, and the arrow's words say from whom", function()
    local r = S.Find("items", "red burlap bandana")
    assert(r[1], "not found")
    local ways = S.Ways(r[1])
    assert(ways[1] and ways[1].how == "Drops from", ways[1] and ways[1].how)
    local places = S.Places(r[1])
    assert(places[1].what:find("drops from", 1, true), places[1].what)
    local lines = S.Details(r[1])
    assert(lines[1]:find("^Drops from: "), lines[1])
end)
test("one letter finds nothing, and a long list is cut off", function()
    assert(#S.Find("items", "a") == 0)
    assert(#S.Find("items", "of") <= 400)
end)
test("the window: pick a kind, type, click a row, and the arrow has a waypoint", function()
    addon.QuestSearchOpen("kobold vermin", "npcs")
    local row
    for _, f in ipairs(made) do if f.entry and f.entry.thing and not row then row = f end end
    assert(row and row.entry.name == "Kobold Vermin", row and row.entry.name or "no row")
    row.scripts.OnEnter(row)
    row.scripts.OnClick(row)
    assert(db.waypoints[1] and db.waypoints[1].name == "Kobold Vermin", db.waypoints[1] and db.waypoints[1].name)
end)
test("/lazy find item <text> opens on items", function()
    addon:HandleExtraCommand("find", "item bandana")
    local ok
    for _, f in ipairs(made) do if f.entry and f.entry.kind == "items" and f.shown then ok = true end end
    assert(ok, "no item rows")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
