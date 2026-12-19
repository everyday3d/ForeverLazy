-- Cubbyhole (no game needed): lua tests/cubbyhole.lua
local FILES = { "Core.lua", "Box.lua", "UpdateCheck.lua", "Options.lua" }

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local function Thing(name)
    local t = { shown = true, scripts = {}, kids = {}, name = name }
    local methods = {
        CreateTexture = function() return Thing() end, CreateFontString = function() return Thing() end,
        SetScript = function(self, a, v) self.scripts[a] = v end,
        SetPoint = function(self, ...) self.point = { ... } end,
        SetParent = function(self, p) self.parent = p end,
        SetTexture = function(self, v) self.texture = v end,
        SetSize = function(self, w, h) self.w, self.h = w, h end,
        GetWidth = function(self) return self.w or 198 end, GetHeight = function() return 900 end,
        GetCenter = function() return 1500, 800 end,
        GetName = function(self) return self.name end,
        GetChildren = function(self) return (table.unpack or unpack)(self.kids) end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end, IsShown = function(self) return self.shown end,
        IsForbidden = function() return false end, IsProtected = function() return false end,
    }
    return setmetatable(t, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) == "string" and (k:find("^Set%u") or k:find("^Clear") or k:find("^Register") or k:find("^Hook") or k:find("^Enable")) then
            return function() end
        end
        return nil
    end })
end

local function Load(theirs, oneforall)
    local frames, made, said = {}, {}, {}
    _G.CubbyholeDB, _G.ForeverLazyButtonBox, _G.SlashCmdList = nil, theirs, {}
    _G.OneForAllMinimapCollector = oneforall
    _G.CreateFrame = function(_, name) local f = Thing(name); frames[#frames + 1] = f; if name then made[name] = f end; return f end
    _G.UIParent = Thing("UIParent"); _G.UIParent.w = 1600
    _G.Minimap = Thing("Minimap")
    local button = Thing("LibDBIcon10_Thing")
    local pin = Thing("HereBeDragonsPin3")
    Minimap.kids = { button, pin }
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
    _G.C_Timer = { After = function(_, fn) fn() end }
    _G.C_AddOns = { IsAddOnLoaded = function() return false end, GetAddOnMetadata = function() return "0.1.0" end }
    _G.hooksecurefunc = function() end
    local ns = {}
    for _, file in ipairs(FILES) do assert(loadfile("Cubbyhole/" .. file))("Cubbyhole", ns) end
    for _, f in ipairs(frames) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "PLAYER_LOGIN") end end
    local function heard(text) for _, m in ipairs(said) do if m:find(text, 1, true) then return true end end return false end
    return ns.addon, made, button, pin, heard
end

test("it takes the addon buttons and leaves the map pins", function()
    local _, made, button, pin = Load()
    assert(made.CubbyholeButton, "the button is there")
    assert(button.parent == made.CubbyholePanel and pin.parent == nil)
end)

test("/cubby opens and closes it", function()
    local _, made = Load()
    local panel = made.CubbyholePanel
    SlashCmdList.CUBBYHOLE("")
    assert(panel.shown)
    SlashCmdList.CUBBYHOLE("")
    assert(not panel.shown)
end)

test("a skin changes the picture, and gold is the unset one", function()
    local addon, made = Load()
    addon.SetSkin("frost")
    assert(made.CubbyholeButton and addon.GetDB().skin == "frost")
    addon.SetSkin("gold")
    assert(addon.GetDB().skin == nil)
end)

test("Forever Lazy's box on the screen keeps this one out of the way", function()
    local _, made, button, _, heard = Load(Thing("ForeverLazyButtonBox"))
    assert(not made.CubbyholeButton and button.parent == nil and heard("staying out of the way"))
end)

test("OneForAll collecting minimap buttons keeps this one out of the way", function()
    local _, made, button, _, heard = Load(nil, Thing("OneForAllMinimapCollector"))
    assert(not made.CubbyholeButton and button.parent == nil and heard("OneForAll"))
end)

test("OneForAll showing up late: the box lets go of its buttons and hides", function()
    local addon, made, button = Load()
    assert(button.parent == made.CubbyholePanel and made.CubbyholeButton.shown)
    _G.OneForAllMinimapCollector = Thing("OneForAllMinimapCollector")      -- it makes its button a little after login
    addon.Collect()
    assert(not made.CubbyholeButton.shown and not made.CubbyholePanel.shown)
    assert(button.boxX == nil)                                              -- not pulled back into this box
    _G.OneForAllMinimapCollector.shown = false                              -- it is switched off again: the box comes back
    addon.Collect()
    assert(made.CubbyholeButton.shown and button.parent == made.CubbyholePanel)
    _G.OneForAllMinimapCollector = nil
end)

test("right-click opens the menu, its rows change the settings, and right-click closes it", function()
    local addon, made = Load()
    made.CubbyholeButton.scripts.OnClick(made.CubbyholeButton, "RightButton")
    local menu = made.CubbyholeMenu
    assert(menu and menu.shown and not made.CubbyholePanel.shown)
    menu.rows[1].scripts.OnClick(menu.rows[1])
    assert(addon.GetDB().lock == true)
    made.CubbyholeButton.scripts.OnClick(made.CubbyholeButton, "RightButton")
    assert(not menu.shown)
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
