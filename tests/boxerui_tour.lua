-- the welcome tour: nothing fades while it is up, and every card has its dog line
local here = arg[0]:match("^(.*)[/\\]") or "."
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok   " .. name) else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local now, frames = 0, {}
local function Frame()
    local f = { shown = true, alpha = 1, scripts = {} }
    return setmetatable(f, { __index = function(_, k)
        if k == "SetScript" then return function(self, what, fn) self.scripts[what] = fn end end
        if k == "SetAlpha" then return function(self, a) self.alpha = a end end
        if k == "SetText" then return function(self, s) self.said = s end end
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "Show" then return function(self) self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end end
        if k == "Hide" then return function(self) self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end end
        if k == "CreateTexture" or k == "CreateFontString" then return function() return Frame() end end
        if type(k) == "string" and k:match("^%u") then return function() end end
    end })
end
UIParent = Frame()
CreateFrame = function(_, name) local f = Frame(); if name then _G[name] = f end; frames[#frames + 1] = f; return f end
GetTime = function() return now end
local B = { DB = function() return {} end }
local woken = 0
local ns = { B = B, mods = { Gabby = { addon = { ChatWake = function() woken = woken + 1 end } } } }
assert(loadfile(here .. "/../BoxerUI/Fade.lua"))("BoxerUI", ns)
local fader = frames[#frames]
assert(loadfile(here .. "/../BoxerUI/Welcome.lua"))("BoxerUI", ns)
local panel = Frame()
_G.BoxerUIRightPanel = panel
local function Run(seconds) for _ = 1, seconds * 20 do now = now + 0.05; fader.scripts.OnUpdate(fader, 0.05) end end

test("a quiet panel fades", function() Run(30); assert(panel.alpha == 0, panel.alpha) end)
test("the tour brings it back and holds it there", function()
    B.Welcome(1)
    assert(B.touring)
    Run(60)
    assert(panel.alpha == 1 and woken > 0, panel.alpha)
end)
test("every card says something", function()
    local card = _G.BoxerUIWelcome
    for i = 1, 9 do B.Welcome(i); assert((card.woof.said or "") ~= "", i) end
end)
test("after the tour it fades as before", function()
    _G.BoxerUIWelcome:Hide()
    assert(not B.touring)
    Run(10); assert(panel.alpha == 1)
    Run(30); assert(panel.alpha == 0, panel.alpha)
end)
print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
