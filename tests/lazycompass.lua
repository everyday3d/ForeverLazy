-- The ForeverLazyCompass addon, loaded in its .toc order with the real quest data (no game needed):
--   .\tools\sync_compass.ps1   then   lua tests/lazycompass.lua
unpack = unpack or table.unpack          -- the game has it
local function Frame()
    local f = { shown = true, scripts = {}, hooks = {} }
    local methods = {
        Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end,
        IsShown = function(s) return s.shown end,
        SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end,
        SetTexture = function(s, t) s.texture = t end,
        SetSize = function(s, w, h) s.w, s.h = w, h end,
        SetFrameLevel = function(s, l) s.level = l end, GetFrameLevel = function(s) return s.level or 1 end,
        SetScript = function(s, w, fn) s.scripts[w] = fn end, GetScript = function(s, w) return s.scripts[w] end,
        HookScript = function(s, w, fn) s.hooks[w] = fn end,
        CreateFontString = function() return Frame() end, CreateTexture = function() return Frame() end,
        GetWidth = function() return 360 end, GetEffectiveScale = function() return 1 end,
        SetChecked = function(s, v) s.checked = v end, GetChecked = function(s) return s.checked end,
    }
    setmetatable(f, { __index = function(_, k) if methods[k] then return methods[k] end if type(k) == "string" and k:match("^%u") then return function() end end end })
    return f
end

-- one flat continent: a zone map is 1000 yards wide, maps are set side by side
local function World(map, zx, zy) return map * 2000 + zx * 1000, zy * 1000, 1 end
local me = { x = 0, y = 0 }
local units = {}
local pinCount = { world = 0, mini = 0 }
local HBD = {
    GetWorldCoordinatesFromZone = function(_, x, y, m) return World(m, x, y) end,
    GetPlayerWorldPosition = function() return me.x, me.y, 1 end,
    GetPlayerZone = function() return 1429 end,
    GetUnitWorldPosition = function(_, u) local p = units[u]; if p then return p.x, p.y, 1 end end,
    -- 0 is north and it grows to the left; here +y is north and +x is east
    GetWorldVector = function(_, _, px, py, x, y) return -math.atan(x - px, y - py) % (2 * math.pi), 1 end,
}
local PINS = {
    RemoveAllWorldMapIcons = function() pinCount.world = 0 end, RemoveAllMinimapIcons = function() pinCount.mini = 0 end,
    AddWorldMapIconMap = function() pinCount.world = pinCount.world + 1 end,
    AddMinimapIconMap = function() pinCount.mini = pinCount.mini + 1 end,
}

local function Start(opt)
    opt = opt or {}
    local g = { frames = {}, named = {}, said = {}, log = {}, objectives = {}, done = {}, later = {} }
    CreateFrame = function(_, name) local f = Frame(); g.frames[#g.frames + 1] = f; if name then g.named[name] = f end return f end
    UIParent = Frame()
    ForeverLazyCompassDB, TrueNorthDB, ForeverLazyCompass, TomTom, Questie, QuestieLoader, ForeverLazyDB = opt.saved, nil, nil, opt.tomtom, opt.questie, opt.loader, nil
    LibStub = function(name) return name == "HereBeDragons-2.0" and HBD or PINS end
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) g.said[#g.said + 1] = m end }
    SlashCmdList = {}
    local clock = 100
    GetTime = function() clock = clock + 1; return clock end
    GetPlayerFacing = function() return 0 end
    UnitIsGhost = function() return g.ghost == true end
    UnitExists = function(u) return units[u] ~= nil end
    UnitIsUnit = function() return false end
    UnitName = function(u) return units[u] and units[u].name end
    UnitClass = function() return "Mage", "MAGE" end
    RAID_CLASS_COLORS = { MAGE = { r = 0.2, g = 0.8, b = 0.9 } }
    UnitLevel = function() return 10 end
    C_Timer = { After = function(_, fn) fn() end }
    C_Map = { GetBestMapForUnit = function() return 1429 end, GetMapInfo = function() return { name = "Elwynn Forest" } end,
        GetPlayerMapPosition = function() return { GetXY = function() return 0.25, 0.5 end } end }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #g.log end,
        GetInfo = function(i) return g.log[i] end,
        IsComplete = function(id) return g.done[id] == true end,
        GetQuestObjectives = function(id) return g.objectives[id] or {} end,
    }
    C_SuperTrack, C_DeathInfo = nil, nil
    Settings = nil
    local ns = {}
    for line in io.lines("TrueNorth/TrueNorth.toc") do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") then assert(loadfile("TrueNorth/" .. line:gsub("\\", "/")))("TrueNorth", ns) end
    end
    g.ns, g.addon = ns, ns.addon
    function g.Event(event, arg)
        for _, f in ipairs(g.frames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, event, arg) end end
    end
    g.Event("ADDON_LOADED", "TrueNorth")
    g.Event("PLAYER_LOGIN")
    function g.Draw()
        g.addon.Update(1)
        return g.named.ForeverLazyCompass_Bar
    end
    function g.Shown()
        local n = 0
        for _, m in ipairs(g.named.ForeverLazyCompass_Bar.markers) do if m.shown then n = n + 1 end end
        return n
    end
    return g
end

local passed, failed = 0, 0
local function test(label, fn)
    me.x, me.y, units = 0, 0, {}
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. label) else failed = failed + 1; print("FAIL  " .. label .. "\n      " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "differs") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end

-- "Kobold Camp Cleanup" (quest 7): kill kobold vermin (creature 6), hand in to creature 197
local function GiveQuest(g)
    g.log = { { isHeader = true, title = "Elwynn Forest" }, { questID = 7, title = "Kobold Camp Cleanup" } }
    g.objectives[7] = { { text = "Kobold Vermin slain: 3/10" } }
    g.addon.Quests.Dirty()
end

test("/fc crafts and /lazy crafts open a window with my trade skills", function()
    local g = Start()
    C_SkillInfo = { GetNumSkillLines = function() return 2 end,
        GetSkillLineInfo = function(i) return ({ { name = "Mining", rank = 120, maxRank = 150, skillID = 186 }, { name = "Swords", rank = 5, maxRank = 300, skillID = 43 } })[i] end }
    assert(SlashCmdList["FOREVERLAZYCOMPASSLAZY"], "no /lazy without Forever Lazy")
    SlashCmdList["FOREVERLAZYCOMPASSLAZY"]("crafts")
    local win = g.named.ForeverLazyCompass_TradeSkills
    assert(win and win.shown, "no window")
    eq(#win.bars, 1, "only trade skills, not Swords")
    SlashCmdList["FOREVERLAZYCOMPASS"]("crafts")
    assert(not win.shown, "the same command closes it again")
    C_SkillInfo = nil
end)
test("it starts: a bar, switched on, with directions", function()
    local g = Start()
    local bar = g.Draw()
    assert(bar and bar.shown, "no bar")
    assert(bar.letters and bar.letters[1].shown, "no N")
    eq(TomTom, nil, "a TomTom stand-in without Questie")
end)

test("a guard's flag goes on the compass with the picture of what I asked for, until I get there", function()
    local g = Start()
    g.addon.CompassGuardFlag = function() return 1429, 0.5, 0.5, "Tailoring Trainer", "one" end
    g.addon.Pins.GuardGossip()
    g.addon.Pins.GuardCheck()
    local guard = g.addon.Pins.Guard(nil)
    assert(guard and guard.name == "Guard: Tailoring Trainer", "no guard marker")
    assert(guard.serviceIcon:find("Trade_Tailoring"), tostring(guard.serviceIcon))
    local sources, target = g.addon.Collect(guard.x, guard.y - 100, guard.instance, 500)
    eq(sources[1][7].who, "Next stop"); eq(target, guard)
    assert(not g.addon.Pins.Guard(guard.instance, guard.x, guard.y), "still there after I arrived")
end)

test("my quest is marked at its nearest creature, then at who takes it", function()
    local g = Start(); GiveQuest(g)
    local t = g.addon.Quests.Targets(1, 0, 0)
    eq(#t, 1); eq(t[1].done, false); eq(t[1].line, "Kobold Vermin slain: 3/10")
    local hunt = { t[1].x, t[1].y }
    g.done[7] = true; g.addon.Quests.Dirty()
    t = g.addon.Quests.Targets(1, 0, 0)
    eq(#t, 1); eq(t[1].done, true)
    assert(t[1].x ~= hunt[1] or t[1].y ~= hunt[2], "the hand-in is at the hunting spot")
    me.x, me.y = t[1].x, t[1].y - 100
    local sources, target = g.addon.Collect(me.x, me.y, 1, 500)
    eq(sources[1][7].kind, "turnin"); eq(target.name, "Kobold Camp Cleanup"); eq(target.detail, "Ready to hand in")
    g.Draw(); eq(g.Shown(), 1)
end)

test("only my top quest gets a skull: the others are thin ticks, a hand-in keeps its ?, and the important ones are on top", function()
    local g = Start()
    local list = {}
    for i = 1, 5 do
        list[i] = { instance = 1, x = (i - 3) * 20, y = 100, title = "Quest " .. i, line = "Things: 0/5", done = i == 4, id = i }
    end
    g.addon.Quests.TargetsNow = function() return list end
    TrueNorthDB.compassPill = false          -- the ticks are the plain bar's
    local bar = g.Draw()
    eq(g.Shown(), 5)
    local skulls, ticks, asks = 0, 0, 0
    for i = 1, 5 do
        local m = bar.markers[i]
        local texture = m.icon.shown and tostring(m.icon.texture) or ""
        if texture:find("RaidTargetingIcon_8", 1, true) then skulls = skulls + 1; eq(i, 1, "the skull is on the first marker")
        elseif texture:find("ActiveQuestIcon", 1, true) then asks = asks + 1
        elseif m.w == 4 then ticks = ticks + 1 end
        if i > 1 then assert(m.level < bar.markers[i - 1].level, "a lesser marker is drawn over a more important one") end
    end
    eq(skulls, 1, "skulls"); eq(ticks, 3, "ticks"); eq(asks, 1, "hand-ins")
    -- a marker used for a tick before must be able to show an icon again
    list = { list[4] }
    g.Draw()
    assert(bar.markers[1].icon.shown and bar.markers[1].w == 16)
end)

test("pins: by command, on both maps, removed again", function()
    local g = Start()
    g.addon.Command("pin 45 60 herbs")
    local p = TrueNorthDB.pins[1]
    eq(p.name, "herbs"); eq(p.map, 1429); eq(pinCount.world, 1); eq(pinCount.mini, 1)
    g.addon.Command("pin"); eq(#TrueNorthDB.pins, 2); eq(TrueNorthDB.pins[2].zx, 0.25)
    g.addon.Command("pin 450 60"); eq(#TrueNorthDB.pins, 2, "a pin off the map")
    g.addon.Pins.Remove(p); eq(#TrueNorthDB.pins, 1)
    g.addon.Command("pins clear"); eq(#TrueNorthDB.pins, 0); eq(pinCount.world, 0)
end)

test("alt-click on the world map makes a pin, a plain click does not", function()
    local canvas = Frame()
    canvas.GetNormalizedCursorPosition = function() return 0.3, 0.4 end
    WorldMapFrame = { ScrollContainer = canvas, GetMapID = function() return 1429 end }
    local alt = false
    IsAltKeyDown = function() return alt end
    local g = Start()
    canvas.hooks.OnMouseUp(canvas, "LeftButton"); eq(#TrueNorthDB.pins, 0)
    alt = true
    canvas.hooks.OnMouseUp(canvas, "LeftButton"); eq(#TrueNorthDB.pins, 1); eq(TrueNorthDB.pins[1].zy, 0.4)
    WorldMapFrame, IsAltKeyDown = nil, nil
end)

test("my group is marked by initial, and can be switched off", function()
    local g = Start()
    units.party1 = { name = "Faulker", x = 0, y = 50 }
    local sources = g.addon.Collect(0, 0, 1, 500)
    eq(#sources, 1); eq(sources[1][5], "F"); eq(sources[1][4][1], 0.2)
    TrueNorthDB.showParty = false
    eq(#(g.addon.Collect(0, 0, 1, 501)), 0)
end)

test("releasing notes the graveyard, and the spirit healer shows beside my body", function()
    local g = Start()
    me.x, me.y = World(1429, 0.5, 0.5)
    g.Event("PLAYER_DEAD")
    me.y = me.y - 80                      -- carried to the graveyard
    g.ghost = true
    g.Event("PLAYER_ALIVE")
    me.y = me.y - 20
    g.Draw()
    eq(g.Shown(), 2)
    local icon = g.named.ForeverLazyCompass_Bar.markers[2].icon.texture
    assert(icon:find("Spell_Holy_Resurrection", 1, true), "its own picture: " .. tostring(icon))
    g.ghost = false
    g.Event("PLAYER_DEAD")
    eq(g.addon.Healer(), nil)
end)

test("as a ghost only my body shows", function()
    local g = Start(); GiveQuest(g)
    g.addon.Command("pin 45 60")
    me.x, me.y = World(1429, 0.5, 0.5)
    g.Event("PLAYER_DEAD")
    me.y = me.y - 80
    g.ghost = true
    g.Draw()
    eq(g.Shown(), 1)
    assert(g.named.ForeverLazyCompass_Bar.markers[1].icon.texture:find("TrueNorth\\media\\tombstone", 1, true), "its own tombstone")
end)

--------------------------------------------------------------------------------
-- Questie
--------------------------------------------------------------------------------
local function FakeQuestie(ready)
    local q = { ready = ready, onReady = {}, onUpdate = {}, asked = 0 }
    q.global = { db = { char = {} }, API = { isReady = ready,
        RegisterOnReady = function(fn) q.onReady[#q.onReady + 1] = fn end,
        RegisterForQuestUpdates = function(fn) q.onUpdate[#q.onUpdate + 1] = fn end } }
    local DB = { QuestPointers = {} }
    -- Questie knows a different place for creature 6 than we do, and nothing else
    DB.QueryNPCSingle = function(id, field)
        q.asked = q.asked + 1
        if id == 6 and field == "spawns" then return { [12] = { { 10, 10 } } } end
        return nil
    end
    local none = function() return nil end
    DB.QueryQuestSingle, DB.QueryObjectSingle, DB.QueryItemSingle = none, none, none
    q.loader = { ImportModule = function(_, name) if name == "QuestieDB" then return DB end error("no module " .. name) end }
    return q
end

test("with Questie ready its data comes first, ours fills what it lacks", function()
    local q = FakeQuestie(true)
    local g = Start({ questie = q.global, loader = q.loader }); GiveQuest(g)
    eq(g.addon.Quests.QuestieState(), "ready")
    local t = g.addon.Quests.Targets(1, 0, 0)
    local wx, wy = World(1429, 0.1, 0.1)
    eq(#t, 1); eq(t[1].x, wx, "not Questie's place"); eq(t[1].y, wy)
end)

test("while Questie loads ours is used, then it takes over", function()
    local q = FakeQuestie(false)
    local g = Start({ questie = q.global, loader = q.loader }); GiveQuest(g)
    eq(g.addon.Quests.QuestieState(), "loading")
    local ours = g.addon.Quests.Targets(1, 0, 0)[1].x
    eq(q.asked, 0, "asked Questie before it was ready")
    q.global.API.isReady = true
    eq(#q.onReady, 1); q.onReady[1]()
    assert(g.addon.Quests.Targets(1, 0, 0)[1].x ~= ours, "still the old place")
    eq(#q.onUpdate, 1); q.onUpdate[1](7)
end)

test("a Questie that errors does not take the compass down", function()
    local q = FakeQuestie(true)
    q.loader = { ImportModule = function() return { QuestPointers = {}, QueryQuestSingle = function() error("boom") end,
        QueryNPCSingle = function() error("boom") end, QueryObjectSingle = function() error("boom") end,
        QueryItemSingle = function() error("boom") end } end }
    local g = Start({ questie = q.global, loader = q.loader }); GiveQuest(g)
    eq(#g.addon.Quests.Targets(1, 0, 0), 1)
end)

test("the quest focused in Questie goes first, quest or objective focus", function()
    local g = Start()
    g.log = { { questID = 7, title = "A" }, { questID = 6, title = "B" } }
    g.done[7], g.done[6] = true, true
    local t = g.addon.Quests.Targets(1, 0, 0)
    eq(#t, 2)
    local far = t[2].id
    Questie = { db = { char = { TrackerFocus = far } } }
    eq(g.addon.Quests.Targets(1, 0, 0)[1].id, far)
    Questie.db.char.TrackerFocus = far .. " 1"
    eq(g.addon.Quests.Targets(1, 0, 0)[1].id, far)
    g.addon.Command("pin 45 60")
    local _, target = g.addon.Collect(0, 0, 1, 900)
    eq(target.name, far == 7 and "A" or "B", "the focused quest is the next stop, not the pin")
end)

test("Questie's TomTom buttons make one pin, and take it away again", function()
    local q = FakeQuestie(true)
    local g = Start({ questie = q.global, loader = q.loader })
    assert(TomTom and TomTom.isForeverLazyCompass and TomTom.AddWaypoint, "no stand-in")
    g.addon.Command("pin 5 5 mine")
    local w = TomTom:AddWaypoint(1429, 0.4, 0.5, { title = "Ogtinc", from = "Questie" })
    eq(w[1], 1429); eq(w[2], 0.4); eq(w[3], 0.5); eq(w.title, "Ogtinc"); eq(w.from, "Questie")
    TomTom:AddWaypoint(1429, 0.6, 0.5, { title = "Another", from = "Questie" })
    eq(#TrueNorthDB.pins, 2, "mine and Questie's latest")
    -- after a reload Questie hands back a saved copy, not the same table
    TomTom:RemoveWaypoint({ 1429, 0.6, 0.5, title = "Another", from = "Questie" })
    eq(#TrueNorthDB.pins, 1); eq(TrueNorthDB.pins[1].name, "mine")
    eq(TomTom:AddWaypoint(1429, 0.1, 0.1, { title = "someone else" }), nil)
    eq(#TrueNorthDB.pins, 1, "another addon made a pin through the stand-in")
    TrueNorthDB.questieButtons = false; g.addon.Questie.Buttons(); eq(TomTom, nil)
end)

test("a real TomTom is left alone", function()
    local real = { AddWaypoint = function() end }
    local q = FakeQuestie(true)
    local g = Start({ questie = q.global, loader = q.loader, tomtom = real })
    eq(TomTom, real)
    TrueNorthDB.questieButtons = false; g.addon.Questie.Buttons(); eq(TomTom, real)
end)

--------------------------------------------------------------------------------
-- Another addon on the bar (Forever Lazy)
--------------------------------------------------------------------------------
test("one bar: the other addon's markers lead, my quest markers stay off", function()
    local g = Start(); GiveQuest(g)
    units.party1 = { name = "Faulker", x = 0, y = 50 }
    g.addon.Command("pin 45 60 herbs")
    local imported = 0
    assert(ForeverLazyCompass.Register("ForeverLazy", {
        covers = { quests = true },
        Sources = function() return { { 1, 0, 50, { 1, 1, 1 }, nil, 3, { who = "Your partner", name = "Faulker" } } } end,
        Target = function() return { instance = 1, x = 0, y = 90, name = "Plan stop", detail = "do it" } end,
        Settings = function() imported = imported + 1; return { compassDirections = nil, compassIcons = true, compassScale = 1.4,
            compassHideCombat = true, units = "m", pos = { point = "CENTER", x = 5, y = 6 } } end,
    }))
    local sources, target = g.addon.Collect(0, 0, 1, 500)
    eq(sources[1][7].who, "Your partner"); eq(#sources, 2, "partner once, plus my pin"); eq(sources[2][7].name, "herbs")
    eq(target.name, "Plan stop")
    eq(TrueNorthDB.compassScale, 1.4); eq(TrueNorthDB.compassDirections, false); eq(TrueNorthDB.units, "m")
    eq(TrueNorthDB.pos.compass.point, "CENTER"); eq(TrueNorthDB.compassHideCombat, true)
    TrueNorthDB.compassScale = 1
    ForeverLazyCompass.Register("ForeverLazy", { Settings = function() imported = imported + 1; return { compassScale = 2 } end })
    eq(TrueNorthDB.compassScale, 1, "settings are taken over once")
    eq(imported, 1)
end)

test("another addon's error is said once and the bar goes on", function()
    local g = Start()
    ForeverLazyCompass.Register("Broken", { Sources = function() error("oops") end })
    g.Draw(); g.Draw()
    local n = 0
    for _, m in ipairs(g.said) do if m:find("oops", 1, true) then n = n + 1 end end
    eq(n, 1)
    assert(g.named.ForeverLazyCompass_Bar.shown)
end)

test("the menu, the commands and the settings page work", function()
    local g = Start()
    local items
    g.addon.ShowMenu = function(list) items = list end
    local bar = g.Draw()
    bar.scripts.OnMouseUp(bar, "RightButton")
    assert(items and #items >= 10, "no menu")
    items[5].fn(); eq(TrueNorthDB.compassPill, false)          -- on to start with, so the menu turns it off
    items[9].fn(); eq(TrueNorthDB.showParty, false)
    g.addon.Command("off"); g.Draw(); eq(bar.shown, false)
    g.addon.Command(""); g.Draw(); eq(bar.shown, true)
    g.addon.Command("debug"); g.addon.Command("help"); g.addon.Command("pins")
    local panel = g.named.ForeverLazyCompass_Options
    panel.scripts.OnShow(panel)
    ForeverLazyCompass.OpenOptions()
end)

test("Forever Lazy's own hand-off code works with the bar", function()
    local g = Start(); GiveQuest(g)
    local fh = assert(io.open("ForeverLazy/Extras.lua", "rb")); local src = fh:read("a"):gsub("\r\n", "\n"); fh:close()
    local body = assert(src:match("\n(local provider = {.-\n})\naddon%.CompassProvider"), "no hand-off code in Extras.lua")
    local stop = { instance = 1, x = 0, y = 90, name = "Plan stop" }
    local old = { pos = { compass = { point = "TOP", x = 1, y = -2 } }, units = "yd", compassIcons = true, compassScale = 1.2 }
    local env = setmetatable({
        DB = function() return old end,
        ns = { LocalizeLabel = function(s) return s end },
        CompassSources = function() return { { 1, 0, 90, { 1, 1, 1 }, nil, nil, { who = "Next stop", name = "Plan stop", wp = stop } } } end,
        DuoPartnerSource = function() return nil end,
        addon = { CompassTarget = function() return stop end, WaypointDetail = function() return "talk to them" end,
            CompassCorpse = function() return nil end, CompassSettings = function() return old end },
    }, { __index = _G })
    local provider = assert(load(body .. "\nreturn provider", "provider", "t", env))()
    assert(ForeverLazyCompass.Register("ForeverLazy", provider))
    local sources, target = g.addon.Collect(0, 0, 1, 700)
    eq(#sources, 1, "its next stop only: no second set of quest markers"); eq(sources[1][7].who, "Next stop")
    eq(target.name, "Plan stop"); eq(target.detail, "talk to them")
    eq(TrueNorthDB.compassScale, 1.2); eq(TrueNorthDB.pos.compass.x, 1); eq(TrueNorthDB.compassDirections, false)
    g.Draw(); eq(g.Shown(), 1)
    for _, m in ipairs(g.said) do assert(not m:find("failed", 1, true), m) end
    -- a next stop on another continent: the quests that are here get their markers back
    env.addon.CompassProvider = provider
    env.ns.api = { hbd = { GetPlayerWorldPosition = function() return 0, 0, 1 end } }
    stop.instance = 0
    local away = g.addon.Collect(0, 0, 1, 800)
    assert(provider.covers.quests == false and #away > 1, "my own quest markers are back")
    stop.instance = 1
    g.addon.Collect(0, 0, 1, 900)
    assert(provider.covers.quests == true)
end)

test("the move from ForeverLazy Compass: pins and settings come over once, though the old folder loads after me", function()
    local g = Start()                                   -- the old folder has not loaded yet: fresh settings
    local mine = TrueNorthDB
    ForeverLazyCompassDB = { compassScale = 1.3, pins = { { name = "old pin", map = 1429, zx = 0.5, zy = 0.5 } }, pos = {} }
    g.Event("ADDON_LOADED", "ForeverLazyCompass")
    assert(TrueNorthDB == mine, "the same table, so nothing holds a stale one")
    eq(mine.compassScale, 1.3); eq(mine.pins[1].name, "old pin"); eq(mine.moved, true)
    eq(mine.compassBar, true, "new settings keep their defaults")
    mine.compassScale = 0.9
    g.Event("ADDON_LOADED", "ForeverLazyCompass")
    eq(mine.compassScale, 0.9, "not a second time")
    g = Start({ saved = { compassScale = 1.2 } })       -- the old folder loaded first
    eq(TrueNorthDB.compassScale, 1.2)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
