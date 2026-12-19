-- Tipple on its own, and keeping its lines to itself beside Forever Lazy (no game needed): lua tests/tipple.lua
local FILES = { "libs/LibTippleTalent/Talent.lua", "Core.lua", "Glass.lua", "Inventory.lua", "ItemHelp.lua", "UpdateCheck.lua", "Talents.lua", "Options.lua" }

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local function Frame()
    local f
    f = setmetatable({ scripts = {}, shown = true, textures = false }, { __index = function() return function() end end })
    f.SetScript = function(self, n, fn) self.scripts[n] = fn end
    f.CreateTexture = function()
        local t = Frame()
        t.Show = function(self) self.shown = true end
        t.Hide = function(self) self.shown = false end
        t.SetColorTexture = function(self, r, g, b) self.r, self.g, self.b = r, g, b end
        f.textures = f.textures or {}   -- false until the first one
        table.insert(f.textures, t)
        return t
    end
    return f
end

local function Load(loaded, keep)
    local frames, said = {}, {}
    if not keep then _G.TippleDB = nil end
    _G.SlashCmdList = {}
    _G.CreateFrame = function() local f = Frame(); frames[#frames + 1] = f; return f end
    _G.C_Timer = { After = function() end }
    _G.UIParent = {}
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
    _G.C_AddOns = { IsAddOnLoaded = function(n) return loaded and loaded[n] or false end }
    _G.GameTooltip = Frame()
    _G.GameTooltip.NineSlice = { SetAlpha = function(self, a) self.alpha = a end }
    _G.ITEM_QUALITY_COLORS = { [4] = { r = 0.6, g = 0.2, b = 0.9 } }
    local ns = {}
    for _, file in ipairs(FILES) do
        assert(loadfile("Tipple/" .. file))("Tipple", ns)
    end
    local function fire(e, arg)
        for _, f in ipairs(frames) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, e, arg) end end
    end
    fire("ADDON_LOADED", "Tipple")
    fire("PLAYER_LOGIN")
    local function heard(text) for _, m in ipairs(said) do if m:find(text, 1, true) then return true end end return false end
    return ns.addon, heard
end

test("on its own everything is on, and the tooltip is dressed", function()
    local addon = Load()
    local db = addon.GetDB()
    assert(db.look and db.edges and db.tipSpec and db.keyTips and db.combineTips)
    assert(GameTooltip.textures and #GameTooltip.textures > 0 and GameTooltip.NineSlice.alpha == 0)
    assert(addon.HandleExtraCommand, "the other files are running")
end)

test("turning the glass off gives the game's border back, and it stays off next time", function()
    local addon = Load()
    SlashCmdList.TIPPLE("look off")
    assert(GameTooltip.NineSlice.alpha == 1)
    for _, t in ipairs(GameTooltip.textures) do assert(t.shown == false) end
    addon = Load(nil, true)
    assert(addon.GetDB().look == false and not GameTooltip.textures)
end)

test("pressing Shift over something builds the tooltip again", function()
    Load()
    local fired = {}
    local frames = {}
    local real = _G.CreateFrame
    _G.CreateFrame = function() local f = Frame(); frames[#frames + 1] = f; return f end
    local ns = {}
    for _, file in ipairs(FILES) do assert(loadfile("Tipple/" .. file))("Tipple", ns) end
    _G.CreateFrame = real
    GameTooltip.IsShown = function() return true end
    GameTooltip.GetItem = function() return "Linen", "item:2589" end
    GameTooltip.GetUnit = function() return nil end
    _G.UnitExists = function() return false end
    local again = 0
    GameTooltip.RefreshData = function() again = again + 1 end
    for _, f in ipairs(frames) do
        if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "MODIFIER_STATE_CHANGED", "LSHIFT", 1) end
    end
    assert(again == 1, again)
end)
test("beside Forever Lazy Tipple stands aside, until the override is ticked", function()
    local addon, heard = Load({ ForeverLazy = true })
    assert(addon.Quiet() and not GameTooltip.textures, "no glass")
    assert(heard("standing aside"))
    SlashCmdList.TIPPLE("has linen")
    assert(heard("/tipple override on"))
    SlashCmdList.TIPPLE("override on")
    assert(not addon.Quiet() and GameTooltip.textures and GameTooltip.NineSlice.alpha == 0, "glass at once")
    SlashCmdList.TIPPLE("override off")
    assert(addon.Quiet() and GameTooltip.NineSlice.alpha == 1)
end)
test("GlassSkin's tooltips are left alone", function()
    _G.GlassSkinDB = nil
    Load({ GlassSkin = true })
    assert(not GameTooltip.textures)
    _G.GlassSkinDB = { windows = { tooltips = false } }
    Load({ GlassSkin = true })
    assert(GameTooltip.textures, "with GlassSkin's tooltips off, mine are on")
    _G.GlassSkinDB = nil
end)

test("an epic item gets its own colour, a plain one Tipple's teal", function()
    local addon = Load()
    local r, g, b = addon.TipColour("quality", 4)
    assert(r == 0.6 and g == 0.2 and b == 0.9)
    assert(addon.TipColour("quality", 1) == nil)
end)

test("the lines' own words speak of /tipple", function()
    local _, heard = Load()
    SlashCmdList.TIPPLE("has")
    assert(heard("/tipple has <part of an item name>"))
    SlashCmdList.TIPPLE("wat")
    assert(heard("/tipple opens the options"))
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)