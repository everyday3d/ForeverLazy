-- LazyChat: my own chat window in place of the game's. A rounded panel with pill tabs (General, Guild, Party, Whispers,
-- Loot) and a pill to type in. Off until switched on, in the options.
-- The game still receives and words every message: whatever it writes into its first chat window is copied into mine,
-- sorted by the kind of message. Typing goes through the game's own edit box, moved into my window.
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local Print = addon.Print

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
local KINDS = {
    guild = { "GUILD", "OFFICER", "GUILD_ACHIEVEMENT" },
    party = { "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" },
    whisper = { "WHISPER", "WHISPER_INFORM", "BN_WHISPER", "BN_WHISPER_INFORM" },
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

local function TabText(tab)
    local name = L(tab.name)
    if tab.unread > 0 then name = name .. " |cffff7a6e" .. (tab.unread > 99 and "99+" or tab.unread) .. "|r" end
    tab.label:SetText(name)
end

local function Receive(text, r, g, b, id, old)
    if type(text) == "nil" then return end
    if not old then text = Stamped(text) end
    local kind = addon.ChatKind(id) or addon.ChatKindByColour(r, g, b)
    tabs.all.log:AddMessage(text, r, g, b)
    local tab = kind and tabs[kind]
    if not tab then return end
    tab.log:AddMessage(text, r, g, b)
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
end

function addon.ChatPick(key)
    if not (running and tabs[key]) then return end
    current = key
    tabs[key].unread = 0
    tabs[key].log:ScrollToBottom()
    Paint()
end
function addon.ChatCurrent() return current end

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
end

local function Grabbable(f)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() if not DB().chatLock then box:StartMoving() end end)
    f:SetScript("OnDragStop", Remember)
end

local function Log(index)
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
events:SetScript("OnEvent", function()
    -- a moment later, so the settings are in and the game's chat windows are set out
    if C_Timer and C_Timer.After then C_Timer.After(1, Start) else Start() end
end)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["LazyChat.lua"] = true end end
