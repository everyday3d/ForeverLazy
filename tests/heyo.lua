-- Heyo: the conversation rules, the typing rules, and the whole addon run against stand-ins for the game.
date = os.date
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local ns = {}
local function Load(file) assert(loadfile("Heyo/" .. file))("Heyo", ns) end
Load("Store.lua"); Load("Typing.lua")
local Store, Typing = ns.Store, ns.Typing

test("realms do not split a chat", function()
    assert(Store.Key("Nanners-Realm") == Store.Key("nanners"))
    assert(Store.Short("Nanners-Realm") == "Nanners")
end)

test("a whisper adds to unread, reading clears it, my own do not count", function()
    local db = {}
    Store.Add(db, "Nanners", "hi", false, 100)
    Store.Add(db, "Nanners", "hello", true, 101)
    Store.Add(db, "Nanners", "got a bar?", false, 102)
    assert(Store.Chat(db, "nanners").unread == 2)
    assert(Store.Unread(db) == 2)
    Store.Read(db, "Nanners")
    assert(Store.Unread(db) == 0)
end)

test("muted chats are left out of the unread total", function()
    local db = {}
    Store.Add(db, "A", "x", false, 1); Store.Add(db, "B", "y", false, 2)
    Store.Chat(db, "A").muted = true
    assert(Store.Unread(db) == 1)
end)

test("history is capped", function()
    local db = {}
    for i = 1, 260 do Store.Add(db, "A", "m" .. i, false, i) end
    local c = Store.Chat(db, "A")
    assert(#c.msgs == 200 and c.msgs[1].text == "m61")
end)

test("the list: pinned first, then newest; filters and search", function()
    local db = {}
    Store.Add(db, "Old", "a", false, 10); Store.Add(db, "New", "b", false, 50); Store.Add(db, "Pin", "c", true, 5)
    Store.Chat(db, "Pin").pinned = true
    local l = Store.List(db, "all", "")
    assert(l[1].name == "Pin" and l[2].name == "New" and l[3].name == "Old")
    assert(#Store.List(db, "unread", "") == 2)
    Store.SetDraft(db, "Old", "half a thought")
    local d = Store.List(db, "drafts", "")
    assert(#d == 1 and d[1].name == "Old")
    assert(#Store.List(db, "all", "ne") == 1)
    assert(#Store.List(db, "all", "c") == 1)        -- finds the last message too ("c" is Pin's)
end)

test("times read as now, minutes, hours, days", function()
    assert(Store.Ago(1000, 990) == "now" and Store.Ago(1000, 700) == "5m" and Store.Ago(10000, 2800) == "2h" and Store.Ago(300000, 40000) == "3d")
end)

test("quick replies fill in the blanks, or say which blank is missing", function()
    local ctx = { name = "Nanners", zone = "Orgrimmar", class = "Paladin", level = 60 }
    assert(Store.Expand("/omw", ctx) == "On my way, Nanners!")
    assert(Store.Expand("/invite", ctx) == "Level 60 Paladin here. Can I get an invite?")
    assert(Store.Expand("hello {name}", ctx) == "hello Nanners")
    assert(Store.Expand("plain words", ctx) == "plain words")
    local text, missing = Store.Expand("/loc", { name = "x" })
    assert(text == nil and missing == "zone")
    assert(Store.IsShortcut("/omw") and not Store.IsShortcut("/nope") and not Store.IsShortcut("omw"))
end)

test("typing: sent now, then at most every few seconds, and a stop says so", function()
    local s = {}
    assert(Typing.Out(s, "a", true, 0) == "T1")
    assert(Typing.Out(s, "a", true, 1) == nil)
    assert(Typing.Out(s, "a", true, 3.5) == "T1")
    assert(Typing.Out(s, "a", false, 4) == "T0")
    assert(Typing.Out(s, "a", false, 5) == nil)
end)

test("typing: someone counts as typing for a few seconds", function()
    local s = {}
    Typing.Note(s, "a", true, 10)
    assert(Typing.Is(s, "a", 12) and not Typing.Is(s, "a", 16) and not Typing.Is(s, "b", 12))
    Typing.Note(s, "a", false, 13)
    assert(not Typing.Is(s, "a", 13))
end)

test("a message has a fingerprint both sides can work out", function()
    assert(Store.Hash("hello") == Store.Hash("hello") and Store.Hash("hello") ~= Store.Hash("hellp") and #Store.Hash("x") == 8)
end)

test("sending: pending until the game confirms; an offline answer marks it failed", function()
    local db = {}
    Store.Pending(db, "Bob", "are you there", 10)
    assert(Store.Chat(db, "bob").msgs[1].status == "sending")
    Store.Sent(db, "Bob", "are you there", 11)
    assert(#Store.Chat(db, "bob").msgs == 1 and Store.Chat(db, "bob").msgs[1].status == "sent")
    Store.Pending(db, "Bob", "hello?", 12)
    assert(Store.MarkFailed(db, "Bob"))
    assert(Store.Chat(db, "bob").msgs[2].status == "failed")
    Store.Sent(db, "Bob", "typed in the game chat", 13)      -- no pending one: added
    assert(#Store.Chat(db, "bob").msgs == 3)
end)

test("the game's 'no player named' line gives the name", function()
    assert(Store.NotFound("No player named 'Bob' is currently playing.") == "Bob")
    assert(Store.NotFound("You are now Away") == nil)
end)

test("away notes are kept and cleared when they whisper again", function()
    local db = {}
    Store.Add(db, "Amy", "hi", false, 1)
    Store.SetAway(db, "Amy", "gone fishing")
    assert(Store.Chat(db, "amy").away == "gone fishing")
    Store.Add(db, "Amy", "back", false, 2)
    assert(Store.Chat(db, "amy").away == nil)
end)

test("layout: day labels, groups, and the status under my last message", function()
    local now = os.time()
    local db = {}
    Store.Add(db, "Amy", "one", false, now - 3 * 86400)
    Store.Add(db, "Amy", "two", false, now - 100)
    Store.Add(db, "Amy", "three", false, now - 90)
    Store.Add(db, "Amy", "mine", true, now - 10)
    local items = Store.Layout(Store.Chat(db, "amy"), 1, now)
    local kinds = {}
    for _, it in ipairs(items) do kinds[#kinds + 1] = it.kind end
    assert(table.concat(kinds, ",") == "day,msg,day,msg,msg,msg,status", table.concat(kinds, ","))
    assert(items[3].text == "Today")
    assert(items[5].tight == true and items[4].showTime == false and items[5].showTime == true)
    assert(items[6].tight == false)
    assert(items[7].text == "Delivered")
end)

test("layout: the New divider, and search shows only the matches", function()
    local now = os.time()
    local db = {}
    for i = 1, 4 do Store.Add(db, "Amy", "msg " .. i .. (i == 3 and " dragon" or ""), false, now - 10) end
    local c = Store.Chat(db, "amy")
    local items = Store.Layout(c, 1, now, 3)
    local at
    for k, it in ipairs(items) do if it.kind == "new" then at = k end end
    assert(at and items[at + 1].kind == "msg" and items[at + 1].i == 3)
    local set, n = Store.Find(c, "DRAGON")
    assert(n == 1 and set[3])
    local only = Store.Layout(c, 1, now, 3, set)
    local msgs = 0
    for _, it in ipairs(only) do if it.kind == "msg" then msgs = msgs + 1 end; assert(it.kind ~= "new" and it.kind ~= "status") end
    assert(msgs == 1)
end)

test("reactions attach to the message with that fingerprint, and clear", function()
    local db = {}
    local _, m = Store.Add(db, "Amy", "nice one", false, 1)
    local c = Store.Chat(db, "amy")
    Store.React(c, m.h, "heart", "theirs")
    assert(m.reacts.theirs == "heart")
    Store.React(c, m.h, "laugh", "mine")
    Store.React(c, m.h, nil, "theirs")
    assert(m.reacts.mine == "laugh" and m.reacts.theirs == nil)
    Store.React(c, m.h, nil, "mine")
    assert(m.reacts == nil)
    assert(Store.IsReaction("heart") and not Store.IsReaction("nope"))
end)

test("read receipts mark my messages up to that one", function()
    local db = {}
    local _, a = Store.Add(db, "Amy", "first", true, 1)
    local _, b = Store.Add(db, "Amy", "second", true, 2)
    local _, c2 = Store.Add(db, "Amy", "third", true, 3)
    Store.Receipt(Store.Chat(db, "amy"), b.h, 50)
    assert(a.readAt == 50 and b.readAt == 50 and c2.readAt == nil)
    local items = Store.Layout(Store.Chat(db, "amy"), 1, 100)
    assert(items[#items].text == "Delivered")
    Store.Receipt(Store.Chat(db, "amy"), c2.h, 60)
    items = Store.Layout(Store.Chat(db, "amy"), 1, 100)
    assert(items[#items].text:find("^Read "))
end)

test("a quoted reply: attached now, or kept until the reply arrives", function()
    local db = {}
    local _, orig = Store.Add(db, "Amy", "want to run a dungeon later tonight", true, 1)
    local c = Store.Chat(db, "amy")
    local replyHash = Store.Hash("sure, what time?")
    Store.Quote(c, replyHash, orig.h, false)               -- the note comes first
    local _, reply = Store.Add(db, "Amy", "sure, what time?", false, 2)
    assert(reply.quote and reply.quote:find("^want to run"))
    local _, mine = Store.Add(db, "Amy", "8pm", true, 3)
    Store.Quote(c, mine.h, reply.h, true)                 -- the reply is here already
    assert(mine.quote == "sure, what time?")
end)

test("quiet times: do not disturb, combat and instance", function()
    assert(Store.IsQuiet({ dnd = true }, {}) and not Store.IsQuiet({}, { combat = true }))
    assert(Store.IsQuiet({ dndCombat = true }, { combat = true }) and not Store.IsQuiet({ dndCombat = true }, {}))
    assert(Store.IsQuiet({ dndInstance = true }, { instance = true }))
end)

test("auto-reply: only in quiet time, only when on, once every ten minutes", function()
    local c = {}
    local o = { autoreply = true, autoreplyText = "busy" }
    assert(Store.ShouldAutoReply(c, 1000, o, true) and not Store.ShouldAutoReply(c, 1000, o, false))
    c.autoAt = 1000
    assert(not Store.ShouldAutoReply(c, 1300, o, true) and Store.ShouldAutoReply(c, 1700, o, true))
    assert(not Store.ShouldAutoReply(c, 5000, { autoreply = false, autoreplyText = "x" }, true))
end)

test("folders filter the list; unset means Other", function()
    local db = {}
    Store.Add(db, "A", "x", false, 1); Store.Add(db, "B", "y", false, 2)
    Store.Chat(db, "A").folder = "Guild"
    assert(#Store.List(db, "all", "", "Guild") == 1 and Store.List(db, "all", "", "Guild")[1].name == "A")
    assert(#Store.List(db, "all", "", "Other") == 1 and #Store.List(db, "all", "", "all") == 2)
end)

test("stickers become pictures, raid words and unknown words are left alone", function()
    local s = Store.Stickerize("hi :heart: and :notasticker:", 28)
    assert(s:find("|TInterface\\AddOns\\Heyo\\media\\stickers\\heart:28|t", 1, true) and s:find(":notasticker:", 1, true))
    assert(Store.Preview({ msgs = { { text = "look :gg:", out = false } } }) == "look (gg)")
    assert(Store.Expand("kill {skull} first", {}) == "kill {skull} first")
    local t, missing = Store.Expand("{zone} {skull}", {})
    assert(t == nil and missing == "zone")
end)
test("focus modes: who still gets through, and what they say back", function()
    assert(Store.IsQuiet({ focus = "Raiding" }, {}) and not Store.IsQuiet({ focus = "Raiding" }, { guild = true }))
    assert(not Store.IsQuiet({ focus = "Away" }, { friend = true }) and Store.IsQuiet({ focus = "Away" }, { guild = true }))
    assert(Store.IsQuiet({ focus = "Sleeping" }, { friend = true, guild = true }))
    assert(not Store.IsQuiet({ focus = "Trading" }, {}) and not Store.IsQuiet({}, {}))
    local c = {}
    local ok, text = Store.ShouldAutoReply(c, 1000, { focus = "Trading" }, false)   -- Trading answers even when not quiet
    assert(ok and text:find("trading"))
    c.autoAt = 1000
    assert(not Store.ShouldAutoReply(c, 1100, { focus = "Trading" }, false))
    ok, text = Store.ShouldAutoReply({}, 1000, { focus = "Sleeping" }, true)
    assert(ok and text:find("asleep"))
    assert(not Store.ShouldAutoReply({}, 1000, { focus = "Do not disturb" }, true))   -- no words of its own
end)

test("effects and smart replies follow what was said", function()
    assert(Store.Effect("gg guys") == "stars" and Store.Effect("love you <3") == "hearts" and Store.Effect("lol that was good") == "laugh")
    assert(Store.Effect("see you at the mine") == nil and Store.Effect("") == nil)
    local s = Store.Suggest("can I get an inv?")
    assert(s[1] == "Sure, sending an invite!" and #s <= 3)
    assert(Store.Suggest("thanks!")[1] == "No problem!")
    assert(Store.Suggest("how much for the bar?")[1] == "What's your offer?")
    assert(Store.Suggest("are you coming tonight?")[1] == "Yes")
    assert(#Store.Suggest("the mine is east") == 0)
end)

test("pins, nicknames and what a chat has shared", function()
    local db = {}
    local c = Store.Add(db, "Zed", "look |cff0070dd|Hitem:12345:0:0:0|h[Cool Sword]|h|r :gg:", false, 100)
    local _, m = Store.Add(db, "Zed", "second", false, 110)
    assert(Store.Pinned(c) == nil)
    Store.TogglePin(m); assert(Store.Pinned(c) == m)
    Store.TogglePin(m); assert(Store.Pinned(c) == nil)
    c.nick = "Big Z"; assert(Store.Display(c) == "Big Z")
    Store.Locate(c, m.h, { map = 1, x = 500, y = 500, zone = "Here" }, false)
    local kinds = {}
    for _, s in ipairs(Store.Shared(c)) do kinds[s.kind] = (kinds[s.kind] or 0) + 1 end
    assert(kinds.item == 1 and kinds.sticker == 1 and kinds.place == 1)
    assert(c.total == 2 and c.first == 100)
end)

test("unsending: mine for two minutes, hides words, reactions and place", function()
    local db = {}
    local c, m = Store.Pending(db, "Zed", "oops wrong chat", 1000)
    assert(Store.CanUnsend(m, 1100) and not Store.CanUnsend(m, 1200))
    m.loc = { map = 1, x = 1, y = 1 }
    Store.Unsend(c, m.h, true)
    assert(m.unsent and m.text == "(message unsent)" and m.loc == nil)
    assert(not Store.CanUnsend(m, 1010))
    assert(Store.Preview(c) == "(unsent)")
end)

test("send later: counted per chat, due ones come out, very late ones are dropped", function()
    local db = {}
    Store.Later.Add(db, "Zed", "soon", 100); Store.Later.Add(db, "Amy", "tomorrow", 90000); Store.Later.Add(db, "zed-Realm", "ancient", 10)
    assert(Store.Later.Count(db, "Zed") == 2)
    local due, late = Store.Later.Due(db, 5000)
    assert(late == 2 and #due == 0)                          -- both older than an hour at 5000
    Store.Later.Add(db, "Zed", "now", 4990)
    due, late = Store.Later.Due(db, 5000)
    assert(#due == 1 and due[1].text == "now" and late == 0 and #db.later == 1)
    assert(Store.Later.Cancel(db, "Amy") == 1 and #db.later == 0)
end)

test("groups: invites travel as text, members are matched without realms", function()
    local msg = Store.EncodeInvite("abcd1234", "Tuesday Raid!", { "Me", "Amy", "Bob" })
    assert(msg == "GI|abcd1234|Tuesday Raid|Me,Amy,Bob")
    local inv = Store.DecodeInvite(msg)
    assert(inv.id == "abcd1234" and inv.name == "Tuesday Raid" and #inv.members == 3)
    assert(Store.DecodeInvite("nonsense") == nil)
    local db = {}
    local c = Store.NewGroup(db, inv.id, inv.name, inv.members, 100)
    assert(c.name == "g:abcd1234" and Store.Display(c) == "Tuesday Raid" and Store.Chat(db, "g:abcd1234") == c)
    assert(Store.IsMember(c, "amy-Realm") and not Store.IsMember(c, "Zed"))
    local gc, m = Store.AddGroup(db, "abcd1234", "Amy-Realm", "hello", false, 110)
    assert(gc == c and m.from == "Amy" and c.unread == 1)
    assert(Store.Preview(c) == "Amy: hello")
    assert(Store.AddGroup(db, "ffffffff", "Amy", "x", false, 1) == nil)   -- unknown group
    Store.RemoveMember(c, "Amy"); assert(not Store.IsMember(c, "Amy"))
end)
-- the whole addon, with the game stood in for
local handlers, sentChat, sentAddon, printed, sounds = {}, {}, {}, {}, 0
local clicks = {}
local function Frame()
    return setmetatable({}, { __index = function(t, k)
        return function(self, ...)
            if k == "SetScript" then
                local ev, fn = ...
                if ev == "OnEvent" then handlers[#handlers + 1] = fn end
                if ev == "OnClick" then clicks[#clicks + 1] = fn end
            end
            if k:find("Height") or k:find("Width") or k:find("Level") or k == "GetStringWidth" then return 80 end
            if k == "GetText" then return self._text or "" end
            if k == "SetText" then self._text = ... end
            if k == "IsShown" then return self._shown == true end
            if k == "Show" then self._shown = true end
            if k == "Hide" then self._shown = false end
            if k == "GetVerticalScrollRange" then return 0 end
            return t
        end
    end })
end
local playerGuid = "Player-1-0000"
CreateFrame = function() return Frame() end
UIParent = Frame(); GameFontNormal = { GetFont = function() return "x", 12, "" end }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) printed[#printed + 1] = s end }
SlashCmdList = {}
UnitName = function() return "Me" end; UnitClass = function() return "Paladin" end; UnitLevel = function() return 60 end
GetRealZoneText = function() return "Orgrimmar" end
GetTime = function() return 100 end; GetServerTime = function() return 5000 end
PlaySound = function() sounds = sounds + 1 end
SendChatMessage = function(text, kind, _, target) sentChat[#sentChat + 1] = { text, kind, target } end
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(p, m, ch, t) sentAddon[#sentAddon + 1] = { p, m, ch, t } end }
GetPlayerInfoByGUID = function() return "Paladin", "PALADIN" end
RAID_CLASS_COLORS = { PALADIN = { r = 0.96, g = 0.55, b = 0.73 } }
C_Timer = { After = function(_, fn) fn() end }
InCombatLockdown = function() return false end; IsInInstance = function() return false, 'none' end
HeyoDB = nil

for _, f in ipairs { "WhatsNew.lua", "Core.lua", "UI.lua" } do Load(f) end
local function Fire(event, ...) for _, h in ipairs(handlers) do h(nil, event, ...) end end
Fire("ADDON_LOADED", "Heyo"); Fire("PLAYER_LOGIN")

test("a whisper arrives: stored, counted, with a sound", function()
    Fire("CHAT_MSG_WHISPER", "hey there", "Nanners-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    local c = HeyoDB.chats.nanners
    assert(c and c.unread == 1 and c.class == "PALADIN" and c.name == "Nanners-Realm")
    assert(sounds == 1)
end)

test("opening the window and picking the chat reads it", function()
    SlashCmdList.HEYO("")
    assert(ns.addon.UI.IsViewing("nanners"))
    assert(HeyoDB.chats.nanners.unread == 0)
end)

test("a whisper while the chat is open is read at once and makes no sound", function()
    Fire("CHAT_MSG_WHISPER", "you there?", "Nanners-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    assert(HeyoDB.chats.nanners.unread == 0 and #HeyoDB.chats.nanners.msgs == 2 and sounds == 1)
end)

test("sending goes out as a whisper and my own message is kept", function()
    ns.addon.Send("Nanners-Realm", "yep, here")
    assert(sentChat[1][1] == "yep, here" and sentChat[1][2] == "WHISPER" and sentChat[1][3] == "Nanners-Realm")
    Fire("CHAT_MSG_WHISPER_INFORM", "yep, here", "Nanners-Realm")
    local m = HeyoDB.chats.nanners.msgs
    assert(m[#m].out and m[#m].text == "yep, here")
end)

test("typing from the other side shows, and mine is announced to them", function()
    Fire("CHAT_MSG_ADDON", "Heyo", "T1", "WHISPER", "Nanners-Realm")
    assert(Typing.Is(ns.addon.typingState, "nanners", 100))
    ns.addon.TypingOut("Nanners-Realm", true)
    assert(sentAddon[#sentAddon][2] == "T1" and sentAddon[#sentAddon][4] == "Nanners-Realm")
end)

test("typing can be turned off, and then nothing is sent", function()
    local before = #sentAddon
    SlashCmdList.HEYO("typing off")
    ns.addon.TypingOut("Zobar", true)
    assert(#sentAddon == before and HeyoDB.opts.typing == false)
    SlashCmdList.HEYO("typing on")
end)

test("a name on the command line starts a chat", function()
    SlashCmdList.HEYO("merlin")
    assert(HeyoDB.chats.merlin and HeyoDB.chats.merlin.name == "Merlin")
end)

test("forget removes a chat; unknown names are told so", function()
    printed = {}
    SlashCmdList.HEYO("forget merlin")
    assert(HeyoDB.chats.merlin == nil)
    SlashCmdList.HEYO("forget nobody")
    assert(printed[#printed]:find("No chat with nobody"))
end)

test("the 'no player named' line marks my last message as not delivered", function()
    SlashCmdList.HEYO("")
    SlashCmdList.HEYO("ghost")
    ns.addon.Send("Ghost", "anyone there")
    Fire("CHAT_MSG_SYSTEM", "No player named 'Ghost' is currently playing.")
    local m = HeyoDB.chats.ghost.msgs
    assert(m[#m].status == "failed")
end)

test("an away reply is shown in the chat", function()
    Fire("CHAT_MSG_AFK", "I am fishing", "Nanners-Realm")
    assert(HeyoDB.chats.nanners.away == "I am fishing")
end)

test("another Heyo's reaction, receipt and quote land on the right messages", function()
    local c = HeyoDB.chats.nanners
    local mine = c.msgs[#c.msgs]
    for i = #c.msgs, 1, -1 do if c.msgs[i].out then mine = c.msgs[i]; break end end
    Fire("CHAT_MSG_ADDON", "Heyo", "R|" .. mine.h .. "|heart", "WHISPER", "Nanners-Realm")
    assert(mine.reacts and mine.reacts.theirs == "heart")
    Fire("CHAT_MSG_ADDON", "Heyo", "R|" .. mine.h .. "|none", "WHISPER", "Nanners-Realm")
    assert(mine.reacts == nil)
    Fire("CHAT_MSG_ADDON", "Heyo", "RD|" .. mine.h, "WHISPER", "Nanners-Realm")
    assert(mine.readAt)
    Fire("CHAT_MSG_ADDON", "Heyo", "R|zzzz|heart", "WHISPER", "Nanners-Realm")      -- junk is ignored
end)

test("my reaction and my receipt are announced; receipts can be switched off", function()
    local c = HeyoDB.chats.nanners
    local m = c.msgs[1]
    ns.addon.React(c, m, "laugh")
    assert(m.reacts.mine == "laugh" and sentAddon[#sentAddon][2] == "R|" .. m.h .. "|laugh")
    ns.addon.React(c, m, "laugh")
    assert(m.reacts == nil and sentAddon[#sentAddon][2]:find("|none$"))
    local before = #sentAddon
    SlashCmdList.HEYO("receipts off")
    ns.addon.Receipt(c)
    assert(#sentAddon == before)
    SlashCmdList.HEYO("receipts on")
    ns.addon.Receipt(c)
    assert(sentAddon[#sentAddon][2]:find("^RD|"))
end)

test("a quoted reply goes out with a note to their Heyo", function()
    local c = HeyoDB.chats.nanners
    local quoted = c.msgs[1].h
    ns.addon.Send("Nanners-Realm", "answering that", quoted)
    local m = c.msgs[#c.msgs]
    assert(m.quote and sentAddon[#sentAddon][2] == "Q|" .. m.h .. "|" .. quoted)
end)

test("do not disturb: whispers are kept but make no sound", function()
    local before = sounds
    SlashCmdList.HEYO("dnd on")
    SlashCmdList.HEYO("")                                        -- close the window so it is not being viewed
    SlashCmdList.HEYO("")
    Fire("CHAT_MSG_WHISPER", "quiet please", "Zobar", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    assert(HeyoDB.chats.zobar.unread == 1 and sounds == before)
    SlashCmdList.HEYO("dnd off")
end)

test("auto-reply answers once in quiet time, and says what you set", function()
    SlashCmdList.HEYO("autoreply in a raid, back soon")
    SlashCmdList.HEYO("dnd on")
    local n = #sentChat
    Fire("CHAT_MSG_WHISPER", "you there?", "Merlin", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    Fire("CHAT_MSG_WHISPER", "hello??", "Merlin", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    assert(#sentChat == n + 1 and sentChat[#sentChat][1] == "in a raid, back soon" and sentChat[#sentChat][3] == "Merlin")
    SlashCmdList.HEYO("autoreply off"); SlashCmdList.HEYO("dnd off")
end)
test("a chat in its own window counts as being read, and unknown names are told so", function()
    SlashCmdList.HEYO("")                                         -- make sure the main window is not showing this chat
    if ns.addon.UI.IsViewing("merlin") then SlashCmdList.HEYO("") end
    HeyoDB.chats.merlin.unread = 3
    SlashCmdList.HEYO("pop merlin")
    assert(HeyoDB.chats.merlin.unread == 0 and ns.addon.UI.IsViewing("merlin"))
    Fire("CHAT_MSG_WHISPER", "ping", "Merlin", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    assert(HeyoDB.chats.merlin.unread == 0)
    printed = {}
    SlashCmdList.HEYO("pop nobodyatall")
    assert(printed[#printed]:find("No chat with nobodyatall"))
end)

test("only three windows stay open at once", function()
    for _, n in ipairs({ "Amy", "Bob", "Cat", "Dan" }) do
        SlashCmdList.HEYO(n); SlashCmdList.HEYO("pop " .. n)
    end
    local open = 0
    for _, k in ipairs({ "merlin", "amy", "bob", "cat", "dan" }) do if ns.addon.UI.pops[k] and ns.addon.UI.pops[k]:IsShown() then open = open + 1 end end
    assert(open <= 3, open)
end)
test("a group: made with a command, invites go out, members talk, strangers are ignored", function()
    sentAddon = {}
    SlashCmdList.HEYO("group Raid Amy Bob")
    local g
    for _, c in pairs(HeyoDB.chats) do if c.group and c.title == "Raid" then g = c end end
    assert(g and #g.group.members == 3)
    local toAmy, toBob = false, false
    for _, a in ipairs(sentAddon) do
        if a[2]:find("^GI|") and a[4] == "Amy" then toAmy = true end
        if a[2]:find("^GI|") and a[4] == "Bob" then toBob = true end
    end
    assert(toAmy and toBob)
    local id = g.group.id
    Fire("CHAT_MSG_ADDON", "Heyo", "G|" .. id .. "|hello team", "WHISPER", "Amy-Realm")
    assert(g.msgs[#g.msgs].text == "hello team" and g.msgs[#g.msgs].from == "Amy")
    local n = #g.msgs
    Fire("CHAT_MSG_ADDON", "Heyo", "G|" .. id .. "|sneaky", "WHISPER", "Zed")
    assert(#g.msgs == n)
    sentAddon = {}
    ns.addon.SendChat(g, "hi all")
    local sent = {}
    for _, a in ipairs(sentAddon) do sent[a[4]] = a[2] end
    assert(sent.Amy == "G|" .. id .. "|hi all" and sent.Bob and not sent.Me and g.msgs[#g.msgs].out)
    Fire("CHAT_MSG_ADDON", "Heyo", "GL|" .. id, "WHISPER", "Bob")
    assert(not Store.IsMember(g, "Bob"))
    sentAddon = {}
    ns.addon.LeaveGroup(g)
    assert(HeyoDB.chats["g:" .. id] == nil and #sentAddon >= 1 and sentAddon[1][2] == "GL|" .. id)
end)

test("a group invite from a stranger waits until you say /heyo join", function()
    printed = {}
    Fire("CHAT_MSG_ADDON", "Heyo", "GI|abcd1234|Guild Run|Zed,Me", "WHISPER", "Zed")
    assert(HeyoDB.chats["g:abcd1234"] == nil and printed[#printed]:find("invited you"))
    SlashCmdList.HEYO("join Zed")
    assert(HeyoDB.chats["g:abcd1234"] and HeyoDB.chats["g:abcd1234"].title == "Guild Run")
    Fire("CHAT_MSG_ADDON", "Heyo", "GI|eeeeeeee|Not For Me|Zed,Amy", "WHISPER", "Zed")   -- I'm not on that list
    assert(HeyoDB.invites.zed == nil)
end)

test("sharing a place: the words go as a whisper, the spot to their Heyo, and a waypoint works", function()
    C_Map = { GetBestMapForUnit = function() return 1454 end, GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.25 end } end }
    GetZoneText = function() return "Orgrimmar" end
    local c = HeyoDB.chats["nanners"]
    sentChat, sentAddon = {}, {}
    ns.addon.ShareLocation(c)
    assert(sentChat[1][1] == "I'm in Orgrimmar (50.0, 25.0)")
    local m = c.msgs[#c.msgs]
    assert(m.loc.map == 1454 and m.loc.x == 500 and sentAddon[1][2] == "L|" .. m.h .. "|1454|500|250|Orgrimmar")
    -- theirs: the spot may arrive before or after the words
    Fire("CHAT_MSG_ADDON", "Heyo", "L|" .. Store.Hash("meet me here") .. "|1411|300|700|Durotar", "WHISPER", "Nanners-Realm")
    Fire("CHAT_MSG_WHISPER", "meet me here", "Nanners-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    local theirs = c.msgs[#c.msgs]
    assert(theirs.loc and theirs.loc.x == 300 and theirs.loc.zone == "Durotar")
    Fire("CHAT_MSG_WHISPER", "and here", "Nanners-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    Fire("CHAT_MSG_ADDON", "Heyo", "L|" .. Store.Hash("and here") .. "|1411|10|20|Durotar", "WHISPER", "Nanners-Realm")
    assert(c.msgs[#c.msgs].loc.x == 10)
    local got
    TomTom = { AddWaypoint = function(_, map, x, y, o) got = { map, x, y, o.title } end }
    ns.addon.GoTo(theirs.loc)
    assert(got[1] == 1411 and got[2] == 0.3 and got[4] == "Durotar")
    TomTom = nil
end)

test("unsend: mine goes out as a note, theirs is hidden when their Heyo says so", function()
    local c = HeyoDB.chats["nanners"]
    sentAddon = {}
    local _, m = ns.addon.Send("Nanners-Realm", "sent to the wrong person")
    assert(ns.addon.Unsend(c, m) and m.unsent and sentAddon[#sentAddon][2] == "U|" .. m.h)
    Fire("CHAT_MSG_WHISPER", "ugh forget that", "Nanners-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    local theirs = c.msgs[#c.msgs]
    Fire("CHAT_MSG_ADDON", "Heyo", "U|" .. theirs.h, "WHISPER", "Nanners-Realm")
    assert(theirs.unsent and theirs.text == "(message unsent)")
end)

test("send later: waits, then goes out when due, and can be cancelled", function()
    local c = HeyoDB.chats["nanners"]
    sentChat = {}
    ns.addon.Schedule(c, "reminder text", 10)
    assert(Store.Later.Count(HeyoDB, "Nanners") == 1)
    ns.addon.CheckLater(); assert(#sentChat == 0)
    HeyoDB.later[1].at = 4000
    ns.addon.CheckLater()
    assert(sentChat[1] and sentChat[1][1] == "reminder text" and sentChat[1][3] == "Nanners-Realm")
    ns.addon.Schedule(c, "never mind", 10)
    assert(Store.Later.Cancel(HeyoDB, "Nanners") == 1 and Store.Later.Count(HeyoDB, "Nanners") == 0)
end)

test("focus: a mode mutes strangers and answers in its own words; off restores", function()
    SlashCmdList.HEYO("focus raiding")
    assert(HeyoDB.opts.focus == "Raiding")
    sentChat = {}
    Fire("CHAT_MSG_WHISPER", "hello?", "Quark", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    assert(sentChat[1] and sentChat[1][1]:find("in a raid") and sentChat[1][3] == "Quark")
    SlashCmdList.HEYO("focus off")
    assert(HeyoDB.opts.focus == nil)
    SlashCmdList.HEYO("dnd")
    assert(HeyoDB.opts.focus == "Do not disturb" and HeyoDB.opts.dnd)
    SlashCmdList.HEYO("dnd off")
    assert(HeyoDB.opts.focus == nil and not HeyoDB.opts.dnd)
end)

test("quick switch and sheets open without errors", function()
    ns.addon.UI.Palette(); ns.addon.UI.Palette()
    SlashCmdList.HEYO("go")
    ns.addon.UI.Open("Nanners")
    for _, k in ipairs({ "shared", "card", "newgroup" }) do assert(pcall(ns.addon.UI.ShowPanel, k), k) end
    assert(pcall(ns.addon.UI.Effect, "gg", "nanners"))
end)
test("what's new: newest first, matches the .toc, shown once per version", function()
    local list = ns.WhatsNew
    assert(#list >= 2)
    for i, r in ipairs(list) do
        assert(r.version and r.date and #r.changes > 0, "entry " .. i)
        if i > 1 then assert(r.version ~= list[i - 1].version) end
    end
    local toc = io.open("Heyo/Heyo.toc"):read("*a")
    assert(toc:match("## Version:%s*(%S+)") == list[1].version, "toc version and the newest entry differ")
    assert(HeyoDB.seen == list[1].version)                       -- the login in the test shows it once
end)

test("what's new: the window opens, pages through versions and closes", function()
    local UI = ns.addon.UI
    assert(pcall(UI.WhatsNew, 1) and pcall(UI.WhatsNew, 2) and pcall(UI.WhatsNew, 99) and pcall(UI.WhatsNew))
    SlashCmdList.HEYO("new")
    SlashCmdList.HEYO("whatsnew")
end)
test("every button's click handler runs without an error", function()
    for i, fn in ipairs(clicks) do
        local ok, err = pcall(fn, Frame())
        assert(ok, "button " .. i .. ": " .. tostring(err))
    end
end)

test("quest links get the yellow ! in front, once, and the colour stays with the link", function()
    local I = "|TInterface\\AddOns\\Heyo\\media\\questmark:0|t "
    local a = "|cffffff00|Hquest:123:5|h[Wolves]|h|r"
    local q = "|Hquestie:77:GUID|h|cff00ff00[Boars (77)]|r|h"
    assert(Store.QuestIcon(a) == I .. a, Store.QuestIcon(a))
    assert(Store.QuestIcon(q) == I .. q)
    assert(Store.QuestIcon("hi " .. a .. " and " .. q .. "!") == "hi " .. I .. a .. " and " .. I .. q .. "!")
    assert(Store.QuestIcon(Store.QuestIcon(a)) == I .. a, "twice is the same as once")
    assert(Store.QuestIcon("no links here") == "no links here" and Store.QuestIcon(nil) == nil)
    assert(Store.QuestIcon("|Hitem:1:0|h[Sword]|h") == "|Hitem:1:0|h[Sword]|h")
end)
test("Battle.net whispers get their own chat, send through Battle.net, and stay out of the game's chat", function()
    assert(Store.Key("bn:Ramirez1974") == "bn:ramirez1974" and Store.Short("bn:Ramirez1974") == "Ramirez1974")
    assert(Store.Key("Ramirez1974") ~= Store.Key("bn:Ramirez1974"), "a character and a Battle.net friend never mix")
    C_BattleNet = { GetAccountInfoByID = function(id) return { accountName = "Ramirez1974", battleTag = "Ram#1234", bnetAccountID = id } end,
                    GetFriendAccountInfo = function() return { accountName = "Ramirez1974", battleTag = "Ram#1234", bnetAccountID = 77 } end }
    BNGetNumFriends = function() return 1 end
    local sentBn = {}
    BNSendWhisper = function(id, text) sentBn[#sentBn + 1] = { id, text } end
    local before = #sentChat
    Fire("CHAT_MSG_BN_WHISPER", "hello from bnet", "|Kq1|k", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, 77)
    local c = HeyoDB.chats["bn:ramirez1974"]
    assert(c and c.bn and #c.msgs == 1 and c.msgs[1].text == "hello from bnet" and c.unread == 1)
    assert(Store.Display(c) == "Ramirez1974")
    local rc, m = ns.addon.Send("bn:Ramirez1974", "hi back")
    assert(#sentBn == 1 and sentBn[1][1] == 77 and sentBn[1][2] == "hi back", "goes out through BNSendWhisper")
    assert(#sentChat == before, "no plain whisper and no addon message for a Battle.net chat")
    assert(m.status == "sending")
    Fire("CHAT_MSG_BN_WHISPER_INFORM", "hi back", "|Kq1|k", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, 77)
    assert(m.status == "sent")
    BNGetNumFriends = function() return 0 end
    local _, m2 = ns.addon.Send("bn:Ramirez1974", "anyone?")
    assert(m2.status == "failed", "a friend who is not found marks it failed")
end)
test("a Battle.net friend's character and their Battle.net chat are one chat", function()
    C_BattleNet = { GetFriendAccountInfo = function() return { accountName = "Quillfriend", battleTag = "Q#1", bnetAccountID = 5,
        gameAccountInfo = { isOnline = true, clientProgram = "WoW", characterName = "Quilly", realmName = "", classFile = "MAGE" } } end,
        GetAccountInfoByID = function(id) return { accountName = "Quillfriend" } end }
    BNGetNumFriends = function() return 1 end
    ns.addon.BNetChanged()
    assert(ns.addon.Canon("Quilly") == "bn:Quillfriend" and ns.addon.Canon("Someone") == "Someone")
    Fire("CHAT_MSG_WHISPER", "psst", "Quilly", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    assert(HeyoDB.chats["bn:quillfriend"] and #HeyoDB.chats["bn:quillfriend"].msgs == 1, "the whisper joined the Battle.net chat")
    assert(not HeyoDB.chats["quilly"], "no second chat for the character")
    assert(Store.Display(HeyoDB.chats["bn:quillfriend"]) == "Quilly", "named after the character")
end)
test("an older chat with a friend's character is folded into the Battle.net chat", function()
    local d = HeyoDB
    d.chats["quilly"] = { key = "quilly", name = "Quilly", msgs = { { t = 5, h = "aaaaaaaa", text = "old one", out = false }, { t = 50, h = "bbbbbbbb", text = "old two", out = true, status = "sent" } }, unread = 2, last = 50, draft = "" }
    d.chats["bn:quillfriend"].msgs[#d.chats["bn:quillfriend"].msgs + 1] = { t = 20, h = "cccccccc", text = "newer", out = false }
    ns.addon.BNetChanged(); ns.addon.BNetFriends()
    assert(not d.chats["quilly"], "old chat gone")
    local c = d.chats["bn:quillfriend"]
    local texts = {}
    for _, m in ipairs(c.msgs) do texts[#texts + 1] = m.text end
    local joined = table.concat(texts, ",")
    assert(joined:find("old one,", 1, true) == 1 and joined:find("old two", 1, true), joined)
    assert(c.unread >= 2)
end)
test("a Battle.net friend who has Heyo still gets typing signs and receipts, through his character", function()
    HeyoDB.opts.typing = true; HeyoDB.opts.bnetsync = true
    local before = #sentAddon
    ns.addon.BNetChanged(); ns.addon.BNetFriends()
    ns.addon.TypingOut("bn:Quillfriend", true)
    local last = sentAddon[#sentAddon]
    assert(#sentAddon > before and last[4] == "Quilly", "the typing message goes to his character")
    Fire("CHAT_MSG_ADDON", "Heyo", "T1", "WHISPER", "Quilly")
    assert(Typing.Is(ns.addon.typingState, "bn:quillfriend", GetTime()), "his typing shows on the Battle.net chat")
    HeyoDB.opts.bnetsync = false
    local n = #sentAddon
    ns.addon.SendMsg("bn:Quillfriend", "RD|aaaaaaaa")
    assert(#sentAddon == n, "nothing goes out while it is off")
    HeyoDB.opts.bnetsync = true
end)
test("tidying, shortcodes, search in every message, reminders and online alerts", function()
    local db = { chats = {} }
    db.chats["ghost"] = { key = "ghost", name = "Ghost", msgs = {}, draft = "", unread = 0, last = 1 }
    db.chats["kept"] = { key = "kept", name = "Kept", msgs = { { t = 1, text = "hello there, the dragon flies at dawn", h = "11111111" }, { t = 2, text = "ok", h = "22222222" } }, draft = "", unread = 0, last = 2 }
    db.chats["draft"] = { key = "draft", name = "Draft", msgs = {}, draft = "hi", unread = 0, last = 1 }
    db.chats["watch"] = { key = "watch", name = "Watch", msgs = {}, draft = "", unread = 0, last = 1, alert = true }
    local gone = Store.PruneEmpty(db, nil)
    assert(#gone == 1 and gone[1] == "ghost" and not db.chats["ghost"] and db.chats["kept"] and db.chats["draft"] and db.chats["watch"])
    db.chats["new"] = { key = "new", name = "New", msgs = {}, draft = "", unread = 0, last = 1 }
    assert(#Store.PruneEmpty(db, "new") == 0 and db.chats["new"], "the chat you are looking at stays")
    -- search goes through every message, not just the last one
    local hit = Store.List(db, "all", "dragon", "all")
    assert(#hit == 1 and hit[1].key == "kept")
    assert(Store.MatchSnippet(db.chats["kept"], "dragon"):find("dragon", 1, true))
    assert(Store.MatchSnippet(db.chats["kept"], "zebra") == nil)
    -- :shortcodes:
    assert(Store.Expand("gg :skull: :love: :wink: and :heart: at 12:30:45") == "gg {skull} <3 ;) and :heart: at 12:30:45")
    -- reminders
    Store.Remind.Add(db, "Kept", "hello there", 100)
    Store.Remind.Add(db, "Kept", "later", 500)
    local due = Store.Remind.Due(db, 200)
    assert(#due == 1 and due[1].text == "hello there" and #db.reminders == 1)
    -- online notice
    assert(Store.OnlineName("|Hplayer:Pal:123|h[Pal]|h has come online.") == "Pal")
    assert(Store.OnlineName("something else") == nil)
end)
test("edit a sent message, big stickers, and group rename, add and @mentions", function()
    -- edit
    local c = { msgs = { { h = "aaaaaaaa", out = true, text = "teh", t = 1000 }, { h = "bbbbbbbb", out = false, text = "theirs", t = 1001 } } }
    assert(Store.CanEdit(c.msgs[1], 1500) and not Store.CanEdit(c.msgs[1], 1000 + 901) and not Store.CanEdit(c.msgs[2], 1500))
    local m = Store.EditMsg(c, "aaaaaaaa", "the", true)
    assert(m and m.text == "the" and m.edited and m.h == "aaaaaaaa")
    assert(Store.EditMsg(c, "bbbbbbbb", "hacked", true) == nil, "only my own message can be changed by me")
    assert(Store.EditMsg(c, "aaaaaaaa", "", true) == nil)
    -- the other side
    Fire("CHAT_MSG_WHISPER", "wat", "Editor-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    local ec = HeyoDB.chats["editor"]
    Fire("CHAT_MSG_ADDON", "Heyo", "E|" .. ec.msgs[1].h .. "|what", "WHISPER", "Editor-Realm")
    assert(ec.msgs[1].text == "what" and ec.msgs[1].edited, "their edit lands on their message")
    -- big stickers
    assert(Store.OnlyStickers(":heart:") and Store.OnlyStickers(":heart: :wow:") and not Store.OnlyStickers("hi :heart:"))
    assert(not Store.OnlyStickers(":heart::heart::heart::heart:") and not Store.OnlyStickers("no stickers"))
    -- groups
    local d = HeyoDB
    local g = Store.NewGroup(d, "deadbeef", "Crew", { "Me", "Amy" }, 5)
    assert(Store.AddMember(g, "Zed") == "Zed" and Store.IsMember(g, "zed") and Store.AddMember(g, "Zed") == nil)
    assert(Store.RenameGroup(g, "New Crew") == "New Crew" and g.title == "New Crew")
    Fire("CHAT_MSG_ADDON", "Heyo", "GN|deadbeef|Raid Night", "WHISPER", "Amy")
    assert(g.title == "Raid Night", "a member can rename")
    Fire("CHAT_MSG_ADDON", "Heyo", "GN|deadbeef|Hijacked", "WHISPER", "Stranger")
    assert(g.title == "Raid Night", "a stranger cannot")
    Fire("CHAT_MSG_ADDON", "Heyo", "GA|deadbeef|Bob", "WHISPER", "Amy")
    assert(Store.IsMember(g, "Bob"))
    -- an @mention gets through a muted group
    g.muted = true
    HeyoDB.opts.banner = true; HeyoDB.opts.dnd = false; HeyoDB.opts.sound = false; SlashCmdList.HEYO("focus off")
    local me = UnitName("player")
    local banners = 0
    local before = ns.addon.UI.Banner
    ns.addon.UI.Banner = function(...) banners = banners + 1 end
    Fire("CHAT_MSG_ADDON", "Heyo", "G|deadbeef|hello all", "WHISPER", "Amy")
    local quiet = banners
    Fire("CHAT_MSG_ADDON", "Heyo", "G|deadbeef|hey @" .. me .. " look", "WHISPER", "Amy")
    ns.addon.UI.Banner = before
    assert(banners == quiet + 1, "the mention is announced, the plain message is not")
end)
--------------------------------------------------------------------------------
-- Message effects, live location, contact photos
--------------------------------------------------------------------------------
test("store: effects are checked, wait for a late message and only play once while fresh", function()
    local db = {}
    local c, m = Store.Add(db, "Fxer", "boom", false, 1000)
    assert(Store.IsFx("slam") and Store.IsFx("confetti") and not Store.IsFx("explode") and not Store.IsFx(nil))
    assert(Store.SetFx(c, m.h, "explode", false) == nil and m.fx == nil)
    assert(Store.SetFx(c, m.h, "slam", false) == m and m.fx == "slam")
    assert(Store.FxDue(m, 1100) and not Store.FxDue(m, 1000 + 601), "too old to play")
    m.fxSeen = true
    assert(not Store.FxDue(m, 1100), "once")
    -- the effect note may come before the words
    Store.SetFx(c, Store.Hash("later"), "gentle", false)
    local _, m2 = Store.Add(db, "Fxer", "later", false, 1010)
    Store.ApplyPending(c, m2)
    assert(m2.fx == "gentle")
    -- unsend takes the effect away
    Store.Unsend(c, m2.h, false)
    assert(m2.fx == nil and not Store.FxDue(m2, 1011))
end)

test("store: a live place is live while updates keep coming, then goes stale or ends", function()
    local db = {}
    local c, m = Store.Add(db, "Liver", "I'm sharing", false, 1000)
    assert(Store.LiveUpdate(c, m.h, { map = 1, x = 10, y = 20 }, false, 1000) == m)
    assert(m.live and m.loc.x == 10 and Store.IsLive(m, 1020))
    Store.LiveUpdate(c, m.h, { map = 1, x = 30, y = 20 }, false, 1030)
    assert(m.loc.x == 30 and Store.IsLive(m, 1070) and not Store.IsLive(m, 1030 + Store.LIVE_STALE))
    Store.LiveEnd(c, m.h, false)
    assert(not Store.IsLive(m, 1031) and m.liveEnded)
    -- an update that comes before the words waits for them
    Store.LiveUpdate(c, Store.Hash("second"), { map = 2, x = 5, y = 6 }, false, 2000)
    local _, m2 = Store.Add(db, "Liver", "second", false, 2001)
    Store.ApplyPending(c, m2)
    assert(m2.loc and m2.loc.x == 5 and Store.IsLive(m2, 2010))
    assert(not Store.IsLive(nil, 1))
end)

test("store: photos are class, none or a sticker", function()
    assert(Store.IsPhoto("class") and Store.IsPhoto("none") and Store.IsPhoto("heart"))
    assert(not Store.IsPhoto("skull") and not Store.IsPhoto(nil) and not Store.IsPhoto(""))
end)

test("another Heyo's effect lands on the message, before or after the words", function()
    local c = HeyoDB.chats.nanners
    Fire("CHAT_MSG_WHISPER", "wow nice", "Nanners-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    local m = c.msgs[#c.msgs]
    Fire("CHAT_MSG_ADDON", "Heyo", "FX|" .. m.h .. "|slam", "WHISPER", "Nanners-Realm")
    assert(m.fx == "slam")
    Fire("CHAT_MSG_ADDON", "Heyo", "FX|" .. Store.Hash("party time") .. "|confetti", "WHISPER", "Nanners-Realm")
    Fire("CHAT_MSG_WHISPER", "party time", "Nanners-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    assert(c.msgs[#c.msgs].fx == "confetti")
    Fire("CHAT_MSG_ADDON", "Heyo", "FX|" .. m.h .. "|explode", "WHISPER", "Nanners-Realm")   -- junk is ignored
    assert(m.fx == "slam")
end)

test("sending with an effect tells their Heyo; the effect is shown on my own bubble too", function()
    local c = HeyoDB.chats.nanners
    sentAddon = {}
    local _, m = ns.addon.Send("Nanners-Realm", "pew pew")
    ns.addon.SendEffect(c, m, "loud")
    assert(m.fx == "loud" and sentAddon[#sentAddon][2] == "FX|" .. m.h .. "|loud" and sentAddon[#sentAddon][4] == "Nanners-Realm")
    local before = #sentAddon
    ns.addon.SendEffect(c, m, "explode")
    assert(#sentAddon == before, "a made-up effect is not sent")
end)

test("effects play on a bubble and finish without errors", function()
    local UI = ns.addon.UI
    local b = Frame()
    local m = { fx = "slam", text = "x", h = "00000001" }
    b.m = m; b._shown = true
    for _, kind in ipairs({ "slam", "loud", "gentle", "confetti" }) do
        m.fx = kind
        UI.PlayFx(b, m)
        for _ = 1, 40 do UI.FxTick(0.05) end
    end
    UI.FxStop(b)
end)

test("a live location: start, move, stop; theirs follows along and ends", function()
    C_Map = { GetBestMapForUnit = function() return 1454 end, GetPlayerMapPosition = function() return { GetXY = function() return C_Map.x or 0.5, 0.25 end } end }
    GetZoneText = function() return "Orgrimmar" end
    local c = HeyoDB.chats["nanners"]
    sentChat, sentAddon = {}, {}
    ns.addon.LiveStart(c, 15)
    local m = c.msgs[#c.msgs]
    assert(sentChat[1][1]:find("^I'm sharing my live location with you for 15 minutes %(Orgrimmar, 50.0, 25.0%)$"))
    assert(m.live and m.loc.x == 500 and m.liveEnds == 5000 + 900 and ns.addon.LiveActive(c))
    local sawL, sawLV
    for _, a in ipairs(sentAddon) do
        if a[2] == "L|" .. m.h .. "|1454|500|250|Orgrimmar" then sawL = true end
        if a[2] == "LV|" .. m.h .. "|1454|500|250|Orgrimmar" then sawLV = true end
    end
    assert(sawL and sawLV, "a plain place for older Heyos and a live one")
    local n = #sentAddon
    ns.addon.LiveTick()
    assert(#sentAddon == n, "not moved, not time yet: nothing sent")
    C_Map.x = 0.6
    ns.addon.LiveTick()
    assert(sentAddon[#sentAddon][2] == "LV|" .. m.h .. "|1454|600|250|Orgrimmar" and m.loc.x == 600)
    ns.addon.LiveStop(c)
    assert(sentAddon[#sentAddon][2] == "LE|" .. m.h and not ns.addon.LiveActive(c) and m.liveEnded)
    -- it ends by itself when the time is up
    ns.addon.LiveStart(c, 15)
    local realNow = GetServerTime
    GetServerTime = function() return 5000 + 1000 end
    ns.addon.LiveTick()
    GetServerTime = realNow
    assert(not ns.addon.LiveActive(c) and sentAddon[#sentAddon][2]:find("^LE|"))
    -- theirs
    Fire("CHAT_MSG_WHISPER", "I'm sharing my live location", "Nanners-Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, playerGuid)
    local theirs = c.msgs[#c.msgs]
    Fire("CHAT_MSG_ADDON", "Heyo", "LV|" .. theirs.h .. "|1411|300|700|Durotar", "WHISPER", "Nanners-Realm")
    assert(theirs.live and theirs.loc.x == 300 and Store.IsLive(theirs, ns.addon.Now()))
    Fire("CHAT_MSG_ADDON", "Heyo", "LV|" .. theirs.h .. "|1411|320|700|Durotar", "WHISPER", "Nanners-Realm")
    assert(theirs.loc.x == 320)
    printed = {}
    ns.addon.Follow(c, theirs)
    Fire("CHAT_MSG_ADDON", "Heyo", "LE|" .. theirs.h, "WHISPER", "Nanners-Realm")
    assert(not theirs.live and theirs.liveEnded and printed[#printed]:find("stopped sharing"))
    Fire("CHAT_MSG_ADDON", "Heyo", "LV|zzzz|1|2", "WHISPER", "Nanners-Realm")   -- junk is ignored
end)

test("contact photos: theirs are kept when valid; mine is sent to the people who have Heyo", function()
    local c = HeyoDB.chats.nanners
    Fire("CHAT_MSG_ADDON", "Heyo", "AV|heart", "WHISPER", "Nanners-Realm")
    assert(c.photo == "heart")
    Fire("CHAT_MSG_ADDON", "Heyo", "AV|skull", "WHISPER", "Nanners-Realm")
    assert(c.photo == "heart", "an unknown photo is ignored")
    Fire("CHAT_MSG_ADDON", "Heyo", "AV|class", "WHISPER", "Nanners-Realm")
    assert(c.photo == "class")
    c.platform = "W"
    sentAddon = {}
    ns.addon.SetMyPhoto("gg")
    local told
    for _, a in ipairs(sentAddon) do if a[2] == "AV|gg" and a[4] == "Nanners-Realm" then told = true end end
    assert(told and HeyoDB.opts.photo == "gg")
    ns.addon.SetMyPhoto("skull")
    assert(HeyoDB.opts.photo == "gg")
    ns.addon.SetMyPhoto("class")
    c.platform = nil
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)