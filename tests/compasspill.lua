-- The soft pill look of the compass bar (no game needed): lua tests/compasspill.lua
unpack = unpack or table.unpack
local function Frame()
    local f = { shown = true, scripts = {}, children = {} }
    f.Show = function(s) s.shown = true end
    f.Hide = function(s) s.shown = false end
    f.SetShown = function(s, v) s.shown = v and true or false end
    f.IsShown = function(s) return s.shown end
    f.SetText = function(s, t) s.text = t end
    f.SetTexture = function(s, t) s.texture = t; s.colourTexture = nil end
    f.SetColorTexture = function(s, r, g, b, a) s.colourTexture = { r, g, b, a }; s.texture = nil end
    f.SetVertexColor = function(s, r, g, b, a) s.vertex = { r, g, b, a } end
    f.SetAlpha = function(s, a) s.alpha = a end
    f.SetScale = function(s, a) s.scale = a end
    f.SetSize = function(s, w, h) s.w, s.h = w, h end
    f.SetHeight = function(s, h) s.h = h end
    f.GetWidth = function() return 360 end
    f.SetPoint = function(s, point, _, _, x) s.point, s.x = point, x end
    f.ClearAllPoints = function(s) s.cleared = true end
    f.SetScript = function(s, w, fn) s.scripts[w] = fn end
    f.GetScript = function(s, w) return s.scripts[w] end
    f.CreateFontString = function() local x = Frame(); x.SetFont = function(s, font, size, flags) s.font = { font, size, flags } end; x.GetFont = function() return "Fonts\\small.ttf", 11, "" end; return x end
    f.CreateTexture = function() return Frame() end
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
    return f
end
CreateFrame = function() return Frame() end
UIParent = Frame()
SetRaidTargetIconTexture = function(icon, n) icon.raid = n end
GameTooltip = Frame()
local db = { units = "yd", compassDirections = true }
local hbd = { GetWorldVector = function(_, _, px, py, x, y) return -math.atan(x - px, y - py) % (2 * math.pi), 1 end }
local addon = { GetDB = function() return db end }
local ns = { L = function(s) return s end, addon = addon, api = { hbd = hbd } }
assert(loadfile("ForeverLazy/CompassExtras.lua"))("ForeverLazy", ns)
assert(loadfile("ForeverLazy/CompassBar.lua"))("ForeverLazy", ns)
local bar = addon.CompassMake("Test")

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "differs") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end

-- three things ahead: dead centre, a long way to the left, and one near the right edge
local function Sources()
    return {
        { 1, 0, 100, { 1, 0.8, 0 }, nil, nil, { who = "My quest", name = "Hunt", kind = "kill" } },
        { 1, -300, 100, { 0.9, 0.3, 0.3 }, nil, nil, { who = "Your friend's quest", name = "Friend" } },
        { 1, 100, 100, { 0.96, 0.55, 0.73 }, "T", nil, { who = "In my group", name = "Tank" } },
        { 1, 10, 100, { 0.4, 0.8, 1 }, nil, 1, { who = "My pin", name = "Pin" } },
        { 1, 5, 100, { 0.7, 0.5, 1 }, nil, nil, { who = "Next stop", name = "Stop" } },
    }
end
local function Draw() addon.CompassPlace(bar, Sources(), 1, 0, 0, 0) end

test("off (the default), the bar is as it was: a flat strip, blocks, no fading", function()
    Draw()
    eq(bar.pillOn, false); eq(bar.h, 18)
    assert(bar.bg.shown and bar.tick.shown, "the plain strip is shown")
    for _, p in ipairs(bar.pillParts) do assert(not p.shown, "a piece of the pill shows") end
    for i = 1, 5 do eq(bar.markers[i].alpha, 1); eq(bar.markers[i].scale, 1) end
    assert(bar.markers[2].tex.colourTexture, "a block, not a dot")
end)
test("ticked: a rounded pill, taller, with its pointer", function()
    db.compassPill = true
    Draw()
    eq(bar.pillOn, true); eq(bar.h, 24)
    assert(not bar.bg.shown and not bar.tick.shown)
    for _, p in ipairs(bar.pillParts) do assert(p.shown, "a piece of the pill is missing") end
    assert(#bar.pillParts >= 8, "outline, fill, line and dot")
end)
test("markers fade and shrink towards the edges, and the one dead ahead is untouched", function()
    local ahead, edge = bar.markers[1], bar.markers[2]
    eq(ahead.alpha, 1); eq(ahead.scale, 1)
    assert(edge.alpha < 0.7 and edge.scale < 0.9 and edge.alpha > 0.4 and edge.scale > 0.7, edge.alpha .. " " .. edge.scale)
    local a1, s1 = addon.CompassEdge(0); eq(a1, 1); eq(s1, 1)
    local a2 = addon.CompassEdge(1); assert(a2 > 0.4 and a2 < 0.5)
end)
test("a shrunk marker still sits where it belongs on the bar", function()
    local m = bar.markers[2]
    assert(math.abs(m.x * m.scale) > 0 and m.x < 0, "left of the middle")
end)
test("each kind of marker has its own picture", function()
    addon.CompassDraw(bar, (function()
        local d = {}
        for i, s in ipairs(Sources()) do d[i] = { marker = bar.markers[i], source = s, offset = 0 } end
        return d
    end)(), 0, 0, 0)
    local hunt, friend, tank, pin, stop = bar.markers[1], bar.markers[2], bar.markers[3], bar.markers[4], bar.markers[5]
    assert(hunt.icon.texture:find("RaidTargetingIcon_8", 1, true), "a quest to kill: a skull")
    eq(friend.tex.texture, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "someone else's quest: a round dot")
    eq(tank.tex.texture, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "a person: a dot in their colour")
    eq(tank.letter.text, "T")
    eq(pin.icon.raid, 1, "a pin: the star")
    eq(stop.icon.raid, 3, "the next stop: a diamond")
end)
test("the letters are bigger and bolder, fade at the edges, and go back when switched off", function()
    addon.CompassDraw(bar, {}, 0, 0, 0)
    local n = bar.letters[1]
    eq(n.font[2], 15); eq(n.font[3], "OUTLINE")
    db.compassPill = nil
    Draw(); addon.CompassDraw(bar, {}, 0, 0, 0)
    eq(n.font[2], 11, "the small letters are back")
    eq(bar.pillOn, false); eq(bar.h, 18)
    assert(bar.bg.shown)
end)
test("the distance sits lower under a pill marker", function()
    db.compassPill, db.compassDistance = true, true
    Draw()
    local d = {}
    for i, s in ipairs(Sources()) do d[i] = { marker = bar.markers[i], source = s, offset = 0 } end
    addon.CompassDraw(bar, d, 0, 0, 0)
    assert(bar.markers[1].dist.cleared and bar.markers[1].dist.x == 0)
end)
test("the same marker used again after a dot shows a block again when the pill is off", function()
    db.compassPill = nil
    Draw()
    assert(bar.markers[2].tex.colourTexture, "a block again")
    eq(bar.markers[2].scale, 1)
end)

test("a skin puts its picture behind the markers, and the usual look comes back after", function()
    db.compassPill, db.compassSkin = false, "neon"
    Draw()
    eq(bar.look, "neon"); eq(bar.pillOn, true); eq(bar.h, 24)
    assert(bar.art.shown and bar.art.texture:find("skin_neon.tga", 1, true), tostring(bar.art.texture))
    for _, part in ipairs(bar.pillParts) do eq(part.shown, false, "pill part under a skin") end
    db.compassSkin = nil
    Draw()
    eq(bar.look, "plain"); eq(bar.pillOn, false); eq(bar.art.shown, false)
    db.compassSkin = "nonsense"
    Draw(); eq(bar.look, "plain")
    db.compassSkin = nil
end)

test("the banner follows my faction, the gryphons get their end caps, the ruler its numbers", function()
    UnitFactionGroup = function() return "Horde" end
    db.compassSkin = "banner"; Draw()
    assert(bar.art.texture:find("banner_h", 1, true))
    UnitFactionGroup = nil
    db.compassSkin = "gryphon"; Draw()
    eq(#bar.caps, 2); eq(bar.caps[1].shown, true)
    db.compassSkin = "ruler"; Draw()
    eq(bar.caps[1].shown, false); eq(#bar.degrees, 4); eq(bar.degrees[1].shown, true)
    db.compassSkin = "gold"; Draw()
    eq(bar.degrees[1].shown, false)
    db.compassSkin = nil
end)

test("my class skin is the picture for my class, and the gold one when the class is not known", function()
    db.compassSkin = "class"
    UnitClass = function() return "Druid", "DRUID" end
    bar.look = nil; Draw()
    assert(bar.art.texture:find("skin_class_druid.tga", 1, true), tostring(bar.art.texture))
    for _, class in ipairs({ "warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid" }) do
        local file = io.open("ForeverLazy/media/skins/skin_class_" .. class .. ".tga", "rb")
        assert(file, "no picture for " .. class); file:close()
    end
    UnitClass = function() return nil end
    bar.look = nil; Draw()
    assert(bar.art.texture:find("skin_gold.tga", 1, true))
    UnitClass, db.compassSkin = nil, nil
    Draw()
end)

test("closing in: only where I am heading glows, only when ticked, and the marker is put back after", function()
    eq(addon.CompassCloseness(60), nil); eq(addon.CompassCloseness(nil), nil); eq(addon.CompassCloseness(0), 1); eq(addon.CompassCloseness(30), 0.5)
    local function draw(y)
        local s = { { 1, 0, y, { 1, 1, 1 }, nil, nil, { who = "In my group", name = "A" } },
                    { 1, 0, y, { 1, 1, 1 }, nil, 1, { who = "My pin", name = "Pin" } } }
        addon.CompassDraw(bar, { { marker = bar.markers[1], source = s[1], offset = 0 }, { marker = bar.markers[2], source = s[2], offset = 0 } }, 0, 0, 0)
    end
    draw(10); assert(not bar.markers[2].glow, "off until ticked")
    db.compassGlow = true
    draw(100); assert(not bar.markers[2].glow, "too far off")
    draw(15)
    local m = bar.markers[2]
    assert(m.glow.shown and m.icon.w == 22 and not bar.markers[1].glow, "the pin glows, the person does not")
    draw(100); assert(not m.glow.shown and m.icon.w == 16)
    db.compassGlow = nil
end)
test("next skin goes round all of them and back to the usual", function()
    db.compassSkin = nil
    local seen = {}
    for _ = 1, #addon.CompassSkins do seen[#seen + 1] = addon.CompassNextSkin() end
    eq(#seen, 10); eq(seen[#seen], "Usual"); eq(db.compassSkin, nil)
end)
test("the picker shows every skin and a click sets it", function()
    local old, made = CreateFrame, {}
    local function F() local f = { scripts = {} }; f.SetScript = function(s, k, fn) s.scripts[k] = fn end
        f.CreateTexture = function() return F() end; f.CreateFontString = function() return F() end
        return setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end }) end
    CreateFrame = function() local f = F(); made[#made + 1] = f; return f end
    UnitClass, UnitFactionGroup = function() return "Druid", "DRUID" end, function() return "Alliance" end
    db.compassSkin = nil
    local picker = addon.CompassSkinPicker()
    eq(#picker.rows, #addon.CompassSkins)
    picker.rows[5].scripts.OnClick(picker.rows[5]); eq(db.compassSkin, addon.CompassSkins[5].key)
    picker.rows[1].scripts.OnClick(picker.rows[1]); eq(db.compassSkin, nil)
    CreateFrame = old
end)
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
