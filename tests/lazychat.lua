-- LazyChat (no game needed): lua tests/lazychat.lua
local made, hooks, loaded = {}, {}, {}
local function Thing(name, parent)
    local t = { shown = true, scripts = {}, name = name, parent = parent, alpha = 1, lines = {}, w = 460, h = 230 }
    local methods = {
        GetNormalTexture = function() return Thing() end,
        CreateTexture = function() return Thing() end, CreateFontString = function() return Thing() end,
        SetScript = function(self, a, v) self.scripts[a] = v end,
        HookScript = function(self, a, v) self.scripts["hook" .. a] = v end,
        SetPoint = function(self, ...) self.point = { ... } end,
        SetText = function(self, v) self.text = v end,
        SetAlpha = function(self, v) self.alpha = v end,
        SetParent = function(self, p) self.parent = p end,
        SetSize = function(self, w, h) self.w, self.h = w, h end,
        GetWidth = function(self) return self.w end, GetHeight = function(self) return self.h end,
        GetLeft = function() return 100.4 end, GetBottom = function() return 50.6 end,
        GetFrameLevel = function() return 5 end,
        GetFont = function() return "font", 12, "" end,
        SetFont = function(self, _, size) self.size = size end,
        ScrollToBottom = function() end,
        AddMessage = function(self, text) self.lines[#self.lines + 1] = text end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end, IsShown = function(self) return self.shown end,
    }
    return setmetatable(t, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) ~= "string" then return nil end
        for _, verb in ipairs({ "^Set%u", "^Register", "^Enable", "^Clear", "^Start", "^Stop" }) do
            if k:find(verb) then return function() end end
        end
        return nil
    end })
end
local events
CreateFrame = function(_, name, parent)
    local f = Thing(name, parent)
    if name then made[name] = f else events = events or f end
    return f
end
UIParent = Thing("UIParent")
hooksecurefunc = function(target, name, fn) hooks[#hooks + 1] = { target, name, fn } end
C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] end }
GetCVar = function() return "none" end
date = function() return "11:02" end
ChatTypeInfo = { GUILD = { id = 4 }, WHISPER = { id = 7 }, WHISPER_INFORM = { id = 8 }, PARTY = { id = 2 }, LOOT = { id = 20 }, SAY = { id = 1 } }
ChatFrame1 = Thing("ChatFrame1")
ChatFrame1.GetNumMessages = function() return 1 end
ChatFrame1.GetMessageInfo = function() return "earlier", 1, 1, 1, 4 end
ChatFrame1EditBox = Thing("ChatFrame1EditBox")
GeneralDockManager, ChatFrame1ButtonFrame = Thing(), Thing()

local db, said = {}, {}
local addon = { GetDB = function() return db end, Print = function(m) said[#said + 1] = m end }
local ns = { addon = addon, L = function(s) return s end }
assert(loadfile("ForeverLazy/LazyChat.lua"))("ForeverLazy", ns)
local function login() events.scripts.OnEvent(events, "PLAYER_LOGIN") end
local function arrives(text, id)
    for _, h in ipairs(hooks) do if h[2] == "AddMessage" then h[3](ChatFrame1, text, 1, 1, 1, id) end end
end

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function log(i) return made["ForeverLazyChatLog" .. i] end
local function label(i) return made["ForeverLazyChatTab" .. i].label.text end

test("off to start with, the game's chat untouched", function()
    db.chatFont = 18
    login()
    assert(db.chatTextSize == 18 and db.chatFont == nil, "an old size moves to its own name")
    db.chatTextSize = nil
    assert(not addon.ChatRunning() and not made.ForeverLazyChat and ChatFrame1.alpha == 1 and #hooks == 0)
end)

test("stays out of the way of another chat addon", function()
    db.chat, loaded["Prat-3.0"] = true, true
    login()
    assert(not addon.ChatRunning() and said[#said]:find("Prat"))
    loaded["Prat-3.0"] = nil
end)

test("switched on: window made, game's chat unseen, edit box moved in", function()
    login()
    assert(addon.ChatRunning() and made.ForeverLazyChat)
    assert(ChatFrame1.alpha == 0 and GeneralDockManager.parent == made.ForeverLazyChatHidden)
    assert(ChatFrame1EditBox.point[2] == made.ForeverLazyChatType)
    assert(log(1).lines[1] == "earlier" and log(2).lines[1] == "earlier", "what was there comes along, with no new time on it")
    assert(log(1).shown and not log(2).shown)
end)

test("each line lands in General and in its own tab, with the time", function()
    arrives("hello guild", 4)
    arrives("psst", 7)
    arrives("a say", 1)
    arrives("loot!", 20)
    arrives("from an addon", nil)
    assert(#log(1).lines == 6 and log(1).lines[2] == "|cff9a9a9a11:02|r hello guild")
    assert(#log(2).lines == 2 and #log(3).lines == 0 and #log(4).lines == 1 and #log(5).lines == 1)
    GetCVar = function() return "%H:%M " end
    arrives("stamped already", 2)
    assert(log(3).lines[1] == "stamped already")
    GetCVar = function() return "none" end
end)

test("in a dungeon, where the chat type is hidden, party lines are sorted by their colour", function()
    ChatTypeInfo.PARTY = { id = 2, r = 0.667, g = 0.667, b = 1 }
    ChatTypeInfo.INSTANCE_CHAT = { id = 3, r = 1, g = 0.5, b = 0 }
    ChatTypeInfo.GUILD = { id = 4, r = 0.25, g = 1, b = 0.25 }
    issecretvalue = function(v) return v == "hidden" end
    assert(addon.ChatKindByColour(0.667, 0.667, 1) == "party" and addon.ChatKindByColour(1, 0.5, 0) == "party")
    assert(addon.ChatKindByColour(0.25, 1, 0.25) == "guild" and addon.ChatKindByColour(0.3, 0.3, 0.3) == nil)
    assert(addon.ChatKindByColour("hidden", 1, 1) == nil, "a hidden colour is left alone")
    local before = #log(3).lines
    for _, h in ipairs(hooks) do if h[2] == "AddMessage" then h[3](ChatFrame1, "inc", 0.667, 0.667, 1, "hidden") end end
    assert(#log(3).lines == before + 1, "it reaches the Party tab")
    issecretvalue = nil
end)

test("tabs count what has not been seen", function()
    assert(label(4):find("1") and label(2) == "Guild" and label(5) == "Loot", "on General only whispers count")
    addon.ChatPick("whisper")
    assert(label(4) == "Whispers" and log(4).shown and not log(1).shown)
    arrives("raid time", 4)
    arrives("another", 4)
    assert(label(2):find("2"))
    made.ForeverLazyChatTab2.scripts.OnClick()
    assert(addon.ChatCurrent() == "guild" and label(2) == "Guild")
end)

test("a broken message never breaks the game's chat", function()
    local plain = log(1).AddMessage
    log(1).AddMessage = function() error("no") end
    arrives("boom", 4)
    log(1).AddMessage = plain
end)

test("where it is dragged and sized is kept, and can be put back", function()
    local box = made.ForeverLazyChat
    local started = 0
    box.StartMoving = function() started = started + 1 end
    box.scripts.OnDragStart()
    box.w, box.h = 500.2, 260
    box.scripts.OnDragStop()
    assert(started == 1 and db.chatPos[1] == 100 and db.chatPos[2] == 51 and db.chatSize[1] == 500)
    db.chatLock = true
    box.scripts.OnDragStart()
    addon.ChatRefresh()
    assert(started == 1 and not made.ForeverLazyChatGrip.shown)
    addon.ChatReset()
    assert(db.chatPos == nil and box.w == 460)
    db.chatLock = nil
end)

test("the whole window scales, staying put", function()
    local box = made.ForeverLazyChat
    box.SetScale = function(self, v) self.scale = v end
    ChatFrame1EditBox.SetScale = function(self, v) self.scale = v end
    db.chatPos = { 100, 60 }
    addon.ChatScale(1.25)
    assert(db.chatScale == 1.25 and box.scale == 1.25 and ChatFrame1EditBox.scale == 1.25)
    assert(db.chatPos[1] == 80 and db.chatPos[2] == 48, "the same spot on the screen")
    addon.ChatScale(9)
    assert(db.chatScale == 1.8)
    addon.ChatReset()
    assert(db.chatScale == nil and box.scale == 1)
end)

test("text size and background follow the settings", function()
    db.chatTextSize, db.chatAlpha = 28, 0.5
    addon.ChatRefresh()
    assert(log(1).size == 28 and made.ForeverLazyChat.plate.alpha == 0.5)
end)

local clock, sounds = 100, 0
UnitName = function() return "Tank Hanks" end
GetRealmName = function() return "Forever" end
GetTime = function() return clock end
PlaySound = function() sounds = sounds + 1 end
local function tick(seconds) local box = made.ForeverLazyChat; for _ = 1, seconds * 10 do box.scripts.OnUpdate(box, 0.1) end end
local function heard(event, msg, sender) clock = clock + 5; events.scripts.OnEvent(events, event, msg, sender) end

test("the last lines are kept for this character, not Battle.net ones, and no more than 200", function()
    db.chatKept = nil
    arrives("keep me", 4)
    arrives("|Kq1|k says hi", 7)
    local list = db.chatKept["Tank Hanks-Forever"]
    assert(#list == 1 and list[1][1]:find("keep me") and list[1][5] == "guild")
    for i = 1, 230 do arrives("line " .. i, 1) end
    assert(#list == 200 and list[200][1]:find("line 230"))
    db.chatKeep = false
    arrives("not this one", 4)
    assert(list[200][1]:find("line 230"))
    db.chatKeep = nil
end)

test("a whisper or my name sounds and flashes; my own words and longer words do not", function()
    addon.ChatPick("all")
    sounds = 0
    heard("CHAT_MSG_GUILD", "anyone for a run", "Bob")
    heard("CHAT_MSG_GUILD", "a tankard of ale", "Bob")
    heard("CHAT_MSG_SAY", "i am tank hanks", "Tank Hanks-Forever")
    assert(sounds == 0, "nothing for those: " .. sounds)
    heard("CHAT_MSG_GUILD", "hey Tank, you on?", "Bob")
    assert(sounds == 1)
    heard("CHAT_MSG_WHISPER", "psst", "Bob")
    assert(sounds == 2)
    db.chatAlerts = false
    heard("CHAT_MSG_WHISPER", "psst", "Bob")
    assert(sounds == 2)
    db.chatAlerts = nil
    addon.ChatPick("whisper"); addon.ChatPick("guild"); addon.ChatPick("all")
end)

test("it fades when quiet and comes back with a new line or the mouse", function()
    local box = made.ForeverLazyChat
    arrives("something", 1)
    tick(10); assert(box.alpha == 1, "not yet")
    tick(12); assert(box.alpha < 0.3, "faded: " .. box.alpha)
    arrives("wake up", 1)
    tick(2); assert(box.alpha == 1)
    tick(22); assert(box.alpha < 0.3)
    box.IsMouseOver = function() return true end
    tick(2); assert(box.alpha == 1)
    box.IsMouseOver = nil
    db.chatFade = false
    tick(30); assert(box.alpha == 1, "off in the options")
    db.chatFade = nil
end)

test("switching it off asks for a reload", function()
    addon.ChatEnable(false)
    assert(db.chat == nil and said[#said]:find("reload"))
end)

test("the disc picture is there", function()
    local art = io.open("ForeverLazy/media/chat_round.tga", "rb")
    assert(art)
    art:close()
end)

test("after a reload the kept lines come back, marked as earlier", function()
    db = { chat = true, chatHistory = true, chatKept = { ["Tank Hanks-Forever"] = { { "old whisper", 1, 1, 1, "whisper" } } } }
    hooks, events = {}, nil
    local again = { GetDB = function() return db end, Print = function() end }
    assert(loadfile("ForeverLazy/LazyChat.lua"))("ForeverLazy", { addon = again, L = function(s) return s end })
    APP = again
    login()
    assert(log(1).lines[1] == "old whisper" and log(1).lines[2]:find("earlier") and log(4).lines[1] == "old whisper")
end)

test("the Long chat history tick box (chatHistory = true) does not get in the way", function()
    db.chatHistory = true
    arrives("loot with long history on", 20)
    assert(log(5).lines[#log(5).lines]:find("long history on"), "it reaches the Loot tab")
    assert(db.chatHistory == true and type(db.chatKept) == "table")
end)

local function link(name) return "|Hplayer:" .. name .. ":1|h[" .. name .. "]|h" end
local function who(i) return made["ForeverLazyChatWho" .. i] end

test("a tab for each person under Whispers: only their lines, unread counts, reply on a second click, closing", function()
    local a = APP
    a.ChatPick("whisper")
    arrives(link("Bob-Forever") .. " whispers: hi", 7)
    arrives("To " .. link("Amy") .. ": hello", 8)
    arrives(link("Bob-Forever") .. " whispers: you there?", 7)
    assert(who(1).label.text == "All" and who(2).label.text:find("Bob") and who(2).label.text:find("2"), tostring(who(2).label.text))
    assert(who(3).label.text == "Amy", "nothing unread for what I sent")
    who(2).scripts.OnClick(who(2), "LeftButton")
    assert(who(2).label.text == "Bob", "read")
    local bob = log(6)
    assert(bob.shown and not log(4).shown and #bob.lines == 2)
    local sent
    ChatFrame_SendTell = function(n) sent = n end
    who(2).scripts.OnClick(who(2), "LeftButton")
    assert(sent == "Bob-Forever")
    who(2).scripts.OnClick(who(2), "RightButton")
    assert(who(2).label.text == "Amy" and not who(3).shown and log(4).shown, "closed, back to all")
    a.ChatPick("all")
    assert(not who(1).shown and log(1).shown and not log(4).shown)
end)

test("Gabby has no Whispers tab: whispers still show in General, nothing breaks", function()
    db = { chat = true, chatKept = { ["Tank Hanks-Forever"] = { { "old whisper", 1, 1, 1, "whisper" } } } }
    hooks, events = {}, nil
    for k in pairs(made) do made[k] = nil end
    local cb = { GetDB = function() return db end, Print = function() end, chatNoWhispers = true }
    assert(loadfile("ForeverLazy/LazyChat.lua"))("Gabby", { addon = cb, L = function(s) return s end })
    APP = cb
    login()
    assert(made.ForeverLazyChatTab1 and made.ForeverLazyChatTab4 and not made.ForeverLazyChatTab5, "four tabs: General, Guild, Party, Loot")
    assert(made.ForeverLazyChatTab4.label.text == "Loot", made.ForeverLazyChatTab4.label.text)
    assert(log(1).lines[1] == "old whisper", "an old kept whisper still comes back, in General")
    arrives(link("Bob-Forever") .. " whispers: hi", 7)
    arrives("loot!", 20)
    assert(log(1).lines[#log(1).lines - 1]:find("whispers: hi"), "the whisper is in General")
    assert(#log(4).lines == 1, "only the loot is in the Loot tab")
    local before = sounds
    heard("CHAT_MSG_WHISPER", "psst", "Bob")           -- no tab to flash, no error, but the whisper sound still plays
    assert(sounds == before + 1, "the default whisper sound")
    cb.WhisperElsewhere = function() return "Heyo" end
    before = sounds
    heard("CHAT_MSG_WHISPER", "psst", "Bob")
    assert(sounds == before, "Heyo is running: no sound from Gabby")
    heard("CHAT_MSG_GUILD", "hey Tank, you on?", "Bob")
    assert(sounds == before + 1, "my name still sounds")
    cb.ChatPick("whisper"); cb.ChatPick("loot"); cb.ChatPick("all")
    assert(not made.ForeverLazyChatWho1, "no row of people")
end)

test("the standalone Gabby's quiet mode: the shared file does nothing when Forever Lazy is in charge", function()
    local frames, quiet = 0, { GetDB = function() return {} end, Print = function() end, chatQuiet = true }
    local real = CreateFrame
    CreateFrame = function(...) frames = frames + 1; return real(...) end
    local hooked = #hooks
    assert(loadfile("ForeverLazy/LazyChat.lua"))("Gabby", { addon = quiet, L = function(s) return s end })
    CreateFrame = real
    assert(frames == 0 and #hooks == hooked and quiet.ChatEnable == nil, "nothing made, nothing hooked")
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
