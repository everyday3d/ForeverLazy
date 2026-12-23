-- Gabby's chat window (no game needed): lua tests/gabby_window.lua
local made, hooks, loaded = {}, {}, {}
local function Thing(name, parent)
    local t = { shown = true, scripts = {}, name = name, parent = parent, alpha = 1, lines = {}, w = 520, h = 230, text = "", offset = 0 }
    local methods = {
        GetNormalTexture = function() return Thing() end,
        CreateTexture = function() return Thing() end, CreateFontString = function() return Thing() end,
        SetScript = function(self, a, v) self.scripts[a] = v end,
        HookScript = function(self, a, v) self.scripts["hook" .. a] = v end,
        SetPoint = function(self, ...) self.point = { ... } end,
        SetText = function(self, v) self.text = v end, GetText = function(self) return self.text end,
        SetAlpha = function(self, v) self.alpha = v end,
        SetParent = function(self, p) self.parent = p end,
        SetSize = function(self, w, h) self.w, self.h = w, h end,
        GetWidth = function(self) return self.w end, GetHeight = function(self) return self.h end,
        GetLeft = function() return 100.4 end, GetBottom = function() return 50.6 end,
        GetFrameLevel = function() return 5 end,
        GetFont = function() return "font", 12, "" end,
        SetFont = function(self, _, size) self.size = size end,
        ScrollToBottom = function(self) self.offset = 0 end, ScrollToTop = function() end, ScrollUp = function() end, ScrollDown = function() end,
        GetScrollOffset = function(self) return self.offset end,
        AddMessage = function(self, text, r, g, b) self.lines[#self.lines + 1] = text; self.colours = self.colours or {}; self.colours[#self.lines] = { r, g, b } end,
        GetNumMessages = function(self) return #self.lines end,
        GetMessageInfo = function(self, i) local c = self.colours and self.colours[i] or {}; return self.lines[i], c[1], c[2], c[3] end,
        Clear = function(self) self.lines = {}; self.colours = {} end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end, IsShown = function(self) return self.shown end,
        SetChecked = function(self, v) self.checked = v end, GetChecked = function(self) return self.checked end,
        Click = function(self, ...) if self.scripts.OnClick then self.scripts.OnClick(self, ...) end end,
        SetFocus = function(self) self.focus = true end, ClearFocus = function(self) self.focus = false end, HasFocus = function(self) return self.focus end,
        HighlightText = function() end,
        GetScale = function() return 1 end,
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
UnitName = function() return "Tank Hanks" end
GetRealmName = function() return "Forever" end
local now = 1000
GetTime = function() return now end
sounds = 0
PlaySound = function() sounds = sounds + 1 end
ChatTypeInfo = { GUILD = { id = 4 }, PARTY = { id = 2 }, SAY = { id = 1 }, LOOT = { id = 20 }, SYSTEM = { id = 9 } }
ChatFrame1 = Thing("ChatFrame1")
ChatFrame1.GetNumMessages = function() return 0 end
ChatFrame1EditBox = Thing("ChatFrame1EditBox")
GeneralDockManager, ChatFrame1ButtonFrame = Thing(), Thing()
channels = { [2] = "Trade - City", [4] = "LookingForGroup", [1] = "General - Elwynn" }
GetChannelName = function(n) return n, channels[n] end

local db = { chat = true }
local said = {}
local addon = { GetDB = function() return db end, Print = function(m) said[#said + 1] = m end, WhisperElsewhere = function() return nil end }
local ns = { addon = addon, L = function(s) return s end }
assert(loadfile("Gabby/Window.lua"))("Gabby", ns)

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function login() events.scripts.OnEvent(events, "PLAYER_LOGIN") end
local function arrives(text, id, r, g, b)
    for _, h in ipairs(hooks) do if h[2] == "AddMessage" then h[3](ChatFrame1, text, r or 1, g or 1, b or 1, id) end end
end
local function heard(event, msg, sender) events.scripts.OnEvent(events, event, msg, sender) end
local function tab(i) return made["GabbyChatTab" .. i] end
local function label(i) return tab(i).label.text end
local function lines(i) return tab(i).log and tab(i).log.lines end
local function allTabs() for _, id in ipairs({ "lfg", "loot", "mentions" }) do addon.ChatTabSet(id, true) end end
local function tick(dt) made.GabbyChat.scripts.OnUpdate(made.GabbyChat, dt) end

test("starts with the usual tabs, and no Whispers tab", function()
    login()
    assert(addon.ChatRunning() and made.GabbyChat)
    local names = {}
    for i = 1, 8 do if tab(i) and tab(i).shown then names[#names + 1] = label(i) end end
    assert(table.concat(names, ",") == "General,Guild,Party,Trade", "only four tabs to begin with: " .. table.concat(names, ","))
    assert(not addon.ChatTabIsOn("lfg") and not addon.ChatTabIsOn("loot") and not addon.ChatTabIsOn("mentions"))
    -- the rest are optional: turn them on for the tests that follow
    for _, id in ipairs({ "lfg", "loot", "mentions" }) do addon.ChatTabSet(id, true) end
    names = {}
    for i = 1, 8 do if tab(i) and tab(i).shown then names[#names + 1] = label(i) end end
    assert(table.concat(names, ",") == "General,Guild,Party,Trade,LFG,Loot,Mentions", table.concat(names, ","))
end)

test("lines are sorted into tabs: guild, trade channel, LFG channel, loot, mentions", function()
    arrives("hello guild", 4)
    arrives("|Hchannel:channel:2|h[2. Trade - City]|h |Hplayer:Bob:1|h[Bob]|h: selling a sword", 1)
    arrives("|Hchannel:channel:4|h[4. LookingForGroup]|h |Hplayer:Amy:1|h[Amy]|h: LFM RFC", 1)
    arrives("you receive loot", 20)
    arrives("|Hplayer:Bob:1|h[Bob]|h says: hey Tank, you there?", 1)
    arrives("|Hplayer:Tank:1|h[Tank]|h says: my own words only", 1)
    local all, guild, party, trade, lfg, loot, mentions = lines(1), lines(2), lines(3), lines(4), lines(5), lines(6), lines(7)
    assert(#all == 6, #all)
    assert(#guild == 1 and #party == 0 and #trade == 1 and trade[1]:find("selling a sword"))
    assert(#lfg == 1 and lfg[1]:find("LFM RFC") and #loot == 1)
    assert(#mentions == 1 and mentions[1]:find("hey Tank"), "only a line that names me; my own name as speaker does not count")
end)

test("unread counts: mentions always, other tabs only away from General", function()
    assert(label(7):find("1"), label(7))
    assert(label(2) == "Guild" and label(4) == "Trade", "on General only mentions count")
    made.GabbyChat.scripts.OnUpdate = made.GabbyChat.scripts.OnUpdate
    addon.ChatPick("mentions")
    assert(label(7) == "Mentions")
    arrives("a guild line while on mentions", 4)
    assert(label(2):find("1"), label(2))
    addon.ChatPick("guild"); assert(label(2) == "Guild")
    addon.ChatPick("all")
end)

test("a tab can be turned off: its lines stay in General; turned on again it is back in place", function()
    addon.ChatPick("all")
    assert(addon.ChatTabIsOn("guild") and addon.ChatTabIsOn("trade"))
    addon.ChatTabSet("guild", false)
    assert(not addon.ChatTabIsOn("guild"))
    local names = {}
    for i = 1, 8 do if tab(i) and tab(i).shown then names[#names + 1] = label(i) end end
    assert(table.concat(names, ",") == "General,Party,Trade,LFG,Loot,Mentions", table.concat(names, ","))
    local before = #lines(1)
    arrives("guild line while the tab is off", 4)
    assert(#lines(1) == before + 1 and lines(1)[#lines(1)]:find("while the tab is off"), "General still gets it")
    addon.ChatTabSet("guild", true)
    names = {}
    for i = 1, 8 do if tab(i) and tab(i).shown then names[#names + 1] = label(i) end end
    assert(table.concat(names, ",") == "General,Guild,Party,Trade,LFG,Loot,Mentions", table.concat(names, ","))
    -- a default tab that was removed comes back in its usual spot
    local list = addon.GetDB().cbTabs
    for i, s in ipairs(list) do if s.id == "party" then table.remove(list, i) break end end
    addon.ChatTabSet("party", true)
    assert(addon.ChatTabIsOn("party"))
    names = {}
    for i = 1, 8 do if tab(i) and tab(i).shown then names[#names + 1] = label(i) end end
    assert(table.concat(names, ",") == "General,Guild,Party,Trade,LFG,Loot,Mentions", table.concat(names, ","))
end)

test("my own colour for a kind of message", function()
    db.cbColours = { guild = { 0.1, 0.9, 0.2 } }
    arrives("coloured guild", 4, 0.25, 1, 0.25)
    local c = tab(2).log.colours[#tab(2).log.lines]
    assert(c[1] == 0.1 and c[2] == 0.9 and c[3] == 0.2)
    db.cbColours = nil
end)

test(":skull: becomes the raid mark picture", function()
    arrives("look at :skull: there", 1)
    local l = lines(1)[#lines(1)]
    assert(l:find("UI%-RaidTargetingIcon_8") and not l:find(":skull:"), l)
end)

test("typing :star: goes out as the game's own {star}", function()
    local eb = ChatFrame1EditBox
    eb.text = "pull :star: first"
    eb.GetText = function(self) return self.text end
    eb.SetText = function(self, v) self.text = v end
    eb.scripts.hookOnTextChanged(eb, true)
    assert(eb.text == "pull {star} first", eb.text)
end)

test("search shows only matching lines", function()
    addon.ChatPick("all")
    local sb = made.GabbySearch
    assert(not sb.shown, "the search box waits")
    made.GabbyFind.scripts.OnClick()
    assert(sb.shown, "Find opens it")
    sb.text = "sword"
    sb.scripts.OnTextChanged(sb, true)
    local res = made.GabbyChatLogResults
    assert(res and #res.lines == 1 and res.lines[1]:find("selling a sword"), res and #res.lines)
    sb.text = "zzz"
    sb.scripts.OnTextChanged(sb, true)
    assert(res.lines[1]:find("nothing found"))
    sb.text = ""
    sb.scripts.OnTextChanged(sb, true)
    sb.scripts.OnEscapePressed(sb)
    assert(not sb.shown, "Escape closes it")
end)

test("Copy gives the tab's text without colours and links", function()
    local text = addon.ChatTabText("trade")
    assert(text:find("selling a sword") and not text:find("|H"), text)
end)

test("Latest: shown when scrolled up, counts new lines, jumps back", function()
    local lg = tab(1).log
    local latest = made.GabbyLatest
    lg.offset = 5
    tick(0.3)
    assert(latest.shown, "shown while scrolled up")
    arrives("something new", 1)
    tick(0.3)
    assert(latest.label.text:find("+1"), latest.label.text)
    latest.scripts.OnClick(latest)
    assert(lg.offset == 0 and not latest.shown)
    tick(0.3)
    assert(not latest.shown)
end)

test("a new tab: plus button, editor, choose sources, done", function()
    made.GabbyPlus.scripts.OnClick()
    local ed = made.GabbyTabEditor
    assert(ed and ed.shown and #db.cbTabs == 8)
    made.GabbyTabName.text = "Quests"
    for _, c in ipairs(ed.checks) do if c.key == "system" then c.checked = true end end
    ed.done.scripts.OnClick()
    assert(label(8) == "Quests", label(8))
    arrives("Quest completed: Wolves", 9)
    assert(#lines(8) == 1 and lines(8)[1]:find("Quest completed"), "system lines land in the new tab")
    assert(#lines(3) == 0)
    addon.ChatResetTabs()
    assert(#db.cbTabs == 7)
    allTabs()
end)

test("the whole window hides when quiet and comes back with a new line", function()
    local box = made.GabbyChat
    box.alpha = 1
    for _ = 1, 20 do tick(1) end          -- 20 quiet seconds
    assert(box.alpha < 0.05, "hidden: " .. box.alpha)
    arrives("a line wakes it", 1)
    for _ = 1, 6 do tick(0.2) end
    assert(box.alpha > 0.9, "back: " .. box.alpha)
    db.chatHideIdle = false
    for _ = 1, 40 do tick(1) end
    assert(box.alpha > 0.15 and box.alpha < 0.3, "only dimmed: " .. box.alpha)
    db.chatHideIdle = nil
    arrives("wake", 1); for _ = 1, 6 do tick(0.2) end
end)

test("in combat it fades when that option is on", function()
    local box = made.GabbyChat
    db.chatCombatFade = true
    events.scripts.OnEvent(events, "PLAYER_REGEN_DISABLED")
    for _ = 1, 10 do tick(0.5) end
    assert(box.alpha < 0.3, "faded in combat: " .. box.alpha)
    events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
    arrives("wake", 1)
    for _ = 1, 10 do tick(0.5) end
    assert(box.alpha > 0.9)
    db.chatCombatFade = nil
end)

test("a name said in a channel makes the sound and flashes Mentions; whispers sound unless Heyo is on", function()
    sounds = 0
    heard("CHAT_MSG_GUILD", "anyone for a run", "Bob")
    assert(sounds == 0)
    heard("CHAT_MSG_GUILD", "hey Tank, you on?", "Bob")
    assert(sounds == 1)
    heard("CHAT_MSG_GUILD", "I am Tank Hanks", "Tank Hanks-Forever")
    assert(sounds == 1, "my own line")
    now = now + 5
    heard("CHAT_MSG_WHISPER", "psst", "Bob")
    assert(sounds == 2)
    addon.WhisperElsewhere = function() return "Heyo" end
    now = now + 5
    heard("CHAT_MSG_WHISPER", "psst", "Bob")
    assert(sounds == 2)
    addon.WhisperElsewhere = function() return nil end
    db.chatAlerts = false
    now = now + 5
    heard("CHAT_MSG_GUILD", "hey Tank", "Bob")
    assert(sounds == 2)
    db.chatAlerts = nil
end)

test("a tab menu: right-click offers change, pop out and remove", function()
    local t = tab(4)
    t.scripts.OnClick(t, "RightButton")
    local menu = made.GabbyMenu
    assert(menu and menu.shown)
    assert(menu.rows[1].label.text:find("Change") and menu.rows[2].label.text:find("Pop out") and menu.rows[3].label.text:find("Turn this tab off") and menu.rows[4].label.text:find("Remove"))
    -- pop out
    menu.rows[2].scripts.OnClick()
    local pop = made.GabbyPoptrade
    assert(pop and pop.shown and pop.log.lines[1]:find("selling a sword"), "what the tab had comes along")
    arrives("|Hchannel:channel:2|h[2. Trade - City]|h |Hplayer:Cy:1|h[Cy]|h: wts shield", 1)
    assert(pop.log.lines[#pop.log.lines]:find("wts shield"), "new lines too")
    -- put back
    t.scripts.OnClick(t, "RightButton")
    assert(menu.rows[2].label.text:find("Put it back"))
    menu.rows[2].scripts.OnClick()
    assert(not pop.shown)
end)

test("a tab can be changed and removed", function()
    local t = tab(4)
    t.scripts.OnClick(t, "RightButton")
    made.GabbyMenu.rows[1].scripts.OnClick()
    local ed = made.GabbyTabEditor
    assert(ed and ed.shown)
    made.GabbyTabName.text = "Market"
    ed.done.scripts.OnClick()
    assert(label(4) == "Market", label(4))
    assert(db.cbTabs[4].name == "Market")
    -- remove
    t.scripts.OnClick(t, "RightButton")
    made.GabbyMenu.rows[1].scripts.OnClick()
    ed.remove.scripts.OnClick()
    assert(#db.cbTabs == 6 and not tab(7).shown and label(4) == "LFG", label(4))
    addon.ChatResetTabs()
    assert(#db.cbTabs == 7 and label(4) == "Trade")
    allTabs()
end)

test("lines are kept with their sources, and come back into the right tabs after a reload", function()
    local kept = db.chatKept["Tank Hanks-Forever"]
    local found
    for _, l in ipairs(kept) do if l[1]:find("hello guild") then found = l end end
    assert(found and found[5] == "guild", found and found[5])
    db.chatKept = { ["Tank Hanks-Forever"] = { { "an old guild line", 1, 1, 1, "guild" }, { "an old whisper", 1, 1, 1, "whisper" }, { "old trade", 1, 1, 1, "mentions,trade" } } }
    db.cbTabs = { { id = "all", name = "General", all = true }, { id = "guild", name = "Guild", src = { guild = true } }, { id = "party", name = "Party", src = { party = true } }, { id = "trade", name = "Trade", src = { trade = true } }, { id = "lfg", name = "LFG", src = { lfg = true } }, { id = "loot", name = "Loot", src = { loot = true } }, { id = "mentions", name = "Mentions", src = { mentions = true } } }
    for k in pairs(made) do made[k] = nil end
    hooks, events = {}, nil
    assert(loadfile("Gabby/Window.lua"))("Gabby", ns)
    login()
    allTabs()
    assert(#lines(2) == 1 and lines(2)[1]:find("old guild"), "guild tab")
    assert(#lines(4) == 1 and #lines(7) == 1 and lines(7)[1]:find("old trade"), "trade and mentions tabs")
    assert(lines(1)[#lines(1)]:find("earlier"))
end)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
