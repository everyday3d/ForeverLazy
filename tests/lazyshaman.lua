-- LazyShaman on its own (no game needed): lua tests/lazyshaman.lua
GetTime = function() return 1000 end
unpack = table.unpack
InCombatLockdown = function() return false end
UnitClass = function() return "SHAMAN", "SHAMAN" end
local function Frame(name)
    local f = { shown = true, attrs = {}, scripts = {}, name = name }
    f.SetAttribute = function(self, k, v) self.attrs[k] = v end
    f.SetText = function(self, t) self.text = t end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self) self.shown = false end
    f.SetShown = function(self, v) self.shown = v and true or false end
    f.IsShown = function(self) return self.shown end
    f.SetScript = function(self, w, fn) self.scripts[w] = fn end
    f.HookScript = f.SetScript
    f.SetChecked = function(self, v) self.checked = v end
    f.CreateFontString = function() return Frame() end
    f.CreateTexture = function() return Frame() end
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
    if name then _G[name] = f end
    return f
end
local made = {}
CreateFrame = function(_, name, parent)
    local f = Frame(name)
    f.parent = parent
    f.GetParent = function(self) return self.parent end
    made[#made + 1] = f
    return f
end
UIParent, GameTooltip = Frame(), Frame()
local said = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, line) said[#said + 1] = line end }
local foreverLazy = false
C_AddOns = { IsAddOnLoaded = function(n) return n == "ForeverLazy" and foreverLazy end }
GetNumSpellTabs = function() return 1 end
GetSpellTabInfo = function() return "x", "y", 0, 2 end
GetSpellBookItemName = function(i) return ({ "Searing Totem", "Rockbiter Weapon" })[i] end
SlashCmdList = {}

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function Load()
    local ns = {}
    for _, file in ipairs({ "LazyShaman/Core.lua", "ForeverLazy/Shaman.lua", "LazyShaman/Options.lua" }) do
        assert(loadfile(file))("LazyShaman", ns)
    end
    for _, f in ipairs(made) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "ADDON_LOADED", "LazyShaman") end end
    return ns.addon
end

test("with Forever Lazy installed it builds nothing and takes no command of the shared file", function()
    foreverLazy = true
    local addon = Load()
    assert(addon.Shaman == nil and addon.ShamanRefresh == nil and addon.HandleExtraCommand == nil)
    addon.Command("all")
    assert(said[#said]:find("staying out of the way"))
    LazyShaman_Options.scripts.OnShow()
    foreverLazy, made = false, {}
end)

test("on its own: the totem bar is on at once, under its own names", function()
    local addon = Load()
    assert(LazyShamanDB.shamTotemBar == true)
    LazyShamanDB.shamFold = false
    addon.ShamanRefresh()
    assert(LazyShaman_Shaman.shown and LazyShaman_Totem2.attrs.macrotext1 == "/cast Searing Totem")
    assert(LazyShaman_DropTotems.attrs.macrotext1:find("Searing Totem"))
    assert(not _G.ForeverLazy_Shaman and BINDING_NAME_ == nil)
    assert(_G["BINDING_NAME_CLICK LazyShaman_DropTotems:LeftButton"])
end)

test("its commands and options say its own name", function()
    local addon = ({ Load() })[1]
    addon.Command("all")
    assert(said[#said] and table.concat(said, "\n"):find("LazyShaman:|r shaman helpers: 8 of 8 on (/ls all|off, or its options page)", 1, true), table.concat(said, "\n"))
    addon.Command("off")
    assert(LazyShamanDB.shamTotemBar == nil)
    LazyShaman_Options.scripts.OnShow()
    addon.Command("lock")
    assert(LazyShamanDB.shamLocked == true)
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
