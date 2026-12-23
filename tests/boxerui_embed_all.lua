-- Every built-in module of BoxerUI loads (no game needed): lua tests/boxerui_embed_all.lua
-- A stand-in game that answers anything: this only proves the files read in order, in their own namespaces, without a Lua error
-- and that the guard keeps a copy out when the separate addon is in charge. What they do in the game is not checked here.
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local any
any = setmetatable({}, {
    __index = function(_, k) if type(k) == "string" then return any end end,
    __call = function() return any end,
    __concat = function(a, b) return "" end,
    __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end,
    __div = function() return 0 end, __unm = function() return 0 end, __mod = function() return 0 end,
    __lt = function() return false end, __le = function() return false end, __len = function() return 0 end,
})
local real = {}
setmetatable(_G, { __index = function(_, k) if type(k) == "string" and not real[k] then return any end end })

local function Frame(name)
    local f = { name = name, shown = true }
    return setmetatable(f, { __index = function(t, k)
        if type(k) ~= "string" then return nil end
        return function(self, ...)
            if k == "SetScript" or k == "HookScript" then local ev, fn = ...; self["on" .. ev] = fn end
            if k == "Show" then self.shown = true elseif k == "Hide" then self.shown = false end
            if k == "IsShown" or k == "IsVisible" then return self.shown end
            if k == "CreateFontString" or k == "CreateTexture" or k == "CreateAnimationGroup" or k == "CreateAnimation" then return Frame() end
            if k == "GetWidth" or k == "GetHeight" or k == "GetLeft" or k == "GetTop" or k == "GetRight" or k == "GetBottom" or k == "GetStringWidth" or k == "GetScale" or k == "GetAlpha" then return 100 end
            if k == "GetName" then return name end
            if k == "GetPoint" then return "CENTER", nil, "CENTER", 0, 0 end
            return self
        end
    end })
end
local function Define(k, v) real[k] = true; rawset(_G, k, v) end
Define("CreateFrame", function(kind, name) local f = Frame(name); if name then rawset(_G, name, f) end; return f end)
Define("UIParent", Frame("UIParent"))
Define("SlashCmdList", {})
Define("UISpecialFrames", {})
Define("DEFAULT_CHAT_FRAME", { AddMessage = function() end })
Define("UnitName", function() return "Tester" end)
Define("GetTime", function() return 100 end)
Define("time", os.time)
Define("C_AddOns", { IsAddOnLoaded = function() return false end, DoesAddOnExist = function() return false end, GetAddOnEnableState = function(_, n) return 0 end, GetAddOnInfo = function() return { loadable = false } end })
-- these must be real, not "anything": modules test them with == and arithmetic
Define("UnitLevel", function() return 10 end)
Define("GetNumQuestLogEntries", function() return 0, 0 end)

local function Toc()
    local f = assert(io.open("BoxerUI/BoxerUI.toc", "rb")); local text = f:read("*a"); f:close()
    local files = {}
    for line in text:gmatch("[^\r\n]+") do
        local p = line:match("^(Modules\\[^\r\n]+%.lua)%s*$")
        if p then files[#files + 1] = p end
    end
    return files, text
end
local function Host()
    BoxerUIDB = {}
    local ns = {}
    assert(loadfile("BoxerUI/Core.lua"))("BoxerUI", ns)
    return ns
end

local files, tocText = Toc()
local byModule, order = {}, {}
for _, p in ipairs(files) do
    local name = p:match("^Modules\\([^\\]+)\\")
    if not byModule[name] then byModule[name] = {}; order[#order + 1] = name end
    table.insert(byModule[name], p)
end

test("all fifteen modules are in the .toc", function()
    assert(#order == 15, "modules in toc: " .. #order)
end)

local KEY = { Deepster = "deepster", PillboxUF = "pillbox", Gabby = "gabby", Bagtastic = "bagtastic", Tipple = "tipple",
    Cubbyhole = "cubbyhole", TrueNorth = "truenorth", Skillbench = "skillbench", BragBook = "bragbook", GlassSkin = "glass",
    Heyo = "heyo", LazyShaman = "lazyshaman", LazyRider = "lazyrider", BoxerExtras = "extras", Pallyative = "pallyative" }

for _, name in ipairs(order) do
    test(name .. ": every file loads in its own namespace", function()
        local host = Host()
        for _, p in ipairs(byModule[name]) do
            local fn = assert(loadfile("BoxerUI/" .. p:gsub("\\", "/")))
            local ok, err = pcall(fn, "BoxerUI", host)
            assert(ok, p .. ": " .. tostring(err))
        end
        assert(host.mods and host.mods[name], name .. " got no namespace")
        assert(host.B.embedded[KEY[name]], "not counted as built in")
    end)
    test(name .. ": stays out when the separate addon is installed and enabled", function()
        C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function(n) return n == name end, GetAddOnEnableState = function(_, n) return 2 end, GetAddOnInfo = function() return { loadable = true } end }
        local host = Host()
        for _, p in ipairs(byModule[name]) do
            local fn = assert(loadfile("BoxerUI/" .. p:gsub("\\", "/")))
            local ok, err = pcall(fn, "BoxerUI", host)
            assert(ok, p .. ": " .. tostring(err))
        end
        assert(not (host.mods and host.mods[name]), "ran anyway")
        C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function() return false end, GetAddOnEnableState = function(_, n) return 0 end, GetAddOnInfo = function() return { loadable = false } end }
    end)
end

local function LoadExtras(host)
    for _, p in ipairs(byModule.BoxerExtras) do assert(pcall(assert(loadfile("BoxerUI/" .. p:gsub("\\", "/"))), "BoxerUI", host)) end
end
test("Lazy Extras: the ticks write what the helpers read", function()
    local host = Host(); LoadExtras(host)
    local B = host.B
    assert(B.ExtraGet("handInPing") == true and B.ExtraGet("rangeColor") == false, "defaults")
    B.ExtraSet("handInPing", false)
    assert(BoxerUIDB.extras.handInPing == false and B.ExtraGet("handInPing") == false)
    B.ExtraSet("handInPing", true)
    assert(BoxerUIDB.extras.handInPing == nil and B.ExtraGet("handInPing") == true)
    B.ExtraSet("rangeColor", true)
    assert(BoxerUIDB.extras.rangeColor == true)
    assert(B.ExtraGet("questSparkles") == true and B.ExtraGet("nodeSparkles") == true and B.ExtraGet("levelCard") == true)
    B.ExtraSet("levelCard", false); assert(BoxerUIDB.extras.levelCard == false and B.ExtraGet("levelCard") == false)
    B.ExtraSet("fishLog", true); B.ExtraSet("fishLog", false)
    assert(BoxerUIDB.extras.fishLog == nil)
end)
test("the level-up card gets the dog, biscuits that end by themselves and a woof", function()
    local host = Host(); LoadExtras(host)
    local addon = host.mods.BoxerExtras.addon
    local function Stub() return setmetatable({}, { __index = function() return function() return Stub() end end }) end
    local real = CreateFrame
    local hidden
    CreateFrame = function() local c = Stub(); c.Hide = function() hidden = true end; return c end
    local f = Stub()
    f.boxer, f.cheer, f.biscuits, f.title, f.under, f.xpbar, f.mountbar, f.ticker, f.face, f.crown, f.party = true, Stub(), false, Stub(), Stub(), false, false, false, false, false, false
    local woofs = 0
    PlaySoundFile = function(path, channel) assert(path:find("woof.ogg", 1, true) and channel == "SFX"); woofs = woofs + 1 end
    addon.DressLevelCard(f, { done = true, level = 12 }, {})
    local c = rawget(f, "biscuits")
    assert(#c.pieces == 36 and not hidden and woofs == 1)
    for _ = 1, 40 do addon.BiscuitStep(c, 0.1) end
    assert(hidden)
    CreateFrame = real
end)
test("there is a heading and a saying of its own for every level from 2 to 60", function()
    local host = Host(); LoadExtras(host)
    local addon = host.mods.BoxerExtras.addon
    local heads, says, n = {}, {}, 0
    for level = 2, 60 do
        local e = assert(addon.LevelSayings[level], "no words for level " .. level)
        assert(#e[1] <= 16, "heading too long: " .. e[1])
        assert(#e[2] <= 70, "saying too long: " .. e[2])
        assert(not heads[e[1]], "same heading twice: " .. e[1])
        assert(not says[e[2]], "same saying twice: " .. e[2])
        heads[e[1]], says[e[2]], n = true, true, n + 1
    end
    assert(n == 59)
    assert(addon.LevelCardHeading({ done = true, level = 20 }) == "TWENTY!!")
    assert(addon.LevelCardHeading({ level = 20 }) == nil)
end)
test("the road to 60 fills up and counts down", function()
    local host = Host(); LoadExtras(host)
    local addon = host.mods.BoxerExtras.addon
    assert(addon.LevelFraction(1) == 0 and addon.LevelFraction(60) == 1 and addon.LevelFraction(70) == 1)
    assert(addon.LevelToGo(59):find("^1 level to 60") and addon.LevelToGo(12):find("^48 levels") and addon.LevelToGo(60):find("TOP DOG"))
end)
test("the mount fund: about 100g before 40, about 1000g from 40", function()
    local host = Host(); LoadExtras(host)
    local addon = host.mods.BoxerExtras.addon
    local at, words = addon.MountFund({ level = 12 }, 234567)
    assert(math.abs(at - 0.234567) < 1e-9 and words == "Mount fund: 23g 45s of about 100g", words)
    assert(addon.MountFund({ level = 39 }, 2000000) == 1)
    at, words = addon.MountFund({ level = 40 }, 2500000)
    assert(at == 1 and words == "Mount money's ready! Walkies, but FAST.", words)
    at, words = addon.MountFund({ level = 41 }, 2500000)
    assert(at == 0.25 and words == "Fast mount fund: 250g 0s of about 1000g", words)
    assert(addon.MountFund({ level = 60 }, 20000000) == 1)
    at, words = addon.MountFund({ level = 40, done = true }, 500000)
    assert(at == 0.5 and words == "Mount fund: 50g 0s of about 100g", words)
end)
test("40 and 60 are the big ones: more biscuits in waves, more woofs, up longer", function()
    local host = Host(); LoadExtras(host)
    local addon = host.mods.BoxerExtras.addon
    assert(addon.MilestoneWords({ done = true, level = 40 }) == "MOUNT DAY!")
    assert(addon.MilestoneWords({ done = true, level = 60 }) == "TOP DOG!")
    assert(addon.MilestoneWords({ done = true, level = 41 }) == nil and addon.MilestoneWords({ level = 40 }) == nil)
    local function Stub() return setmetatable({}, { __index = function() return function() return Stub() end end }) end
    local real = CreateFrame
    CreateFrame = function() return Stub() end
    local woofs = 0
    PlaySoundFile = function() woofs = woofs + 1 end
    C_Timer = { After = function(_, fn) fn() end }
    local f = Stub()
    f.boxer, f.cheer, f.biscuits, f.title, f.under, f.xpbar, f.mountbar, f.ticker, f.face = true, Stub(), false, Stub(), Stub(), false, false, false, false
    f.crown, f.party = false, false
    addon.DressLevelCard(f, { done = true, level = 60, whole = true }, {})
    assert(f.stay == 30 and woofs == 5 and #rawget(f, "biscuits").pieces == 160, woofs)
    assert(#rawget(f, "party").rain == 90 and #rawget(f, "party").booms == 10)
    for _ = 1, 100 do addon.PartyStep(rawget(f, "party"), 0.1) end
    f.biscuits, woofs = false, 0
    addon.DressLevelCard(f, { done = true, level = 40, whole = true }, {})
    assert(f.stay == 16 and woofs == 3 and #rawget(f, "biscuits").pieces == 96, woofs)
    CreateFrame = real
end)
test("BoxerUI comes first: its extras and Heyo stay when Forever Lazy is installed and enabled", function()
    C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function(n) return n == "ForeverLazy" end, GetAddOnEnableState = function(_, n) return 2 end, GetAddOnInfo = function() return { loadable = true } end }
    local host = Host(); LoadExtras(host)
    assert(host.mods and host.mods.BoxerExtras)
    for _, p in ipairs(byModule.Heyo) do assert(pcall(assert(loadfile("BoxerUI/" .. p:gsub("\\", "/"))), "BoxerUI", host)) end
    assert(host.mods and host.mods.Heyo)
    C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function() return false end, GetAddOnEnableState = function(_, n) return 0 end, GetAddOnInfo = function() return { loadable = false } end }
end)
test("Lazy Extras: sparkle is on for quest items, and for nodes only while Find Minerals or Find Herbs is on", function()
    local host = Host(); LoadExtras(host)
    local B = host.B
    local cvar = { outlineModeShowLootEffectWhenDisabled = "0" }
    local tracking = { { "Find Minerals", false }, { "Find Herbs", false } }
    real.ForeverLootSparkles = true; real.C_Spell = true; real.C_CVar = true; real.C_Minimap = true; real.InCombatLockdown = true; real.GetSpellInfo = true
    C_CVar = { GetCVar = function(k) return cvar[k] end, SetCVar = function(k, v) cvar[k] = v end }
    C_Minimap = { GetNumTrackingTypes = function() return #tracking end, GetTrackingInfo = function(i) return tracking[i][1], 0, tracking[i][2] end }
    GetSpellInfo = function(id) return id == 2580 and "Find Minerals" or (id == 2383 and "Find Herbs" or nil) end
    InCombatLockdown = function() return false end
    -- quest sparkles ticked: on whatever the tracking is
    B.SparkleApply()
    assert(cvar.outlineModeShowLootEffectWhenDisabled == "1")
    -- quest sparkles off, nodes ticked, no tracking: off
    B.ExtraSet("questSparkles", false)
    assert(cvar.outlineModeShowLootEffectWhenDisabled == "0", "nothing wanted")
    tracking[1][2] = true
    B.SparkleApply()
    assert(cvar.outlineModeShowLootEffectWhenDisabled == "1", "Find Minerals is on")
    tracking[1][2] = false; tracking[2][2] = true
    B.SparkleApply()
    assert(cvar.outlineModeShowLootEffectWhenDisabled == "1", "Find Herbs is on")
    tracking[2][2] = false
    B.SparkleApply()
    assert(cvar.outlineModeShowLootEffectWhenDisabled == "0", "tracking off again")
    B.ExtraSet("nodeSparkles", false); tracking[1][2] = true
    B.SparkleApply()
    assert(cvar.outlineModeShowLootEffectWhenDisabled == "0", "nodes unticked")
    C_CVar, C_Minimap = nil, nil
end)
test("Skin: every module's look takes BoxerUI's glass colours", function()
    real.GlassSkin = true
    local host = Host()
    for _, name in ipairs({ "Deepster", "Gabby", "Pallyative" }) do
        for _, p in ipairs(byModule[name]) do assert(pcall(assert(loadfile("BoxerUI/" .. p:gsub("\\", "/"))), "BoxerUI", host)) end
    end
    assert(host.mods.Gabby.addon.Look.gold[1] ~= nil)
    local before = host.mods.Gabby.addon.Look.navy[3]
    assert(loadfile("BoxerUI/Skin.lua"))("BoxerUI", host)
    for _, name in ipairs({ "Deepster", "Gabby", "Pallyative" }) do
        local look = host.mods[name].addon.Look
        local er, eg, eb = 0.31, 0.82, 0.77
        if rawget(_G, "GlassSkin") and GlassSkin.Accent then er, eg, eb = GlassSkin.Accent() end
        assert(look.gold[1] == er and look.gold[2] == eg and look.gold[3] == eb, name .. " accent is the glass accent, not gold")
        assert(look.navy[3] == 0.14 and look.navy[1] == 0.06, name .. " ground is the glass fill")
    end
    assert(before ~= 0.14)
end)
test("every built-in module has its saved settings declared", function()
    for _, v in ipairs({ "DeepsterDB", "PillboxUFDB", "GabbyDB", "BagtasticDB", "LazyBagsDB", "TippleDB", "LibTippleDB", "CubbyholeDB", "TrueNorthDB", "SkillbenchDB", "BragBookDB", "GlassSkinDB", "HeyoDB", "LazyShamanDB", "LazyRiderDB", "PallyativeDB" }) do
        assert(tocText:find(v, 1, true), v)
    end
end)

test("no copy still points at its old addon folder", function()
    for _, p in ipairs(files) do
        local f = assert(io.open("BoxerUI/" .. p:gsub("\\", "/"), "rb")); local t = f:read("*a"); f:close()
        for _, n in ipairs(order) do
            assert(not t:find("AddOns\\\\" .. n .. "\\\\", 1, false), p .. " still points at " .. n)
        end
    end
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
