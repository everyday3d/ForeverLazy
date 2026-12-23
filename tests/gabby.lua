-- Gabby (no game needed): lua tests/gabby.lua
-- The standalone addon's own files (Core, Options) run against stand-ins for the game; the shared chat files have their own tests.
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local handlers, said, shown, allFrames = {}, {}, {}, {}
local function Frame()
    return setmetatable({}, { __index = function(t, k)
        return function(self, ...)
            if k == "SetScript" then
                local ev, fn = ...
                if ev == "OnEvent" then handlers[#handlers + 1] = fn end
                if ev == "OnShow" then self._onshow = fn end
            end
            if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
            if k == "GetChecked" then return self._checked end
            if k == "SetChecked" then self._checked = ... end
            if k == "GetValue" then return self._value or 0 end
            if k == "SetValue" then self._value = ... end
            return t
        end
    end })
end
CreateFrame = function() local f = Frame(); allFrames[#allFrames + 1] = f; return f end
UIParent = Frame()
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) said[#said + 1] = s end }
SlashCmdList = {}
Settings = { RegisterCanvasLayoutCategory = function() return { GetID = function() return 1 end } end, RegisterAddOnCategory = function() end,
    OpenToCategory = function(id) shown[#shown + 1] = id end }
date = os.date
local loadedAddons = {}
C_AddOns = { IsAddOnLoaded = function(n) return loadedAddons[n] end }

local ns = {}
local clock = 100
local function Load(file) assert(loadfile("Gabby/" .. file))("Gabby", ns) end
filters = {}
ChatFrame_AddMessageEventFilter = function(ev, fn) filters[ev] = fn end
GetTime = function() return clock end
UnitName = function() return "Tank" end
Load("Core.lua"); Load("Spam.lua"); Load("Options.lua")
local addon = ns.addon
assert(addon.SPAM_ON == false, "the spam filters are switched off")
addon.SPAM_ON = true   -- the filtering itself is still tested
-- the spam filter is asked by Gabby's window, never registered on the game's chat
assert(next(filters) == nil, "no message filter may be put on the game's chat")
filters.CHAT_MSG_CHANNEL, filters.CHAT_MSG_WHISPER = addon.SpamFilter, addon.SpamFilter
local function Fire(event, ...) for _, h in ipairs(handlers) do h(nil, event, ...) end end

test("the shared files' words are changed to Gabby's own", function()
    assert(addon.Reword("/lazy chat preset") == "/gabby preset")
    assert(addon.Reword("Forever Lazy: chat tabs") == "Gabby: chat tabs")
    assert(ns.L == addon.Reword and addon.Reword(nil) == nil)
    addon.Print("try /lazy chat copy")
    assert(said[#said]:find("Gabby:") and said[#said]:find("/gabby copy"))
end)

test("first run: the window is on, settings are kept in GabbyDB", function()
    Fire("ADDON_LOADED", "Gabby")
    assert(GabbyDB and GabbyDB.chat == true and GabbyDB.setUp)
    assert(addon.GetDB() == GabbyDB and addon.GetRoot() == GabbyDB)
    GabbyDB.chat = false
    Fire("ADDON_LOADED", "SomethingElse")
    assert(GabbyDB.chat == false, "a later start does not turn it back on")
end)

test("a whisper addon like Heyo is noticed", function()
    assert(addon.WhisperElsewhere() == nil)
    loadedAddons.Heyo = true
    assert(addon.WhisperElsewhere() == "Heyo")
    loadedAddons.Heyo = nil
end)

test("no Forever Lazy: not quiet", function() assert(addon.chatQuiet == nil) end)

test("/gabby opens the options, and commands reach the shared handler", function()
    SlashCmdList.GABBY("")
    assert(shown[#shown] == 1)
    local got
    function addon:HandleExtraCommand(cmd, rest) got = { cmd, rest } end
    SlashCmdList.GABBY("words one, two")
    assert(got and got[1] == "chat" and got[2] == "words one, two")
    local enabled
    addon.ChatEnable = function(v) enabled = v end
    SlashCmdList.GABBY("on")
    assert(enabled == true)
    SlashCmdList.GABBY("off")
    assert(enabled == false)
end)

test("the options page builds and shows the saved choices", function()
    local page
    for _, f in ipairs(allFrames) do if rawget(f, '_onshow') then page = f end end
    assert(page, 'the page waits for its first show')
    GabbyDB.chatTimes = false
    page._onshow()
    page._onshow()   -- shown again: no second build, no error
    addon.OptionsRefresh()
    assert(GabbyDB.chatTimes == false)
end)

test("gold sellers are caught, however they spell it", function()
    local spam = {
        "WTS cheap gold www.goldzone.com 0.05$ per 1k instant delivery",
        "|cff00ff00G.O.L.D|r 1k = 5 USD, safe and fast delivery, paypal ok",
        "buy g0ld cheap at best-gold dot com, live support 24/7",
        "Power leveling 1-60 cheap, paypal, discount code WOW10",
        "BUY GOLD, only $12 per 10k, trusted, in stock",
    }
    for _, s in ipairs(spam) do
        local pts = addon.SpamScore(s)
        assert(pts >= 3, "should be spam (" .. pts .. "): " .. s)
    end
end)

test("normal talk and trade lines are left alone", function()
    local fine = {
        "WTS [Linen Cloth] x40 cheap, whisper me",
        "LFM Deadmines, need tank and healer, fast run please",
        "anyone selling a stack of Copper Ore? what is your price",
        "I need 50 gold for my mount, can anyone help",
        "the delivery quest in Stormwind is bugged for me",
        "WTB Thunderfury, paying well in gold",
        "neuro mage looking for a group, safe route to the mine?",
        "bus drivers at 12:45, usd is not a word here",
    }
    for _, s in ipairs(fine) do
        local pts = addon.SpamScore(s)
        assert(pts < 3, "should be fine (" .. pts .. "): " .. s)
    end
end)

test("the spam filters are a beta feature: off until turned on", function()
    local f = filters.CHAT_MSG_CHANNEL
    assert(f, "the filter is there")
    GabbyDB.spam = nil
    assert(f(nil, "CHAT_MSG_CHANNEL", "WTS cheap gold www.goldzone.com 0.05$ per 1k instant delivery", "Seller-Forever") == false, "off by default")
    SlashCmdList.GABBY("spam on")
    assert(GabbyDB.spam == true)
end)

test("the filter drops spam in public chat and counts it", function()
    local f = filters.CHAT_MSG_CHANNEL
    local drop = f(nil, "CHAT_MSG_CHANNEL", "WTS cheap gold www.goldzone.com 0.05$ per 1k instant delivery", "Seller-Forever")
    assert(drop == true and addon.SpamCounts().gold == 1 and #addon.SpamBlocked() == 1)
    assert(f(nil, "CHAT_MSG_CHANNEL", "hello everyone, how are you", "Bob-Forever") == false)
end)

test("never filters me, a friend, or a group member; whispers only for gold", function()
    local f, ad = filters.CHAT_MSG_CHANNEL, "WTS cheap gold www.goldzone.com 0.05$ per 1k instant delivery"
    assert(f(nil, "CHAT_MSG_CHANNEL", ad, "Tank-Forever") == false, "my own line")
    C_FriendList = { IsFriend = function(g) return g == "Player-1-FRIEND" end }
    assert(f(nil, "CHAT_MSG_CHANNEL", ad, "Pal-Forever", "", "", "", "", 0, 1, "", 0, 5, "Player-1-FRIEND") == false, "a friend")
    C_FriendList = nil
    UnitInParty = function(n) return n == "Mate" end
    assert(f(nil, "CHAT_MSG_CHANNEL", ad, "Mate-Forever") == false, "a group member")
    UnitInParty = nil
    assert(filters.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", ad, "Seller-Forever") == true, "a gold whisper from a stranger")
    assert(filters.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", "same long line said again and again", "Bob") == false)
    assert(filters.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", "same long line said again and again", "Bob") == false, "repeats are not checked in whispers")
end)

test("the same message again within a minute is dropped, later it is let through", function()
    local f = filters.CHAT_MSG_CHANNEL
    local line = "LFM Ragefire Chasm, need two more, whisper me"
    assert(f(nil, "CHAT_MSG_CHANNEL", line, "A-Forever") == false)
    clock = clock + 20
    assert(f(nil, "CHAT_MSG_CHANNEL", line, "B-Forever") == true, "said again by someone else")
    clock = clock + 90
    assert(f(nil, "CHAT_MSG_CHANNEL", line, "A-Forever") == false, "a minute and a half later")
    GabbyDB.spamRepeats = false
    assert(f(nil, "CHAT_MSG_CHANNEL", line, "A-Forever") == false, "switched off")
    GabbyDB.spamRepeats = nil
end)

test("my own blocked words, and the master switches", function()
    local f = filters.CHAT_MSG_CHANNEL
    GabbyDB.spamWords, GabbyDB.spamWordsOn = "chuck norris, rickroll", true
    assert(f(nil, "CHAT_MSG_CHANNEL", "Chuck Norris facts incoming", "X-Forever") == true)
    assert(f(nil, "CHAT_MSG_CHANNEL", "a nice day", "X-Forever") == false)
    GabbyDB.spamWordsOn = nil
    assert(f(nil, "CHAT_MSG_CHANNEL", "Chuck Norris facts again", "X-Forever") == false, "off")
    GabbyDB.spamGold = false
    assert(f(nil, "CHAT_MSG_CHANNEL", "WTS cheap gold www.goldzone.com 0.05$ per 1k instant delivery", "Y-Forever") == false, "gold filter off")
    GabbyDB.spamGold = nil
    GabbyDB.spam = nil
    assert(f(nil, "CHAT_MSG_CHANNEL", "WTS cheap gold www.goldzone.com 0.05$ per 1k instant delivery", "Z-Forever") == false, "all off")
    SlashCmdList.GABBY("spam off")
    assert(GabbyDB.spam == nil)
end)

test("a seller caught twice is blocked from then on; Ctrl+right-click blocks by hand; 'Not spam' undoes it", function()
    local f = filters.CHAT_MSG_CHANNEL
    GabbyDB.spam = true
    local ad = "WTS cheap gold www.goldzone.com 0.05$ per 1k instant delivery"
    assert(f(nil, "CHAT_MSG_CHANNEL", ad, "Sally-Forever") == true)
    assert(f(nil, "CHAT_MSG_CHANNEL", "totally normal hello there friend", "Sally-Forever") == false, "one strike is not enough")
    assert(f(nil, "CHAT_MSG_CHANNEL", ad .. " again", "Sally-Forever") == true)
    assert(f(nil, "CHAT_MSG_CHANNEL", "now something innocent here", "Sally-Forever") == true, "after two, everything from them goes")
    assert(f(nil, "CHAT_MSG_WHISPER", "psst innocent", "Sally-Forever") == true, "whispers too")
    addon.SpamAllow("Sally-Forever")
    assert(f(nil, "CHAT_MSG_CHANNEL", ad, "Sally-Forever") == false, "allowed means never filtered")
    addon.SpamBlockName("Tim-Forever")
    assert(f(nil, "CHAT_MSG_CHANNEL", "lovely weather in the barrens today", "Tim-Forever") == true, "blocked by hand")
    SlashCmdList.GABBY("spam allow Tim")
    assert(f(nil, "CHAT_MSG_CHANNEL", "lovely weather in the barrens today again", "Tim-Forever") == false)
    GabbyDB.spam = nil
end)

test("the blocked list window builds", function()
    GabbyDB.spam = true
    SlashCmdList.GABBY("spam")
    GabbyDB.spam = nil
end)
test("a hidden (secret) message is left alone", function()
    issecretvalue = function(v) return v == "hidden" end
    assert(filters.CHAT_MSG_CHANNEL(nil, "CHAT_MSG_CHANNEL", "hidden", "A") == false)
    issecretvalue = nil
end)
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
