-- LazyMap (no game needed): lua tests/lazymap.lua
local function Thing(name)
    local t = { shown = true, scripts = {}, kids = {}, name = name, w = 198 }
    local methods = {
        CreateTexture = function() return Thing() end, CreateFontString = function() return Thing() end,
        SetScript = function(self, a, v) self.scripts[a] = v end,
        HookScript = function(self, a, v) self.scripts["hook" .. a] = v end,
        SetPoint = function(self, ...) self.point = { ... } end,
        SetText = function(self, v) self.text = v end,
        SetTexture = function(self, v) self.texture = v end,
        SetMaskTexture = function(self, v) self.mask = v end,
        SetVertexColor = function(self, r, g, b) self.color = { r, g, b } end,
        SetSize = function(self, w, h) self.w, self.h = w, h end,
        GetWidth = function(self) return self.w end,
        GetHeight = function() return 900 end,
        GetCenter = function(self) return self.cx or 1500, self.cy or 800 end,
        IsMouseOver = function(self) return self.over and true or false end,
        StartMoving = function() end, StopMovingOrSizing = function() end,
        EnableMouse = function() end,
        GetFrameLevel = function() return 2 end,
        GetName = function(self) return self.name end,
        GetChildren = function(self) return (table.unpack or unpack)(self.kids) end,
        SetParent = function(self, p) self.parent = p end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end, IsShown = function(self) return self.shown end,
    }
    return setmetatable(t, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) ~= "string" then return nil end
        for _, verb in ipairs({ "^Set%u", "^Clear", "^Register" }) do if k:find(verb) then return function() end end end
        return nil
    end })
end
local made, frames = {}, {}
CreateFrame = function(_, name)
    local f = Thing(name)
    frames[#frames + 1] = f
    if name then made[name] = f end
    return f
end
Minimap, MinimapBackdrop, MinimapCompassTexture = Thing("Minimap"), Thing(), Thing()
UIParent = Thing("UIParent")
UIParent.w = 1600
local library = Thing("LibDBIcon10_Quest")
LibStub = function(name)
    if name ~= "LibDBIcon-1.0" then return nil end
    return { GetButtonList = function() return { "Quest" } end, GetMinimapButton = function() return library end,
        RegisterCallback = function() end }
end
local blizzard = Thing("QueueStatusMinimapButton")
issecurevariable = function(name) return name == "QueueStatusMinimapButton" end
local button, pin = Thing("LibDBIcon10_Thing"), Thing("HereBeDragonsPin3")
Minimap.kids = { button, pin, blizzard }
hooksecurefunc = function() end
local loaded = {}
C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] end }
UnitXP = function() return 640 end
UnitXPMax = function() return 1000 end
GetXPExhaustion = function() return 200 end
UnitLevel = function() return 24 end
GetMinimapZoneText = function() return "Westfall" end
GetPlayerFacing = function() return 0 end
local now = 100
GetTime = function() return now end

local db, said = {}, {}
local addon = { GetDB = function() return db end, Print = function(m) said[#said + 1] = m end,
    CompassTarget = function() return { instance = 0, x = 1, y = 1, name = "|cff00ff00Hogger|r" } end }
local hbd = { GetPlayerWorldPosition = function() return 0, 0, 0 end, GetWorldVector = function() return math.pi / 2, 214 end }
local ns = { addon = addon, L = function(s) return s end, api = { hbd = hbd } }
assert(loadfile("ForeverLazy/LazyMap.lua"))("ForeverLazy", ns)
local events = frames[1]

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function near(a, b) return math.abs(a - b) < 0.001 end
local function Text(pattern)
    local found = {}
    local function look(f) if type(f) == "table" and type(f.text) == "string" and f.text:find(pattern) then found[#found + 1] = f end end
    for _, f in ipairs(frames) do look(rawget(f, "text")); look(f) end
    return found[1] and found[1].text
end

test("rim points and ring pieces go the right way round", function()
    local x, y = addon.MapRimPoint(0, 10)
    assert(near(x, 0) and near(y, 10), "north is up")
    x, y = addon.MapRimPoint(math.pi / 2, 10)
    assert(near(x, -10) and near(y, 0), "the angle grows towards the west")
    x, y = addon.MapRimPoint(math.pi / 4, 10, true)
    assert(near(x, -10) and near(y, 10), "the corner of a square")
    x = addon.MapRingPiece(1, 90, 100)
    assert(x > 0, "the ring starts at the top and goes clockwise")
    local sx, sy = addon.MapRingPiece(23, 90, 100, true)
    assert(near(sx, 100) and sy <= 100 and sy >= -100, "the right side of a square ring")
    local lit, blue = addon.MapRingFill(640, 1000, 200, 100)
    assert(lit == 64 and blue == 84 and addon.MapRingFill(0, 0, 0, 100) == nil)
    assert(addon.MapTimeToLevel(360, 100, 600) == "36m" and addon.MapTimeToLevel(1000, 100, 600) == "1h 40m")
    assert(addon.MapTimeToLevel(100, 0, 600) == nil)
end)

test("only addon buttons go in the box", function()
    assert(addon.MapIsAddonButton("LibDBIcon10_Questie") and addon.MapIsAddonButton("ForeverLazy_MinimapButton"))
    assert(not addon.MapIsAddonButton("HereBeDragonsPin3") and not addon.MapIsAddonButton("MinimapZoomIn") and not addon.MapIsAddonButton(nil))
    assert(not addon.MapIsAddonButton("GatherMateMinimapIcon") and not addon.MapIsAddonButton("Some_Minimap_12"))
end)

test("everything is off to start with", function()
    events.scripts.OnEvent(events, "PLAYER_LOGIN")
    assert(not addon.MapRunning() and MinimapBackdrop.shown and not Minimap.mask and not made.ForeverLazyMapArt)
end)

test("stays out of the way of SexyMap", function()
    loaded.SexyMap, db.mmRing = true, true
    addon.MapRefresh()
    assert(not addon.MapRunning() and said[#said]:find("SexyMap"))
    loaded.SexyMap, db.mmRing = nil, nil
end)

local tracking, mail = Thing(), Thing()
MinimapCluster = { Tracking = tracking, IndicatorFrame = { MailFrame = mail } }
test("a look keeps the game's tracking and mail on the rim", function()
    addon.MapSet("look", "capsule")
    assert(tracking.parent == Minimap and mail.parent == Minimap)
    assert(tracking.point[4] < 0 and tracking.point[5] > 0, "tracking at the upper left")
    assert(mail.point[4] > 0 and mail.point[5] > 0, "mail at the upper right")
end)

test("they drag round the rim and stay where dropped", function()
    assert(addon.MapRimAngle(0, 10) == 0 and addon.MapRimAngle(-10, 0) == 90 and addon.MapRimAngle(10, 0) == -90)
    local scripts = mail.scripts
    assert(scripts.hookOnDragStart and scripts.hookOnDragStop)
    Minimap.GetEffectiveScale = function() return 1 end
    Minimap.GetCenter = function() return 500, 500 end
    GetCursorPosition = function() return 500, 400 end        -- straight below
    scripts.hookOnDragStart()
    scripts.hookOnDragStop()
    assert(db.mmSpots.mail == 180 or db.mmSpots.mail == -180)
    assert(math.abs(mail.point[4]) < 0.01 and mail.point[5] < 0, "now at the bottom")
    mail:SetPoint("CENTER")
    db.mmSpots = nil
    Minimap.GetCenter = nil
end)

test("a look dresses the map, and tells others its shape", function()
    addon.MapSet("look", "royal")
    assert(addon.MapRunning() and made.ForeverLazyMapArt and not MinimapBackdrop.shown)
    assert(Minimap.mask:find("WHITE8X8") and GetMinimapShape() == "SQUARE")
    addon.MapSet("look", "capsule")
    assert(Minimap.mask:find("TempPortraitAlphaMask") and GetMinimapShape() == "ROUND")
    assert(Text("Westfall"))
end)

test("a second set of coordinates under the map is hidden", function()
    local function Words(text)
        return { GetText = function() return text end, SetAlpha = function(self, a) self.alpha = a end,
            GetDebugName = function() return "MinimapCluster.Coords" end }
    end
    local coords, zone = Words("27.6, 77.7"), Words("Booty Bay")
    local holder = Thing()
    holder.GetRegions = function() return coords, zone end
    MinimapCluster.GetChildren = function() return holder end
    addon.MapHushCoords()
    assert(coords.alpha == 0 and zone.alpha == nil)
    assert(db.mmStray == "MinimapCluster.Coords")
    MinimapCluster.GetChildren = nil
    -- one that hangs from somewhere else entirely, but lies over my pill
    local over, away = Words("27.6, 77.7"), Words("1.0, 2.0")
    local function Where(r, x) r.GetCenter = function() return x, 800 end; r.IsVisible = function() return true end; r.GetEffectiveScale = function() return 1 end end
    Where(over, 1500); Where(away, 100)
    local other = { GetRegions = function() return over, away end }
    EnumerateFrames = function(last) if not last then return other end return nil end
    for _, f in ipairs(frames) do f.GetEffectiveScale = f.GetEffectiveScale or function() return 1 end end
    addon.MapHushCoords()
    assert(over.alpha == 0 and away.alpha == nil)
    EnumerateFrames = nil
end)

test("each extra goes on and off", function()
    for _, what in ipairs({ "ring", "compass", "arrow" }) do addon:HandleExtraCommand("map", what .. " on") end
    addon.MapSet("box", true)
    assert(db.mmRing and db.mmCompass and db.mmArrow and db.mmBox)
    assert(made.ForeverLazyMapRing.shown and made.ForeverLazyMapCompass.shown and made.ForeverLazyMapArrow.shown)
    assert(button.parent == made.ForeverLazyButtonBoxPanel and library.parent == made.ForeverLazyButtonBoxPanel)
    assert(pin.parent == nil and blizzard.parent == nil, "pins and the game's own stay put")
    assert(Text("64%%"), "the experience pill")
    assert(Text("Hogger  %-  214 yd"), "the next stop, without colour codes")
    for _, what in ipairs({ "ring", "compass", "arrow" }) do addon:HandleExtraCommand("map", what .. " off") end
    assert(not made.ForeverLazyMapRing.shown and not made.ForeverLazyMapCompass.shown and not made.ForeverLazyMapArrow.shown)
end)

test("the box opens towards the middle, and closes by itself if asked", function()
    local point, relative = addon.MapBoxCorner(1500, 800, 1600, 900)
    assert(point == "TOPRIGHT" and relative == "TOPLEFT")
    point, relative = addon.MapBoxCorner(50, 50, 1600, 900)
    assert(point == "BOTTOMLEFT" and relative == "BOTTOMRIGHT")
    local main, panel = made.ForeverLazyButtonBox, made.ForeverLazyButtonBoxPanel
    assert(not panel.shown)
    main.scripts.OnClick(main)
    assert(panel.shown and panel.w == 80, "two buttons side by side")
    panel.scripts.OnUpdate(panel, 5)
    assert(panel.shown, "stays open unless asked")
    db.mmBoxClose = true
    panel.scripts.OnUpdate(panel, 5)
    assert(not panel.shown)
    main.cx, main.cy = 100, 200
    main.scripts.OnDragStart(main)
    main.scripts.OnDragStop(main)
    assert(db.mmBoxPos[1] == 100 and db.mmBoxPos[2] == 200)
    addon.MapBoxReset()
    assert(db.mmBoxPos == nil)
    db.mmBoxLock = true
    main.scripts.OnDragStart(main)
    main.scripts.OnDragStop(main)
    assert(db.mmBoxPos == nil, "locked, it does not move")
end)

test("the box wears the picked skin", function()
    local main = made.ForeverLazyButtonBox
    assert(#addon.BOXSKINS == 8)
    for _, s in ipairs(addon.BOXSKINS) do
        addon.MapBoxSkin(s.key)
        assert(main.icon.texture:find("mm_box_" .. s.key, 1, true))
        local art = io.open("ForeverLazy/media/mm_box_" .. s.key .. ".tga", "rb")
        assert(art, "no picture for " .. s.key)
        art:close()
    end
    addon.MapBoxSkin("gold")
    assert(db.mmBoxSkin == nil)
end)

test("the box has no commands, and goes off", function()
    addon:HandleExtraCommand("map", "box off")
    assert(db.mmBox and said[#said]:find("capsule|royal"), "box is not a command word")
    addon.MapSet("box", false)
    assert(not db.mmBox and not made.ForeverLazyButtonBox.shown)
end)
test("taking the look away asks for a reload", function()
    addon.MapSet("look", "off")
    assert(db.mmLook == nil and said[#said]:find("reload"))
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
