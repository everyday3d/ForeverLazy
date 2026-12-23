-- BoxerUI built-in modules (no game needed): lua tests/boxerui_modules.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function Frame(name)
    return setmetatable({ name = name, shown = true }, { __index = function(t, k) return function(self, ...)
        if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
        if k == "Show" then self.shown = true end
        if k == "Hide" then self.shown = false end
        if k == "SetShown" then self.shown = (...) and true or false end
        if k == "SetParent" then self.parent = (...) end
        if k == "SetEnabled" then self.enabled = (...) end
        if k == "SetText" then self.text = (...) end
        if k == "IsShown" then return self.shown end
        if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
        return self end end })
end
local made = {}
CreateFrame = function(kind, name) local f = Frame(name); f.kind = kind; made[#made + 1] = f; return f end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
UnitName = function() return "Tester" end
local loaded, exists, enabled = {}, {}, {}
C_AddOns = {
    IsAddOnLoaded = function(n) return loaded[n] and true or false end,
    DoesAddOnExist = function(n) return exists[n] and true or false end,
    GetAddOnEnableState = function(_, n) return enabled[n] and 2 or 0 end,
        GetAddOnInfo = function(n) return { loadable = enabled[n] and true or false } end,
}

local function Fresh()
    BoxerUIDB = nil
    SlashCmdList = {}
    SLASH_DEEPSTER1 = nil
    local ns = {}
    assert(loadfile("BoxerUI/Core.lua"))("BoxerUI", ns)
    return ns
end
local function LoadDeepster(ns)
    for _, f in ipairs({ "Core" }) do assert(loadfile("BoxerUI/Modules/Deepster/" .. f .. ".lua"))("BoxerUI", ns) end
end

test("with no separate addon, the built-in copy runs, with a namespace of its own", function()
    local ns = Fresh(); LoadDeepster(ns)
    assert(ns.mods and ns.mods.Deepster and ns.mods.Deepster.addon, "its code ran")
    assert(ns.B.embedded.deepster == true)
    assert(SLASH_DEEPSTER1 == "/deeps" and SlashCmdList.DEEPSTER)
    assert(ns.B.Loaded({ key = "deepster", addon = "Deepster" }), "the window counts it as there")
end)

test("a separate Deepster that is installed and enabled stays in charge", function()
    exists.Deepster, enabled.Deepster = true, true
    local ns = Fresh(); LoadDeepster(ns)
    assert(not (ns.mods and ns.mods.Deepster), "the copy did nothing")
    assert(ns.B.standalone.deepster == true and not ns.B.embedded.deepster)
    exists.Deepster, enabled.Deepster = nil, nil
end)

test("a separate Deepster that is installed but disabled does not block the copy", function()
    exists.Deepster, enabled.Deepster = true, false
    local ns = Fresh(); LoadDeepster(ns)
    assert(ns.mods and ns.mods.Deepster)
    exists.Deepster = nil
end)

test("ticked off in the window, the copy stays out after a /reload", function()
    local ns = Fresh()
    ns.B.SetEmbedded("deepster", false)
    assert(BoxerUIDB.embed.deepster == false)
    -- the next session: same saved settings
    local saved = BoxerUIDB
    local ns2 = {}
    assert(loadfile("BoxerUI/Core.lua"))("BoxerUI", ns2)
    BoxerUIDB = saved
    LoadDeepster(ns2)
    assert(not (ns2.mods and ns2.mods.Deepster))
    assert(not ns2.B.Loaded({ key = "deepster", addon = "Deepster" }))
    ns2.B.SetEmbedded("deepster", true)
    assert(ns2.B.EmbedOn("deepster"))
end)

test("the .toc lists every built-in file and its saved settings", function()
    local f = assert(io.open("BoxerUI/BoxerUI.toc", "rb")); local toc = f:read("*a"); f:close()
    for _, name in ipairs({ "Core", "Look", "Meter", "Options" }) do
        assert(toc:find("Modules\\Deepster\\" .. name .. ".lua", 1, true), name)
    end
    assert(toc:find("## SavedVariables: BoxerUIDB", 1, true) and toc:find("DeepsterDB", 1, true))
end)

test("each built-in module gets its own tab in the window, and its options page is shown inside it", function()
    local ns = Fresh(); LoadDeepster(ns)
    Deepster_Options = Frame("Deepster_Options"); Deepster_Options.shown = false
    for _, f in ipairs({ "Backup", "Profiles", "KeyBind", "Panels", "Window" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
    -- the window needs the other pieces only for the buttons' text
    for _, fn in ipairs({ "PanelsOn", "BarsOn", "PlatesOn", "InfoOn", "CooldownsOn", "TransportOn", "CombatTextOn" }) do ns.B[fn] = ns.B[fn] or function() return false end end
    ns.B.Toggle()
    local tab
    for _, f in ipairs(made) do if f.kind == "Button" and f.text == "Damage meter" and rawget(f, "onOnClick") then tab = f end end
    assert(tab, "a Deepster tab exists (named for what it does: Damage meter)")
    tab.onOnClick(tab)
    assert(Deepster_Options.shown, "its options page is shown")
    local page = Deepster_Options.parent
    assert(page and page ~= UIParent, "inside the window, not on its own")
    local home
    for _, f in ipairs(made) do if f.kind == "Button" and f.text == "Home" then home = f end end
    home.onOnClick(home)
    assert(not Deepster_Options.shown, "back on the home page the options page is hidden")
    Deepster_Options = nil
end)

test("a module that is not built in has no tab", function()
    local ns = Fresh()
    for i = #made, 1, -1 do made[i] = nil end
    for _, f in ipairs({ "Backup", "Profiles", "KeyBind", "Panels", "Window" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
    for _, fn in ipairs({ "PanelsOn", "BarsOn", "PlatesOn", "InfoOn", "CooldownsOn", "TransportOn", "CombatTextOn" }) do ns.B[fn] = ns.B[fn] or function() return false end end
    ns.B.Toggle()
    for _, f in ipairs(made) do assert(not (f.kind == "Button" and f.text == "Damage meter")) end
end)
print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
