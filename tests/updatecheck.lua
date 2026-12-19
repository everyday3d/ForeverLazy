-- The version line in the options and the newer-version note (no game needed): lua tests/updatecheck.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local sent, prefixes, handler, timers = {}, {}, nil, {}
local meta = { Version = "0.1.1", Title = "LazyShaman" }
GetAddOnMetadata = function(_, key) return meta[key] end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(p) prefixes[#prefixes + 1] = p end,
    SendAddonMessage = function(p, m, c) sent[#sent + 1] = { p, m, c } end,
}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
UnitName = function() return "Me" end
IsInGroup = function() return true end
IsInRaid = function() return false end
IsInGuild = function() return false end
local frame = { RegisterEvent = function() end, SetScript = function(self, what, fn) if what == "OnEvent" then handler = fn end end }
CreateFrame = function() return frame end

local said = {}
local function Load(ns)
    local chunk = assert(loadfile("ForeverLazy/UpdateCheck.lua"))
    chunk("LazyShaman", ns)
end

local ns = { addon = { Print = function(m) said[#said + 1] = m end } }
Load(ns)
local addon = ns.addon

test("it says which version is running", function()
    local first, second = addon.UpdateLines()
    assert(first == "LazyShaman 0.1.1 is running.", first)
    assert(second:find("No newer version seen", 1, true), second)
end)

test("it registers its prefix and says its own name and version to the group", function()
    assert(prefixes[1] == "FLUPD")
    handler(frame, "GROUP_ROSTER_UPDATE")
    for _, fn in ipairs(timers) do fn() end
    assert(#sent == 1 and sent[1][2] == "LazyShaman=0.1.1" and sent[1][3] == "PARTY", tostring(sent[1] and sent[1][2]))
end)

test("a newer version from someone else is shown, once, in chat", function()
    handler(frame, "CHAT_MSG_ADDON", "FLUPD", "LazyShaman=0.1.2", "PARTY", "Bob-Realm")
    handler(frame, "CHAT_MSG_ADDON", "FLUPD", "LazyShaman=0.1.2", "PARTY", "Cy-Realm")
    local running, other, who = addon.UpdateNow()
    assert(running == "0.1.1" and other == "0.1.2" and who == "Bob", tostring(other) .. " " .. tostring(who))
    local first, second = addon.UpdateLines()
    assert(second:find("Update available: 0.1.2", 1, true) and second:find("Bob has it", 1, true), second)
    assert(#said == 1, #said)
end)

test("another addon's version, an older one and my own message change nothing", function()
    handler(frame, "CHAT_MSG_ADDON", "FLUPD", "Bagtastic=9.9.9", "PARTY", "Bob-Realm")
    handler(frame, "CHAT_MSG_ADDON", "FLUPD", "LazyShaman=0.0.9", "PARTY", "Dee-Realm")
    handler(frame, "CHAT_MSG_ADDON", "FLUPD", "LazyShaman=5.0.0", "PARTY", "Me-Realm")
    handler(frame, "CHAT_MSG_ADDON", "OTHER", "LazyShaman=5.0.0", "PARTY", "Eve-Realm")
    local _, other = addon.UpdateNow()
    assert(other == "0.1.2", tostring(other))
end)

test("versions compare by number, not by text", function()
    assert(addon.UpdateCompare("0.10.0", "0.9.0") == 1)
    assert(addon.UpdateCompare("0.52.8", "0.52.8") == 0)
    assert(addon.UpdateCompare("0.52", "0.52.1") == -1)
end)

test("an addon with its own version note only borrows the lines", function()
    local own = { addon = { loaded = { ["Version.lua"] = true }, newerVersion = "0.4.0", newerFrom = "Zed", Print = print } }
    local before = #prefixes
    Load(own)
    assert(#prefixes == before, "it registered a second prefix")
    local running, other, who = own.addon.UpdateNow()
    assert(running == "0.1.1" and other == "0.4.0" and who == "Zed")
end)

test("an options page row draws two lines and refreshes when shown", function()
    local made = {}
    local function Str() local s = { text = "" }; function s:SetPoint() end; function s:SetJustifyH() end; function s:SetWidth() end
        function s:SetText(t) self.text = t end; made[#made + 1] = s; return s end
    local shown
    local parent = { CreateFontString = function() return Str() end, HookScript = function(_, what, fn) if what == "OnShow" then shown = fn end end }
    local h = addon.UpdateRow(parent, 16, -10, 400)
    assert(h > 0 and #made == 2)
    assert(made[1].text == "LazyShaman 0.1.1 is running.", made[1].text)
    meta.Version = "0.1.1"
    shown()
    assert(made[2].text:find("Update available", 1, true))
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
