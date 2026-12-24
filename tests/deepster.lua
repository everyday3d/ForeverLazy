-- Deepster, the damage meter on its own (no game needed): lua tests/deepster.lua
local function Run(withForeverLazy)
    local said, frames, tabs = {}, {}, {}
    local function Frame(kind, name)
        local f = { scripts = {}, events = {}, name = name }
        setmetatable(f, { __index = function(_, k)
            if k == "GetHeight" then return function() return 120 end end
            return function() end
        end })
        f.SetScript = function(self, n, fn) self.scripts[n] = fn end
        f.RegisterEvent = function(self, e) self.events[e] = true end
        f.CreateFontString = function() return Frame() end
        f.CreateTexture = function() return Frame() end
        frames[#frames + 1] = f
        return f
    end
    CreateFrame = Frame
    UIParent = Frame("Frame", "UIParent")
    ChatFrame1 = Frame("Frame", "ChatFrame1")
    NUM_CHAT_WINDOWS = 1
    GetChatWindowInfo = function(i) return i == 1 and tabs[1] or nil end
    FCF_OpenNewWindow = function(n) tabs[1] = n; return ChatFrame1 end
    GetTime = function() return 100 end
    InCombatLockdown = function() return false end
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, line) said[#said + 1] = line end }
    IsAddOnLoaded = function(n) return n == "ForeverLazy" and withForeverLazy end
    C_AddOns, Settings, C_Timer, C_DamageMeter, DeepsterDB, SlashCmdList = nil, nil, nil, nil, nil, {}
    local ns = {}
    for _, file in ipairs({ "Core.lua", "Look.lua", "UpdateCheck.lua", "Meter.lua", "Options.lua" }) do
        assert(loadfile("Deepster/" .. file))("Deepster", ns)
    end
    for _, f in ipairs(frames) do
        if f.events.ADDON_LOADED then f.scripts.OnEvent(f, "ADDON_LOADED", "Deepster") end
    end
    return ns.addon, said, tabs
end

local asked
StaticPopupDialogs = {}
StaticPopup_Show = function(which) asked = which end
local addon, said, tabs = Run(false)
assert(addon.MeterSet and DeepsterDB.meterOn == true, "on from the start")
SlashCmdList.DEEPSTER("on")
assert(tabs[1] == "Meter", "makes the Meter chat tab")
SlashCmdList.DEEPSTER("healing")
assert(DeepsterDB.meterMetric == "healing", "/deeps healing")
-- a raid's worth of players: the wheel moves down the list
local drawn = {}
ChatFrame1.AddMessage = function(_, line) drawn[#drawn + 1] = line end
ChatFrame1.Clear = function() drawn = {} end
Enum = { DamageMeterType = { Dps = 1 }, DamageMeterSessionType = { Current = 1, Overall = 0 } }
local many = {}
for i = 1, 25 do many[i] = { name = "Player" .. i, totalAmount = 1000 - i, amountPerSecond = 1000 - i, classFilename = "MAGE" } end
C_DamageMeter = { GetCombatSessionFromType = function() return { combatSources = many } end }
DeepsterDB.meterMetric = "dps"
addon.MeterScroll(0)
assert(table.concat(drawn, "\n"):find("Player1[^%d]") and drawn[2]:find("25 players"), "starts at the top and says there are more")
addon.MeterScroll(3)
local text = table.concat(drawn, "\n")
assert(text:find("Player4[^%d]") and not text:find("Player1[^%d]") and drawn[1]:find("flmeter:reset") and drawn[2]:find("4%-"), "scrolled down, buttons still first")
addon.MeterScroll(-99)
assert(table.concat(drawn, "\n"):find("Player1[^%d]"), "back to the top")
C_DamageMeter = nil
-- a narrow chat tab: every line stays one line, so the buttons stay in sight
local function Seen(line)
    local w = 0
    line = line:gsub("|TInterface\\Buttons[^:|]*:%d+:(%d+)[^|]*|t", function(n) w = w + tonumber(n); return "" end)
    line = line:gsub("|T.-|t", function() w = w + 14; return "" end)
    line = line:gsub("|H.-|h", ""):gsub("|h", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return w + 8 * #line
end
ChatFrame1.GetWidth = function() return 300 end
ChatFrame1.GetFont = function() return "font", 14, "" end
ChatFrame1.CreateFontString = function()
    local text = ""
    return { SetFont = function() end, Hide = function() end, SetText = function(_, v) text = v end, GetStringWidth = function() return Seen(text) end }
end
ChatFrame1.GetHeight = function() return 120 end
C_DamageMeter = { GetCombatSessionFromType = function() return { combatSources = {
    { name = "Phanshift Forever", totalAmount = 18800, amountPerSecond = 90, classFilename = "DRUID" },
    { name = "Tank", totalAmount = 1900, amountPerSecond = 9, classFilename = "PALADIN" } } } end }
DeepsterDB.meterMetric = "dps"
addon.MeterShow("current")
assert(drawn[1]:find("flmeter:reset"), "buttons first")
for _, line in ipairs(drawn) do assert(Seen(line) <= 296, "wraps: " .. line) end
C_DamageMeter = nil
-- and when the game still wraps a row, the meter takes room away until it does not
local function Bar() for _, l in ipairs(drawn) do local n = 0; for w in l:gmatch("WHITE8X8:10:(%d+)") do n = n + tonumber(w) end; if n > 0 then return n end end return 0 end
C_DamageMeter = { GetCombatSessionFromType = function() return { combatSources = { { name = "Ann", totalAmount = 100, amountPerSecond = 100, classFilename = "MAGE" } } } end }
addon.MeterShow("overall")
local before = Bar()
ChatFrame1.visibleLines = { { IsShown = function() return true end, GetText = function() return "x" end, GetNumLines = function() return 2 end } }
for i = 1, 6 do addon.MeterScroll(0) end
assert(before > 0 and Bar() < before, "shorter after a wrap: " .. before .. " then " .. Bar())
assert(DeepsterDB.meterFit and DeepsterDB.meterFit.wrapped == 1, "noted for bug reports")
ChatFrame1.visibleLines = nil
C_DamageMeter = nil
addon.MeterMenu()
addon.MeterPick("hps")
assert(DeepsterDB.meterMetric == "hps", "picked from the drop-down")
addon.MeterShow("overall")
assert(DeepsterDB.meterSegment == "overall", "the choice in the tab: everything")
addon.MeterShow("current")
assert(DeepsterDB.meterSegment == "current", "and back to this fight")
local cleared = 0
C_DamageMeter = { ResetAllCombatSessions = function() cleared = cleared + 1 end }
addon.MeterAskReset()
assert(asked == "LazyMeter_METER_RESET" or asked == "Deepster_METER_RESET", "Reset asks first")
assert(cleared == 0, "nothing cleared until yes")
StaticPopupDialogs[asked].OnAccept()
assert(cleared == 1, "yes clears the game's meter")
C_DamageMeter = nil
SlashCmdList.DEEPSTER("off")
assert(DeepsterDB.meterOn == false, "/deeps off")
local all = table.concat(said, "\n")
assert(all:find("Deepster:") and not all:find("Forever Lazy") and not all:find("/lazy"), "speaks for itself")
print("ok    Deepster works on its own")

addon, said = Run(true)
assert(not addon.MeterSet, "the meter stays out with Forever Lazy installed")
SlashCmdList.DEEPSTER("on")
assert(table.concat(said, "\n"):find("Forever Lazy is installed"), "and says why")
print("ok    Deepster stays quiet beside Forever Lazy")
