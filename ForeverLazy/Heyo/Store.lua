-- Made from Heyo\Store.lua by tools/sync_heyo.ps1: change it there, not here.
-- Heyo: the conversations. Pure data and rules (no game calls), so they can be tested on their own.
local HOST, host = ...
host.Heyo = host.Heyo or { embedded = true, host = host }
local ns = host.Heyo
local ADDON = "Heyo"

local Store = {}
ns.Store = Store

local CAP = 200          -- messages kept for each conversation
Store.LIMIT = 255        -- the game's limit for one whisper, in bytes
Store.FOLDERS = { "Friends", "Guild", "Trade", "Other" }
Store.STICKERS = { "heart", "smile", "laugh", "sad", "gg", "plus", "wow" }
Store.REACTIONS = { "heart", "laugh", "sad", "plus", "wow" }

local isSticker, isReaction = {}, {}
for _, s in ipairs(Store.STICKERS) do isSticker[s] = true end
for _, s in ipairs(Store.REACTIONS) do isReaction[s] = true end
function Store.IsReaction(code) return isReaction[code] == true end
function Store.IsSticker(code) return isSticker[code] == true end

-- The game gives a friend's account name as a placeholder that is handed out afresh each time it starts, so a chat
-- saved under it turns up under another friend later. The BattleTag is the friend's own and stays put.
function Store.Tag(info)
    local name, t = info and info.accountName, info and info.battleTag
    if type(name) == "string" and name ~= "" and not name:find("|", 1, true) then return name end
    if type(t) == "string" and t ~= "" then return t end
    return name
end

-- chats saved under a placeholder: who they were with cannot be told any more, so they are kept to read, under a name
-- nothing can be sent to and no friend's chat will join
function Store.Retire(db)
    local old = {}
    for key, c in pairs(db and db.chats or {}) do
        if key:sub(1, 5) == "bn:|k" then old[#old + 1] = { key = key, c = c } end
    end
    table.sort(old, function(a, b) return (a.c.last or 0) < (b.c.last or 0) end)
    local n = 0
    for _, o in ipairs(old) do
        repeat n = n + 1 until not db.chats["bn:old chat " .. n]
        local c = o.c
        local label = "Old chat " .. n
        c.nick = (c.nick and c.nick ~= "") and c.nick or (label .. ((c.char and c.char ~= "") and (" (" .. c.char .. "?)") or ""))
        c.name, c.key, c.char, c.alert = "bn:" .. label, "bn:" .. label:lower(), nil, nil
        db.chats[o.key] = nil
        db.chats[c.key] = c
    end
    return #old
end

-- one conversation per person: the realm is left off, so "Nanners" and "Nanners-Realm" are the same chat
-- a Battle.net chat is named "bn:" and then the account name (so it never mixes with a character of the same name)
function Store.IsBN(name) return tostring(name or ""):sub(1, 3) == "bn:" end
function Store.Key(name)
    name = tostring(name or "")
    if Store.IsBN(name) then return name:lower() end
    return (name:gsub("%-.*$", ""):lower())
end
function Store.Short(name)
    name = tostring(name or "")
    if Store.IsBN(name) then return name:sub(4) end
    return (name:gsub("%-.*$", ""))
end

-- a short fingerprint of a message's words: both players can work it out, so it names a message across the wire
function Store.Hash(text)
    text = tostring(text or "")
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 4294967296 end
    return string.format("%08x", h)
end

function Store.Chat(db, name, create)
    local key = Store.Key(name)
    if key == "" then return nil end
    db.chats = db.chats or {}
    local c = db.chats[key]
    if not c and create then
        c = { key = key, name = name, msgs = {}, unread = 0, last = 0, draft = "" }
        db.chats[key] = c
    end
    return c, key
end

local function Plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("[\r\n]+", " "))
end
local function Snippet(text)
    local s = Plain(text)
    if #s > 40 then s = s:sub(1, 38) .. ".." end
    return s
end
Store.Snippet = Snippet

local function Push(c, m, now)
    c.first = c.first or now
    c.total = (c.total or 0) + 1
    c.msgs[#c.msgs + 1] = m
    if #c.msgs > CAP then table.remove(c.msgs, 1) end
    c.last = now or c.last
end

-- a message in or out. Incoming ones add to the unread count (the caller clears it if the chat is open)
function Store.Add(db, name, text, out, now, extra)
    local c = Store.Chat(db, name, true)
    if not c then return nil end
    if not out and name and name ~= "" then c.name = name end
    local m = { t = now or 0, out = out and true or false, text = tostring(text or ""), h = Store.Hash(text) }
    if out then m.status = "sent" end
    if not out then
        c.away = nil
        if c.pendq and c.pendq[m.h] then m.quote = c.pendq[m.h]; c.pendq[m.h] = nil end
        c.unread = (c.unread or 0) + 1
    end
    Push(c, m, now)
    if extra and extra.class then c.class = extra.class end
    return c, m
end

-- my own message, the moment I send it: "sending" until the game says it went (or that nobody is there)
function Store.Pending(db, name, text, now)
    local c = Store.Chat(db, name, true)
    if not c then return nil end
    local m = { t = now or 0, out = true, text = tostring(text or ""), h = Store.Hash(text), status = "sending" }
    Push(c, m, now)
    return c, m
end

-- the game says my whisper went: finish the pending one, or add it (it was typed in the game's own chat)
function Store.Sent(db, name, text, now, extra)
    local c = Store.Chat(db, name, false)
    if c then
        for i = #c.msgs, math.max(1, #c.msgs - 5), -1 do
            local m = c.msgs[i]
            if m.out and m.status == "sending" and m.text == text then m.status = "sent"; return c, m end
        end
    end
    return Store.Add(db, name, text, true, now, extra)
end

-- "No player named 'X' is currently playing." gives X
local function Pattern(fmt)
    local esc = fmt:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    esc = esc:gsub("%%s", "(.+)")
    return "^" .. esc .. "$"
end
function Store.NotFound(text)
    local fmt = (_G and _G.ERR_CHAT_PLAYER_NOT_FOUND_S) or "No player named '%s' is currently playing."
    return (tostring(text or ""):match(Pattern(fmt)))
end

function Store.MarkFailed(db, name)
    local c = Store.Chat(db, name, false)
    if not c then return nil end
    for i = #c.msgs, math.max(1, #c.msgs - 5), -1 do
        local m = c.msgs[i]
        if m.out and m.status == "sending" then m.status = "failed"; return c, m end
    end
end

function Store.SetAway(db, name, text)
    local c = Store.Chat(db, name, false)
    if c then c.away = (text and text ~= "") and text or nil end
    return c
end

function Store.Read(db, name)
    local c = Store.Chat(db, name)
    if c then c.unread = 0 end
    return c
end

function Store.MarkUnread(db, name)
    local c = Store.Chat(db, name)
    if c then c.unread = math.max(1, c.unread or 0) end
    return c
end

function Store.SetDraft(db, name, text)
    local c = Store.Chat(db, name, text ~= nil and text ~= "")
    if c then c.draft = text or "" end
end

function Store.Forget(db, name)
    local c, key = Store.Chat(db, name)
    if c then db.chats[key] = nil; return true end
end

-- chats with nothing in them (a name that was opened and never written to) are tidied away
function Store.PruneEmpty(db, keep)
    local gone = {}
    for key, c in pairs(db.chats or {}) do
        if key ~= keep and not c.group and #(c.msgs or {}) == 0 and (c.draft or "") == "" and not c.pinned and not c.alert
           and not (c.nick and c.nick ~= "") and Store.Later.Count(db, c.name) == 0 then gone[#gone + 1] = key end
    end
    for _, k in ipairs(gone) do db.chats[k] = nil end
    return gone
end

function Store.Preview(c)
    local m = c.msgs[#c.msgs]
    if not m then return "" end
    local text = Plain(m.text):gsub(":(%w+):", function(code) if isSticker[code] then return "(" .. code .. ")" end end)
    if m.unsent then return "(unsent)" end
    local who = m.out and "You: " or ((c.group and m.from) and (m.from .. ": ") or "")
    return who .. text
end

-- the newest message that has these words in it (a little of what is around them), or nil
function Store.MatchSnippet(c, q)
    q = tostring(q or ""):lower()
    if q == "" then return nil end
    for i = #(c.msgs or {}), 1, -1 do
        local m = c.msgs[i]
        if not m.unsent then
            local t = Plain(m.text)
            local at = t:lower():find(q, 1, true)
            if at then
                local a = math.max(1, at - 12)
                return (a > 1 and "..." or "") .. t:sub(a, at + #q + 24)
            end
        end
    end
end

-- the sidebar: pinned first, then newest first. filter is "all", "unread" or "drafts"; search matches the name or the last message;
-- folder is nil/"all" or one of Store.FOLDERS
function Store.List(db, filter, search, folder)
    local out = {}
    search = (search or ""):lower()
    for _, c in pairs(db.chats or {}) do
        local ok = true
        if filter == "unread" then ok = (c.unread or 0) > 0
        elseif filter == "drafts" then ok = (c.draft or "") ~= "" end
        if ok and folder and folder ~= "all" then ok = (c.folder or "Other") == folder end
        if ok and search ~= "" then
            ok = Store.Short(c.name):lower():find(search, 1, true) ~= nil or (c.group and (c.title or ""):lower():find(search, 1, true) ~= nil) or (c.nick or ""):lower():find(search, 1, true) ~= nil or Store.MatchSnippet(c, search) ~= nil
        end
        if ok then out[#out + 1] = c end
    end
    table.sort(out, function(a, b)
        if (a.pinned and 1 or 0) ~= (b.pinned and 1 or 0) then return a.pinned and true or false end
        if (a.last or 0) ~= (b.last or 0) then return (a.last or 0) > (b.last or 0) end
        return a.key < b.key
    end)
    return out
end

function Store.Unread(db)
    local n = 0
    for _, c in pairs(db.chats or {}) do
        if not c.muted then n = n + (c.unread or 0) end
    end
    return n
end

-- "now", "5m", "2h", "3d"
function Store.Ago(now, t)
    if not t or t == 0 then return "" end
    local d = math.max(0, now - t)
    if d < 60 then return "now" end
    if d < 3600 then return math.floor(d / 60) .. "m" end
    if d < 86400 then return math.floor(d / 3600) .. "h" end
    return math.floor(d / 86400) .. "d"
end

--------------------------------------------------------------------------------
-- How a chat is laid out: day labels, groups of messages, the status under my last one
--------------------------------------------------------------------------------
function Store.Clock(t)
    if not (date and t and t > 0) then return "" end
    return (date("%I:%M %p", t):gsub("^0", ""))
end
local function DayKey(t) return date and date("%Y%j", t) or "d" end
function Store.DayLabel(now, t)
    if not date then return "" end
    if DayKey(t) == DayKey(now) then return "Today" end
    if DayKey(t) == DayKey(now - 86400) then return "Yesterday" end
    return date("%b %d", t)
end

function Store.StatusText(m)
    if not m or not m.out then return nil end
    if m.status == "failed" then return "Not delivered - they are offline" end
    if m.status == "sending" then return "Sending..." end
    if m.readAt then return "Read " .. Store.Clock(m.readAt) end
    return "Delivered"
end

-- which messages match a search inside a chat (a set of positions)
function Store.Find(c, q)
    q = tostring(q or ""):lower()
    local set, n = {}, 0
    if q == "" then return nil, 0 end
    for i, m in ipairs(c.msgs) do
        if Plain(m.text):lower():find(q, 1, true) then set[i] = true; n = n + 1 end
    end
    return set, n
end

-- the list of things to draw, in order. only (a set of positions) limits it to search matches
function Store.Layout(c, first, now, newFrom, only)
    local items, prev = {}, nil
    for i = math.max(1, first or 1), #c.msgs do
        local m = c.msgs[i]
        if not only or only[i] then
            if not prev or DayKey(prev.t) ~= DayKey(m.t) then
                items[#items + 1] = { kind = "day", text = Store.DayLabel(now, m.t) }
                prev = nil
            end
            local broke = false
            if newFrom and i == newFrom and not only then items[#items + 1] = { kind = "new" }; broke = true end
            local tight = not broke and prev ~= nil and prev.out == m.out and prev.from == m.from and (m.t - prev.t) < 120
            items[#items + 1] = { kind = "msg", i = i, m = m, tight = tight }
            prev = m
        end
    end
    for k, it in ipairs(items) do
        if it.kind == "msg" then
            local nxt = items[k + 1]
            it.showTime = not (nxt and nxt.kind == "msg" and nxt.tight)
        end
    end
    if not only then
        local last = c.msgs[#c.msgs]
        if last and last.out and #items > 0 and not c.group then
            items[#items + 1] = { kind = "status", text = Store.StatusText(last), failed = last.status == "failed" }
        end
    end
    return items
end

--------------------------------------------------------------------------------
-- What two Heyos tell each other: reactions, read receipts and quoted replies
--------------------------------------------------------------------------------
local function Find(c, h, out)
    for i = #c.msgs, 1, -1 do
        local m = c.msgs[i]
        if m.h == h and (out == nil or m.out == out) then return m, i end
    end
end

-- who is "mine" or "theirs"; code nil clears it
function Store.React(c, h, code, who)
    local m = Find(c, h)
    if not m then return nil end
    m.reacts = m.reacts or {}
    m.reacts[who] = code
    if not m.reacts.mine and not m.reacts.theirs then m.reacts = nil end
    return m
end

-- I read up to my message with this fingerprint: mark it and my earlier ones as read
function Store.Receipt(c, h, now)
    local target, at = Find(c, h, true)
    if not target then return nil end
    for i = at, 1, -1 do
        local m = c.msgs[i]
        if m.out then
            if m.readAt then break end
            m.readAt = now
        end
    end
    return target
end

-- a reply to a quoted message: newHash is the reply, quotedHash what it answers. out is whether the reply is mine
function Store.Quote(c, newHash, quotedHash, out)
    local quoted = Find(c, quotedHash)
    if not quoted then return nil end
    local snip = Snippet(quoted.text)
    local reply = Find(c, newHash, out)
    if reply then reply.quote = snip; return reply end
    c.pendq = c.pendq or {}
    c.pendq[newHash] = snip
end

--------------------------------------------------------------------------------
-- Quiet times and away replies
--------------------------------------------------------------------------------
-- Focus modes: a name for a set of rules. quiet: no sound or pop-ups. friends/guild: those people still get through. reply: an auto-reply.
Store.FOCUS_ORDER = { "Raiding", "Away", "Sleeping", "Trading", "Do not disturb" }
Store.FOCUS = {
    ["Raiding"] = { quiet = true, guild = true, friends = true, reply = "I'm in a raid right now. I'll answer when we're done." },
    ["Away"] = { quiet = true, friends = true, reply = "I'm away from the keyboard. I'll answer when I'm back." },
    ["Sleeping"] = { quiet = true, reply = "I'm asleep. I'll answer in the morning." },
    ["Trading"] = { quiet = false, reply = "I'm trading. Tell me what you're after: I'll answer in a moment.", replyAlways = true },
    ["Do not disturb"] = { quiet = true },
}

-- ctx: combat, instance, friend, guild (is the person writing to me a friend or guildmate)
function Store.IsQuiet(opts, ctx)
    opts, ctx = opts or {}, ctx or {}
    if opts.dnd then return true end
    if opts.dndCombat and ctx.combat then return true end
    if opts.dndInstance and ctx.instance then return true end
    local f = Store.FOCUS[opts.focus or ""]
    if f and f.quiet then
        if f.friends and ctx.friend then return false end
        if f.guild and ctx.guild then return false end
        return true
    end
    return false
end

-- an auto-reply: a focus mode's own words, or the ones set with /heyo autoreply. Once to each person every ten minutes.
-- returns whether to send, and the words
function Store.ShouldAutoReply(c, now, opts, quiet)
    opts = opts or {}
    local f = Store.FOCUS[opts.focus or ""]
    local text, on
    if f and f.reply then text, on = f.reply, (quiet or f.replyAlways)
    else text, on = opts.autoreplyText, (opts.autoreply and quiet) end
    if not on or not text or text == "" then return false end
    if now - (c.autoAt or 0) < 600 then return false end
    return true, text
end
--------------------------------------------------------------------------------
-- Quick replies: /omw and friends, with the blanks filled in
--------------------------------------------------------------------------------
Store.SHORTCUTS = {
    omw = "On my way, {name}!",
    sec = "Give me a minute, {name}.",
    busy = "I'm busy in {zone}. I'll whisper you later.",
    invite = "Level {level} {class} here. Can I get an invite?",
    price = "How much are you asking, {name}?",
    thanks = "Thanks, {name}!",
    loc = "I'm in {zone}.",
}
Store.SHORTCUT_ORDER = { "omw", "sec", "busy", "invite", "price", "thanks", "loc" }

-- :skull: :star: :love: :wink: ... typed in a message turn into raid icons and faces (the stickers keep their own :words:)
Store.SHORTCODES = { skull = "{skull}", star = "{star}", x = "{x}", cross = "{x}", square = "{square}", circle = "{circle}", triangle = "{triangle}",
    diamond = "{diamond}", moon = "{moon}", love = "<3", grin = ":D", wink = ";)", cry = ":(", salute = "o7", tongue = ":P", shock = ":O",
    laughing = "xD", cat = ":3" }

-- returns the text to send, or nil and the name of the blank that could not be filled
function Store.Expand(text, ctx)
    text = tostring(text or "")
    local word = text:match("^/(%w+)$")
    if word and Store.SHORTCUTS[word:lower()] then text = Store.SHORTCUTS[word:lower()] end
    text = text:gsub(":(%w+):", function(code) return Store.SHORTCODES[code:lower()] end)
    local missing
    local out = text:gsub("{(%w+)}", function(field)
        local v = ctx and ctx[field]
        if v == nil or v == "" then
            -- the game's own raid icon words ({skull}, {star}...) are left for the game to turn into pictures
            if Store.RAID_WORDS[field:lower()] then return "{" .. field .. "}" end
            missing = missing or field
            return "{" .. field .. "}"
        end
        return tostring(v)
    end)
    if missing then return nil, missing end
    return out
end
Store.RAID_WORDS = { skull = true, star = true, x = true, cross = true, square = true, circle = true, triangle = true, diamond = true, moon = true }

-- is this a shortcut I know? (for the Tab key)
function Store.IsShortcut(text)
    local word = tostring(text or ""):match("^/(%w+)$")
    return word ~= nil and Store.SHORTCUTS[word:lower()] ~= nil
end

-- stickers: ":heart:" shows as our own drawing (people without Heyo just see the word)
-- our own gold "!" (media\questmark, drawn by tools\build_questmark.ps1) in front of a quest link so it stands out.
-- Display only: an icon cannot be sent in a message. Safe to run twice on the same text.
local QICON = "|TInterface\\AddOns\\ForeverLazy\\media\\heyo\\questmark:0|t"
function Store.QuestIcon(msg)
    if type(msg) ~= "string" or not msg:find("|Hquest", 1, true) then return msg end
    local out, pos = {}, 1
    while true do
        local s = msg:find("|Hquest", pos, true)
        if not s then out[#out + 1] = msg:sub(pos); break end
        local start = s
        -- the colour code right in front belongs to the link
        if s > 10 and msg:sub(s - 10, s - 1):find("^|c%x%x%x%x%x%x%x%x$") then start = s - 10 end
        out[#out + 1] = msg:sub(pos, start - 1)
        if msg:sub(math.max(1, start - #QICON - 1), start - 1) ~= QICON .. " " then out[#out + 1] = QICON .. " " end
        out[#out + 1] = msg:sub(start, s + 5)
        pos = s + 6
    end
    return table.concat(out)
end
function Store.Stickerize(text, size)
    return (tostring(text or ""):gsub(":(%w+):", function(code)
        if isSticker[code] then return "|TInterface\\AddOns\\ForeverLazy\\media\\heyo\\stickers\\" .. code .. ":" .. (size or 28) .. "|t" end
    end))
end

--------------------------------------------------------------------------------
-- Names, pins, locations, unsend
--------------------------------------------------------------------------------
function Store.Display(c)
    if c.group then return c.title or "Group" end
    if c.nick and c.nick ~= "" then return c.nick end
    if c.bn and c.char and c.char ~= "" then return c.char end   -- a Battle.net friend shows as the character they are playing
    if c.bn then return (Store.Short(c.name):gsub("#%d+$", "")) end
    return Store.Short(c.name)
end

-- fold chat "from" into chat "into" (same person, two chats): messages by time, counts added, the old chat removed
function Store.Merge(db, fromKey, intoKey)
    local a, b = db.chats and db.chats[fromKey], db.chats and db.chats[intoKey]
    if not (a and b) or a == b or a.group or b.group then return false end
    for _, m in ipairs(a.msgs or {}) do b.msgs[#b.msgs + 1] = m end
    for i, m in ipairs(b.msgs) do m.__i = i end
    table.sort(b.msgs, function(x, y) if (x.t or 0) ~= (y.t or 0) then return (x.t or 0) < (y.t or 0) end return x.__i < y.__i end)
    for _, m in ipairs(b.msgs) do m.__i = nil end
    b.unread = (b.unread or 0) + (a.unread or 0)
    b.total = (b.total or 0) + (a.total or 0)
    b.last = math.max(b.last or 0, a.last or 0)
    local f1, f2 = a.first or 0, b.first or 0
    b.first = (f1 > 0 and (f2 == 0 or f1 < f2)) and f1 or b.first
    if (b.draft or "") == "" then b.draft = a.draft or "" end
    b.class = b.class or a.class
    b.nick = b.nick or a.nick
    b.muted = b.muted or a.muted
    b.folder = b.folder or a.folder
    db.chats[fromKey] = nil
    return true
end

function Store.Pinned(c)
    for i = #c.msgs, 1, -1 do if c.msgs[i].pinned then return c.msgs[i], i end end
end
function Store.TogglePin(m) m.pinned = (not m.pinned) or nil; return m.pinned end

-- a place the other player shared: loc = { map, x, y } (x and y from 0 to 1000)
function Store.Locate(c, h, loc, out)
    local m
    for i = #c.msgs, 1, -1 do if c.msgs[i].h == h and c.msgs[i].out == out then m = c.msgs[i]; break end end
    if m then m.loc = loc; return m end
    if not out then
        c.pendl = c.pendl or {}
        c.pendl[h] = loc
    end
end
function Store.ApplyPending(c, m)
    if c.pendl and c.pendl[m.h] then m.loc = c.pendl[m.h]; c.pendl[m.h] = nil end
    if c.pendlive and c.pendlive[m.h] then m.live = true; m.liveT = c.pendlive[m.h]; c.pendlive[m.h] = nil end
    if c.pendfx and c.pendfx[m.h] then m.fx = c.pendfx[m.h]; c.pendfx[m.h] = nil end
end

-- a live location: the place keeps moving for a while (the sender's Heyo sends a new one every few seconds)
Store.LIVE_STALE = 45   -- seconds without an update before it counts as over
function Store.LiveUpdate(c, h, loc, out, now)
    local m = Store.Locate(c, h, loc, out)
    if m then
        m.live = true; m.liveT = now; m.liveEnded = nil
    else
        c.pendlive = c.pendlive or {}
        c.pendlive[h] = now
    end
    return m
end
function Store.LiveEnd(c, h, out)
    for i = #c.msgs, 1, -1 do
        local m = c.msgs[i]
        if m.h == h and m.out == out then m.live = nil; m.liveEnded = true; return m end
    end
end
function Store.IsLive(m, now)
    return m ~= nil and m.live == true and ((now or 0) - (m.liveT or 0)) < Store.LIVE_STALE
end

-- message effects: the sender picks one, the other Heyo plays it on the bubble
Store.EFFECTS = { "slam", "loud", "gentle", "confetti" }
Store.EFFECT_NAMES = { slam = "Slam", loud = "Loud", gentle = "Gentle", confetti = "Confetti" }
local isFx = {}
for _, s in ipairs(Store.EFFECTS) do isFx[s] = true end
function Store.IsFx(code) return isFx[code] == true end
function Store.SetFx(c, h, kind, out)
    if not isFx[kind] then return nil end
    for i = #c.msgs, 1, -1 do
        local m = c.msgs[i]
        if m.h == h and m.out == out and not m.unsent then m.fx = kind; return m end
    end
    if not out then c.pendfx = c.pendfx or {}; c.pendfx[h] = kind end
end
-- an effect plays once, and only for a message that is still fresh (not a whole old history the first time you open it)
function Store.FxDue(m, now)
    return m ~= nil and m.fx ~= nil and not m.fxSeen and not m.unsent and ((now or 0) - (m.t or 0)) <= 600
end

-- contact photos: "class" (the class icon, the default), "none" (just the first letter) or one of the stickers
function Store.IsPhoto(code) return code == "class" or code == "none" or isSticker[code] == true end

-- unsend: mine within two minutes (the other side's Heyo is told), or theirs when their Heyo says so
-- my own message can be fixed for 15 minutes (the other side sees it say "edited")
function Store.CanEdit(m, now) return m.out and not m.unsent and m.t and now - m.t <= 900 and not m.loc end
function Store.EditMsg(c, h, text, out)
    text = tostring(text or "")
    if text == "" then return nil end
    for i = #c.msgs, 1, -1 do
        local m = c.msgs[i]
        if m.h == h and m.out == out and not m.unsent then m.text = text; m.edited = true; return m end
    end
end

-- a message that is only stickers (up to three) shows big, with no bubble
function Store.OnlyStickers(text)
    local n = 0
    local rest = tostring(text or ""):gsub(":(%w+):", function(code) if isSticker[code] then n = n + 1; return "" end end)
    return n > 0 and n <= 3 and rest:match("^%s*$") ~= nil
end

function Store.CanUnsend(m, now) return m.out and not m.unsent and m.t and now - m.t <= 120 end
function Store.Unsend(c, h, out)
    for i = #c.msgs, 1, -1 do
        local m = c.msgs[i]
        if m.h == h and m.out == out then
            m.text = "(message unsent)"; m.unsent = true; m.reacts = nil; m.quote = nil; m.loc = nil; m.pinned = nil; m.live = nil; m.fx = nil
            return m
        end
    end
end

-- everything a chat has shared: item links, places and stickers, newest first
function Store.Shared(c)
    local out = {}
    for i = #c.msgs, 1, -1 do
        local m = c.msgs[i]
        if not m.unsent then
            for link, name in m.text:gmatch("|H(item:[^|]+)|h%[([^%]]+)%]|h") do out[#out + 1] = { kind = "item", link = link, name = name, t = m.t, out = m.out } end
            if m.loc then out[#out + 1] = { kind = "place", loc = m.loc, name = m.loc.zone or "A place", t = m.t, out = m.out } end
            for code in m.text:gmatch(":(%w+):") do if isSticker[code] then out[#out + 1] = { kind = "sticker", code = code, name = ":" .. code .. ":", t = m.t, out = m.out } end end
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- Effects, smart replies
--------------------------------------------------------------------------------
local function Has(text, ...)
    local low = " " .. tostring(text or ""):lower():gsub("[%p]", " ") .. " "
    for _, w in ipairs({ ... }) do if low:find(" " .. w .. " ", 1, true) then return true end end
    return false
end

-- a full-window effect for some words ("stars", "hearts", "laugh")
function Store.Effect(text)
    text = tostring(text or "")
    if text:find("<3", 1, true) or text:find(":heart:", 1, true) or Has(text, "love you", "luv u") then return "hearts" end
    if Has(text, "gg", "grats", "congrats", "congratulations", "gz", "gratz", "poggers") or text:lower():find("happy birthday", 1, true) then return "stars" end
    if Has(text, "lol", "lmao", "rofl", "haha", "hahaha", "xd") or text:find(":laugh:", 1, true) then return "laugh" end
    return nil
end

-- up to three replies for what they just wrote (with {name} blanks)
function Store.Suggest(text)
    local s = {}
    local function Add(...) for _, r in ipairs({ ... }) do if #s < 3 then s[#s + 1] = r end end end
    text = tostring(text or "")
    if Has(text, "inv", "invite", "lfg", "lfm") then Add("Sure, sending an invite!", "Sorry, we're full.") end
    if Has(text, "thanks", "thx", "ty", "thank you", "tysm") then Add("No problem!", "Anytime, {name}!") end
    if Has(text, "gg", "grats", "congrats", "gz") then Add("Thanks!") end
    if Has(text, "sorry", "my bad", "oops") then Add("No worries!") end
    if Has(text, "where are you", "where r u", "wya", "where you at") then Add("/loc") end
    if Has(text, "price", "how much", "cost", "sell", "selling") then Add("What's your offer?", "Not for sale, sorry.") end
    if Has(text, "wtb", "wts", "craft", "crafting", "can you make") then Add("What do you need made?", "Send me the mats and I'll craft it.") end
    if Has(text, "you there", "u there", "around", "afk") then Add("Yep, I'm here.", "Give me a minute, {name}.") end
    if Has(text, "help", "can you help") then Add("Sure, what do you need?") end
    if Has(text, "hi", "hey", "hello", "yo", "heyo", "sup") then Add("Hey {name}!", "Hey, what's up?") end
    if #s == 0 and text:find("%?%s*$") then Add("Yes", "No", "Not sure, one sec.") end
    return s
end

--------------------------------------------------------------------------------
-- Send later
--------------------------------------------------------------------------------
Store.Later = {}
function Store.Later.Add(db, name, text, at)
    db.later = db.later or {}
    db.later[#db.later + 1] = { name = name, text = text, at = at }
end
function Store.Later.Count(db, name)
    local n, key = 0, Store.Key(name)
    for _, j in ipairs(db.later or {}) do if Store.Key(j.name) == key then n = n + 1 end end
    return n
end
function Store.Later.Cancel(db, name)
    local n, key, keep = 0, Store.Key(name), {}
    for _, j in ipairs(db.later or {}) do
        if Store.Key(j.name) == key then n = n + 1 else keep[#keep + 1] = j end
    end
    db.later = keep
    return n
end
-- what is due now (removed from the list); anything more than an hour late is dropped and counted
function Store.Later.Due(db, now)
    local due, keep, late = {}, {}, 0
    for _, j in ipairs(db.later or {}) do
        if j.at <= now then
            if now - j.at > 3600 then late = late + 1 else due[#due + 1] = j end
        else keep[#keep + 1] = j end
    end
    db.later = keep
    return due, late
end

--------------------------------------------------------------------------------
-- Group chats: a name, the people, and a chat that lives in the same list as the whispers
--------------------------------------------------------------------------------
function Store.CleanGroupName(name)
    return (tostring(name or ""):gsub("[^%w ']", ""):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 24))
end
function Store.GroupKey(id) return "g:" .. id end

function Store.NewGroup(db, id, name, members, now)
    local c = Store.Chat(db, Store.GroupKey(id), true)
    c.name = Store.GroupKey(id)
    c.title = Store.CleanGroupName(name)
    c.group = { id = id, members = members }
    c.last = now
    c.folder = c.folder or "Other"
    return c
end

-- the words that start a group change: "/rename New name", "/add Someone"
function Store.RenameGroup(c, title)
    local clean = Store.CleanGroupName(title)
    if clean == "" then return nil end
    c.title = clean
    return clean
end
function Store.AddMember(c, who)
    local w = Store.Short(who):gsub("[^%w]", "")
    if w == "" or Store.IsMember(c, w) then return nil end
    w = w:sub(1, 1):upper() .. w:sub(2):lower()
    c.group.members[#c.group.members + 1] = w
    return w
end

function Store.IsMember(c, who)
    if not (c and c.group) then return false end
    local key = Store.Key(who)
    for _, m in ipairs(c.group.members) do if Store.Key(m) == key then return true end end
    return false
end
function Store.RemoveMember(c, who)
    local key, keep = Store.Key(who), {}
    for _, m in ipairs(c.group.members) do if Store.Key(m) ~= key then keep[#keep + 1] = m end end
    c.group.members = keep
end

-- a message in a group: from is who wrote it
function Store.AddGroup(db, id, from, text, out, now)
    local c = Store.Chat(db, Store.GroupKey(id), false)
    if not c then return nil end
    local m = { t = now or 0, out = out and true or false, text = tostring(text or ""), h = Store.Hash(text), from = Store.Short(from) }
    if out then m.status = "sent" else c.unread = (c.unread or 0) + 1 end
    Push(c, m, now)
    return c, m
end

-- "GI|id|name|a,b,c" and back
function Store.EncodeInvite(id, name, members)
    return "GI|" .. id .. "|" .. Store.CleanGroupName(name) .. "|" .. table.concat(members, ",")
end
function Store.DecodeInvite(msg)
    local id, name, list = tostring(msg or ""):match("^GI|(%x+)|([^|]+)|(.+)$")
    if not id then return nil end
    local members = {}
    for who in list:gmatch("[^,]+") do members[#members + 1] = who end
    return { id = id, name = name, members = members }
end

-- reminders: "tell me about this message in 10 minutes"
Store.Remind = {}
function Store.Remind.Add(db, name, text, at)
    db.reminders = db.reminders or {}
    db.reminders[#db.reminders + 1] = { name = name, text = text, at = at }
end
function Store.Remind.Due(db, now)
    local due, keep = {}, {}
    for _, r in ipairs(db.reminders or {}) do
        if r.at <= now then due[#due + 1] = r else keep[#keep + 1] = r end
    end
    db.reminders = keep
    return due
end

-- "[Name] has come online." gives Name
function Store.OnlineName(text)
    local fmt = (_G and _G.ERR_FRIEND_ONLINE_SS) or "|Hplayer:%s|h[%s]|h has come online."
    local esc = fmt:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%s", "(.-)")
    local a, b = tostring(text or ""):match("^" .. esc .. "$")
    local who = b or a
    if who then who = who:gsub(":.*$", "") end
    return who
end
