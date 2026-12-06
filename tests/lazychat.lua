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
ChatTypeInfo = { GUILD = { id = 4 }, WHISPER = { id = 7 }, PARTY = { id = 2 }, LOOT = { id = 20 }, SAY = { id = 1 } }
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

test("switching it off asks for a reload", function()
    addon.ChatEnable(false)
    assert(db.chat == nil and said[#said]:find("reload"))
end)

test("the disc picture is there", function()
    local art = io.open("ForeverLazy/media/chat_round.tga", "rb")
    assert(art)
    art:close()
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
