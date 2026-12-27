-- LazyChat: my own chat window in place of the game's. A rounded panel with pill tabs (General, Guild, Party, Whispers,
-- Loot) and a pill to type in. Off until switched on, in the options.
-- The game still receives and words every message: whatever it writes into its first chat window is copied into mine,
-- sorted by the kind of message. Typing goes through the game's own edit box, moved into my window.
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local Print = addon.Print
if addon.chatQuiet then return end   -- the standalone Gabby stands aside when Forever Lazy is installed

local function DB() return addon.GetDB() end

local ROUND = "Interface\\AddOns\\" .. ADDON .. "\\media\\chat_round"
local EDGE = { 0.62, 0.76, 1 }
local FILL = { 0.08, 0.11, 0.27 }
local TABS = {
    { key = "all", name = "General" },
    { key = "guild", name = "Guild" },
    { key = "party", name = "Party" },
    { key = "whisper", name = "Whispers" },
    { key = "loot", name = "Loot" },
}
if addon.chatNoWhispers then
    -- Gabby: whispers are Heyo's job. They still show in General, there is just no tab (or people row) for them
    for i, spec in ipairs(TABS) do if spec.key == "whisper" then table.remove(TABS, i) break end end
end
local KINDS = {
    guild = { "GUILD", "OFFICER", "GUILD_ACHIEVEMENT" },
    party = { "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" },
    whisper = (not addon.chatNoWhispers) and { "WHISPER", "WHISPER_INFORM", "BN_WHISPER", "BN_WHISPER_INFORM" } or nil,
    loot = { "LOOT", "MONEY", "CURRENCY", "TRADESKILLS" },
}
local RIVALS = { "Prat-3.0", "Chattynator", "ElvUI", "Glass", "ls_Glass" }
local WIDTH, HEIGHT = 460, 230
local KEEP = 500

local box, hidden, editPill, editHint, editBox
local running = false
local tabs = {}             -- key -> button, with .log, .unread
local current = "all"
local kindOf                -- chat type id -> tab key
local Log                   -- makes a message list (below)
local ToPerson, PaintPeople -- the tabs for each person under Whispers (below)
local people = {}           -- key -> { name, log, unread, last, open }
local who                   -- the person whose conversation is shown, or nil for all of them

local function Secret(v) return issecretvalue and issecretvalue(v) end

--------------------------------------------------------------------------------
-- Rounded shapes: one white disc, cut in nine and stretched
--------------------------------------------------------------------------------
local PIECES = {
    -- from corner, to corner, across the disc, down the disc
    { "tl", 0, 0.5, 0, 0.5 }, { "t", 0.49, 0.51, 0, 0.5 }, { "tr", 0.5, 1, 0, 0.5 },
    { "l", 0, 0.5, 0.49, 0.51 }, { "c", 0.49, 0.51, 0.49, 0.51 }, { "r", 0.5, 1, 0.49, 0.51 },
    { "bl", 0, 0.5, 0.5, 1 }, { "b", 0.49, 0.51, 0.5, 1 }, { "br", 0.5, 1, 0.5, 1 },
}

local function Disc(frame, sublevel, radius, inset)
    local set = {}
    for _, p in ipairs(PIECES) do
        local t = frame:CreateTexture(nil, "BACKGROUND", nil, sublevel)
        t:SetTexture(ROUND)
        t:SetTexCoord(p[2], p[3], p[4], p[5])
        set[p[1]] = t
    end
    local r = radius - inset
    for _, corner in ipairs({ { "tl", "TOPLEFT", inset, -inset }, { "tr", "TOPRIGHT", -inset, -inset },
        { "bl", "BOTTOMLEFT", inset, inset }, { "br", "BOTTOMRIGHT", -inset, inset } }) do
        local t = set[corner[1]]
        t:SetSize(r, r)
        t:SetPoint(corner[2], frame, corner[2], corner[3], corner[4])
    end
    local function between(name, a, b)
        set[name]:SetPoint("TOPLEFT", set[a[1]], a[2])
        set[name]:SetPoint("BOTTOMRIGHT", set[b[1]], b[2])
    end
    between("t", { "tl", "TOPRIGHT" }, { "tr", "BOTTOMLEFT" })
    between("b", { "bl", "TOPRIGHT" }, { "br", "BOTTOMLEFT" })
    between("l", { "tl", "BOTTOMLEFT" }, { "bl", "TOPRIGHT" })
    between("r", { "tr", "BOTTOMLEFT" }, { "br", "TOPRIGHT" })
    between("c", { "tl", "BOTTOMRIGHT" }, { "br", "TOPLEFT" })
    return set
end

local function Colour(set, c, a)
    for _, t in pairs(set) do t:SetVertexColor(c[1], c[2], c[3], a or 1) end
end

-- a rounded plate with a rim, on a frame of its own so its see-through-ness leaves the words alone
local function Plate(parent, radius)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(math.max(parent:GetFrameLevel() - 1, 0))
    f.rim = Disc(f, 0, radius, 0)
    f.fill = Disc(f, 1, radius, 2)
    Colour(f.rim, EDGE)
    Colour(f.fill, FILL, 0.96)
    return f
end

--------------------------------------------------------------------------------
-- Sorting what the game writes
--------------------------------------------------------------------------------
local function TypeIds()
    local map = {}
    local any = false
    for tab, names in pairs(KINDS) do
        for _, name in ipairs(names) do
            local info = _G.ChatTypeInfo and _G.ChatTypeInfo[name]
            local id = (info and info.id) or (GetChatTypeIndex and GetChatTypeIndex(name))
            if id and id ~= 0 then map[id] = tab; any = true end
        end
    end
    return any and map or nil
end

function addon.ChatKind(id)
    if type(id) == "nil" or Secret(id) then return nil end
    kindOf = kindOf or TypeIds()
    return kindOf and kindOf[id] or nil
end

-- In a dungeon the game hides the chat type of what other players say (a secret value), so the line is sorted by its colour
-- instead: party, raid and instance chat each have their own colour in the game's chat settings
local colours
function addon.ChatKindByColour(r, g, b)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" or Secret(r) or Secret(g) or Secret(b) then return nil end
    if not colours or #colours == 0 then
        colours = {}
        for tab, names in pairs(KINDS) do
            for _, name in ipairs(names) do
                local info = _G.ChatTypeInfo and _G.ChatTypeInfo[name]
                if info and type(info.r) == "number" then colours[#colours + 1] = { info.r, info.g, info.b, tab } end
            end
        end
    end
    for _, c in ipairs(colours) do
        if math.abs(c[1] - r) < 0.02 and math.abs(c[2] - g) < 0.02 and math.abs(c[3] - b) < 0.02 then return c[4] end
    end
    return nil
end

-- the time in front of a line, unless the game is already set to put one there
local function Stamped(text)
    if DB().chatTimes == false or not date then return text end
    local game = GetCVar and GetCVar("showTimestamps")
    if game and game ~= "none" then return text end
    local ok, line = pcall(function() return "|cff9a9a9a" .. date("%H:%M") .. "|r " .. text end)
    return ok and line or text
end

--------------------------------------------------------------------------------
-- Kept after a reload or a logout: the last lines, for each character
--------------------------------------------------------------------------------
local HISTORY = 200

local function Mine() return ((UnitName and UnitName("player")) or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "") end

local function Number(v) return type(v) == "number" and not Secret(v) end

local function Keep(text, r, g, b, kind)
    local db = DB()
    if db.chatKeep == false then return end
    -- hidden lines cannot be saved, and Battle.net names ("|K...") mean nothing after a relog
    if Secret(text) or type(text) ~= "string" or text:find("|K", 1, true) then return end
    -- ("chatKept", not "chatHistory": that name is the Long chat history tick box)
    if type(db.chatKept) ~= "table" then db.chatKept = {} end
    local list = db.chatKept[Mine()] or {}
    db.chatKept[Mine()] = list
    list[#list + 1] = { text, Number(r) and r or 1, Number(g) and g or 1, Number(b) and b or 1, kind }
    while #list > HISTORY do table.remove(list, 1) end
end

local function BringBack()
    local db = DB()
    local list = db.chatKeep ~= false and type(db.chatKept) == "table" and db.chatKept[Mine()]
    if not list or #list == 0 then return end
    for _, line in ipairs(list) do
        tabs.all.log:AddMessage(line[1], line[2], line[3], line[4])
        local tab = line[5] and tabs[line[5]]
        if tab then tab.log:AddMessage(line[1], line[2], line[3], line[4]) end
        if line[5] == "whisper" and tabs.whisper then ToPerson(line[1], line[2], line[3], line[4], nil, true) end
    end
    tabs.all.log:AddMessage("|cff9a9a9a" .. L("--- earlier ---") .. "|r")
end

--------------------------------------------------------------------------------
-- Fading when quiet
--------------------------------------------------------------------------------
local QUIET, DIM = 15, 0.2
local quiet, shade = 0, 1

local function Wake() quiet = 0 end

local function TabText(tab)
    local name = L(tab.name)
    if tab.unread > 0 then name = name .. " |cffff7a6e" .. (tab.unread > 99 and "99+" or tab.unread) .. "|r" end
    tab.label:SetText(name)
end

local function Receive(text, r, g, b, id, old)
    if type(text) == "nil" then return end
    if not old then text = Stamped(text) end
    local kind = addon.ChatKind(id) or addon.ChatKindByColour(r, g, b)
    -- links, names, highlights: done to my own copy of the line, never to the game's chat
    if not old and addon.ChatTransform then text = addon.ChatTransform(text) end
    tabs.all.log:AddMessage(text, r, g, b)
    if not old then Wake(); Keep(text, r, g, b, kind) end
    local tab = kind and tabs[kind]
    if not tab then return end
    tab.log:AddMessage(text, r, g, b)
    if kind == "whisper" and tabs.whisper then ToPerson(text, r, g, b, id, old) end
    -- what I cannot see right now is counted: whispers always, the rest only while neither it nor General is open
    if not old and current ~= kind and kind ~= "loot" and (kind == "whisper" or current ~= "all") then
        tab.unread = tab.unread + 1
        TabText(tab)
    end
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------
local function Paint()
    for _, spec in ipairs(TABS) do
        local tab = tabs[spec.key]
        local on = spec.key == current
        Colour(tab.plate.rim, on and { 0.84, 0.9, 1 } or { 0.44, 0.56, 0.82 })
        Colour(tab.plate.fill, on and { 0.28, 0.47, 0.84 } or { 0.11, 0.15, 0.34 }, 0.96)
        tab.log:SetShown(on)
        TabText(tab)
    end
    PaintPeople()
end

function addon.ChatPick(key)
    if not (running and tabs[key]) then return end
    if key == "whisper" and current == "whisper" then who = nil end
    current = key
    tabs[key].unread = 0
    tabs[key].flash = nil
    Wake()
    tabs[key].log:ScrollToBottom()
    Paint()
end
function addon.ChatCurrent() return current end

--------------------------------------------------------------------------------
-- A tab for each person under Whispers. Who a line belongs to is read from the name link the game puts in it.
--------------------------------------------------------------------------------
local PEOPLE, PILL = 20, 84
local pills = {}
local logs = #TABS          -- logs made so far, for their names

local function WhoIs(text)
    if Secret(text) or type(text) ~= "string" then return nil end
    local bn, id = text:match("|HBNplayer:(.-):(%d+)")
    if bn then return "bn:" .. id, bn, true end
    local name = text:match("|Hplayer:([^:|]+)")
    if name then return name, name:match("^[^%-]+") or name, false end
end

local function Outgoing(id)
    if type(id) == "nil" or Secret(id) then return false end
    local info = _G.ChatTypeInfo or {}
    return (info.WHISPER_INFORM and info.WHISPER_INFORM.id == id) or (info.BN_WHISPER_INFORM and info.BN_WHISPER_INFORM.id == id) or false
end

local order = 0
ToPerson = function(text, r, g, b, id, old)
    local key, name, bnet = WhoIs(text)
    if not key then return end
    local p = people[key]
    if not p then
        -- room for twenty: the one quiet longest makes way, and its list is used again
        local count, oldest = 0, nil
        for k, q in pairs(people) do
            count = count + 1
            if not oldest or q.last < people[oldest].last then oldest = k end
        end
        local log
        if count >= PEOPLE and oldest then
            log = people[oldest].log
            if log.Clear then log:Clear() end
            if who == oldest then who = nil end
            people[oldest] = nil
        else
            logs = logs + 1
            log = Log(logs)
            log:Hide()
        end
        order = order + 1
        p = { key = key, log = log, unread = 0, born = order }
        people[key] = p
        local size = DB().chatTextSize or 13
        if log.GetFont then
            local path, _, flags = log:GetFont()
            if path then log:SetFont(path, size, flags) end
        end
    end
    order = order + 1
    p.name, p.bnet, p.last, p.open = name, bnet, order, true
    p.log:AddMessage(text, r, g, b)
    if not old and not Outgoing(id) and not (current == "whisper" and who == key) then p.unread = p.unread + 1 end
    if running and current == "whisper" then PaintPeople() end
end

-- type to them, as clicking their name in the chat does
local function Reply(p)
    local send
    if p.bnet then
        send = (ChatFrameUtil and ChatFrameUtil.SendBNetTell) or ChatFrame_SendBNetTell
    else
        send = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
    end
    if not send then return end
    local target = p.bnet and p.name or p.key
    if securecallfunction then securecallfunction(send, target) else send(target) end
end

local function PillClick(self, button)
    local key = self.who
    if button == "RightButton" then
        if key and people[key] then
            people[key].open = false
            if who == key then who = nil end
            Paint()
        end
        return
    end
    if key and who == key then Reply(people[key]); return end     -- a second click on a name answers them
    who = key
    if key and people[key] then people[key].unread = 0 end
    Paint()
    local log = key and people[key].log or tabs.whisper.log
    log:ScrollToBottom()
    Wake()
end

local function Pill(i)
    local pill = pills[i]
    if pill then return pill end
    pill = CreateFrame("Button", "ForeverLazyChatWho" .. i, box)
    pill:SetSize(PILL - 4, 22)
    pill:SetPoint("TOPLEFT", box, "TOPLEFT", 12 + (i - 1) * PILL, -8)
    pill:SetFrameLevel(8)
    pill.plate = Plate(pill, 11)
    pill.label = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pill.label:SetPoint("CENTER")
    pill:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pill:SetScript("OnClick", PillClick)
    pills[i] = pill
    return pill
end

-- the newest conversations that fit across the window, kept in the order they started
local function Showing()
    local list = {}
    for _, p in pairs(people) do if p.open then list[#list + 1] = p end end
    table.sort(list, function(a, b) return a.last > b.last end)
    local fit = math.max(1, math.floor(((box:GetWidth() or WIDTH) - 40) / PILL) - 1)
    while #list > fit do table.remove(list) end
    table.sort(list, function(a, b) return a.born < b.born end)
    return list
end

local function ColourPill(pill, on, hot)
    Colour(pill.plate.rim, hot and { 1, 0.85, 0.3 } or on and { 0.84, 0.9, 1 } or { 0.44, 0.56, 0.82 })
    Colour(pill.plate.fill, hot and { 0.72, 0.52, 0.1 } or on and { 0.28, 0.47, 0.84 } or { 0.11, 0.15, 0.34 }, 0.96)
end

PaintPeople = function()
    if not box then return end
    local list = (current == "whisper") and Showing() or {}
    local row = #list > 0
    if who and not people[who] then who = nil end
    local chosen = current == "whisper" and who and people[who] or nil
    for _, p in pairs(people) do p.log:SetShown(p == chosen) end
    if not tabs.whisper then return end
    local whisper = tabs.whisper.log
    whisper:SetShown(current == "whisper" and not chosen)
    local top = row and -36 or -12
    whisper:SetPoint("TOPLEFT", box, "TOPLEFT", 14, top)
    if chosen then chosen.log:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -36) end
    local used = 0
    if row then
        used = 1
        local all = Pill(1)
        all.who = nil
        all.label:SetText(L("All"))
        ColourPill(all, not chosen, false)
        all:Show()
        for _, p in ipairs(list) do
            used = used + 1
            local pill = Pill(used)
            pill.who = p.key
            local name = p.name
            if p.unread > 0 then name = name .. " |cffff7a6e" .. p.unread .. "|r" end
            pill.label:SetText(name)
            ColourPill(pill, chosen == p, p.unread > 0)
            pill:Show()
        end
    end
    for i = used + 1, #pills do pills[i]:Hide() end
end

--------------------------------------------------------------------------------
-- Alerts: a sound and a flashing tab for a whisper, or when someone says my name
--------------------------------------------------------------------------------
local HEARD = {
    CHAT_MSG_WHISPER = "whisper", CHAT_MSG_BN_WHISPER = "whisper",
    CHAT_MSG_SAY = "all", CHAT_MSG_YELL = "all", CHAT_MSG_CHANNEL = "all",
    CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "guild",
    CHAT_MSG_PARTY = "party", CHAT_MSG_PARTY_LEADER = "party", CHAT_MSG_RAID = "party", CHAT_MSG_RAID_LEADER = "party",
    CHAT_MSG_INSTANCE_CHAT = "party", CHAT_MSG_INSTANCE_CHAT_LEADER = "party",
}

-- is the word there on its own (not inside a longer one)?
local function Said(text, word)
    local from = 1
    while true do
        local a, b = text:find(word, from, true)
        if not a then return false end
        if not text:sub(a - 1, a - 1):match("^%a") and not text:sub(b + 1, b + 1):match("^%a") then return true end
        from = b + 1
    end
end

local function NamesMe(msg, sender)
    if Secret(msg) or Secret(sender) or type(msg) ~= "string" then return false end
    local me = UnitName and UnitName("player")
    if type(me) ~= "string" or me == "" then return false end
    me = me:lower()
    if type(sender) == "string" and (sender:lower() == me or sender:lower():find(me .. "-", 1, true) == 1) then return false end
    local text = msg:lower()
    local first = me:match("^%S+")
    return Said(text, me) or (first ~= me and #first >= 3 and Said(text, first))
end

local sounded = -10
function addon.ChatHeard(event, msg, sender)
    local key = HEARD[event]
    if not (running and key) or DB().chatAlerts == false then return end
    if key ~= "whisper" and not NamesMe(msg, sender) then return end
    Wake()
    local tab = tabs[key]
    if tab then tab.flash = current == key and 3 or true end        -- a tab I am not looking at flashes until I open it (Gabby has no Whispers tab: only the sound)
    if not tab and key ~= "whisper" then return end
    if not tab and addon.WhisperElsewhere and addon.WhisperElsewhere() then return end   -- Heyo or another whisper addon makes its own sound
    local now = GetTime and GetTime() or 0
    if PlaySound and now - sounded > 2 then
        sounded = now
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081, "Master")
    end
end

local blink = 0
local function Over()
    if box.IsMouseOver and box:IsMouseOver() then return true end
    for _, tab in pairs(tabs) do if tab.IsMouseOver and tab:IsMouseOver() then return true end end
    return false
end

local function Tick(_, elapsed)
    elapsed = elapsed or 0
    blink = blink + elapsed
    local lit = blink % 0.8 < 0.4
    local flashing, ended = false, false
    for _, tab in pairs(tabs) do
        if tab.flash then
            if type(tab.flash) == "number" then
                tab.flash = tab.flash - elapsed
                if tab.flash <= 0 then tab.flash, ended = nil, true end
            end
            if tab.flash then
                flashing = true
                Colour(tab.plate.rim, { 1, 0.85, 0.3 })
                Colour(tab.plate.fill, lit and { 0.72, 0.52, 0.1 } or { 0.11, 0.15, 0.34 }, 0.96)
            end
        end
    end
    if ended then Paint() end
    -- a name with something unread blinks
    for _, pill in ipairs(pills) do
        local p = pill.who and people[pill.who]
        if p and p.unread > 0 and pill:IsShown() then ColourPill(pill, false, lit) end
    end
    quiet = quiet + elapsed
    local typing = editBox and editBox.HasFocus and editBox:HasFocus()
    if typing or flashing or Over() then Wake() end
    local want = (DB().chatFade ~= false and quiet > QUIET) and DIM or 1
    if shade ~= want then
        shade = shade + (want - shade) * math.min(1, elapsed * (want > shade and 14 or 3))
        if math.abs(shade - want) < 0.02 then shade = want end
        box:SetAlpha(shade)
    end
end

local function Place()
    local db = DB()
    box:SetScale(db.chatScale or 1)
    -- the typing box is the game's, so it is not inside mine and has to be sized to match
    if editBox and editBox.SetScale then
        local game = _G.ChatFrame1 and _G.ChatFrame1.GetScale and _G.ChatFrame1:GetScale() or 1
        editBox:SetScale((db.chatScale or 1) / game)
    end
    local size, pos = db.chatSize, db.chatPos
    box:SetSize(size and size[1] or WIDTH, size and size[2] or HEIGHT)
    box:ClearAllPoints()
    box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos and pos[1] or 24, pos and pos[2] or 36)
end

local function Remember()
    box:StopMovingOrSizing()
    local left, bottom = box:GetLeft(), box:GetBottom()
    if not left then return end
    local db = DB()
    db.chatPos = { math.floor(left + 0.5), math.floor(bottom + 0.5) }
    db.chatSize = { math.floor(box:GetWidth() + 0.5), math.floor(box:GetHeight() + 0.5) }
    Place()
    PaintPeople()      -- a wider window fits more names
end

local function Grabbable(f)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() if not DB().chatLock then box:StartMoving() end end)
    f:SetScript("OnDragStop", Remember)
end

Log = function(index)
    local f = CreateFrame("ScrollingMessageFrame", "ForeverLazyChatLog" .. index, box)
    f:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -12)
    f:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -14, 48)
    f:SetFontObject(_G.ChatFontNormal or _G.GameFontHighlight)
    f:SetJustifyH("LEFT")
    f:SetFading(false)
    f:SetMaxLines(KEEP)
    f:SetIndentedWordWrap(true)
    f:SetHyperlinksEnabled(true)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(self, delta)
        if IsShiftKeyDown and IsShiftKeyDown() then
            if delta > 0 then self:ScrollToTop() else self:ScrollToBottom() end
            return
        end
        for _ = 1, 3 do
            if delta > 0 then self:ScrollUp() else self:ScrollDown() end
        end
    end)
    -- names, items and the rest work as they do in the game's window
    f:SetScript("OnHyperlinkClick", function(_, link, text, button)
        if SetItemRef then SetItemRef(link, text, button, _G.ChatFrame1) end
    end)
    f:SetScript("OnHyperlinkEnter", function(self, link)
        if not (GameTooltip and type(link) == "string" and (link:find("^item:") or link:find("^spell:") or link:find("^quest:") or link:find("^enchant:"))) then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() end
    end)
    f:SetScript("OnHyperlinkLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return f
end

local function Make()
    box = CreateFrame("Frame", "ForeverLazyChat", UIParent)
    box:SetFrameStrata("LOW")
    box:SetFrameLevel(5)
    box:SetClampedToScreen(true)
    box:SetMovable(true)
    box:SetResizable(true)
    if box.SetResizeBounds then box:SetResizeBounds(330, 140, 900, 600) end
    box:EnableMouse(true)
    Grabbable(box)
    box.plate = Plate(box, 22)

    for i, spec in ipairs(TABS) do
        local tab = CreateFrame("Button", "ForeverLazyChatTab" .. i, box)
        tab:SetSize(86, 26)
        tab:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 12 + (i - 1) * 90, 4)
        tab:SetFrameLevel(7)
        tab.plate = Plate(tab, 13)
        tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tab.label:SetPoint("CENTER")
        tab.name, tab.unread = spec.name, 0
        tab.log = Log(i)
        tab:SetScript("OnClick", function() addon.ChatPick(spec.key) end)
        Grabbable(tab)
        tabs[spec.key] = tab
    end

    editPill = CreateFrame("Frame", "ForeverLazyChatType", box)
    editPill:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 10, 9)
    editPill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -10, 9)
    editPill:SetHeight(32)
    editPill:SetFrameLevel(7)
    editPill.plate = Plate(editPill, 16)
    editHint = editPill:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    editHint:SetPoint("LEFT", editPill, "LEFT", 16, 0)
    editHint:SetText(L("Press Enter to chat"))

    local grip = CreateFrame("Button", "ForeverLazyChatGrip", box)
    grip:SetSize(16, 16)
    grip:SetPoint("TOPRIGHT", box, "TOPRIGHT", -5, -5)
    grip:SetFrameLevel(8)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    local art = grip:GetNormalTexture()
    if art then art:SetTexCoord(0, 1, 1, 0) end
    grip:SetScript("OnMouseDown", function() if not DB().chatLock then box:StartSizing("TOPRIGHT") end end)
    grip:SetScript("OnMouseUp", Remember)
    box.grip = grip
end

-- the settings that can change while it is up
local function Dress()
    local db = DB()
    local alpha = db.chatAlpha or 0.92
    box.plate:SetAlpha(alpha)
    local size = db.chatTextSize or 13
    for _, tab in pairs(tabs) do
        local path, _, flags
        if tab.log.GetFont then path, _, flags = tab.log:GetFont() end
        if path then tab.log:SetFont(path, size, flags) end
    end
    for _, p in pairs(people) do
        local path, _, flags
        if p.log.GetFont then path, _, flags = p.log:GetFont() end
        if path then p.log:SetFont(path, size, flags) end
    end
    if db.chatLock then box.grip:Hide() else box.grip:Show() end
end

function addon.ChatRefresh()
    if running then Dress() end
end

-- bigger or smaller all over, with the bottom left corner staying where it is on the screen
function addon.ChatScale(value)
    local db = DB()
    value = math.max(0.6, math.min(1.8, value or 1))
    local ratio = (db.chatScale or 1) / value
    local pos = db.chatPos or { 24, 36 }
    db.chatPos = { math.floor(pos[1] * ratio + 0.5), math.floor(pos[2] * ratio + 0.5) }
    db.chatScale = value ~= 1 and value or nil
    if running then Place() end
end

function addon.ChatReset()
    local db = DB()
    db.chatPos, db.chatSize, db.chatScale = nil, nil, nil
    if running then Place() end
end

--------------------------------------------------------------------------------
-- The game's window gives way. Its edit box stays: typing, commands and whispers work as ever
--------------------------------------------------------------------------------
local function PutAway(f)
    if f and f.SetParent then
        if securecallfunction then securecallfunction(f.SetParent, f, hidden) else f:SetParent(hidden) end
    end
end

local function TakeEditBox()
    local eb = _G.ChatFrame1EditBox or (_G.ChatFrame1 and _G.ChatFrame1.editBox)
    if not eb then return end
    editBox = eb
    -- it belongs to the game's window, which is made invisible
    if eb.SetIgnoreParentAlpha then eb:SetIgnoreParentAlpha(true) end
    eb:SetFrameStrata("MEDIUM")
    local seating = false
    local function Seat()
        if seating then return end
        seating = true
        eb:ClearAllPoints()
        eb:SetPoint("TOPLEFT", editPill, "TOPLEFT", 4, 0)
        eb:SetPoint("BOTTOMRIGHT", editPill, "BOTTOMRIGHT", -4, 0)
        seating = false
    end
    Seat()
    if hooksecurefunc then hooksecurefunc(eb, "SetPoint", Seat) end
    if eb.GetRegions then
        for _, region in ipairs({ eb:GetRegions() }) do
            if region.GetObjectType and region:GetObjectType() == "Texture" then region:SetAlpha(0) end
        end
    end
    if eb.HookScript then
        eb:HookScript("OnEditFocusGained", function() editHint:Hide() end)
        eb:HookScript("OnEditFocusLost", function() editHint:Show() end)
    end
end

local function HideGameChat()
    local chat = _G.ChatFrame1
    hidden = CreateFrame("Frame", "ForeverLazyChatHidden", UIParent)
    hidden:Hide()
    for _, name in ipairs({ "GeneralDockManager", "ChatFrame1Tab", "ChatFrame1ButtonFrame", "ChatFrameMenuButton",
        "ChatFrameChannelButton", "QuickJoinToastButton", "ChatFrame1ResizeButton" }) do
        PutAway(_G[name])
    end
    PutAway(chat.ScrollBar)
    PutAway(chat.ScrollToBottomButton)
    -- not hidden, or it would stop taking in messages and take the edit box with it
    local fading = false
    local function Unseen()
        if fading then return end
        fading = true
        chat:SetAlpha(0)
        fading = false
    end
    Unseen()
    if hooksecurefunc then hooksecurefunc(chat, "SetAlpha", Unseen) end
    chat:EnableMouse(false)
    chat:EnableMouseWheel(false)
    if chat.SetHyperlinksEnabled then chat:SetHyperlinksEnabled(false) end
end

--------------------------------------------------------------------------------
-- Starting
--------------------------------------------------------------------------------
local function Rival()
    if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return nil end
    for _, name in ipairs(RIVALS) do
        if C_AddOns.IsAddOnLoaded(name) then return name end
    end
end

-- the text size once shared a name with the choice of font (1 to 5): a size left there is moved to its own
local function OwnSize(db)
    if type(db.chatFont) == "number" and db.chatFont >= 10 then
        db.chatTextSize, db.chatFont = db.chatTextSize or db.chatFont, nil
    end
end

local function Start()
    local db = DB()
    if db then OwnSize(db) end
    local chat = _G.ChatFrame1
    if running or not (db and db.chat and chat and hooksecurefunc) then return end
    local other = Rival()
    if other then
        Print(string.format(L("LazyChat is staying out of the way while %s is on."), other))
        return
    end
    Make()
    running = true
    Place()
    Dress()
    Paint()
    pcall(BringBack)       -- whatever is in the saved lines, the window still has to finish starting
    box:SetScript("OnUpdate", Tick)
    -- what is already on the screen comes along
    if chat.GetNumMessages then
        for i = 1, chat:GetNumMessages() do
            pcall(function()
                local text, r, g, b, id = chat:GetMessageInfo(i)
                Receive(text, r, g, b, id, true)
            end)
        end
    end
    hooksecurefunc(chat, "AddMessage", function(_, text, r, g, b, id)
        -- never let a message of mine break the game's own chat
        pcall(Receive, text, r, g, b, id)
    end)
    HideGameChat()
    TakeEditBox()
    Place()
end

function addon.ChatEnable(on)
    DB().chat = on and true or nil
    if on then
        Start()
    elseif running then
        Print(L("type /reload to get the game's own chat back"))
    end
end

function addon.ChatRunning() return running end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
for event in pairs(HEARD) do pcall(events.RegisterEvent, events, event) end
events:SetScript("OnEvent", function(_, event, msg, sender)
    if event ~= "PLAYER_LOGIN" then pcall(addon.ChatHeard, event, msg, sender); return end
    -- a moment later, so the settings are in and the game's chat windows are set out
    if C_Timer and C_Timer.After then C_Timer.After(1, Start) else Start() end
end)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["LazyChat.lua"] = true end end
