-- Made from Heyo\Core.lua by tools/sync_heyo.ps1: change it there, not here.
-- Heyo: saved data, the whisper events, what two Heyos tell each other (including group chats), and the /heyo command.
local HOST, host = ...
host.Heyo = host.Heyo or { embedded = true, host = host }
local ns = host.Heyo
local ADDON = "Heyo"

local addon = {}
ns.addon = addon
local Store, Typing = ns.Store, ns.Typing

-- Inside Forever Lazy (ns.embedded) Heyo steps aside when it is switched off in the options, or when the separate Heyo addon is installed.
-- HeyoOff() is Forever Lazy's answer: nil, "option" or "standalone".
local function Off()
    if not ns.embedded then return nil end
    local h = ns.host and ns.host.addon
    return h and h.HeyoOff and h.HeyoOff() or nil
end
addon.Off = Off

BINDING_HEADER_HEYO = "Heyo"
BINDING_NAME_HEYO_TOGGLE = "Open Heyo"
BINDING_NAME_HEYO_PALETTE = "Quick switch to a chat"

local function Say(line)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line) else print(line) end
end
function addon.Print(msg) Say("|cfff5c761Heyo:|r " .. tostring(msg)) end

local db
local DEFAULTS = {
    typing = true, receipts = true, colours = true, bnetsync = true, sendsound = true, textSize = 13, hide = true, sound = true, banner = true, effects = true,
    photos = true, photo = "class",
    dnd = false, dndCombat = true, dndInstance = false,
    autoreply = false, autoreplyText = "I'm busy right now. I'll answer you in a bit.",
}
function addon.InitDB()
    HeyoDB = HeyoDB or {}
    db = HeyoDB
    db.chats = db.chats or {}
    db.opts = db.opts or {}
    db.invites = db.invites or {}
    for k, v in pairs(DEFAULTS) do if db.opts[k] == nil then db.opts[k] = v end end
    Store.PruneEmpty(db)   -- chats that were opened and never written to
    -- from 0.1.3 whispers stay out of the game's chat (Heyo shows them); once, switch it on for people who had the old default
    if not db.hideDone then db.hideDone = true; db.opts.hide = true end
    return db
end
function addon.GetDB() return db or addon.InitDB() end
function addon.Opt(name) return addon.GetDB().opts[name] end

local function Now() return (GetServerTime and GetServerTime()) or time() end
addon.Now = Now
local function Me() return UnitName and UnitName("player") or "Me" end

local typingState = {}
addon.typingState = typingState

--------------------------------------------------------------------------------
-- Who is writing: a friend or a guildmate gets through a focus mode
--------------------------------------------------------------------------------
local guildNames = {}
local function ReadGuild()
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
    local seen = {}
    for i = 1, GetNumGuildMembers() do
        local name = GetGuildRosterInfo(i)
        if name then seen[Store.Key(name)] = true end
    end
    guildNames = seen
end
function addon.IsGuildmate(name) return guildNames[Store.Key(name)] == true end
function addon.IsFriend(name)
    if not (C_FriendList and C_FriendList.GetFriendInfo) then return false end
    local ok, info = pcall(C_FriendList.GetFriendInfo, Store.Short(name))
    return ok and info ~= nil and info ~= false
end

-- quiet times: do not disturb, a focus mode, or in combat / in an instance when those are on
function addon.Quiet(sender)
    local ctx = {}
    ctx.combat = InCombatLockdown and InCombatLockdown() and true or false
    if IsInInstance then
        local inside, kind = IsInInstance()
        ctx.instance = inside and (kind == "party" or kind == "raid") or false
    end
    if sender then ctx.friend = addon.IsFriend(sender); ctx.guild = addon.IsGuildmate(sender) end
    return Store.IsQuiet(addon.GetDB().opts, ctx)
end

--------------------------------------------------------------------------------
-- Talking to another Heyo (quiet addon messages, ignored by people without it)
--------------------------------------------------------------------------------
local charOf = {}   -- Battle.net chat key -> the full name of the character he plays (for Heyo-to-Heyo messages)
-- The hidden messages are sent to a character. If they have logged over to another one (or cannot be reached, another kind of
-- realm, say) the game answers with "No player named ...": nothing more is sent to that name until it is heard from again.
local pinged, heard, pending, gone = {}, {}, {}, {}
-- A Battle.net friend the character whisper cannot reach (another kind of server, say) is reached through Battle.net instead.
local gaOf, gaName = {}, {}       -- Battle.net chat key -> game account; game account -> Battle.net chat name
local viaBN, bnFor, recent = {}, {}, {}
local function BnData(ga, payload)
    local send = (C_BattleNet and C_BattleNet.SendGameData) or BNSendGameData
    if send and ga then pcall(send, ga, Typing.PREFIX, payload) end
end
local function Who(name) return (tostring(name or ""):gsub("%-.*$", ""):lower()) end
local function Heard(name) local k = Who(name); heard[k] = true; gone[k] = nil end
-- true: the line is about a hidden message to someone who has been talking to me, so keep it out of the chat
local function HiddenMiss(text)
    local name = Store.NotFound(text)
    if not name then return false end
    local k = Who(name)
    if not (pinged[k] and GetTime() - pinged[k] < 8) then return false end
    if not pending[k] then
        gone[k] = true
        local key = bnFor[k]
        if key and gaOf[key] then   -- what was just sent goes again, the other way
            viaBN[key] = k
            for _, r in ipairs(recent[k] or {}) do
                if GetTime() - r.t < 8 then BnData(gaOf[key], r.payload) end
            end
            recent[k] = nil
        end
    end
    return heard[k] == true or bnFor[k] ~= nil   -- (typed whispers to a Battle.net friend never go to the character: this line is ours)
end
function addon.SendMsg(name, payload)
    if Store.IsBN(name) then   -- Heyo-to-Heyo messages go to the character he is playing (nothing if he is not in WoW, or if it is switched off)
        if addon.Opt("bnetsync") == false then return end
        addon.BNetFriends()
        local key = Store.Key(name)
        name = charOf[key]
        if not name then return end
        local k = Who(name)
        if viaBN[key] == k then BnData(gaOf[key], payload); return end   -- (only while he is on that same character)
        bnFor[k] = key
        local list = recent[k] or {}
        list[#list + 1] = { payload = payload, t = GetTime() }
        if #list > 8 then table.remove(list, 1) end
        recent[k] = list
    end
    if C_ChatInfo and C_ChatInfo.SendAddonMessage and name and name ~= "" then
        if gone[Who(name)] then return end
        pinged[Who(name)] = GetTime()
        pcall(C_ChatInfo.SendAddonMessage, Typing.PREFIX, payload, "WHISPER", name)
    end
end

-- Battle.net friends who are online in this game: a plain whisper to their character reaches them
local bnet, bnetAt
local byChar = {}   -- character -> the Battle.net chat of the friend who plays it

-- one friend, in the newer shape, from whichever Battle.net API this client has
local function FriendAt(i)
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo then return C_BattleNet.GetFriendAccountInfo(i) end
    if BNGetFriendInfo then
        local id, name, tag, _, char, gaid, client, online, _, _, _, _, note = BNGetFriendInfo(i)
        if not id then return nil end
        local g = { isOnline = online, clientProgram = client, characterName = char }
        if BNGetGameAccountInfo and gaid then
            local _, gchar, gclient, realm, _, faction, _, class, _, zone, level = BNGetGameAccountInfo(gaid)
            g.characterName = gchar or char; g.clientProgram = gclient or client; g.realmName = realm; g.factionName = faction
            g.className = class; g.areaName = zone; g.characterLevel = tonumber(level)
        end
        return { bnetAccountID = id, accountName = name, battleTag = tag, note = note, gameAccountInfo = g }
    end
end
local function CanReadFriends() return BNGetNumFriends and ((C_BattleNet and C_BattleNet.GetFriendAccountInfo) or BNGetFriendInfo) end
function addon.BNetFriends()
    local nowt = GetTime and GetTime() or 0
    if bnet and (nowt - (bnetAt or 0)) < 15 and (#bnet > 0 or nowt - (bnetAt or 0) < 3) then return bnet end
    local out = {}
    byChar = {}; charOf = {}; gaOf, gaName = {}, {}
    pcall(function()
        if not CanReadFriends() then return end
        local me, myRealm = Me(), GetRealmName and GetRealmName() or ""
        local n = BNGetNumFriends()
        for i = 1, n do
            local info = FriendAt(i)
            local g = info and info.gameAccountInfo
            if info and info.accountName and info.accountName ~= "" and g and g.isOnline and not (g.clientProgram == "WoW" and g.characterName and g.characterName ~= "") then
                -- online but not in WoW (the app, another game): reachable through Battle.net
                out[#out + 1] = { name = "bn:" .. Store.Tag(info), who = info.accountName, tag = info.battleTag, note = info.note, text = g.richPresence or g.clientProgram, bnOnly = true }
            end
            if g and g.isOnline and g.clientProgram == "WoW" and g.characterName and g.characterName ~= "" and g.characterName ~= me then
                local realm = g.realmName or ""
                local name = g.characterName
                if realm ~= "" and realm ~= myRealm then name = name .. "-" .. realm:gsub("%s", "") end
                local acct = Store.Tag(info)
                if acct and acct ~= "" then
                    if g.gameAccountID then
                        gaOf[Store.Key("bn:" .. acct)] = g.gameAccountID; gaName[g.gameAccountID] = "bn:" .. acct
                    end
                    byChar[Store.Key(g.characterName)] = "bn:" .. acct; name = "bn:" .. acct
                    charOf[Store.Key("bn:" .. acct)] = (realm ~= "" and realm ~= myRealm) and (g.characterName .. "-" .. realm:gsub("%s", "")) or g.characterName
                end
                out[#out + 1] = { name = name, character = g.characterName, class = g.classFile, who = info.accountName, tag = info.battleTag, level = g.characterLevel,
                    className = g.className, realm = realm, zone = g.areaName, faction = g.factionName, note = info.note, text = g.richPresence }
            end
        end
    end)
    table.sort(out, function(a, b) return Store.Short(a.name):lower() < Store.Short(b.name):lower() end)
    -- Battle.net chats are named after the character the friend is playing (kept when they log off)
    pcall(function()
        if not (CanReadFriends() and addon.GetDB) then return end
        local d = addon.GetDB()
        for i = 1, BNGetNumFriends() do
            local info = FriendAt(i)
            local g = info and info.gameAccountInfo
            if info and info.accountName and g and g.isOnline and g.clientProgram == "WoW" and g.characterName and g.characterName ~= "" then
                local bkey = Store.Key("bn:" .. Store.Tag(info))
                local ckey = Store.Key(g.characterName)
                -- an older chat with this friend's character joins their Battle.net chat
                if d.chats and d.chats[ckey] and not d.chats[ckey].group then
                    local bc = Store.Chat(d, "bn:" .. Store.Tag(info), true)
                    bc.bn = true
                    if Store.Merge(d, ckey, bkey) and addon.UI then addon.UI.Changed(nil, false) end
                end
                local c = Store.Chat(d, "bn:" .. Store.Tag(info))
                if c then c.char = g.characterName; c.class = g.classFile or c.class end
            end
        end
    end)
    bnet = out; bnetAt = GetTime and GetTime() or 0
    return out
end
-- what is known about the Battle.net friend behind a chat (a Battle.net chat, or the character row of a friend who is in WoW)
function addon.FriendInfo(name)
    local key = Store.Key(name)
    for _, f in ipairs(addon.BNetFriends()) do
        if Store.Key(f.name) == key then return f end
    end
    if Store.IsBN(name) then
        local want, found = Store.Short(name):lower(), nil
        pcall(function()
            for i = 1, (BNGetNumFriends and BNGetNumFriends() or 0) do
                local info = FriendAt(i)
                if info and (Store.Tag(info) or ""):lower() == want then
                    local g = info.gameAccountInfo or {}
                    found = { name = name, who = info.accountName, tag = info.battleTag, note = info.note, offline = not g.isOnline }
                    if g.isOnline and g.clientProgram == "WoW" and g.characterName and g.characterName ~= "" then
                        found.character = g.characterName; found.level = g.characterLevel; found.className = g.className
                        found.zone = g.areaName; found.realm = g.realmName; found.faction = g.factionName
                    elseif g.isOnline then
                        found.bnOnly = true; found.text = g.richPresence or g.clientProgram
                    end
                    return
                end
            end
        end)
        return found
    end
end
-- the chat name for a friend the game's chat box names by their account name
function addon.BnChatName(t)
    local found
    pcall(function()
        for i = 1, (BNGetNumFriends and BNGetNumFriends() or 0) do
            local info = C_BattleNet and C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(i)
            if info and info.accountName == t then found = Store.Tag(info); return end
        end
    end)
    return "bn:" .. (found or (tostring(t):gsub("|K.-|k", ""):gsub("|[kK]", "")))
end
-- one chat per person: a friend's character whispers join their Battle.net chat
function addon.Canon(name)
    if not name or Store.IsBN(name) then return name end
    addon.BNetFriends()
    return byChar[Store.Key(name)] or name
end
function addon.BNetChanged() bnet = nil; if addon.UI then addon.UI.Changed(nil, false) end end

-- the Invite button: the person behind the chat (or everyone in a Heyo group) into your game group
function addon.InviteChat(c)
    if not c then return false end
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if c.group then
        local me, n = Store.Key(Me()), 0
        for _, who in ipairs(c.group.members) do
            if Store.Key(who) ~= me and invite then invite(who); n = n + 1 end
        end
        return n > 0
    end
    if Store.IsBN(c.name) then
        addon.BNetFriends()
        local ga = gaOf[c.key]
        if ga and BNInviteFriend then BNInviteFriend(ga); return true end
        if charOf[c.key] and invite then invite(charOf[c.key]); return true end
        addon.Print(Store.Display(c) .. " is not in the game right now.")
        return false
    end
    if not invite then return false end
    invite(c.name)
    return true
end

-- which computer each of us plays on: Windows shows blue, Mac and Linux green (told to each other once per session)
function addon.MyPlatform()
    if IsWindowsClient and IsWindowsClient() then return "W" end
    if IsMacClient and IsMacClient() then return "M" end
    if IsLinuxClient and IsLinuxClient() then return "L" end
end
local hello = {}
function addon.Hello(name)
    local p, key = addon.MyPlatform(), Store.Key(name)
    if not p or hello[key] then return end
    local c = Store.Chat(addon.GetDB(), name)
    if c and c.group then return end
    hello[key] = true
    addon.SendMsg(name, "P|" .. p)
    local photo = addon.Opt("photo")
    if photo and photo ~= "class" and Store.IsPhoto(photo) then addon.SendMsg(name, "AV|" .. photo) end
end

-- my contact photo, shown next to my name in other people's Heyo: the class icon (default), just my initial, or a sticker
function addon.SetMyPhoto(code)
    if not Store.IsPhoto(code) then return end
    local d = addon.GetDB()
    d.opts.photo = code
    for _, c in pairs(d.chats) do
        if not c.group and c.platform then addon.SendMsg(c.name, "AV|" .. code) end   -- everyone I know has Heyo
    end
end

function addon.TypingOut(name, hasText)
    if not addon.Opt("typing") then return end
    local c = Store.Chat(addon.GetDB(), name)
    if c and c.group then return end
    local msg = Typing.Out(typingState, Store.Key(name), hasText, GetTime and GetTime() or 0)
    if msg then addon.SendMsg(name, msg) end
end

-- tell them I have read what they sent (the fingerprint of their last message)
function addon.Receipt(c)
    if not (c and not c.group and addon.Opt("receipts")) then return end
    for i = #c.msgs, 1, -1 do
        if not c.msgs[i].out then addon.SendMsg(c.name, "RD|" .. c.msgs[i].h); return end
    end
end

function addon.React(c, m, code)
    if c.group then return end
    local cur = m.reacts and m.reacts.mine
    local new = (cur ~= code) and code or nil
    Store.React(c, m.h, new, "mine")
    addon.SendMsg(c.name, "R|" .. m.h .. "|" .. (new or "none"))
end

-- take back one of my messages (their Heyo hides it too)
function addon.Unsend(c, m)
    if c.group or not Store.CanUnsend(m, Now()) then return false end
    Store.Unsend(c, m.h, true)
    addon.SendMsg(c.name, "U|" .. m.h)
    return true
end

--------------------------------------------------------------------------------
-- Whispers in and out
--------------------------------------------------------------------------------
local function ClassOf(guid)
    if guid and guid ~= "" and GetPlayerInfoByGUID then
        local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
        if ok then return class end
    end
end

-- a new message arrived in chat c: read it if it is open, else count it and tell me (unless it is a quiet time)
local function Notify(c, from, wasWhisper, force)
    local d = addon.GetDB()
    local quiet = addon.Quiet(from)
    local viewing = addon.UI and addon.UI.IsViewing(c.key)
    if viewing then Store.Read(d, c.name); if wasWhisper then addon.Receipt(c) end end
    if addon.UI then
        addon.UI.Changed(c.key, viewing)
        if viewing then addon.UI.Effect(c.msgs[#c.msgs] and c.msgs[#c.msgs].text, c.key) end
        if not viewing and (not c.muted or force) and not quiet then
            if d.opts.sound then addon.PlayMessageSound() end
            if d.opts.banner then addon.UI.Banner(c, c.msgs[#c.msgs] and c.msgs[#c.msgs].text or "") end
        end
    end
    return quiet
end

local function OnWhisper(text, sender, guid)
    local d = addon.GetDB()
    local raw = sender   -- groups and invites are about the character; whisper-chat messages belong to the friend's chat
    sender = addon.Canon(sender)
    -- BoxerUI's group finder keeps its own chatter: not saved here
    if BoxerUIFinderChat and BoxerUIFinderChat(raw, Store.Chat(d, sender) ~= nil, true) then return end
    local key = Store.Key(sender)
    local c, m = Store.Add(d, sender, text, false, Now(), { class = ClassOf(guid) })
    if not c then return end
    if Store.IsBN(sender) then c.bn = true; bnet = nil; addon.BNetFriends() end   -- name the chat after the character
    Store.ApplyPending(c, m)
    Typing.Note(typingState, key, false, 0)
    local quiet = Notify(c, sender, true)
    local ok, reply = Store.ShouldAutoReply(c, Now(), d.opts, quiet)
    if ok and SendChatMessage then
        c.autoAt = Now()
        SendChatMessage(reply, "WHISPER", nil, sender)
    end
end

-- Battle.net whispers: the game hands them over by account id, with a name that can be hidden behind a code
local function BnAccount(id)
    if not id then return nil end
    local ok, info = pcall(function() return C_BattleNet and C_BattleNet.GetAccountInfoByID and C_BattleNet.GetAccountInfoByID(id) end)
    if ok and info then return info end
end
local function BnName(id, sender)
    local info = BnAccount(id)
    local n = Store.Tag(info)
    if not n or n == "" then n = info and info.battleTag and info.battleTag:gsub("#.*$", "") end
    if not n or n == "" then n = tostring(sender or "?"):gsub("|K.-|k", ""):gsub("|[kK]", "") end
    return "bn:" .. n, info
end
function addon.BnIdFor(name)
    local want = Store.Short(name):lower()
    local found
    pcall(function()
        for i = 1, (BNGetNumFriends and BNGetNumFriends() or 0) do
            local info = FriendAt(i)
            if info and ((Store.Tag(info) or ""):lower() == want or ((info.battleTag or ""):gsub("#.*$", ""):lower() == want)) then found = info.bnetAccountID; return end
        end
    end)
    return found
end

local function OnBnWhisper(text, sender, id)
    local d = addon.GetDB()
    local name, info = BnName(id, sender)
    local c, m = Store.Add(d, name, text, false, Now(), nil)
    if not c then return end
    c.bn = true
    Store.ApplyPending(c, m)
    bnet = nil; addon.BNetFriends()   -- re-read the friend list so the chat shows the character they are on now
    local on = charOf[Store.Key(name)]
    if on then Heard(on) end
    Notify(c, name, false)
end

local function OnBnSent(text, sender, id)
    local d = addon.GetDB()
    local name = BnName(id, sender)
    local c = Store.Sent(d, name, text, Now())
    if not c then return end
    c.bn = true
    if addon.UI then addon.UI.Changed(Store.Key(name), true) end
end

local function OnSent(text, target)
    local d = addon.GetDB()
    local raw = target
    target = addon.Canon(target)
    if BoxerUIFinderChat and BoxerUIFinderChat(raw, Store.Chat(d, target) ~= nil) then return end
    local c = Store.Sent(d, target, text, Now())
    if not c then return end
    if addon.UI then addon.UI.Changed(Store.Key(target), true) end
end

-- a friend with an alert switched on has come online
local function Alert(c, text)
    if not (c and c.alert) or c.muted then return end
    if addon.Quiet and addon.Quiet(c.name) then return end
    if addon.UI then addon.UI.Banner(c, text) end
    if addon.GetDB().opts.sound then addon.PlayMessageSound() end
end
local function OnBnOnline(id)
    local info = BnAccount(id)
    if info and info.accountName and info.accountName ~= "" then
        Alert(Store.Chat(addon.GetDB(), "bn:" .. Store.Tag(info)), "is online now")
    end
end

local function OnSystem(text)
    local missed = Store.NotFound(text)
    if HiddenMiss(text) and not pending[Who(missed)] then return end
    local online = Store.OnlineName(text)
    if online then
        local d = addon.GetDB()
        Alert(Store.Chat(d, addon.Canon(online)) or Store.Chat(d, online), "is online now")
        return
    end
    local name = Store.NotFound(text)
    if not name then return end
    local c = Store.MarkFailed(addon.GetDB(), name)
    if c and addon.UI then addon.UI.Changed(c.key, true) end
end

local function OnAway(text, sender)
    local c = Store.SetAway(addon.GetDB(), sender, text)
    if c and addon.UI then addon.UI.Changed(c.key, true) end
end

-- Whispers stay out of the game's chat the way WIM does it: a filter that only ever answers "hide" or "leave it", never changes
-- the message, and steps aside the moment anything is "secret" (dungeons, raids), so the game's own chat handles those itself.
local function Filter(_, _, ...)
    if issecretvalue then
        for i = 1, select("#", ...) do
            if issecretvalue((select(i, ...))) then return false end
        end
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return false end
    local ok, hide = pcall(function() return not Off() and addon.GetDB().opts.hide end)
    return ok and hide and true or false
end

-- send a whisper (it shows as "sending" until the game says it went)
function addon.Send(name, text, quoted)
    name = addon.Canon(name)
    pending[Who(name)] = true
    if Store.IsBN(name) and text and text ~= "" then
        local d = addon.GetDB()
        local c, m = Store.Pending(d, name, text, Now())
        c.bn = true
        local id = addon.BnIdFor(name)
        if id and BNSendWhisper and pcall(BNSendWhisper, id, text) then
            if addon.UI then addon.UI.Changed(Store.Key(name), true); addon.UI.Effect(text, Store.Key(name)) end
        else
            m.status = "failed"
            if addon.UI then addon.UI.Changed(Store.Key(name), true) end
        end
        return c, m
    end
    if not (SendChatMessage and name and text and text ~= "") then return end
    addon.TypingOut(name, false)
    addon.Hello(name)
    local d = addon.GetDB()
    local c, m = Store.Pending(d, name, text, Now())
    if quoted and c then
        Store.Quote(c, m.h, quoted, true)
        addon.SendMsg(name, "Q|" .. m.h .. "|" .. quoted)
    end
    SendChatMessage(text, "WHISPER", nil, name)
    if addon.UI then addon.UI.Changed(Store.Key(name), true); addon.UI.Effect(text, Store.Key(name)) end
    return c, m
end

--------------------------------------------------------------------------------
-- Group chats: each message goes to every member's Heyo as a quiet addon message
--------------------------------------------------------------------------------
local GROUP_LIMIT = 230

function addon.SendGroup(c, text)
    if not (c and c.group and text and text ~= "") then return end
    text = text:sub(1, GROUP_LIMIT)
    local mine = Me():lower()
    for _, who in ipairs(c.group.members) do
        if who:lower() ~= mine then addon.SendMsg(who, "G|" .. c.group.id .. "|" .. text) end
    end
    Store.AddGroup(addon.GetDB(), c.group.id, Me(), text, true, Now())
    if addon.UI then addon.UI.Changed(c.key, true); addon.UI.Effect(text, c.key) end
end

-- send to a chat, whatever kind it is
function addon.SendChat(c, text, quoted)
    if c.group then return addon.SendGroup(c, text) end
    return addon.Send(c.name, text, quoted)
end

function addon.NewGroup(name, members)
    local clean = Store.CleanGroupName(name)
    if clean == "" then addon.Print("Give the group a name: /heyo group <name> <member> <member>..."); return end
    local list, mine, seen = { Me() }, Me():lower(), { [Me():lower()] = true }
    for _, who in ipairs(members) do
        local w = Store.Short(who):gsub("[^%w]", "")
        if w ~= "" and not seen[w:lower()] then seen[w:lower()] = true; list[#list + 1] = w:sub(1, 1):upper() .. w:sub(2):lower() end
    end
    if #list < 2 then addon.Print("Add at least one other person to the group."); return end
    local id = Store.Hash(clean .. tostring(GetTime and GetTime() or 0) .. tostring(Now()) .. Me())
    local c = Store.NewGroup(addon.GetDB(), id, clean, list, Now())
    local invite = Store.EncodeInvite(id, clean, list)
    for _, who in ipairs(list) do if who:lower() ~= mine then addon.SendMsg(who, invite) end end
    addon.Print("Made the group \"" .. clean .. "\" and sent invites to " .. (#list - 1) .. " " .. (#list == 2 and "person" or "people") .. ". They need Heyo to see it.")
    if addon.UI then addon.UI.Changed(nil, false) end
    return c
end

-- fix one of my messages (the other Heyo changes its copy too)
function addon.Edit(c, m, text)
    if not (c and m and not c.group and Store.CanEdit(m, Now())) then return false end
    text = tostring(text or ""):sub(1, 230)
    if text == "" or text == m.text then return false end
    if not Store.EditMsg(c, m.h, text, true) then return false end
    addon.SendMsg(c.name, "E|" .. m.h .. "|" .. text)
    if addon.UI then addon.UI.Changed(c.key, true) end
    return true
end

function addon.RenameGroup(c, title)
    if not (c and c.group) then return end
    local clean = Store.RenameGroup(c, title)
    if not clean then addon.Print("Give the group a name: /rename New name"); return end
    local mine = Me():lower()
    for _, who in ipairs(c.group.members) do
        if who:lower() ~= mine then addon.SendMsg(who, "GN|" .. c.group.id .. "|" .. clean) end
    end
    Store.AddGroup(addon.GetDB(), c.group.id, Me(), "renamed the group to " .. clean, true, Now())
    if addon.UI then addon.UI.Changed(c.key, true) end
end

function addon.AddToGroup(c, who)
    if not (c and c.group) then return end
    local w = Store.AddMember(c, who or "")
    if not w then addon.Print("Pick someone who is not in the group yet: /add Name"); return end
    local mine = Me():lower()
    addon.SendMsg(w, Store.EncodeInvite(c.group.id, c.title or "Group", c.group.members))
    for _, other in ipairs(c.group.members) do
        if other:lower() ~= mine and other:lower() ~= w:lower() then addon.SendMsg(other, "GA|" .. c.group.id .. "|" .. w) end
    end
    Store.AddGroup(addon.GetDB(), c.group.id, Me(), "added " .. w, true, Now())
    if addon.UI then addon.UI.Changed(c.key, true) end
end

function addon.LeaveGroup(c)
    if not (c and c.group) then return end
    local mine = Me():lower()
    for _, who in ipairs(c.group.members) do
        if who:lower() ~= mine then addon.SendMsg(who, "GL|" .. c.group.id) end
    end
    Store.Forget(addon.GetDB(), c.name)
    if addon.UI then addon.UI.Changed(nil, false) end
end

local function AcceptInvite(inv)
    local d = addon.GetDB()
    if Store.Chat(d, Store.GroupKey(inv.id)) then return end
    Store.NewGroup(d, inv.id, inv.name, inv.members, Now())
    addon.Print("You joined the group \"" .. inv.name .. "\".")
    if addon.UI then addon.UI.Changed(nil, false) end
end

--------------------------------------------------------------------------------
-- Sharing where I am
--------------------------------------------------------------------------------
function addon.MyPlace()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return nil end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    if not x or (x == 0 and y == 0) then return nil end
    return { map = map, x = math.floor(x * 1000 + 0.5), y = math.floor(y * 1000 + 0.5), zone = (GetZoneText and GetZoneText()) or "here" }
end

function addon.ShareLocation(c)
    if not c or c.group then addon.Print("Locations can be shared in a whisper chat."); return end
    local p = addon.MyPlace()
    if not p then addon.Print("I can't tell where you are right now (try again outside a loading screen)."); return end
    local text = string.format("I'm in %s (%.1f, %.1f)", p.zone, p.x / 10, p.y / 10)
    local _, m = addon.Send(c.name, text)
    if m then
        m.loc = p
        addon.SendMsg(c.name, string.format("L|%s|%d|%d|%d|%s", m.h, p.map, p.x, p.y, p.zone:gsub("|", "")))
    end
end

-- an arrow to a shared place: TomTom if the player has it, else the game's own map pin
-- quiet = no chat line; track = this is a live place that keeps moving (the old arrow is taken away first)
local trackedUid
function addon.GoTo(loc, quiet, track)
    if type(loc) ~= "table" or type(loc.map) ~= "number" then return end
    local x, y = loc.x / 1000, loc.y / 1000
    local name = loc.zone or "Heyo"
    local function Say(line) if not quiet then addon.Print(line) end end
    if _G.TomTom and TomTom.AddWaypoint then
        if track and trackedUid and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, trackedUid); trackedUid = nil end
        local ok, uid = pcall(TomTom.AddWaypoint, TomTom, loc.map, x, y, { title = name, persistent = false, minimap = true, world = true })
        if track and ok then trackedUid = uid end
        Say("Waypoint set: " .. name .. " (TomTom)")
        return
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local ok = pcall(function()
            C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(loc.map, x, y))
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        end)
        if ok then Say("Map pin set: " .. name); return end
    end
    Say(string.format("%s: open your map, around %.1f, %.1f", name, x * 100, y * 100))
end

--------------------------------------------------------------------------------
-- Live location: my place keeps moving on their map for 15 minutes, an hour or 8 hours
--------------------------------------------------------------------------------
local live = {}      -- chat key -> { h = the message, ends, last = the place I last sent, sentAt, name }
local follow         -- { key, h }: the live place whose arrow I am following
function addon.LiveActive(c) return c ~= nil and live[c.key] ~= nil end
function addon.LiveEnds(c) return c and live[c.key] and live[c.key].ends or nil end

local function LiveMsg(kind, h, p)
    return string.format("%s|%s|%d|%d|%d|%s", kind, h, p.map, p.x, p.y, (tostring(p.zone or ""):gsub("|", "")))
end

function addon.LiveStart(c, minutes)
    if not c or c.group then addon.Print("A live location can be shared in a whisper chat."); return end
    if live[c.key] then addon.LiveStop(c, true) end
    local p = addon.MyPlace()
    if not p then addon.Print("I can't tell where you are right now (try again outside a loading screen)."); return end
    local now = Now()
    local span = minutes >= 60 and (minutes / 60 .. (minutes == 60 and " hour" or " hours")) or (minutes .. " minutes")
    local text = string.format("I'm sharing my live location with you for %s (%s, %.1f, %.1f)", span, p.zone, p.x / 10, p.y / 10)
    local _, m = addon.Send(c.name, text)
    if not m then return end
    m.loc = p; m.live = true; m.liveT = now; m.liveEnds = now + minutes * 60
    live[c.key] = { h = m.h, ends = now + minutes * 60, last = p, sentAt = now, name = c.name }
    addon.SendMsg(c.name, LiveMsg("L", m.h, p))    -- Heyos from before live locations show it as a plain place
    addon.SendMsg(c.name, LiveMsg("LV", m.h, p))
    if addon.UI then addon.UI.Changed(c.key, true) end
end

function addon.LiveStop(c, quiet)
    local s = c and live[c.key]
    if not s then return end
    live[c.key] = nil
    addon.SendMsg(s.name, "LE|" .. s.h)
    Store.LiveEnd(c, s.h, true)
    if not quiet then addon.Print("Stopped sharing your live location with " .. Store.Display(c) .. ".") end
    if addon.UI then addon.UI.Changed(c.key, addon.UI.IsViewing(c.key)) end
end

-- every few seconds: send the new place if I moved (and now and then even if I did not, so they know I am still sharing)
function addon.LiveTick()
    local now = Now()
    for key, s in pairs(live) do
        local c = Store.Chat(addon.GetDB(), s.name)
        if not c then
            live[key] = nil
        elseif now >= s.ends then
            addon.LiveStop(c, true)
            addon.Print("Your live location with " .. Store.Display(c) .. " ended.")
        else
            local p = addon.MyPlace()
            if p then
                local moved = p.map ~= s.last.map or math.abs(p.x - s.last.x) + math.abs(p.y - s.last.y) >= 3
                if moved or now - s.sentAt >= 30 then
                    s.last, s.sentAt = p, now
                    addon.SendMsg(s.name, LiveMsg("LV", s.h, p))
                    Store.LiveUpdate(c, s.h, p, true, now)
                end
            end
        end
    end
end

-- click a live place: the arrow follows it as it moves
function addon.Follow(c, m)
    if not (c and m and m.loc) then return end
    follow = { key = c.key, h = m.h }
    addon.GoTo(m.loc, false, true)
end

--------------------------------------------------------------------------------
-- Message effects (the other Heyo plays them on the bubble)
--------------------------------------------------------------------------------
local fxHinted
function addon.SendEffect(c, m, kind)
    if not (c and m and not c.group and Store.IsFx(kind)) then return end
    Store.SetFx(c, m.h, kind, true)
    addon.SendMsg(c.name, "FX|" .. m.h .. "|" .. kind)
    if not c.platform and not fxHinted then
        fxHinted = true
        addon.Print("Effects are only seen by people who have Heyo too.")
    end
end

--------------------------------------------------------------------------------
-- Send later
--------------------------------------------------------------------------------
function addon.CheckLater()
    local d = addon.GetDB()
    for _, r in ipairs(Store.Remind.Due(d, Now())) do
        addon.Print("Reminder - " .. Store.Short(r.name) .. ": " .. r.text)
        local rc = Store.Chat(d, r.name)
        if rc and addon.UI then addon.UI.Banner(rc, "Reminder: " .. r.text) end
        if d.opts.sound then addon.PlayMessageSound() end
    end
    local due, late = Store.Later.Due(d, Now())
    for _, j in ipairs(due) do
        local c = Store.Chat(d, j.name)
        if c and c.group then addon.SendGroup(c, j.text) else addon.Send(j.name, j.text) end
    end
    if late > 0 then addon.Print(late .. " scheduled " .. (late == 1 and "message was" or "messages were") .. " more than an hour late, so I dropped " .. (late == 1 and "it" or "them") .. ".") end
    if (#due > 0 or late > 0) and addon.UI then addon.UI.Changed(nil, false) end
end

-- "remind me about this message" (in a few minutes)
function addon.Remind(c, m, minutes)
    if not (c and m and m.text) then return end
    Store.Remind.Add(addon.GetDB(), c.name, Store.Snippet(m.text), Now() + minutes * 60)
    addon.Print("I will remind you about that message from " .. Store.Display(c) .. " in " .. (minutes >= 60 and (minutes / 60 .. " hour") or (minutes .. " minutes")) .. ".")
end

function addon.Schedule(c, text, minutes)
    Store.Later.Add(addon.GetDB(), c.name, text, Now() + minutes * 60)
    addon.Print("Scheduled for " .. Store.Short(c.name) .. " in " .. minutes .. " minutes. Open the + menu to cancel.")
end

local function StartLater()
    addon.CheckLater()
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(10, addon.CheckLater); C_Timer.NewTicker(5, addon.LiveTick) end
end

--------------------------------------------------------------------------------
-- What other Heyos tell me
--------------------------------------------------------------------------------
local function OnAddon(prefix, msg, _, sender)
    if prefix ~= Typing.PREFIX then return end
    if Who(sender) ~= Who(Me()) then Heard(sender) end
    local raw = sender   -- groups and invites are about the character; whisper-chat messages belong to the friend's chat
    sender = addon.Canon(sender)
    local d = addon.GetDB()
    -- BoxerUI's group finder keeps its own chatter: not saved here
    if BoxerUIFinderChat and BoxerUIFinderChat(raw, Store.Chat(d, sender) ~= nil, true) then return end
    local key = Store.Key(sender)
    if key == "" or Store.Key(sender) == Me():lower() then return end
    local now = GetTime and GetTime() or 0
    if msg == "T1" or msg == "T0" then
        if not d.opts.typing then return end
        Typing.Note(typingState, key, msg == "T1", now)
        if addon.UI then addon.UI.TypingChanged(key) end
        if msg == "T1" and C_Timer and C_Timer.After then
            C_Timer.After(Typing.HOLD + 0.2, function() if addon.UI then addon.UI.TypingChanged(key) end end)
        end
        return
    end
    -- groups
    local gid, gtext = msg:match("^G|(%x+)|(.*)$")
    if gid then
        local sender = raw
        local c = Store.Chat(d, Store.GroupKey(gid))
        if c and Store.IsMember(c, sender) then
            local gc = Store.AddGroup(d, gid, sender, gtext, false, Now())
            -- an @mention of me gets through even a muted group
            local mention = gtext:lower():find("@" .. Me():lower(), 1, true) ~= nil
            if gc then Notify(gc, sender, false, mention) end
        end
        return
    end
    -- a group was renamed, or someone was added
    local ngid, ntitle = msg:match("^GN|(%x+)|(.+)$")
    if ngid then
        local sender = raw
        local c = Store.Chat(d, Store.GroupKey(ngid))
        if c and Store.IsMember(c, sender) then
            local clean = Store.RenameGroup(c, ntitle)
            if clean then
                Store.AddGroup(d, ngid, sender, "renamed the group to " .. clean, false, Now())
                if addon.UI then addon.UI.Changed(c.key, addon.UI.IsViewing(c.key)) end
            end
        end
        return
    end
    local agid, awho = msg:match("^GA|(%x+)|(%w+)$")
    if agid then
        local sender = raw
        local c = Store.Chat(d, Store.GroupKey(agid))
        if c and Store.IsMember(c, sender) then
            local w = Store.AddMember(c, awho)
            if w then
                Store.AddGroup(d, agid, sender, "added " .. w, false, Now())
                if addon.UI then addon.UI.Changed(c.key, addon.UI.IsViewing(c.key)) end
            end
        end
        return
    end
    local plat = msg:match("^P|([WML])$")
    if plat then
        local pc = Store.Chat(d, sender)
        if pc and not pc.group then
            pc.platform = plat
            addon.Hello(sender)
            if addon.UI then addon.UI.Changed(key, addon.UI.IsViewing(key)) end
        end
        return
    end
    local inv = Store.DecodeInvite(msg)
    if inv then
        local sender = raw
        local key = Store.Key(raw)
        local invited = false
        for _, who in ipairs(inv.members) do if who:lower() == Me():lower() then invited = true end end
        if not invited then return end
        if Store.Chat(d, sender) or addon.IsFriend(sender) or addon.IsGuildmate(sender) then
            AcceptInvite(inv)
        else
            d.invites[key] = inv
            addon.Print(Store.Short(sender) .. " invited you to the Heyo group \"" .. inv.name .. "\". Type /heyo join " .. Store.Short(sender) .. " to accept.")
        end
        return
    end
    local leave = msg:match("^GL|(%x+)$")
    if leave then
        local sender = raw
        local c = Store.Chat(d, Store.GroupKey(leave))
        if c and Store.IsMember(c, sender) then
            Store.RemoveMember(c, sender)
            Store.AddGroup(d, leave, sender, "left the group", false, Now())
            if addon.UI then addon.UI.Changed(c.key, addon.UI.IsViewing(c.key)) end
        end
        return
    end
    -- the rest are about a whisper chat
    local c = Store.Chat(d, sender)
    if not c then return end
    local eh, etext = msg:match("^E|(%x+)|(.+)$")
    if eh then
        Store.EditMsg(c, eh, etext, false)
        if addon.UI then addon.UI.Changed(key, addon.UI.IsViewing(key)) end
        return
    end
    local av = msg:match("^AV|(%w+)$")
    if av then
        if Store.IsPhoto(av) then c.photo = av; if addon.UI then addon.UI.Changed(nil, false) end end
        return
    end
    local lvh, lvmap, lvx, lvy, lvzone = msg:match("^LV|(%x+)|(%d+)|(%d+)|(%d+)|?(.*)$")
    if lvh then
        local loc = { map = tonumber(lvmap), x = tonumber(lvx), y = tonumber(lvy), zone = lvzone ~= "" and lvzone or nil }
        local m = Store.LiveUpdate(c, lvh, loc, false, Now())
        if follow and follow.key == c.key and follow.h == lvh then addon.GoTo(loc, true, true) end
        if m and not m.liveShown then m.liveShown = true; if addon.UI then addon.UI.Changed(key, addon.UI.IsViewing(key)) end end
        return
    end
    local leh = msg:match("^LE|(%x+)$")
    if leh then
        Store.LiveEnd(c, leh, false)
        if follow and follow.key == c.key and follow.h == leh then
            follow = nil
            addon.Print(Store.Display(c) .. " stopped sharing their location.")
        end
        if addon.UI then addon.UI.Changed(key, addon.UI.IsViewing(key)) end
        return
    end
    local lh, map, x, y, zone = msg:match("^L|(%x+)|(%d+)|(%d+)|(%d+)|?(.*)$")
    if lh then
        Store.Locate(c, lh, { map = tonumber(map), x = tonumber(x), y = tonumber(y), zone = zone ~= "" and zone or nil }, false)
    else
        local kind, a, b = msg:match("^(%u+)|(%x+)|?(%w*)$")
        if kind == "R" then
            Store.React(c, a, Store.IsReaction(b) and b or nil, "theirs")
        elseif kind == "RD" then
            Store.Receipt(c, a, Now())
        elseif kind == "Q" and #b == 8 then
            Store.Quote(c, a, b, false)
        elseif kind == "U" then
            Store.Unsend(c, a, false)
        elseif kind == "FX" and Store.IsFx(b) then
            Store.SetFx(c, a, b, false)
        else
            return
        end
    end
    if addon.UI then addon.UI.Changed(key, addon.UI.IsViewing(key)) end
end

--------------------------------------------------------------------------------
-- The command
--------------------------------------------------------------------------------
-- the message chime (media\message.ogg, made by tools\build_heyo_sound.py); the game's whisper ping if the file is not there yet
local CHIME = "Interface\\AddOns\\ForeverLazy\\media\\heyo\\message.ogg"
-- the small sound of sending a message (Options: "Send sound")
function addon.PlaySendSound()
    if addon.Opt("sendsound") == false then return end
    -- our own little sound first (the game's built-in scroll sound is silent on some clients)
    if PlaySoundFile then
        local ok, willPlay = pcall(PlaySoundFile, "Interface\\AddOns\\ForeverLazy\\media\\heyo\\send.ogg", "SFX")
        if ok and willPlay ~= false then return end
    end
    if PlaySound then pcall(PlaySound, (SOUNDKIT and (SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.U_CHAT_SCROLL_BUTTON)) or 856) end
end

function addon.PlayMessageSound()
    if PlaySoundFile then
        local ok, willPlay = pcall(PlaySoundFile, CHIME, "SFX")
        if ok and willPlay ~= false then return end
    end
    if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081) end
end
-- Forever Lazy has an extra whisper ping of its own; with Heyo's sound on it leaves whispers to Heyo, so you never hear two
function _G.HeyoSoundIsOn() if Off() then return false end local ok, d = pcall(addon.GetDB); return ok and d and d.opts and d.opts.sound == true or false end
local HELP = "/heyo (or /hey) opens your whispers, and /heyo <name> starts a chat. Everything else is in the window: Options (settings and text size), Quiet (focus modes), Tools (auto-reply, quick switch, what's new, bug report), Group (new group), and right-click a chat (own window, forget, look)."

local function Flag(word, name, onText, offText)
    local d = addon.GetDB()
    if word == "on" then d.opts[name] = true elseif word == "off" then d.opts[name] = false
    else d.opts[name] = not d.opts[name] end
    addon.Print(d.opts[name] and onText or offText)
    if addon.UI then addon.UI.OptionsChanged() end
end

function addon.SetFocus(name)
    local d = addon.GetDB()
    local want
    if name then
        local low = name:lower()
        if low == "dnd" then low = "do not disturb" end
        for _, f in ipairs(Store.FOCUS_ORDER) do if f:lower() == low then want = f end end
    end
    d.opts.focus = want
    d.opts.dnd = false
    addon.Print(want and ("Focus: " .. want .. ".") or "Focus is off.")
    if addon.UI then addon.UI.OptionsChanged() end
    return want
end

-- "/heyo friends": what the game says about each Battle.net friend who is online, in a window of its own (for bug hunting)
local friendWin
local function FriendCheck()
    local lines = {}
    local n = (BNGetNumFriends and BNGetNumFriends()) or 0
    for i = 1, n do
        local ok, info = pcall(FriendAt, i)
        local g = ok and info and info.gameAccountInfo
        if g and g.isOnline then
            local key = Store.Key("bn:" .. tostring(Store.Tag(info)))
            local c = Store.Chat(addon.GetDB(), "bn:" .. tostring(Store.Tag(info)))
            lines[#lines + 1] = string.format("%d. game=%s  character=%s  realm=%s  project=%s  |  Heyo shows %s", i,
                tostring(g.clientProgram), tostring(g.characterName), tostring(g.realmName), tostring(g.wowProjectID),
                c and tostring(c.char) or "-")
            addon.BNetFriends()
            lines[#lines + 1] = "      hidden notes go to: " .. tostring(charOf[key])
            local api = C_BattleNet
            if api and api.GetFriendNumGameAccounts and api.GetFriendGameAccountInfo then
                for j = 1, api.GetFriendNumGameAccounts(i) or 0 do
                    local a = api.GetFriendGameAccountInfo(i, j)
                    if a then
                        lines[#lines + 1] = string.format("      signed in %d: %s  %s  %s  project=%s", j,
                            tostring(a.clientProgram), tostring(a.characterName), tostring(a.realmDisplayName or a.richPresence), tostring(a.wowProjectID))
                    end
                end
            end
        end
    end
    if #lines == 0 then lines[1] = "No Battle.net friends are online." end
    if not friendWin then
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(640, 360); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); if EverydayKit and EverydayKit.Soften then EverydayKit.Soften(bg) end bg:SetColorTexture(0.055, 0.065, 0.11, 0.99)
        local x = CreateFrame("Button", nil, f, "UIPanelCloseButton"); x:SetPoint("TOPRIGHT", 0, 0)
        local e = CreateFrame("EditBox", nil, f)
        e:SetPoint("TOPLEFT", 14, -36); e:SetPoint("BOTTOMRIGHT", -14, 14)
        e:SetMultiLine(true); e:SetAutoFocus(false); e:SetFontObject(ChatFontNormal)
        e:SetScript("OnEscapePressed", function() f:Hide() end)
        f.text = e
        friendWin = f
    end
    friendWin.text:SetText(table.concat(lines, "\n"))
    friendWin:Show()
end

local function Command(msg)
    local d = addon.GetDB()
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local word, rest = msg:match("^(%S+)%s*(.-)$")
    word = (word or ""):lower()
    if ns.embedded then
        if word == "debug" then local f = SlashCmdList and SlashCmdList["FOREVERLAZY"]; if f then f("debug") end return end
        local why = Off()
        if why then
            addon.Print(why == "standalone" and "The separate Heyo addon is installed, so it runs instead of this one." or "Heyo is switched off. Turn it on in the Forever Lazy options (Chat), then /reload.")
            return
        end
    end
    if msg == "" then if addon.UI then addon.UI.Toggle() end return end
    if word == "help" or msg == "?" then addon.Print(HELP); return end
    if word == "new" or word == "whatsnew" then if addon.UI then addon.UI.WhatsNew(1) end return end
    if word == "friends" then FriendCheck() return end
    if word == "go" or word == "switch" then if addon.UI then addon.UI.Palette() end return end
    if word == "typing" then Flag(rest:lower(), "typing", "Others will see when you type to them.", "Others will not see when you type."); return end
    if word == "size" or word == "text" then
        local n = tonumber(rest)
        if not n then addon.Print("Text size is " .. tostring(d.opts.textSize or 13) .. ". Set it with /heyo size <10 to 20>."); return end
        d.opts.textSize = math.max(10, math.min(20, math.floor(n)))
        addon.Print("Text size is " .. d.opts.textSize .. ".")
        if addon.UI then addon.UI.OptionsChanged(); addon.UI.Changed(nil, true) end
        return
    end
    if word == "sendsound" then Flag(rest:lower(), "sendsound", "A soft sound plays when you send a message.", "Sending is silent."); return end
    if word == "bnet" or word == "battlenet" then Flag(rest:lower(), "bnetsync", "Battle.net friends who have Heyo get your typing signs, receipts and reactions.", "Battle.net chats are plain text only."); return end
    if word == "colours" or word == "colors" then Flag(rest:lower(), "colours", "Bubbles are blue for Windows and green for Mac and Linux.", "Bubbles keep the plain look."); return end
    if word == "receipts" then Flag(rest:lower(), "receipts", "Others will see when you have read their whispers.", "Others will not see when you read."); return end
    if word == "sound" then
        Flag(rest:lower(), "sound", "A sound plays for new whispers.", "No sound for new whispers.")
        if addon.GetDB and addon.GetDB().opts.sound then addon.PlayMessageSound() end          -- so you hear what you turned on
        return
    end
    if word == "banner" then Flag(rest:lower(), "banner", "A small pop-up shows new whispers.", "No pop-up for new whispers."); return end
    if word == "effects" then Flag(rest:lower(), "effects", "Full-window effects are on (gg, <3, lol...).", "Full-window effects are off."); return end
    if word == "dnd" then
        local r = rest:lower()
        if r == "off" then addon.SetFocus(nil) else addon.SetFocus("Do not disturb"); d.opts.dnd = true end
        return
    end
    if word == "focus" then
        local r = rest:lower()
        if r == "" or r == "off" or r == "none" then addon.SetFocus(nil) else
            if not addon.SetFocus(rest) then addon.Print("Focus modes: raiding, away, sleeping, trading, dnd, off.") end
        end
        return
    end
    if word == "hide" then Flag(rest:lower(), "hide", "Whispers stay out of the game's chat, and starting one opens Heyo. /heyo hide off brings the old way back.", "Whispers show in the game's chat again."); return end
    if word == "autoreply" then
        local r = rest:lower()
        if r == "on" or r == "off" or r == "" then
            Flag(r, "autoreply", "Auto-reply is on: while you are in quiet time, people get \"" .. d.opts.autoreplyText .. "\" (once every ten minutes).", "Auto-reply is off.")
        else
            d.opts.autoreplyText = rest:sub(1, 200); d.opts.autoreply = true
            addon.Print("Auto-reply is on, and says: " .. d.opts.autoreplyText)
        end
        return
    end
    if word == "pop" or word == "window" then
        if rest == "" then addon.Print("Say whose chat to open in its own window: /heyo pop <name>"); return end
        if addon.UI then addon.UI.Popout(rest) end
        return
    end
    if word == "group" then
        local name, people = rest:match("^(%S+)%s*(.*)$")
        if not name then addon.Print("Make a group: /heyo group <name> <member> <member>... (the name is one word; use the New group button for more)"); return end
        local list = {}
        for who in people:gmatch("%S+") do list[#list + 1] = who end
        addon.NewGroup(name, list)
        return
    end
    if word == "join" then
        local inv = d.invites[Store.Key(rest)]
        if not inv then addon.Print("No invite from " .. (rest ~= "" and rest or "anyone") .. "."); return end
        d.invites[Store.Key(rest)] = nil
        AcceptInvite(inv)
        return
    end
    if word == "forget" then
        if rest == "" then addon.Print("Say whose chat to forget: /heyo forget <name>"); return end
        addon.Print(Store.Forget(d, rest) and ("Forgot the chat with " .. rest .. ".") or ("No chat with " .. rest .. "."))
        if addon.UI then addon.UI.Changed(nil, false) end
        return
    end
    if addon.UI then addon.UI.Open(msg) end
end
addon.Command = Command

function HeyoHasChat(name)
    local d = addon.GetDB()
    return d ~= nil and Store.Chat(d, addon.Canon(name)) ~= nil
end

SLASH_HEYO1 = "/heyo"
SLASH_HEYO2 = "/hey"
if SlashCmdList then SlashCmdList["HEYO"] = Command end

-- a hidden message that came through Battle.net: the same handling as one whispered by his character
local function OnBnData(prefix, msg, _, ga)
    if prefix ~= Typing.PREFIX or addon.Opt("bnetsync") == false then return end
    addon.BNetFriends()
    local acct = gaName[ga]
    local char = acct and charOf[Store.Key(acct)]
    if not char then return end
    viaBN[Store.Key(acct)] = Who(char)
    OnAddon(prefix, msg, "WHISPER", char)
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "BN_CHAT_MSG_ADDON", "ADDON_LOADED", "PLAYER_LOGIN", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_ADDON",
    "CHAT_MSG_SYSTEM", "CHAT_MSG_AFK", "CHAT_MSG_DND", "GUILD_ROSTER_UPDATE", "BN_FRIEND_ACCOUNT_ONLINE",
    "BN_FRIEND_ACCOUNT_OFFLINE", "BN_FRIEND_INFO_CHANGED", "BN_CONNECTED", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_ACCOUNT_ADDED" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13)
    if Off() then return end
    -- in dungeons and raids chat can be "secret": addons may not read it (the game's own chat still shows it)
    if issecretvalue and (issecretvalue(a1) or issecretvalue(a2)) then return end
    if event == "ADDON_LOADED" then
        if a1 == ADDON then addon.InitDB(); Store.Retire(addon.GetDB()) end
    elseif event == "PLAYER_LOGIN" then
        addon.InitDB()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, Typing.PREFIX) end
        local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
        if add then
            for _, e in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM" }) do pcall(add, e, Filter) end
        end
        if add then
            pcall(add, "CHAT_MSG_SYSTEM", function(_, _, text)
                if issecretvalue and issecretvalue(text) then return false end
                local ok, hide = pcall(function() return not Off() and HiddenMiss(text) end)
                return ok and hide and true or false
            end)
        end
        -- starting a whisper (/w, clicking a name, R to reply) opens the Heyo chat instead of the game's chat box
        if hooksecurefunc and ChatEdit_UpdateHeader and ChatEdit_DeactivateChat then
            hooksecurefunc("ChatEdit_UpdateHeader", function(eb)
                if not (addon.Opt("hide") and addon.UI and eb and eb.GetAttribute) then return end
                local ct = eb:GetAttribute("chatType")
                if ct ~= "WHISPER" and ct ~= "BN_WHISPER" then return end
                local t = eb:GetAttribute("tellTarget")
                if not t or t == "" then return end
                if ct == "BN_WHISPER" then t = addon.BnChatName(t) end
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function() ChatEdit_DeactivateChat(eb); addon.UI.Open(t) end)
                end
            end)
        end
        -- typing /w (or /whisper, /tell) opens Heyo too: "/w " opens it ready for a name, "/w Name " opens that chat
        do
            local WHISPER = { w = true, whisper = true, tell = true, t = true, send = true }
            local function Check(eb)
                if not (addon.Opt("hide") and addon.UI and eb and eb.GetText) or eb.heyoBusy then return end
                local name
                local text = eb:GetText() or ""
                if eb.GetAttribute and (eb:GetAttribute("chatType") == "WHISPER" or eb:GetAttribute("chatType") == "BN_WHISPER") and text == "" then
                    -- the game turns "/w " into whisper mode with an empty box (and a name once one is typed)
                    local t = eb:GetAttribute("tellTarget")
                    if t and t ~= "" then name = (eb:GetAttribute("chatType") == "BN_WHISPER") and addon.BnChatName(t) or t end
                else
                    local cmd, rest = text:match("^/(%a+)%s(.*)$")
                    if not (cmd and WHISPER[cmd:lower()]) then return end
                    name = rest:match("^(%S+)%s$")
                    if rest ~= "" and not name then return end
                end
                eb.heyoBusy = true
                local function Go()
                    eb.heyoBusy = nil
                    eb:SetText(""); if ChatEdit_DeactivateChat then ChatEdit_DeactivateChat(eb) end
                    if name then addon.UI.Open(name) else addon.UI.OpenSearch() end
                end
                if C_Timer and C_Timer.After then C_Timer.After(0, Go) else Go() end
            end
            if hooksecurefunc and ChatEdit_OnTextChanged then hooksecurefunc("ChatEdit_OnTextChanged", Check) end
            for i = 1, 20 do
                local eb = _G["ChatFrame" .. i .. "EditBox"]
                if eb and eb.HookScript then eb:HookScript("OnTextChanged", Check) end
            end
        end        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
        if addon.UI then addon.UI.Start() end
        StartLater()
        local latest = ns.WhatsNew and ns.WhatsNew[1] and ns.WhatsNew[1].version
        if latest and not ns.embedded and addon.GetDB().seen ~= latest then
            addon.GetDB().seen = latest
            if C_Timer and C_Timer.After and addon.UI then C_Timer.After(4, function() addon.UI.WhatsNew(1) end) end
        end
    elseif event == "GUILD_ROSTER_UPDATE" then
        ReadGuild()
    elseif event == "BN_FRIEND_ACCOUNT_ONLINE" or event == "BN_FRIEND_ACCOUNT_OFFLINE" or event == "BN_FRIEND_INFO_CHANGED" or event == "BN_CONNECTED" or event == "BN_FRIEND_LIST_SIZE_CHANGED" or event == "BN_FRIEND_ACCOUNT_ADDED" then
        addon.BNetChanged()
        if event == "BN_FRIEND_ACCOUNT_ONLINE" then OnBnOnline(a1) end
    elseif event == "CHAT_MSG_WHISPER" then
        Heard(a2)
        OnWhisper(a1, a2, a12)
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        pending[Who(a2)] = nil
        gone[Who(a2)] = nil
        OnSent(a1, a2)
    elseif event == "CHAT_MSG_BN_WHISPER" then
        OnBnWhisper(a1, a2, a13)
    elseif event == "CHAT_MSG_BN_WHISPER_INFORM" then
        OnBnSent(a1, a2, a13)
    elseif event == "BN_CHAT_MSG_ADDON" then
        OnBnData(a1, a2, a3, a4)
    elseif event == "CHAT_MSG_ADDON" then
        OnAddon(a1, a2, a3, a4)
    elseif event == "CHAT_MSG_SYSTEM" then
        OnSystem(a1)
    elseif event == "CHAT_MSG_AFK" or event == "CHAT_MSG_DND" then
        OnAway(a1, a2)
    end
end)
