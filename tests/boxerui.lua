-- BoxerUI (no game needed): lua tests/boxerui.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function Frame()
    return setmetatable({}, { __index = function(t, k)
        return function(self, ...)
            if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
            if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
            if k == "Show" then self.shown = true end
            if k == "Hide" then self.shown = false end
            if k == "IsShown" then return self.shown == true end
            if k == "SetText" then self.text = ... end
            if k == "SetEnabled" then self.enabled = ... end
            return t
        end
    end })
end
local frames = {}
CreateFrame = function() local f = Frame(); frames[#frames + 1] = f; return f end
UIParent, UISpecialFrames, SlashCmdList = Frame(), {}, {}
local said = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) said[#said + 1] = s end }
local loaded = { PillboxUF = true, Gabby = true }
C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] end }
local ns = {}
for _, f in ipairs({ "Core", "Panels", "Bars", "Nameplates", "InfoBar", "Cooldowns", "TransportData", "Transport", "CombatText", "Backup", "Profiles", "KeyBind", "Window" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
local B = ns.B
for _, f in ipairs(frames) do if f.onOnEvent then f.onOnEvent(f, "PLAYER_LOGIN") end end

-- stand-ins for two of our addons
local ran = {}
SLASH_PILLBOXUF1 = "/pillbox"; SLASH_PILLBOXUF3 = "/pb"
SlashCmdList.PILLBOXUF = function(msg) ran[#ran + 1] = "pillbox:" .. msg; if msg == "lock" then PillboxUFDB.locked = not PillboxUFDB.locked end end
SLASH_GABBY1 = "/gabby"
SlashCmdList.GABBY = function(msg) ran[#ran + 1] = "gabby:" .. msg end
PillboxUFDB = { locked = true }

test("registers /boxer and /bx", function()
    assert(SlashCmdList.BOXERUI and SLASH_BOXERUI1 == "/boxer" and SLASH_BOXERUI2 == "/bx")
end)
test("knows which modules are installed", function()
    local on = {}
    for _, m in ipairs(B.MODULES) do on[m.key] = B.Loaded(m) end
    assert(on.pillbox and on.gabby and not on.bagtastic and not on.glass)
end)
test("opens a module's options through its own slash command, and only when installed", function()
    for _, m in ipairs(B.MODULES) do if m.key == "gabby" then assert(B.Open(m)) end end
    assert(ran[#ran] == "gabby:")
    for _, m in ipairs(B.MODULES) do if m.key == "bagtastic" then assert(not B.Open(m)) end end
end)
test("layout mode unlocks the frames that can move, and locks them again", function()
    SlashCmdList.BOXERUI("layout")
    assert(PillboxUFDB.locked == false and B.DB().layout == true)
    SlashCmdList.BOXERUI("layout")
    assert(PillboxUFDB.locked == true and B.DB().layout == false)
end)
test("layout mode does not flip a module that is already as wanted", function()
    PillboxUFDB.locked = false
    local n = #ran
    B.SetLayout(true)
    assert(#ran == n and PillboxUFDB.locked == false)
    B.SetLayout(false)
    assert(PillboxUFDB.locked == true)
end)
test("setup sets one look on the modules that have one", function()
    local n = #ran
    local done = B.Setup()
    assert(#done == 1 and done[1] == "Pillbox UF" and ran[#ran] == "pillbox:skin glass" and #ran == n + 1)
end)
test("two bottom panels are made and can be switched off and on", function()
    assert(B.PanelsOn())
    local x, y, w, h = B.PanelRect("left")
    assert(x == 6 and y == 6 and w == 390 and h == 150)
    B.SetPanels(false); assert(not B.PanelsOn())
    B.SetPanels(true); assert(B.PanelsOn())
end)
test("a module is docked into its panel: its saved place and size become the panel's rectangle", function()
    GabbyDB = {}
    GabbyChat = Frame()
    local docked = B.DockAll()
    assert(docked[1] == "Gabby" and #docked == 1)
    assert(GabbyDB.chatPos[1] == 16 and GabbyDB.chatPos[2] == 16)
    assert(GabbyDB.chatSize[1] == 370 and GabbyDB.chatSize[2] == 130)
end)
test("a module that is not installed is not docked", function()
    loaded.Gabby = false
    assert(#B.DockAll() == 0)
    loaded.Gabby = true
end)
test("the window opens and closes", function()
    SlashCmdList.BOXERUI("")
    SlashCmdList.BOXERUI("")
end)
print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
