-- Quest map spots (no game needed): lua tests/questmap.lua
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
local addon = { GetDB = function() return {} end, Print = function() end }
local fields = {
    [1] = { npcDrops = {}, objectDrops = { 500 } },                     -- from the ground and from many mobs
}
for i = 1, 60 do fields[1].npcDrops[i] = 1000 + i end
local function Fill(list, n, map) for i = 1, n do list[#list + 1] = { uiMapId = map, zx = i / 1000, zy = 0.5 } end end
local ns = {
    L = function(s) return s end, addon = addon, dataset = {},
    data = { Field = function(_, id, field) return fields[id] and fields[id][field] end },
    api = {
        AddNpcs = function(list, ids) for _ in ipairs(ids) do Fill(list, 10, 1) end end,
        AddObjects = function(list, ids) if ids[1] == 500 then Fill(list, 200, 1); Fill(list, 20, 2) end end,
    },
}
assert(loadfile("ForeverLazy/QuestMap.lua"))("ForeverLazy", ns)
local S = addon.QuestMapSpots

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function count(list, map, object)
    local n = 0
    for _, s in ipairs(list) do if s.uiMapId == map and (s.object == true) == object then n = n + 1 end end
    return n
end

test("an item from mobs and from the ground keeps both", function()
    local l = S.Pick(S.Gather({ store = "items", ids = { 1 } }))
    assert(count(l, 1, true) == 150, "objects in zone 1: " .. count(l, 1, true))
    assert(count(l, 1, false) == 400, "mobs in zone 1: " .. count(l, 1, false))
end)
test("a full zone does not push out another zone's spots", function()
    local l = S.Pick(S.Gather({ store = "items", ids = { 1 } }))
    assert(count(l, 2, true) == 20)
end)
test("an object objective is marked as on the ground", function()
    local l = S.Gather({ store = "objects", ids = { 500 } })
    assert(#l == 220 and l[1].object)
end)
test("a kill objective is not", function()
    local l = S.Gather({ store = "npcs", ids = { 7 } })
    assert(#l == 10 and not l[1].object)
end)

test("a far quest is not hidden by many nearer spots", function()
    local l = {}
    for _ = 1, 700 do l[#l + 1] = { c = { kind = "object", title = "Near", uiMapId = 1 } } end
    local far = { c = { kind = "kill", title = "Far", uiMapId = 1 } }
    l[#l + 1] = far
    local out = addon.QuestMapBudget(l, 600, { [1] = true })
    assert(#out == 600 and out[600] == far)
end)
test("the zone on the map is served before other zones", function()
    local l = {}
    for _ = 1, 10 do l[#l + 1] = { c = { kind = "kill", title = "Other zone", uiMapId = 2 } } end
    for _ = 1, 10 do l[#l + 1] = { c = { kind = "kill", title = "Viewed", uiMapId = 1 } } end
    local out = addon.QuestMapBudget(l, 10, { [1] = true })
    assert(#out == 10)
    for _, e in ipairs(out) do assert(e.c.uiMapId == 1) end
end)
local Sh = addon.QuestMapShapes
local function At(x, y) return { uiMapId = 1, zx = x, zy = y } end
local function Inside(c, x, y)                      -- is the point inside the outline
    local inside = false
    for i = 1, #c do
        local a, b = c[i], c[i % #c + 1]
        if (a[2] > y) ~= (b[2] > y) and x < a[1] + (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) then inside = not inside end
    end
    return inside
end
test("mobs spread over a patch are one big area, with all of them inside its outline", function()
    local pts = {}
    for i = 0, 5 do for j = 0, 5 do pts[#pts + 1] = At(0.30 + i * 0.04, 0.30 + j * 0.05) end end
    local g = Sh.Groups(pts)
    assert(#g == 1 and #g[1] == 36, "areas: " .. #g)
    local c = Sh.Outline(g[1])
    for _, p in ipairs(pts) do assert(Inside(c, p.zx, p.zy), "outside: " .. p.zx .. "," .. p.zy) end
    assert(#c >= 12 and #c <= 90, "corners: " .. #c)
end)
test("a bent patch gets a bent area: the empty ground inside the bend is left out, and the shading fits the outline", function()
    local pts = {}
    for i = 0, 8 do                                   -- a U: down the left, along the bottom, up the right
        pts[#pts + 1] = At(0.30, 0.30 + i * 0.03)
        pts[#pts + 1] = At(0.46, 0.30 + i * 0.03)
        pts[#pts + 1] = At(0.30 + i * 0.02, 0.54)
    end
    local g = Sh.Groups(pts)
    assert(#g == 1, "areas: " .. #g)
    local c = Sh.Outline(g[1])
    for _, p in ipairs(pts) do assert(Inside(c, p.zx, p.zy), "outside: " .. p.zx .. "," .. p.zy) end
    assert(not Inside(c, 0.38, 0.36), "the middle of the bend is shaded")
    local flat, whole, filled = {}, 0, 0
    for i, p in ipairs(c) do flat[i] = { p[1] * 1.5, p[2] } end
    for i = 1, #flat do local a, b = flat[i], flat[i % #flat + 1]; whole = whole + a[1] * b[2] - b[1] * a[2] end
    for _, t in ipairs(Sh.Triangulate(flat)) do
        local a, b, d = flat[t[1]], flat[t[2]], flat[t[3]]
        local one = (b[1] - a[1]) * (d[2] - a[2]) - (b[2] - a[2]) * (d[1] - a[1])
        assert(one > -1e-12, "a triangle goes the wrong way round")
        filled = filled + one
    end
    assert(whole > 0 and math.abs(filled - whole) < whole * 0.001, "filled " .. filled .. " of " .. whole)
end)
test("two places far apart get an outline each, and a lone stray gets none", function()
    local pts = {}
    for i = 1, 10 do pts[#pts + 1] = At(0.1 + i * 0.005, 0.1); pts[#pts + 1] = At(0.7 + i * 0.005, 0.7) end
    pts[#pts + 1] = At(0.9, 0.1)
    assert(#Sh.Groups(pts) == 2, "areas: " .. #Sh.Groups(pts))
end)
test("one or two mobs still get a ring, which stays on the map", function()
    local c = Sh.Outline({ At(0.001, 0.999) })
    assert(#c >= 6)
    for _, p in ipairs(c) do assert(p[1] > 0 and p[1] < 1 and p[2] > 0 and p[2] < 1) end
    assert(#Sh.Outline({ At(0.5, 0.5), At(0.52, 0.5) }) >= 6)
end)
test("a click goes to a real mob spot near the middle", function()
    local m = Sh.Middle({ At(0.1, 0.5), At(0.5, 0.5), At(0.9, 0.5) })
    assert(m.zx == 0.5)
end)

test("on the minimap a shape is cut to the round edge, and shading fills it when I stand inside", function()
    local big = { { -500, -500 }, { 500, -500 }, { 500, 500 }, { -500, 500 } }
    local c = Sh.ClipShape(big, 70)
    assert(c and #c >= 20, "not round")
    for _, p in ipairs(c) do assert(math.sqrt(p[1] ^ 2 + p[2] ^ 2) <= 70.01) end
    assert(Sh.ClipShape({ { 200, 200 }, { 300, 200 }, { 300, 300 } }, 70) == nil, "far away still drawn")
    local small = Sh.ClipShape({ { 0, 0 }, { 10, 0 }, { 0, 10 } }, 70)
    assert(#small == 3)
end)

test("each quest gets its own colour, and keeps it as other quests come and go", function()
    local titles = {}
    for i = 1, 12 do titles[i] = "Quest " .. i end
    local a = Sh.GiveColours(titles)
    local seen = {}
    for _, title in ipairs(titles) do assert(a[title] and not seen[a[title]], "two quests share a colour"); seen[a[title]] = true end
    local b = Sh.GiveColours({ "Quest 3", "Quest 7", "Quest 3", "A New One" })
    assert(b["Quest 3"] == a["Quest 3"] and b["Quest 7"] == a["Quest 7"], "a colour changed")
    assert(b["A New One"] ~= b["Quest 3"] and b["A New One"] ~= b["Quest 7"])
    local many = {}
    for i = 1, 20 do many[i] = "Many " .. i end
    local c = Sh.GiveColours(many)
    for _, title in ipairs(many) do assert(c[title], "no colour for " .. title) end
end)

test("hovering inside lists every quest whose area is under the mouse, once each", function()
    local square = { { 0, 0 }, { 10, 0 }, { 10, 10 }, { 0, 10 } }
    local over = { { 5, 5 }, { 15, 5 }, { 15, 15 }, { 5, 15 } }
    local one, two = { "One", "Kill Boar: 1/5" }, { "Two" }
    local list = { { info = one, poly = square }, { info = one, poly = square }, { info = two, poly = over }, { info = { "Off" } } }
    local found = Sh.QuestsAt(list, 7, 7)
    assert(#found == 2 and found[1].info == one and found[2].info == two, "found " .. #found)
    assert(#Sh.QuestsAt(list, 2, 2) == 1)
    assert(#Sh.QuestsAt(list, 20, 20) == 0)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
