-- The shared look and pop-up cards (no game needed): lua tests/look.lua
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function RunTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
local made = {}
local function Stub(kind)
    local f = { kind = kind, shown = true, scripts = {}, text = "", points = 0, w = 100, h = 20 }
    function f:SetShown(v) self.shown = v and true or false end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:SetScript(what, fn) self.scripts[what] = fn end
    function f:SetText(t) self.text = t end
    function f:GetText() return self.text end
    function f:SetSize(w, h) self.w, self.h = w, h end
    function f:SetWidth(w) self.w = w end
    function f:SetHeight(h) self.h = h end
    function f:GetWidth() return self.w end
    function f:GetHeight() return self.h end
    function f:GetStringWidth() return #self.text * 6 end
    function f:GetStringHeight() return 14 * (1 + select(2, self.text:gsub("\n", ""))) end
    function f:CreateTexture() return Stub("texture") end
    function f:CreateFontString() return Stub("fontstring") end
    function f:ClearAllPoints() self.points = 0 end
    function f:SetPoint() self.points = self.points + 1 end
    return setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
end
CreateFrame = function(kind, name) local f = Stub(kind); f.name = name; made[#made + 1] = f; return f end
UIParent = Stub("frame")
GameFontNormal = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
local addon = {}
assert(loadfile("ForeverLazy/Look.lua"))("ForeverLazy", { addon = addon })

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
-- the buttons of a card, by their words
local function ButtonNamed(card, words)
    for _, b in ipairs(card.buttons) do if b:IsShown() and b.label.text == words then return b end end
end

test("a card shows its words and its buttons", function()
    local c = addon.Card({ key = "a", title = "T", sub = "S", text = "body", primary = { "Go" }, quiet = { { "Later" }, { "Never" } } })
    assert(c:IsShown() and c.title.text == "T" and c.sub.text == "S" and c.text.text == "body")
    assert(ButtonNamed(c, "Go") and ButtonNamed(c, "Later") and ButtonNamed(c, "Never"))
    assert(addon.CardShowing("a"))
end)
test("a click runs the action and closes the card", function()
    local ran = 0
    local c = addon.Card({ key = "b", title = "T", primary = { "Go", function() ran = ran + 1 end } })
    ButtonNamed(c, "Go").scripts.OnClick()
    assert(ran == 1 and not c:IsShown() and not addon.CardShowing("b"))
end)
test("a button with no action only closes the card", function()
    local c = addon.Card({ key = "c", title = "T", quiet = { { "Later" } } })
    ButtonNamed(c, "Later").scripts.OnClick()
    assert(not c:IsShown())
end)
test("a failing action does not stop the card closing", function()
    local c = addon.Card({ key = "d", title = "T", primary = { "Go", function() error("boom") end } })
    ButtonNamed(c, "Go").scripts.OnClick()
    assert(not c:IsShown())
end)
test("asking again for the same card changes the card that is showing", function()
    local one = addon.Card({ key = "e", title = "first", quiet = { { "A" }, { "B" } } })
    local two = addon.Card({ key = "e", title = "second", quiet = { { "C" } } })
    assert(one == two and two.title.text == "second")
    assert(ButtonNamed(two, "C") and not ButtonNamed(two, "A") and not ButtonNamed(two, "B"))
end)
test("a card goes away by itself after its seconds, but not one asked for again", function()
    local c = addon.Card({ key = "f", title = "T", seconds = 30 })
    RunTimers()
    assert(not c:IsShown())
    c = addon.Card({ key = "g", title = "T", seconds = 30 })
    addon.Card({ key = "g", title = "T again", seconds = 30 })
    timers[1]()                          -- the first timer is for the first showing: the card was asked for again since
    assert(c:IsShown())
end)
test("the hide hook runs once, and CardHide closes a card", function()
    local n = 0
    local c = addon.Card({ key = "h", title = "T", onHide = function() n = n + 1 end })
    addon.CardHide("h"); addon.CardHide("h")
    assert(n == 1 and not c:IsShown())
end)
test("items show their count only when there are several", function()
    local c = addon.Card({ key = "i", title = "T", items = { { "tex1", 10 }, { "tex2", 1 } } })
    assert(c.items[1].count.text == "10" and c.items[2].count.text == "")
    c = addon.Card({ key = "i", title = "T", items = { { "tex1", 3 } } })
    assert(c.items[1]:IsShown() and not c.items[2]:IsShown())
end)
test("a card with more words is taller", function()
    local short = addon.Card({ key = "j", title = "T", text = "one" })
    local h1 = short:GetHeight()
    local tall = addon.Card({ key = "j", title = "T", text = "one\ntwo\nthree\nfour" })
    assert(tall:GetHeight() > h1, h1 .. " vs " .. tall:GetHeight())
end)
test("a panel is dressed once", function()
    local f = Stub("frame")
    addon.Look.Panel(f); local bg = f.look.bg
    addon.Look.Panel(f)
    assert(f.look.bg == bg)
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
