-- Tipple inside Forever Lazy: on by default, one switch puts the tooltips back (no game needed): lua tests/fltipple.lua
local FILES = { "TipBridge.lua", "TipLib.lua", "TipRecipes.lua", "TipTalentLib.lua", "TipGlass.lua", "TipFacts.lua", "TipTalents.lua", "TipNotes.lua" }

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local function Frame()
    local f
    f = setmetatable({ scripts = {}, textures = false }, { __index = function() return function() end end })
    f.SetScript = function(self, n, fn) self.scripts[n] = fn end
    f.CreateTexture = function()
        local t = Frame()
        t.Show = function(self) self.shown = true end
        t.Hide = function(self) self.shown = false end
        f.textures = f.textures or {}
        table.insert(f.textures, t)
        return t
    end
    return f
end

local function Load(settings, loaded, theirs)
    local frames, said, db = {}, {}, settings or {}
    _G.TippleDB, _G.ForeverLazyRecipesDB, _G.LibTipple, _G.LibTippleTalent = theirs, nil, nil, nil
    _G.CreateFrame = function() local f = Frame(); frames[#frames + 1] = f; return f end
    _G.C_Timer = { After = function() end }
    _G.C_AddOns = { IsAddOnLoaded = function(n) return loaded and loaded[n] or false end }
    _G.GameTooltip = Frame()
    _G.GameTooltip.NineSlice = { SetAlpha = function(self, a) self.alpha = a end }
    local bar = { texture = "their bar", height = 8 }
    function bar:SetStatusBarTexture(t) self.texture = t end
    function bar:GetStatusBarTexture() local t = self.texture; return { GetTexture = function() return t end } end
    function bar:SetHeight(h) self.height = h end
    function bar:GetHeight() return self.height end
    _G.GameTooltipStatusBar = bar
    local addon = { GetDB = function() return db end, Print = function(m) said[#said + 1] = m end }
    local ns = { addon = addon, L = function(s) return s end, dataset = { quests = {}, npcs = {}, objects = {}, items = {}, fields = {} } }
    for _, file in ipairs(FILES) do assert(loadfile("ForeverLazy/Tipple/" .. file))("ForeverLazy", ns) end
    for _, f in ipairs(frames) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "PLAYER_LOGIN") end end
    return ns, db, said, bar
end

test("on by default: glass, every part, and no other characters' recipes", function()
    local ns, _, _, bar = Load()
    assert(not ns.tipple.Quiet())
    for _, k in ipairs({ "look", "edges", "tipSpec", "tipTalents", "factSources", "factQuests", "sellPrice", "factRecipes", "keepSell" }) do
        assert(ns.tipple.IsOn(k), k)
    end
    assert(not ns.tipple.IsOn("craftAlts"))
    assert(GameTooltip.textures and GameTooltip.NineSlice.alpha == 0 and bar.height == 4)
end)

test("/lazy tooltips off puts the game's tooltip back, health bar and all", function()
    local ns, db, _, bar = Load()
    ns.addon:HandleExtraCommand("tooltips", "off")
    assert(db.tippleTips == false and ns.tipple.Quiet())
    assert(GameTooltip.NineSlice.alpha == 1 and bar.texture == "their bar" and bar.height == 8)
    for _, t in ipairs(GameTooltip.textures) do assert(t.shown == false) end
    assert(ns.tipple.FactLines(2589) == nil and ns.tipple.KeepOrSell(2589) == nil and ns.tipple.TalentLines({ total = 0 }) == nil)
    ns.addon:HandleExtraCommand("tooltips", "on")
    assert(not ns.tipple.Quiet() and GameTooltip.NineSlice.alpha == 0)
end)

test("switched off before login, nothing is dressed", function()
    Load({ tippleTips = false })
    assert(not GameTooltip.textures)
end)

test("the standalone Tipple takes over only with its override ticked", function()
    assert(not Load(nil, { Tipple = true }, { settings = {} }).tipple.Quiet())
    assert(Load(nil, { Tipple = true }, { settings = { override = true } }).tipple.Quiet())
end)

test("neither library is left as a global for the standalone one to clash with", function()
    local ns = Load()
    assert(ns.LibTipple and ns.LibTippleTalent and _G.LibTipple == nil and _G.LibTippleTalent == nil)
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
