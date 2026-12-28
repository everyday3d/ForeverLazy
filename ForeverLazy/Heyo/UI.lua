-- Made from Heyo\UI.lua by tools/sync_heyo.ps1: change it there, not here.
-- Heyo: the window (sidebar of chats, bubbles, reply box), the floating button and the pop-up for new whispers.
local HOST, host = ...
host.Heyo = host.Heyo or { embedded = true, host = host }
local ns = host.Heyo
local ADDON = "Heyo"
local addon, Store, Typing = ns.addon, ns.Store, ns.Typing

local UI = {}
addon.UI = UI

local C = {
    text = { 0.93, 0.94, 0.97 }, muted = { 0.62, 0.66, 0.74 }, gold = { 0.96, 0.78, 0.38 }, goldDark = { 0.10, 0.07, 0.02 },
    teal = { 0.20, 0.84, 0.75 }, red = { 1.0, 0.48, 0.42 }, green = { 0.42, 0.85, 0.45 },
    panel = { 0.06, 0.075, 0.125 }, side = { 0.07, 0.09, 0.16 }, card = { 0.106, 0.133, 0.22 }, field = { 0.03, 0.04, 0.08 },
    edge = { 0.16, 0.20, 0.31 }, select = { 0.11, 0.16, 0.28 },
}
local ART = "Interface\\AddOns\\ForeverLazy\\media\\heyo\\"
-- the glass look: near-black rounded panels with a teal rim. Inside BoxerUI the theme's accent and tint are used
do
    local accent, tint = BoxerUIAccent or C.teal, BoxerUITint or { 1, 1, 1 }
    local function Shade(r, g, b) return { r * tint[1], g * tint[2], b * tint[3] } end
    local function Of(k) return { accent[1] * k, accent[2] * k, accent[3] * k } end
    C.panel, C.side, C.pop = Shade(0.04, 0.05, 0.08), Shade(0.05, 0.07, 0.10), Shade(0.05, 0.06, 0.09)
    C.card, C.field, C.bar = Shade(0.08, 0.10, 0.15), Shade(0.02, 0.03, 0.04), Shade(0.06, 0.08, 0.12)
    C.edge, C.select, C.gold = Of(0.45), Of(0.18), accent
    -- the fill of the main buttons and of my own bubbles, and the words on it
    C.fill, C.fillText, C.fillTime = Of(0.32), { 0.82, 0.98, 0.95 }, { 0.55, 0.75, 0.72 }
end
-- a rounded background: a 9-slice of media\bubble.tga that takes Tint() like a plain texture does
local function RoundBg(parent, cs)
    local f, corner = {}, 0.25
    local parts = {}
    local function Part(l, r, t, b, setup)
        local x = parent:CreateTexture(nil, "BACKGROUND")
        x:SetTexture(ART .. "bubble"); x:SetTexCoord(l, r, t, b); setup(x); parts[#parts + 1] = x
    end
    Part(0, corner, 0, corner, function(x) x:SetSize(cs, cs); x:SetPoint("TOPLEFT") end)
    Part(1 - corner, 1, 0, corner, function(x) x:SetSize(cs, cs); x:SetPoint("TOPRIGHT") end)
    Part(0, corner, 1 - corner, 1, function(x) x:SetSize(cs, cs); x:SetPoint("BOTTOMLEFT") end)
    Part(1 - corner, 1, 1 - corner, 1, function(x) x:SetSize(cs, cs); x:SetPoint("BOTTOMRIGHT") end)
    Part(corner, 1 - corner, 0, corner, function(x) x:SetHeight(cs); x:SetPoint("TOPLEFT", cs, 0); x:SetPoint("TOPRIGHT", -cs, 0) end)
    Part(corner, 1 - corner, 1 - corner, 1, function(x) x:SetHeight(cs); x:SetPoint("BOTTOMLEFT", cs, 0); x:SetPoint("BOTTOMRIGHT", -cs, 0) end)
    Part(0, corner, corner, 1 - corner, function(x) x:SetWidth(cs); x:SetPoint("TOPLEFT", 0, -cs); x:SetPoint("BOTTOMLEFT", 0, cs) end)
    Part(1 - corner, 1, corner, 1 - corner, function(x) x:SetWidth(cs); x:SetPoint("TOPRIGHT", 0, -cs); x:SetPoint("BOTTOMRIGHT", 0, cs) end)
    Part(corner, 1 - corner, corner, 1 - corner, function(x) x:SetPoint("TOPLEFT", cs, -cs); x:SetPoint("BOTTOMRIGHT", -cs, cs) end)
    function f:SetColorTexture(r, g, b, a) for _, x in ipairs(parts) do x:SetVertexColor(r, g, b, a or 1) end end
    -- the last bubble in a row gets a small corner at the bottom (right for mine, left for theirs), like a tail
    function f:SetTail(side)
        if f.tail == (side or false) then return end
        f.tail = side or false
        parts[4]:SetTexture(ART .. (side == "r" and "bubble_sr" or "bubble")); parts[4]:SetTexCoord(1 - corner, 1, 1 - corner, 1)
        parts[3]:SetTexture(ART .. (side == "l" and "bubble_sl" or "bubble")); parts[3]:SetTexCoord(0, corner, 1 - corner, 1)
    end
    return f
end

local fontPath
local function Fnt(fs, size, c, flags)
    fontPath = fontPath or (GameFontNormal and GameFontNormal:GetFont()) or "Fonts\\FRIZQT__.TTF"
    fs:SetFont(fontPath, size, flags or "")
    c = c or C.text
    fs:SetTextColor(c[1], c[2], c[3])
    return fs
end
local function Tint(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1) end
local function Edges(f, c, level)
    for _, side in ipairs({ "TOP", "BOTTOM" }) do
        local e = f:CreateTexture(nil, "BORDER")
        e:SetPoint(side .. "LEFT"); e:SetPoint(side .. "RIGHT"); e:SetHeight(1); Tint(e, c, 1)
    end
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local e = f:CreateTexture(nil, "BORDER")
        e:SetPoint("TOP" .. side); e:SetPoint("BOTTOM" .. side); e:SetWidth(1); Tint(e, c, 1)
    end
end

-- the ground and rim of a panel, with rounded corners (square where the game has no backdrop to give)
local function Shell(f, bg, a, edge, size)
    if Mixin and BackdropTemplateMixin then
        if not f.SetBackdrop then
            Mixin(f, BackdropTemplateMixin)
            if f.HookScript and f.OnBackdropSizeChanged then f:HookScript("OnSizeChanged", f.OnBackdropSizeChanged) end
        end
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = size or 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(bg[1], bg[2], bg[3], a)
        f:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
        return
    end
    local t = f:CreateTexture(nil, "BACKGROUND"); t:SetAllPoints(); t:SetColorTexture(bg[1], bg[2], bg[3], a)
    Edges(f, edge)
    return t
end

-- a button that looks like one: quiet, lit (gold) or primary (gold, filled)
local function Chip(parent, text, w, primary, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 24)
    b:SetFrameLevel((parent:GetFrameLevel() or 1) + 4)
    b:EnableMouse(true)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp") end
    b.bg = RoundBg(b, 8)
    b.label = Fnt(b:CreateFontString(nil, "OVERLAY"), 12, C.text)
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    local on, hover = false, false
    local function Paint()
        if primary or on then
            Tint(b.bg, C.fill, hover and 1 or 0.92)
            b.label:SetTextColor(C.fillText[1], C.fillText[2], C.fillText[3])
        else
            Tint(b.bg, { 1, 1, 1 }, hover and 0.16 or 0.07)
            b.label:SetTextColor(C.text[1], C.text[2], C.text[3])
        end
    end
    function b.light(state) on = state and true or false; Paint() end
    function b.setText(t) b.label:SetText(t) end
    b:SetScript("OnEnter", function() hover = true; Paint() end)
    b:SetScript("OnLeave", function() hover = false; Paint() end)
    if fn then b:SetScript("OnClick", fn) end
    Paint()
    return b
end

-- a text box with a hint that shows while it is empty
local function Field(parent, w, hint)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(w, 26)
    box:SetFrameLevel((parent:GetFrameLevel() or 1) + 4)
    Shell(box, C.field, 0.95, C.edge, 10)
    local eb = CreateFrame("EditBox", nil, box)
    eb:SetPoint("TOPLEFT", 8, -4); eb:SetPoint("BOTTOMRIGHT", -8, 4)
    eb:SetAutoFocus(false)
    eb:SetFont(fontPath or "Fonts\\FRIZQT__.TTF", 12, "")
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    local h = Fnt(box:CreateFontString(nil, "OVERLAY"), 11, C.muted)
    h:SetPoint("LEFT", 9, 0); h:SetText(hint or "")
    eb.hint = h
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box, eb, h
end

local win, button, banner
-- per-frame notes for message effects (kept here, not on the frames)
local frameNotes = setmetatable({}, { __mode = "k" })
local function Note(f) local n = frameNotes[f]; if not n then n = {}; frameNotes[f] = n end; return n end
local selected, filter, folder, search, findQ = nil, "all", "all", "", ""
local replyTo, editing
local MAXW = 290
local ROW_H = 46

local function DB() return addon.GetDB() end
local function Chat(key) return DB().chats[key] end
local function GT() return GetTime and GetTime() or 0 end
local function After(t, fn) if C_Timer and C_Timer.After then C_Timer.After(t, fn) else fn() end end

-- a colour of your own for a chat (chat menu: "Look")
local ACCENTS = {
    { "Teal", { 0.20, 0.84, 0.75 } }, { "Rose", { 1.0, 0.45, 0.62 } }, { "Violet", { 0.68, 0.52, 1.0 } },
    { "Orange", { 1.0, 0.62, 0.28 } }, { "Green", { 0.42, 0.85, 0.45 } }, { "Sky", { 0.40, 0.72, 1.0 } },
}
local function NameColour(c)
    if c.accent and ACCENTS[c.accent] then return ACCENTS[c.accent][2] end
    local t = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
    if t then return { t.r, t.g, t.b } end
    return C.text
end

-- a round picture for a chat: a coloured circle with their first letter (class colour when known)
local AV_COLOURS = { { 0.35, 0.55, 0.9 }, { 0.8, 0.4, 0.55 }, { 0.5, 0.45, 0.85 }, { 0.85, 0.55, 0.25 }, { 0.3, 0.7, 0.45 }, { 0.25, 0.65, 0.75 } }
local function AvatarColour(name, class, accent)
    if accent and ACCENTS[accent] then return ACCENTS[accent][2] end
    local t = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if t then return { t.r * 0.85, t.g * 0.85, t.b * 0.85 } end
    local h = 0
    for i = 1, #tostring(name or "") do h = (h * 31 + tostring(name):byte(i)) % 997 end
    return AV_COLOURS[h % #AV_COLOURS + 1]
end
-- a contact photo: their own pick when they told us (a sticker, or "none"), else the class icon. nil means just the first letter
local CLASS_ICONS = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
function UI.PhotoFor(class, photo)
    if addon.Opt("photos") == false then return nil end
    if photo == "none" then return nil end
    if photo and Store.IsSticker(photo) then return ART .. "stickers\\" .. photo end
    local t = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if type(t) == "table" and #t >= 4 then return CLASS_ICONS, t end
    return nil
end

local function MakeAvatar(parent, size)
    local av = CreateFrame("Frame", nil, parent)
    av:SetSize(size, size)
    av.ring = av:CreateTexture(nil, "BACKGROUND"); av.ring:SetTexture(ART .. "avatar"); av.ring:SetAllPoints(); av.ring:SetVertexColor(0.96, 0.78, 0.38, 0)
    av.bg = av:CreateTexture(nil, "BORDER"); av.bg:SetTexture(ART .. "avatar")
    av.bg:SetPoint("TOPLEFT", 2, -2); av.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    av.letter = Fnt(av:CreateFontString(nil, "OVERLAY"), math.floor(size * 0.5), { 1, 1, 1 }, "OUTLINE")
    av.letter:SetPoint("CENTER", 0, 0)
    -- the photo: a class icon or a sticker, cut round when the game can (otherwise tucked in so the corners stay inside the circle)
    av.icon = av:CreateTexture(nil, "ARTWORK")
    local masked = av.icon.SetMask ~= nil and pcall(av.icon.SetMask, av.icon, ART .. "avatar")
    local inset = masked and 3 or math.max(3, math.floor(size * 0.16))
    av.icon:SetPoint("TOPLEFT", inset, -inset); av.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    av.icon:Hide()
    function av:Set(name, class, accent, selectedRing, photo)
        local col = AvatarColour(name, class, accent)
        av.bg:SetVertexColor(col[1], col[2], col[3], 1)
        local first = tostring(name or "?"):gsub("^%W+", ""):sub(1, 1)
        local tex, coords = UI.PhotoFor(class, photo)
        if tex then
            av.icon:SetTexture(tex)
            -- a round cut-out (mask) and a crop (tex coords) cannot be on one texture: where the game refuses the crop, drop the cut-out
            local function Crop()
                if coords then av.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) else av.icon:SetTexCoord(0, 1, 0, 1) end
            end
            if not pcall(Crop) then
                pcall(av.icon.SetMask, av.icon, nil)
                local i2 = math.max(3, math.floor(size * 0.16))
                av.icon:ClearAllPoints()
                av.icon:SetPoint("TOPLEFT", i2, -i2); av.icon:SetPoint("BOTTOMRIGHT", -i2, i2)
                pcall(Crop)
            end
            av.icon:Show(); av.letter:SetText("")
        else
            av.icon:Hide()
            av.letter:SetText(first ~= "" and first:upper() or "?")
        end
        av.ring:SetVertexColor(0.96, 0.78, 0.38, selectedRing and 1 or 0)
    end
    return av
end

local function Context(c)
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil
    return {
        name = Store.Display(c), zone = zone, player = UnitName and UnitName("player") or nil,
        class = UnitClass and (UnitClass("player")) or nil, level = UnitLevel and UnitLevel("player") or nil,
    }
end

-- is this person on my friends list and online? (nil when they are not a friend)
local function Online(name)
    if Store.IsBN(name) then      -- a Battle.net friend is not on the game's friends list: ask Battle.net
        local i = addon.FriendInfo and addon.FriendInfo(name)
        if i then return not i.offline end
        return nil
    end
    if not (C_FriendList and C_FriendList.GetFriendInfo) then return nil end
    local ok, info = pcall(C_FriendList.GetFriendInfo, Store.Short(name))
    if not ok or info == nil then return nil end
    if type(info) == "table" then return info.connected and true or false end
    return nil
end


--------------------------------------------------------------------------------
-- The floating button
--------------------------------------------------------------------------------
local function UpdateButton()
    if not button then return end
    local n = Store.Unread(DB())
    button.badge:SetShown(n > 0)
    button.count:SetText(n > 99 and "99+" or tostring(n))
    button.badge:SetWidth(math.max(20, (button.count:GetStringWidth() or 8) + 12))
    -- on the right or top edge of the screen the badge would hang off it: put it on the inside corner instead
    local cx, cy = button:GetCenter()
    local pw, ph = UIParent and UIParent:GetWidth(), UIParent and UIParent:GetHeight()
    if type(cx) == "number" and type(cy) == "number" and type(pw) == "number" and type(ph) == "number" then
        local right = cx > pw / 2
        local top = cy > ph - 60
        button.badge:ClearAllPoints()
        button.badge:SetPoint(right and "TOPLEFT" or "TOPRIGHT", right and -10 or 10, top and -2 or 9)
    end
    button.art:SetAlpha((addon.Opt("dnd") or addon.Opt("focus")) and 0.45 or 1)
end

local function BuildButton()
    local b = CreateFrame("Button", ADDON .. "_Button", UIParent)
    b:SetSize(44, 44)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:SetMovable(true); b:EnableMouse(true); b:RegisterForDrag("LeftButton")
    local pos = DB().pos
    if pos then b:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3]) else b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 24, 260) end
    -- our own drawing: two speech bubbles
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetAllPoints()
    b.art:SetTexture(ART .. "button")
    local glow = b:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints(); glow:SetTexture(ART .. "bubble"); glow:SetVertexColor(1, 1, 1, 0.16)
    b.badge = CreateFrame("Frame", nil, b)
    b.badge:SetSize(22, 20); b.badge:SetPoint("TOPRIGHT", 10, 9)
    b.badge:SetFrameLevel(b:GetFrameLevel() + 4)
    local bb = b.badge:CreateTexture(nil, "BACKGROUND"); bb:SetAllPoints(); bb:SetTexture(ART .. "avatar"); bb:SetVertexColor(1, 0.23, 0.19, 1)   -- a round red badge
    b.count = Fnt(b.badge:CreateFontString(nil, "OVERLAY"), 12, { 1, 1, 1 }, "OUTLINE")
    b.count:SetPoint("CENTER")
    b.badge:Hide()
    b:SetScript("OnDragStart", b.StartMoving)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, _, x, y = self:GetPoint()
        DB().pos = { p, x, y }
        UpdateButton()
    end)
    b:SetScript("OnClick", function() UI.Toggle() end)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Heyo", 0.96, 0.78, 0.38)
        local n = Store.Unread(DB())
        GameTooltip:AddLine(n > 0 and (n .. " unread") or "No new whispers", 0.9, 0.9, 0.9)
        if addon.Opt("focus") then GameTooltip:AddLine("Focus: " .. addon.Opt("focus"), 0.6, 0.6, 0.7) elseif addon.Opt("dnd") then GameTooltip:AddLine("Do not disturb is on", 0.6, 0.6, 0.7) end
        GameTooltip:AddLine("Drag to move", 0.6, 0.6, 0.7)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end

--------------------------------------------------------------------------------
-- A small pop-up for a new whisper: click it to open the chat
--------------------------------------------------------------------------------
local bannerToken = 0
function UI.Banner(c, text)
    if not button then return end
    if not banner then
        banner = CreateFrame("Button", nil, UIParent)
        banner:SetSize(250, 52)
        banner:SetFrameStrata("HIGH")
        banner:SetClampedToScreen(true)
        Shell(banner, C.panel, 0.97, C.gold)
        banner.name = Fnt(banner:CreateFontString(nil, "OVERLAY"), 13, C.text, "OUTLINE")
        banner.name:SetPoint("TOPLEFT", 10, -8)
        banner.body = Fnt(banner:CreateFontString(nil, "OVERLAY"), 11, C.muted)
        banner.body:SetPoint("TOPLEFT", 10, -26); banner.body:SetWidth(230); banner.body:SetJustifyH("LEFT"); banner.body:SetWordWrap(false)
        banner:SetScript("OnClick", function(self) self:Hide(); if self.key then UI.OpenKey(self.key) end end)
        banner:Hide()
    end
    banner:ClearAllPoints()
    banner:SetPoint("LEFT", button, "RIGHT", 10, 0)
    local nc = NameColour(c)
    banner.name:SetText(Store.Display(c)); banner.name:SetTextColor(nc[1], nc[2], nc[3])
    banner.body:SetText((Store.Preview(c):gsub("^You: ", "")))
    banner.key = c.key
    banner:Show()
    bannerToken = bannerToken + 1
    local mine = bannerToken
    After(6, function() if banner and bannerToken == mine then banner:Hide() end end)
end

--------------------------------------------------------------------------------
-- Small menus: right-click a chat, click a bubble
--------------------------------------------------------------------------------
local function CloseMenus()
    if not win then return end
    win.catcher:Hide(); win.menu:Hide(); win.bmenu:Hide(); win.picker:Hide()
end

local RenderMessages, RefreshList

-- menu words: green when something is on, red when it is off
local function OnOff(label, on) return (on and "|cff55dd77" or "|cffff6b6b") .. label .. "|r" end
local function Chosen(label, on) return on and ("|cff55dd77" .. label .. "|r") or label end

local function ShowMenu(anchor, entries, fromRight, above)
    for _, chip in ipairs(win.menu.chips) do chip:Hide() end
    local y = 6
    for i, e in ipairs(entries) do
        local chip = win.menu.chips[i]
        if not chip then
            chip = Chip(win.menu, "", 128, false)
            win.menu.chips[i] = chip
        end
        chip.setText(e.label); chip.light(false)
        chip.armed = false
        chip:ClearAllPoints(); chip:SetPoint("TOPLEFT", 6, -y)
        chip:SetScript("OnClick", function(self)
            if e.confirm and not self.armed then self.armed = true; self.setText("Sure? Click again"); return end
            CloseMenus()
            e.fn()
        end)
        chip:Show()
        y = y + 28
    end
    win.menu:SetSize(140, y + 4)
    win.menu:ClearAllPoints()
    if above then win.menu:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 2)
    elseif fromRight then win.menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2) else win.menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 20, -2) end
    win.catcher:Show(); win.menu:Show()
end

local function ChatMenu(key)
    local c = Chat(key)
    if not c then return end
    local entries = {
        { label = c.pinned and "Unpin" or "Pin", fn = function() c.pinned = not c.pinned; RefreshList() end },
        { label = c.muted and "Unmute" or "Mute", fn = function() c.muted = not c.muted; RefreshList(); UpdateButton() end },
        { label = c.alert and "Stop alerts" or "Alert when online", fn = function() c.alert = (not c.alert) or nil; RefreshList()
            addon.Print(c.alert and ("You will get a note when " .. Store.Display(c) .. " comes online.") or "Alerts are off for that chat.") end },
        { label = "Look: " .. ((c.accent and ACCENTS[c.accent]) and ACCENTS[c.accent][1] or "Plain"), fn = function()
            local nx = (c.accent or 0) + 1
            c.accent = ACCENTS[nx] and nx or nil
            RefreshList(); if selected == c.key then UI.Changed(c.key, true) end
        end },
        { label = "Open in own window", fn = function() UI.Popout(c.name) end },
        { label = "Mark unread", fn = function() Store.MarkUnread(DB(), c.name); RefreshList(); UpdateButton() end },
        { label = "Folder: " .. (c.folder or "Other"), fn = function()
            local at = 0
            for i, f in ipairs(Store.FOLDERS) do if f == (c.folder or "Other") then at = i end end
            c.folder = Store.FOLDERS[at % #Store.FOLDERS + 1]
            RefreshList()
        end },
        { label = "Forget chat", confirm = true, fn = function()
            Store.Forget(DB(), c.name)
            if selected == key then selected = nil end
            UI.Changed(nil, false)
        end },
    }
    local row
    for _, r in ipairs(win.rows) do if r.key == key and r:IsShown() then row = r end end
    ShowMenu(row or win.listHolder, entries)
end

--------------------------------------------------------------------------------
-- Drawing the chat list
--------------------------------------------------------------------------------
local function IsTyping(key) return Typing.Is(addon.typingState, key, GT()) end

function RefreshList()
    if not (win and win:IsShown()) then return end
    local list = Store.List(DB(), filter, search, folder)
    local now = addon.Now()
    -- Battle.net friends who are online in this game, even before you have talked
    if filter == "all" and folder == "all" and addon.BNetFriends then
        local have, q = {}, (search or ""):lower()
        for _, c in ipairs(list) do have[c.key] = true end
        for _, f in ipairs(addon.BNetFriends()) do
            local k = Store.Key(f.name)
            if not have[k] and (q == "" or k:find(q, 1, true)) then
                have[k] = true
                list[#list + 1] = { key = k, name = f.name, class = f.class, pseudo = true, msgs = {}, info = f, bn = Store.IsBN(f.name) or nil, char = f.character }
            end
        end
    end
    -- pinned chats sit above the list as big round pictures
    local pinned = {}
    if filter == "all" and folder == "all" and (search or "") == "" then
        local rest = {}
        for _, c in ipairs(list) do if c.pinned and not c.pseudo then pinned[#pinned + 1] = c else rest[#rest + 1] = c end end
        list = rest
    end
    local PER = 4
    local top = #pinned > 0 and (math.ceil(#pinned / PER) * 56 + 6) or 0
    for k, c in ipairs(pinned) do
        local pb = win.pinAv[k]
        if not pb then
            pb = CreateFrame("Button", nil, win.listHolder)
            pb:SetSize(38, 52)
            if pb.RegisterForClicks then pb:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            pb.av = MakeAvatar(pb, 34); pb.av:SetPoint("TOP", 0, -1)
            pb.label = Fnt(pb:CreateFontString(nil, "OVERLAY"), 9, C.muted)
            pb.label:SetPoint("TOP", pb.av, "BOTTOM", 0, -1); pb.label:SetWidth(38); pb.label:SetWordWrap(false)
            pb.dot = pb:CreateTexture(nil, "OVERLAY"); pb.dot:SetSize(10, 10); pb.dot:SetPoint("TOPRIGHT", pb.av, "TOPRIGHT", 1, 1); pb.dot:SetColorTexture(1, 0.3, 0.3, 1)
            pb:SetScript("OnClick", function(self, button)
                if button == "RightButton" then ChatMenu(self.key) else UI.Select(self.key) end
            end)
            win.pinAv[k] = pb
        end
        pb.key = c.key
        pb:ClearAllPoints(); pb:SetPoint("TOPLEFT", win.listHolder, "TOPLEFT", 2 + ((k - 1) % PER) * 39, -(4 + math.floor((k - 1) / PER) * 56))
        pb.av:Set(Store.Display(c), c.class, c.accent, c.key == selected, c.photo)
        pb.label:SetText(Store.Display(c))
        pb.dot:SetShown((c.unread or 0) > 0 and not c.muted)
        pb:Show()
    end
    for k = #pinned + 1, #win.pinAv do win.pinAv[k]:Hide() end
    for i, c in ipairs(list) do
        local r = win.rows[i]
        if not r then
            r = CreateFrame("Button", nil, win.listHolder)
            r:SetSize(158, ROW_H)
            r:EnableMouse(true)
            if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
            r.stripe = r:CreateTexture(nil, "BORDER")
            r.stripe:SetPoint("TOPLEFT"); r.stripe:SetPoint("BOTTOMLEFT"); r.stripe:SetWidth(3)
            r.av = MakeAvatar(r, 26); r.av:SetPoint("TOPLEFT", 8, -10)
            r.dot = r:CreateTexture(nil, "OVERLAY"); r.dot:SetSize(8, 8); r.dot:SetPoint("BOTTOMRIGHT", r.av, "BOTTOMRIGHT", 2, -1)
            r.name = Fnt(r:CreateFontString(nil, "OVERLAY"), 13, C.text)
            r.name:SetPoint("TOPLEFT", 40, -7); r.name:SetWidth(62); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
            r.ago = Fnt(r:CreateFontString(nil, "OVERLAY"), 10, C.muted)
            r.ago:SetPoint("TOPRIGHT", -8, -9)
            r.sub = Fnt(r:CreateFontString(nil, "OVERLAY"), 11, C.muted)
            r.sub:SetPoint("BOTTOMLEFT", 40, 7); r.sub:SetWidth(84); r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false)
            r.badge = r:CreateTexture(nil, "ARTWORK"); r.badge:SetSize(18, 14); r.badge:SetPoint("BOTTOMRIGHT", -8, 7); Tint(r.badge, C.teal, 1)
            r.count = Fnt(r:CreateFontString(nil, "OVERLAY"), 10, { 0.02, 0.2, 0.17 }, "OUTLINE")
            r.count:SetPoint("CENTER", r.badge, "CENTER")
            r:SetScript("OnEnter", function(self)
                if self.key ~= selected then Tint(self.bg, { 1, 1, 1 }, 0.06) end
                local i = self.info or (addon.FriendInfo and addon.FriendInfo(self.pname))
                if i and GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:AddLine((Store.Short(self.pname):gsub("#%d+$", "")), 0.96, 0.78, 0.38)
                    if i.who and i.who ~= "" then GameTooltip:AddLine("Battle.net: " .. i.who .. ((i.tag and i.tag ~= "") and (" (" .. i.tag .. ")") or ""), 0.9, 0.9, 0.9) end
                    if i.character and i.character ~= "" then GameTooltip:AddLine("Playing " .. i.character, 0.4, 0.85, 0.78) end
                    local line = {}
                    if i.level then line[#line + 1] = "Level " .. i.level end
                    if i.className and i.className ~= "" then line[#line + 1] = i.className end
                    if #line > 0 then GameTooltip:AddLine(table.concat(line, " "), 0.9, 0.9, 0.9) end
                    if i.zone and i.zone ~= "" then GameTooltip:AddLine(i.zone, 0.6, 0.6, 0.7) end
                    local rf = {}
                    if i.realm and i.realm ~= "" then rf[#rf + 1] = i.realm end
                    if i.faction and i.faction ~= "" then rf[#rf + 1] = i.faction end
                    if #rf > 0 then GameTooltip:AddLine(table.concat(rf, ", "), 0.6, 0.6, 0.7) end
                    if i.note and i.note ~= "" then GameTooltip:AddLine("Note: " .. i.note, 0.6, 0.6, 0.7) end
                    if i.offline then GameTooltip:AddLine("Offline", 0.6, 0.6, 0.7) end
                    if i.bnOnly and i.text and i.text ~= "" then GameTooltip:AddLine(i.text, 0.6, 0.6, 0.7) end
                    if self.pseudo then GameTooltip:AddLine("Click to start a chat", 0.4, 0.85, 0.78) end
                    GameTooltip:Show()
                end
            end)
            r:SetScript("OnLeave", function(self)
                if self.key ~= selected then Tint(self.bg, { 1, 1, 1 }, 0) end
                if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            end)
            r:SetScript("OnClick", function(self, button)
                if self.pseudo then UI.Open(self.pname)
                elseif button == "RightButton" then ChatMenu(self.key) else UI.Select(self.key) end
            end)
            win.rows[i] = r
        end
        r.key = c.key; r.pseudo = c.pseudo; r.pname = c.name; r.info = c.info
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", win.listHolder, "TOPLEFT", 0, -(top + (i - 1) * ROW_H))
        local nc = NameColour(c)
        r.name:SetWidth(c.pseudo and 114 or 62)
        r.av:Set(Store.Display(c), c.class, c.accent, nil, c.photo)
        r.name:SetText((c.pinned and "* " or "") .. Store.Display(c))
        r.name:SetTextColor(nc[1], nc[2], nc[3])
        r.ago:SetText(Store.Ago(now, c.last))
        local online = Online(c.name)
        if online == nil then r.dot:Hide() else r.dot:Show(); Tint(r.dot, online and C.green or C.muted, online and 1 or 0.5) end
        if IsTyping(c.key) then
            r.sub:SetText("typing..."); r.sub:SetTextColor(C.teal[1], C.teal[2], C.teal[3])
        elseif (c.draft or "") ~= "" and c.key ~= selected then
            r.sub:SetText("Draft: " .. c.draft); r.sub:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        else
            r.sub:SetText(c.pseudo and "" or (((search or "") ~= "" and Store.MatchSnippet(c, search)) or Store.Preview(c)))
            local unread = (c.unread or 0) > 0
            r.sub:SetTextColor(unread and C.text[1] or C.muted[1], unread and C.text[2] or C.muted[2], unread and C.text[3] or C.muted[3])
        end
        local unread = c.unread or 0
        r.badge:SetShown(unread > 0 and not c.muted)
        r.count:SetText(unread > 0 and not c.muted and tostring(unread > 99 and 99 or unread) or "")
        local ac = c.accent and ACCENTS[c.accent] and ACCENTS[c.accent][2]
        if c.key == selected then Tint(r.bg, C.select, 1); Tint(r.stripe, ac or C.gold, 1)
        elseif ac then Tint(r.bg, { 1, 1, 1 }, 0); Tint(r.stripe, ac, 0.85)
        else Tint(r.bg, { 1, 1, 1 }, 0); Tint(r.stripe, C.gold, 0) end
        if c.pseudo then
            r.ago:SetText(""); r.sub:SetText("Battle.net friend"); r.sub:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
            r.badge:Hide(); r.count:SetText(""); r.dot:Show(); Tint(r.dot, C.green, 1)
        end
        r:Show()
    end
    for i = #list + 1, #win.rows do win.rows[i]:Hide() end
    win.listHolder:SetHeight(math.max(top + #list * ROW_H, 10))
    win.listEmpty:SetShown(#list == 0 and #pinned == 0)
    win.listEmpty:SetText(filter == "all" and folder == "all" and search == "" and "No chats yet.\nType a name above and press Enter." or "Nothing here.")
end

--------------------------------------------------------------------------------
-- Drawing the messages
--------------------------------------------------------------------------------
-- item links inside a bubble's words: a text line can't take hovers, so we measure where
-- each link sits (with a hidden copy of the text) and test the mouse against those boxes
local meas
local function LinkRects(b)
    local txt = b.text:GetText() or ""
    local W = b.text:GetWidth() or 0
    if b.rectsFor == txt and b.rectsW == W then return b.rects end
    local rects = {}
    b.rects, b.rectsFor, b.rectsW = rects, txt, W
    if not txt:find("|Hitem:", 1, true) or W <= 0 then return rects end
    pcall(function()
        if not meas then
            meas = UIParent:CreateFontString(nil, "OVERLAY")
            meas:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -5000, 0); meas:SetJustifyH("LEFT")
        end
        local f, s, fl = b.text:GetFont()
        meas:SetFont(f, s, fl); meas:SetWordWrap(true)
        local function Wd(t) meas:SetWidth(0); meas:SetText(t); return meas:GetStringWidth() or 0 end
        local function Ht(t) meas:SetWidth(W); meas:SetText(t); return meas:GetStringHeight() or 0 end
        local pos = 1
        while true do
            local a, e, link = txt:find("|H(item:[^|]+)|h%[[^%]]+%]|h", pos)
            if not a then break end
            if a > 10 and txt:sub(a - 10, a - 1):match("^|c%x%x%x%x%x%x%x%x$") then a = a - 10 end
            if txt:sub(e + 1, e + 2) == "|r" then e = e + 2 end
            local P, L = txt:sub(1, a - 1), txt:sub(a, e)
            local p2 = P:match(".*\n(.*)$") or P
            local S = p2
            if Wd(S) > W then
                S = ""
                for i = 1, #p2 do
                    if p2:sub(i, i) == " " then
                        local t = p2:sub(i + 1)
                        if Wd(t) <= W then S = t; break end
                    end
                end
            end
            local x0, lw = Wd(S), Wd(L)
            local bottom = Ht(P .. L)
            rects[#rects + 1] = { x0 = x0, x1 = math.min(x0 + lw, W), y0 = bottom - Ht(S .. L), y1 = bottom, link = link, full = L }
            pos = e + 1
        end
    end)
    return rects
end

local function HoverLink(b)
    local rects = LinkRects(b)
    local hit
    if #rects > 0 and b.text:GetLeft() then
        local sc = b.text:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        local x, y = cx / sc - b.text:GetLeft(), b.text:GetTop() - cy / sc
        for _, r in ipairs(rects) do
            if x >= r.x0 and x <= r.x1 and y >= r.y0 and y <= r.y1 then hit = r; break end
        end
    end
    if hit == b.hover then return end
    b.hover = hit
    if not GameTooltip then return end
    if hit then
        GameTooltip:SetOwner(b, "ANCHOR_CURSOR"); pcall(GameTooltip.SetHyperlink, GameTooltip, hit.link); GameTooltip:Show()
        b.tipOn = true
    elseif b.tipOn then
        GameTooltip:Hide(); b.tipOn = nil
    end
end


-- put a shift-clicked link into the Heyo reply box (from bags, the bubble links, anywhere that links to chat)
local function InsertIntoHeyo(link)
    if not (link and win and win:IsShown() and win.edit and selected) then return false end
    if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return false end
    win.edit:SetFocus(); win.edit:Insert(link)
    return true
end
function UI.InsertLink(link) return InsertIntoHeyo(link) end

local function Bubble(i)
    local b = win.bubbles[i]
    if b then return b end
    b = CreateFrame("Button", nil, win.msgHolder)
    b.bg = RoundBg(b, 13)
    b.av = MakeAvatar(b, 22); b.av:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", -4, 0); b.av:Hide()
    b.quote = Fnt(b:CreateFontString(nil, "OVERLAY"), 10, C.muted)
    b.quote:SetPoint("TOPLEFT", 8, -5); b.quote:SetJustifyH("LEFT"); b.quote:SetWordWrap(false)
    b.text = Fnt(b:CreateFontString(nil, "OVERLAY"), 13, C.text)
    b.text:SetJustifyH("LEFT")
    b.time = Fnt(b:CreateFontString(nil, "OVERLAY"), 9, C.muted)
    b.time:SetPoint("BOTTOMRIGHT", -8, 4)
    b.r1 = b:CreateTexture(nil, "OVERLAY"); b.r1:SetSize(13, 13); b.r1:SetPoint("BOTTOMLEFT", 8, 3)
    b.r2 = b:CreateTexture(nil, "OVERLAY"); b.r2:SetSize(13, 13); b.r2:SetPoint("BOTTOMLEFT", 24, 3)
    -- a card under an item link: its picture and name, tooltip on hover
    b.card = CreateFrame("Button", nil, b)
    b.card:SetHeight(24)
    b.card.bg = b.card:CreateTexture(nil, "BACKGROUND"); b.card.bg:SetAllPoints(); Tint(b.card.bg, { 0, 0, 0 }, 0.28)
    b.card.icon = b.card:CreateTexture(nil, "ARTWORK"); b.card.icon:SetSize(18, 18); b.card.icon:SetPoint("LEFT", 3, 0)
    b.card.name = Fnt(b.card:CreateFontString(nil, "OVERLAY"), 11, C.text)
    b.card.name:SetPoint("LEFT", b.card.icon, "RIGHT", 6, 0); b.card.name:SetJustifyH("LEFT"); b.card.name:SetWordWrap(false)
    b.card:SetScript("OnEnter", function(self)
        if self.link and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetHyperlink, GameTooltip, self.link); GameTooltip:Show() end
    end)
    b.card:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b.card:SetScript("OnClick", function(self)
        if self.link and IsShiftKeyDown and IsShiftKeyDown() then
            local full = "|H" .. self.link .. "|h[" .. (self.name:GetText() or "") .. "]|h"
            if InsertIntoHeyo(full) or (ChatEdit_InsertLink and ChatEdit_InsertLink(full)) then return end
        end
        if self.loc then
            local c = selected and Chat(selected)
            local m = type(self.m) == "table" and self.m or nil
            if m and c and not m.out and Store.IsLive(m, addon.Now()) then addon.Follow(c, m)
            elseif not (m and m.out and Store.IsLive(m, addon.Now())) then addon.GoTo(self.loc) end
        end
    end)
    b:SetScript("OnEnter", function(self) self:SetScript("OnUpdate", HoverLink) end)
    b:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil); self.hover = nil
        if self.tipOn then if GameTooltip then GameTooltip:Hide() end; self.tipOn = nil end
    end)
    b:SetScript("OnClick", function(self)
        if self.hover and IsShiftKeyDown and IsShiftKeyDown() and (InsertIntoHeyo(self.hover.full) or (ChatEdit_InsertLink and ChatEdit_InsertLink(self.hover.full))) then return end
        UI.BubbleMenu(self)
    end)
    win.bubbles[i] = b
    return b
end

local function CardIcon(link)
    local kind, id = link:match("^(%a+):(%d+)")
    id = tonumber(id) or 0
    if kind == "spell" or kind == "enchant" then
        return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id)) or 134400
    elseif kind == "achievement" then
        local ok, _, _, _, _, _, _, _, _, _, icon = pcall(GetAchievementInfo, id)
        return (ok and icon) or 134400
    end
    return nil
end
local function ItemIcon(id)
    local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
    return icon or 134400
end

-- blue for a Windows player, green for Mac and Linux (when we know); nil keeps the plain look
local PLAT = { W = { 0.0, 0.38, 0.82 }, M = { 0.08, 0.46, 0.20 }, L = { 0.08, 0.46, 0.20 } }
local function PlatColour(m)
    if not addon.Opt("colours") then return nil end
    local p
    if m.out then p = addon.MyPlatform and addon.MyPlatform()
    else local c = selected and Chat(selected); p = c and not c.group and c.platform end
    return p and PLAT[p] or nil
end

-- sets a bubble's words, quote, item card and reactions, and returns its height
local function Fill(b, m, showTime)
    do   -- the text size is the user's choice (Options, or /heyo size)
        local size = tonumber(addon.Opt("textSize")) or 13
        if b.textSize ~= size then
            local f, _, fl = b.text:GetFont()
            if f then b.text:SetFont(f, size, fl); b.textSize = size end
        end
    end
    showTime = showTime or m.edited
    local jumbo = (not m.unsent) and Store.OnlyStickers(m.text)
    local text = Store.QuestIcon(Store.Stickerize(m.text, jumbo and 64 or 28))
    if m.from and not m.unsent then text = text:gsub("@(%w+)", "|cff67d8c8@%1|r") end   -- @mentions in a group
    if ChatFrame_ReplaceIconAndGroupExpressions then
        local ok, r = pcall(ChatFrame_ReplaceIconAndGroupExpressions, text)
        if ok and type(r) == "string" then text = r end
    end
    if m.pinned then text = "|cfff5c761*|r " .. text end
    if m.from and not m.out then text = "|cff67d8c8" .. m.from .. "|r\n" .. text end
    -- links keep their quality colour in plain bubbles; on blue or green they go white so they can be read
    if not m.unsent and PlatColour(m) then text = text:gsub("|c[%w_:]+(|H.-|h.-|h)|r", "|cffffffff%1|r")
    elseif not m.unsent and not m.out then
        -- a common item's white looks like any other word on the dark bubble: show it green, so it reads as a link
        text = text:gsub("|cnIQ1:(|H.-|h.-|h)|r", "|cff1eff00%1|r"):gsub("|cffffffff(|H.-|h.-|h)|r", "|cff1eff00%1|r")
        if not text:find("|c[%w_:]+|H") then text = text:gsub("(|Hitem:.-|h.-|h)", "|cff1eff00%1|r") end
    end
    local qh = m.quote and 14 or 0
    b.quote:SetShown(m.quote ~= nil)
    if m.quote then b.quote:SetText("> " .. m.quote) end
    b.text:ClearAllPoints(); b.text:SetPoint("TOPLEFT", 8, -(6 + qh))
    b.text:SetWidth(MAXW)
    b.text:SetText(text)
    local w = math.min(math.ceil(b.text:GetStringWidth() or 40), MAXW)
    local link, linkName
    for _, kind in ipairs({ "item", "spell", "achievement", "enchant" }) do
        link, linkName = m.text:match("|H(" .. kind .. ":[^|]+)|h%[([^%]]+)%]|h")
        if link then break end
    end
    if m.unsent then link = nil end
    local loc = (not m.unsent) and m.loc or nil
    if m.quote then w = math.max(w, math.min(math.ceil(b.quote:GetStringWidth() or 40), MAXW)) end
    w = math.max(w, 44, (link or loc) and 150 or 0)
    b.text:SetWidth(w + 2)
    if m.quote then b.quote:SetWidth(w) end
    local th = b.text:GetStringHeight() or 14
    local cardH = 0
    if link or loc then
        cardH = 28
        b.card.link, b.card.loc, b.card.m = link, loc, m
        if loc then
            local label = "Show me on the map"
            if Store.IsLive(m, addon.Now()) then
                label = m.out and ("Sharing live until " .. Store.Clock(m.liveEnds or 0)) or "Live location - follow"
            elseif m.liveEnded or m.live then
                label = m.out and "Live location ended" or "Show me on the map (live ended)"
            end
            b.card.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01"); b.card.name:SetText(label)
        else b.card.icon:SetTexture(CardIcon(link) or ItemIcon(tonumber(link:match("item:(%d+)")) or 0)); b.card.name:SetText(linkName) end
        b.card:SetWidth(w); b.card:ClearAllPoints(); b.card:SetPoint("TOPLEFT", 8, -(6 + qh + th + 4)); b.card:Show()
    else b.card:Hide() end
    local reacts = m.reacts
    local bottom = (showTime or reacts) and 16 or 5
    local function Mark(tex, code)
        if code and Store.IsReaction(code) then tex:SetTexture(ART .. "stickers\\" .. code); tex:Show() else tex:Hide() end
    end
    Mark(b.r1, reacts and reacts.mine); Mark(b.r2, reacts and reacts.theirs)
    if reacts and reacts.mine and not reacts.theirs then b.r1:SetPoint("BOTTOMLEFT", 8, 3) end
    local h = 6 + qh + th + cardH + bottom
    b:SetSize(w + 16, h)
    if m.unsent then
        Tint(b.bg, C.card, 0.5); b.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]); b.time:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    elseif PlatColour(m) then
        Tint(b.bg, PlatColour(m), 1)
        b.text:SetTextColor(1, 1, 1); b.time:SetTextColor(0.88, 0.94, 1)
        b.text:SetShadowColor(0, 0, 0, 0.7); b.text:SetShadowOffset(1, -1)
    elseif m.out then
        Tint(b.bg, C.fill, 1)
        b.text:SetTextColor(C.fillText[1], C.fillText[2], C.fillText[3]); b.time:SetTextColor(C.fillTime[1], C.fillTime[2], C.fillTime[3])
    else
        Tint(b.bg, C.card, 1)
        b.text:SetTextColor(C.text[1], C.text[2], C.text[3]); b.time:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    end
    if m.unsent then b.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end
    if not (not m.unsent and PlatColour(m)) then b.text:SetShadowOffset(0, 0) end
    if jumbo then Tint(b.bg, { 0, 0, 0 }, 0); b.text:SetShadowOffset(0, 0) end   -- a sticker on its own has no bubble
    b.time:SetText(showTime and (Store.Clock(m.t) .. (m.edited and "  edited" or "")) or "")
    b.m = m
    return h
end

local function Place(f, y, out, h, indent)
    f:ClearAllPoints()
    local side, x = out and "TOPRIGHT" or "TOPLEFT", out and -4 or (4 + (indent or 0))
    Note(f).anchor = { side, x, -y }   -- kept so a message effect can scale the bubble without it drifting
    local s = Note(f).scale or 1
    f:SetPoint(side, win.msgHolder, side, x / s, -y / s)
    f:Show()
    return y + h + 6
end

local function Strip(i)
    local s = win.strips[i]
    if s then return s end
    s = Fnt(win.msgHolder:CreateFontString(nil, "OVERLAY"), 10, C.muted)
    win.strips[i] = s
    return s
end

local function RenderHeader(c)
    if not c then
        win.headAv:Hide()
        win.headName:SetText(""); win.headSub:SetText(""); win.pin:Hide(); win.mute:Hide(); win.find:Hide(); win.more:Hide(); win.invite:Hide()
        return
    end
    local nc = NameColour(c)
    win.headName:SetText(Store.Display(c)); win.headName:SetTextColor(nc[1], nc[2], nc[3])
    win.headAv:Set(Store.Display(c), c.class, c.accent, nil, c.photo); win.headAv:Show()
    if IsTyping(c.key) then
        win.headSub:SetText("typing..."); win.headSub:SetTextColor(C.teal[1], C.teal[2], C.teal[3])
    elseif c.away then
        win.headSub:SetText("Away: " .. Store.Snippet(c.away)); win.headSub:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    elseif Store.Pinned(c) then
        win.headSub:SetText("Pinned: " .. Store.Snippet((Store.Pinned(c).text))); win.headSub:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    elseif c.group then
        win.headSub:SetText(#c.group.members .. " people"); win.headSub:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    else
        win.headSub:SetText(#c.msgs .. (#c.msgs == 1 and " message" or " messages")); win.headSub:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    end
    win.pin:Show(); win.mute:Show(); win.find:Show(); win.more:Show(); win.invite:Show()
    win.pin.setText(c.pinned and "Pinned" or "Pin"); win.pin.light(c.pinned)
    win.mute.setText(c.muted and "Muted" or "Mute"); win.mute.light(c.muted)
end

local function UpdateSmart(c)
    for _, chip in ipairs(win.smart) do chip:Hide() end
    if not c then return end
    local last = c.msgs[#c.msgs]
    if not last or last.out or last.unsent then return end
    local x, n = 12, 0
    for _, s in ipairs(Store.Suggest(last.text)) do
        if n >= 3 then break end
        local text = Store.Expand(s, Context(c))
        if text and text ~= "" then
            n = n + 1
            local chip = win.smart[n]
            local w = math.min(200, 18 + 6 * #text)
            chip.reply = text
            chip.setText(#text > 30 and (text:sub(1, 28) .. "..") or text)
            chip:SetWidth(w)
            chip:ClearAllPoints(); chip:SetPoint("BOTTOMLEFT", x, 76); chip:Show()
            x = x + w + 6
        end
    end
end

function RenderMessages()
    if not win then return end
    local c = selected and Chat(selected)
    RenderHeader(c)
    UpdateSmart(c)
    for _, b in ipairs(win.bubbles) do b:Hide() end
    for _, s in ipairs(win.strips) do s:Hide() end
    win.divider:Hide(); win.typingBubble:Hide()
    if not c then
        win.empty:Show(); win.msgHolder:SetHeight(10)
        return
    end
    win.empty:Hide()
    local only, found = Store.Find(c, findQ)
    local first = math.max(1, #c.msgs - 79)
    local items = Store.Layout(c, first, addon.Now(), win.newFrom, only)
    if only and found == 0 then
        local s = Strip(1); s:SetText("Nothing matches."); s:ClearAllPoints(); s:SetPoint("TOP", win.msgHolder, "TOP", 0, -10); s:Show()
    end
    for k, it in ipairs(items) do
        local nx = items[k + 1]
        it.last = it.kind == "msg" and not (nx and nx.kind == "msg" and nx.tight)
    end
    local y, used, strips = 4, 0, (only and found == 0) and 1 or 0
    for _, it in ipairs(items) do
        if it.kind == "new" then
            win.divider:ClearAllPoints()
            win.divider:SetPoint("TOPLEFT", win.msgHolder, "TOPLEFT", 4, -y)
            win.divider:SetPoint("TOPRIGHT", win.msgHolder, "TOPRIGHT", -4, -y)
            win.divider:Show()
            y = y + 20
        elseif it.kind == "day" then
            strips = strips + 1
            local s = Strip(strips)
            s:SetText(it.text); s:ClearAllPoints(); s:SetPoint("TOP", win.msgHolder, "TOP", 0, -y); s:SetTextColor(C.muted[1], C.muted[2], C.muted[3]); s:Show()
            y = y + 18
        elseif it.kind == "msg" then
            used = used + 1
            local b = Bubble(used)
            if it.tight then y = y - 4 end
            if Note(b).anim and Note(b).anim.m ~= it.m then UI.FxStop(b) end
            local h = Fill(b, it.m, it.showTime)
            b.bg:SetTail(it.last and (it.m.out and "r" or "l") or nil)
            local grp = c.group and not it.m.out
            if grp then
                if it.last then b.av:Set(it.m.from or "?"); b.av:Show() else b.av:Hide() end
            else b.av:Hide() end
            y = Place(b, y, it.m.out, h, grp and 26 or 0)
            if it.m.fx and Store.FxDue(it.m, addon.Now()) and win:IsShown() then
                it.m.fxSeen = true
                if addon.Opt("effects") then UI.PlayFx(b, it.m) end
            end
        elseif it.kind == "status" then
            strips = strips + 1
            local s = Strip(strips)
            s:SetText(it.text); s:ClearAllPoints(); s:SetPoint("TOPRIGHT", win.msgHolder, "TOPRIGHT", -8, -(y - 4))
            if it.failed then s:SetTextColor(C.red[1], C.red[2], C.red[3]) else s:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end
            s:Show()
            y = y + 14
        end
    end
    if not only and IsTyping(c.key) then
        local tb = win.typingBubble
        local h = Fill(tb, { text = "\226\128\162  \226\128\162  \226\128\162", out = false, t = 0 }, false)
        tb.dotStep = nil
        tb.bg:SetTail("l")
        y = Place(tb, y, false, h, c.group and 26 or 0)
    end
    win.msgHolder:SetHeight(y + 4)
    After(0.02, function()
        if win and win.scroll.GetVerticalScrollRange and not only then win.scroll:SetVerticalScroll(win.scroll:GetVerticalScrollRange() or 0) end
    end)
end

local function UpdateCounter()
    local n = #(win.edit:GetText() or "")
    win.counter:SetText(n .. " / " .. Store.LIMIT)
    win.counter:SetTextColor(n >= Store.LIMIT and C.red[1] or C.muted[1], n >= Store.LIMIT and C.red[2] or C.muted[2], n >= Store.LIMIT and C.red[3] or C.muted[3])
end

local function UpdateReplyChip()
    if editing then win.replyChip.setText("Editing  x"); win.replyChip:Show()
    elseif replyTo then win.replyChip.setText("Reply: " .. Store.Snippet(replyTo.text):sub(1, 22) .. "  x"); win.replyChip:Show()
    else win.replyChip:Hide() end
end

--------------------------------------------------------------------------------
-- Actions
--------------------------------------------------------------------------------
local function Draft()
    local c = selected and Chat(selected)
    if not c then return end
    local text = win.edit:GetText() or ""
    Store.SetDraft(DB(), c.name, text)
    addon.TypingOut(c.name, text ~= "")
    local has = text ~= ""
    if has ~= win.hadDraft then win.hadDraft = has; RefreshList() end
end

local function SendNow(fx)
    local c = selected and Chat(selected)
    if not c then return end
    local raw = win.edit:GetText() or ""
    if raw == "" then return end
    if type(fx) ~= "string" or not Store.IsFx(fx) then fx = nil end
    if fx and c.group then addon.Print("Message effects work in whisper chats."); return end
    local function ClearBox()
        win.edit:SetText(""); win.edit.hint:Show()
        Store.SetDraft(DB(), c.name, ""); win.hadDraft = false; UpdateCounter()
    end
    if c.group then   -- "/rename New name" and "/add Someone" change the group
        local newName = raw:match("^/rename%s+(.+)$")
        if newName then addon.RenameGroup(c, newName); ClearBox(); return end
        local who = raw:match("^/add%s+(%S+)%s*$")
        if who then addon.AddToGroup(c, who); ClearBox(); return end
    end
    local text, missing = Store.Expand(raw, Context(c))
    if not text then addon.Print("Can't fill in {" .. missing .. "} right now. Edit the message and try again."); return end
    if #text > Store.LIMIT then addon.Print("That's over " .. Store.LIMIT .. " characters. Shorten it and send again."); return end
    if editing then
        local m = editing
        editing = nil; UpdateReplyChip()
        if not addon.Edit(c, m, text) then addon.Print("Too late to edit that one, or nothing changed.") end
        ClearBox(); return
    end
    local quoted = replyTo and replyTo.h or nil
    -- the box is emptied first: if redrawing the chat fails, the words must not stay there to be sent twice
    ClearBox()
    win.edit.hint:Hide()
    replyTo = nil; UpdateReplyChip()
    local sentChat, sentMsg = addon.SendChat(c, text, quoted)
    if fx and sentMsg then addon.SendEffect(sentChat or c, sentMsg, fx); UI.Changed(c.key, true) end
    addon.PlaySendSound()
    win.edit:SetFocus()
end

-- no clipboard in the game: show the words selected so Ctrl+C takes them
function UI.CopyText(text)
    if not win then return end
    local cb = win.copyBox
    if not cb then
        cb = CreateFrame("Frame", nil, win)
        cb:SetSize(380, 58); cb:SetPoint("CENTER", win, "CENTER", 0, 0); cb:SetFrameLevel(win:GetFrameLevel() + 40)
        Shell(cb, C.pop, 0.99, C.gold)
        cb.label = Fnt(cb:CreateFontString(nil, "OVERLAY"), 10, C.muted); cb.label:SetPoint("TOPLEFT", 8, -6)
        cb.label:SetText("Press Ctrl+C to copy, then Esc")
        local e = CreateFrame("EditBox", nil, cb)
        e:SetPoint("TOPLEFT", 8, -24); e:SetPoint("BOTTOMRIGHT", -8, 6); e:SetAutoFocus(false)
        Fnt(e, 13, C.text)
        e:SetScript("OnEscapePressed", function() cb:Hide() end)
        e:SetScript("OnEnterPressed", function() cb:Hide() end)
        cb.edit = e; cb:Hide()
        win.copyBox = cb
    end
    local plain = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|T.-|t", "")
    cb:Show(); cb.edit:SetText(plain); cb.edit:SetFocus(); cb.edit:HighlightText()
end

-- a small box to type a line into (Enter keeps it, Esc leaves it): used so settings never need a typed command
function UI.AskText(label, initial, fn)
    if not win then return end
    local ab = win.askBox
    if not ab then
        ab = CreateFrame("Frame", nil, win)
        ab:SetSize(420, 58); ab:SetPoint("CENTER", win, "CENTER", 0, 0); ab:SetFrameLevel(win:GetFrameLevel() + 40)
        Shell(ab, C.pop, 0.99, C.gold)
        ab.label = Fnt(ab:CreateFontString(nil, "OVERLAY"), 10, C.muted); ab.label:SetPoint("TOPLEFT", 8, -6)
        local e = CreateFrame("EditBox", nil, ab)
        e:SetPoint("TOPLEFT", 8, -24); e:SetPoint("BOTTOMRIGHT", -8, 6); e:SetAutoFocus(false); e:SetMaxLetters(200)
        Fnt(e, 13, C.text)
        e:SetScript("OnEscapePressed", function() ab:Hide() end)
        e:SetScript("OnEnterPressed", function(self) local t = self:GetText() or ""; ab:Hide(); if ab.fn then ab.fn(t) end end)
        ab.edit = e; ab:Hide()
        win.askBox = ab
    end
    ab.fn = fn
    ab.label:SetText(label .. "  (Enter to keep, Esc to leave)")
    ab:Show(); ab.edit:SetText(initial or ""); ab.edit:SetFocus(); ab.edit:HighlightText()
end

function UI.BubbleMenu(b)
    local c = selected and Chat(selected)
    if not (c and type(b.m) == "table" and b.m.h) then return end
    local bm = win.bmenu
    bm.target = b.m
    local isGroup = c.group ~= nil
    for _, rb in ipairs(bm.reacts) do rb:SetShown(not isGroup) end
    bm.reply:SetShown(not isGroup)
    bm.pin.setText(b.m.pinned and "Unpin" or "Pin")
    bm.unsend:SetShown(not isGroup and Store.CanUnsend(b.m, addon.Now()))
    bm.go:SetShown(b.m.loc ~= nil and not b.m.unsent)
    bm.remind10:SetShown(not isGroup); bm.remind60:SetShown(not isGroup)
    bm.edit:SetShown(not isGroup and Store.CanEdit(b.m, addon.Now()))
    bm.forward:SetShown(not b.m.unsent); bm.copy:SetShown(not b.m.unsent)
    bm.bubble = b
    bm:ClearAllPoints()
    bm:SetPoint("BOTTOM", b, "TOP", 0, 2)
    win.catcher:Show(); bm:Show()
end

function UI.Select(key)
    if not win then return end
    local c = key and Chat(key)
    selected = c and key or nil
    Store.PruneEmpty(DB(), selected)
    replyTo = nil; editing = nil; UpdateReplyChip()
    win.panel:Hide()
    findQ = ""; win.findBox:Hide(); win.findEdit:SetText("")
    win.find.light(false)
    win.scroll:ClearAllPoints(); win.scroll:SetPoint("TOPLEFT", 8, -56); win.scroll:SetPoint("BOTTOMRIGHT", -26, 112)
    win.newFrom = nil
    if c then
        local unread = c.unread or 0
        if unread > 0 then win.newFrom = math.max(1, #c.msgs - unread + 1) end
        Store.Read(DB(), c.name)
        if unread > 0 then addon.Receipt(c) end
    end
    win.edit:SetText(c and c.draft or "")
    win.edit.hint:SetShown((win.edit:GetText() or "") == "")
    win.edit.hint:SetText(c and "Write a message" or "Pick a chat first")
    win.hadDraft = c and (c.draft or "") ~= ""
    UpdateCounter()
    RenderMessages()
    RefreshList()
    UpdateButton()
end

function UI.Open(name)
    name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then UI.Toggle(); return end
    name = addon.Canon(name)
    if not Store.IsBN(name) then name = name:sub(1, 1):upper() .. name:sub(2):lower() end
    win = win or UI.Build()
    local c = Store.Chat(DB(), name, true)
    if Store.IsBN(name) then c.bn = true end
    if (c.last or 0) == 0 then c.last = addon.Now() end
    win:Show()
    UI.Select(c.key)
    win.edit:SetFocus()
end

-- a bare /w: open the window with the cursor in the search box, ready for a name
function UI.OpenSearch()
    win = win or UI.Build()
    if not win:IsShown() then UI.Toggle() end
    win:Show()
    win.search:SetFocus()
end

function UI.OpenKey(key)
    if not Chat(key) then return end
    win = win or UI.Build()
    win:Show()
    UI.Select(key)
    win.edit:SetFocus()
end

function UI.Toggle()
    win = win or UI.Build()
    if win:IsShown() then win:Hide(); return end
    win:Show()
    local pick = selected and Chat(selected) and selected
    if not pick then
        local list = Store.List(DB(), "all", "", "all")
        pick = list[1] and list[1].key
    end
    UI.Select(pick)
end

local PopsChanged
function UI.IsViewing(key)
    if win ~= nil and win:IsShown() and selected == key then return true end
    local p = key and UI.pops and UI.pops[key]
    return p ~= nil and p:IsShown()
end

function UI.Changed(key, viewing)
    UpdateButton()
    if PopsChanged then PopsChanged(key) end
    if not (win and win:IsShown()) then return end
    if selected and not Chat(selected) then selected = nil end
    if key == nil or key == selected then
        if viewing and selected then win.newFrom = nil end
        RenderMessages()
    end
    RefreshList()
end

function UI.TypingChanged(key)
    if PopsChanged then PopsChanged(key) end
    if not (win and win:IsShown()) then return end
    RefreshList()
    if key == selected then RenderMessages() end
end

function UI.OptionsChanged()
    UpdateButton()
    if win then
        local fo = addon.Opt("focus")
        win.quiet.setText(fo and (fo == "Do not disturb" and "DND" or fo) or (addon.Opt("dnd") and "DND" or "Quiet"))
        win.quiet.light(fo ~= nil or addon.Opt("dnd"))
    end
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------
local EMOTICONS = { "<3", ":)", ":D", ";)", ":P", ":(", "xD", ":O", "o7", "gg", "<3<3", ":3" }
local RAID = { "{skull}", "{star}", "{x}", "{square}", "{circle}", "{triangle}", "{diamond}", "{moon}" }

function UI.Build()
    local f = CreateFrame("Frame", ADDON .. "_Window", UIParent)
    f:SetSize(640, 440)
    f:SetPoint("CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.rows, f.bubbles, f.strips, f.pinAv = {}, {}, {}, {}
    f.askBox = false
    Shell(f, C.panel, 0.97, C.edge)
    local inset = 4
    local bar = f:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", inset, -inset); bar:SetPoint("TOPRIGHT", -inset, -inset); bar:SetHeight(32 - inset); Tint(bar, C.bar, 1)
    local logo = f:CreateTexture(nil, "OVERLAY")
    logo:SetSize(22, 22); logo:SetPoint("TOPLEFT", 10, -5); logo:SetTexture(ART .. "icon")
    local title = Fnt(f:CreateFontString(nil, "OVERLAY"), 16, C.gold, "OUTLINE")
    title:SetPoint("LEFT", logo, "RIGHT", 6, 0); title:SetText("Heyo")
    local close = Chip(f, "x", 26, false, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -6, -4)
    f.quiet = Chip(f, "Quiet", 78, false, function(self)
        local entries = { { label = Chosen("Focus: off", addon.Opt("focus") == nil), fn = function() addon.SetFocus(nil) end } }
        for _, name in ipairs(Store.FOCUS_ORDER) do
            entries[#entries + 1] = { label = Chosen(name, addon.Opt("focus") == name), fn = function() addon.SetFocus(name); if name == "Do not disturb" then addon.GetDB().opts.dnd = true end end }
        end
        ShowMenu(self, entries, true)
    end)
    f.quiet:SetPoint("RIGHT", close, "LEFT", -6, 0)
    f.quiet.light(addon.Opt("dnd") or addon.Opt("focus") ~= nil)
    f.options = Chip(f, "Options", 66, false, function(self)
        local list = {
            { "typing", "Typing sign" }, { "receipts", "Read receipts" }, { "sound", "Sound" }, { "banner", "Pop-ups" },
            { "effects", "Effects" }, { "photos", "Contact photos" }, { "colours", "Blue / green" }, { "bnetsync", "Battle.net signs" }, { "sendsound", "Send sound" }, { "hide", "Hide in chat" },
        }
        local entries = {}
        for _, o in ipairs(list) do
            entries[#entries + 1] = { label = OnOff(o[2], addon.Opt(o[1])), fn = function()
                local d = addon.GetDB(); d.opts[o[1]] = not d.opts[o[1]]
                UI.OptionsChanged()
                if selected then UI.Changed(selected, true) end
            end }
        end
        -- one click opens the list of sizes; pick one
        entries[#entries + 1] = { label = "Text size: " .. (tonumber(addon.Opt("textSize")) or 13), fn = function()
            local cur, sizes = tonumber(addon.Opt("textSize")) or 13, {}
            for _, s in ipairs({ 10, 11, 12, 13, 14, 16, 18, 20 }) do
                sizes[#sizes + 1] = { label = Chosen(s .. (s == 13 and " (normal)" or ""), s == cur), fn = function()
                    addon.GetDB().opts.textSize = s
                    UI.OptionsChanged()
                    if selected then UI.Changed(selected, true) end
                end }
            end
            ShowMenu(f.options, sizes, true)
        end }
        ShowMenu(self, entries, true)
    end)
    f.options:SetPoint("RIGHT", f.quiet, "LEFT", -6, 0)
    -- everything that used to be a typed command lives in these two menus
    f.tools = Chip(f, "Tools", 56, false, function(self)
        local d = addon.GetDB()
        local entries = {
            { label = OnOff("Auto-reply", addon.Opt("autoreply")), fn = function()
                d.opts.autoreply = not d.opts.autoreply
                addon.Print(d.opts.autoreply and ("Auto-reply is on: while you are in quiet time, people get \"" .. tostring(d.opts.autoreplyText) .. "\"") or "Auto-reply is off.")
            end },
            { label = "Auto-reply words...", fn = function()
                UI.AskText("What the auto-reply says", d.opts.autoreplyText, function(t)
                    t = t:gsub("^%s+", ""):gsub("%s+$", "")
                    if t ~= "" then d.opts.autoreplyText = t:sub(1, 200); d.opts.autoreply = true; addon.Print("Auto-reply is on, and says: " .. d.opts.autoreplyText) end
                end)
            end },
            { label = "Quick switch", fn = function() UI.Palette() end },
            { label = "What's new", fn = function() UI.WhatsNew(1) end },
            { label = "Bug report", fn = function() if addon.Command then addon.Command("debug") end end },
        }
        ShowMenu(self, entries, true)
    end)
    f.tools:SetPoint("RIGHT", f.options, "LEFT", -6, 0)

    -- the sidebar
    local side = CreateFrame("Frame", nil, f)
    side:SetPoint("TOPLEFT", inset, -33); side:SetPoint("BOTTOMLEFT", inset, inset); side:SetWidth(191 - inset)
    local sbg = side:CreateTexture(nil, "BACKGROUND"); sbg:SetAllPoints(); Tint(sbg, C.side, 1)
    local divide = side:CreateTexture(nil, "BORDER")
    divide:SetPoint("TOPRIGHT"); divide:SetPoint("BOTTOMRIGHT"); divide:SetWidth(1); Tint(divide, C.edge, 1)

    local sbox, seb = Field(side, 170, "Find a chat, or type a name")
    sbox:SetPoint("TOPLEFT", 10, -8)
    seb:SetScript("OnTextChanged", function(self, user)
        self.hint:SetShown((self:GetText() or "") == "")
        if not user then return end
        search = self:GetText() or ""
        RefreshList()
    end)
    seb:SetScript("OnEnterPressed", function(self)
        local typed = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        self:SetText(""); self:ClearFocus(); search = ""
        if typed ~= "" then
            local list = Store.List(DB(), "all", typed, "all")
            if #list == 1 then UI.Open(list[1].name) else UI.Open(typed) end
        else RefreshList() end
    end)
    f.search = seb

    f.filters = {}
    local fx = 10
    for _, spec in ipairs({ { "all", "All", 40 }, { "unread", "Unread", 60 }, { "drafts", "Drafts", 56 } }) do
        local chip = Chip(side, spec[2], spec[3], false, function() filter = spec[1]; for k, c in pairs(f.filters) do c.light(k == filter) end; RefreshList() end)
        chip:SetPoint("TOPLEFT", fx, -42)
        f.filters[spec[1]] = chip
        fx = fx + spec[3] + 6
    end
    f.filters.all.light(true)
    local newGroup = Chip(side, "Group", 56, false, function() UI.ShowPanel("newgroup") end)
    newGroup:SetPoint("TOPLEFT", 124, -70)
    f.folderChip = Chip(side, "Folder: All", 108, false, function()
        local order = { "all" }
        for _, name in ipairs(Store.FOLDERS) do order[#order + 1] = name end
        local at = 1
        for i, name in ipairs(order) do if name == folder then at = i end end
        folder = order[at % #order + 1]
        f.folderChip.setText("Folder: " .. (folder == "all" and "All" or folder)); f.folderChip.light(folder ~= "all")
        RefreshList()
    end)
    f.folderChip:SetPoint("TOPLEFT", 10, -70)

    local lscroll = CreateFrame("ScrollFrame", nil, side, "UIPanelScrollFrameTemplate")
    lscroll:SetPoint("TOPLEFT", 6, -102); lscroll:SetPoint("BOTTOMRIGHT", -24, 8)
    f.listHolder = CreateFrame("Frame", nil, lscroll)
    f.listHolder:SetSize(158, 100)
    lscroll:SetScrollChild(f.listHolder)
    f.listEmpty = Fnt(side:CreateFontString(nil, "OVERLAY"), 11, C.muted)
    f.listEmpty:SetPoint("TOP", side, "TOP", 0, -130); f.listEmpty:SetWidth(160); f.listEmpty:SetJustifyH("CENTER")

    -- the conversation
    local pane = CreateFrame("Frame", nil, f)
    pane:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0); pane:SetPoint("BOTTOMRIGHT", -1, 1)
    f.headName = Fnt(pane:CreateFontString(nil, "OVERLAY"), 15, C.text, "OUTLINE")
    f.headAv = MakeAvatar(pane, 32); f.headAv:SetPoint("TOPLEFT", 12, -8)
    f.headName:SetPoint("TOPLEFT", 52, -9)
    f.headSub = Fnt(pane:CreateFontString(nil, "OVERLAY"), 11, C.muted)
    f.headSub:SetPoint("TOPLEFT", 52, -29)
    f.headName:SetWidth(118); f.headName:SetJustifyH("LEFT")
    if f.headName.SetWordWrap then f.headName:SetWordWrap(false) end
    f.pin = Chip(pane, "Pin", 48, false, function()
        local c = selected and Chat(selected); if not c then return end
        c.pinned = not c.pinned; RenderHeader(c); RefreshList()
    end)
    f.pin:SetPoint("TOPRIGHT", -10, -9)
    f.mute = Chip(pane, "Mute", 52, false, function()
        local c = selected and Chat(selected); if not c then return end
        c.muted = not c.muted; RenderHeader(c); RefreshList(); UpdateButton()
    end)
    f.mute:SetPoint("RIGHT", f.pin, "LEFT", -6, 0)
    f.find = Chip(pane, "Find", 44, false, function()
        local on = not f.findBox:IsShown()
        f.findBox:SetShown(on); f.find.light(on)
        f.scroll:ClearAllPoints()
        f.scroll:SetPoint("TOPLEFT", 8, on and -86 or -56); f.scroll:SetPoint("BOTTOMRIGHT", -26, 112)
        if on then f.findEdit:SetFocus() else findQ = ""; f.findEdit:SetText(""); RenderMessages() end
    end)
    f.find:SetPoint("RIGHT", f.mute, "LEFT", -6, 0)
    f.more = Chip(pane, "More", 46, false, function(self) UI.MoreMenu(self) end)
    f.more:SetPoint("RIGHT", f.find, "LEFT", -6, 0)
    f.invite = Chip(pane, "Invite", 50, true, function()
        local c = selected and Chat(selected)
        if c then addon.InviteChat(c) end
    end)
    f.invite:SetPoint("RIGHT", f.more, "LEFT", -6, 0)
    local hline = pane:CreateTexture(nil, "BORDER")
    hline:SetPoint("TOPLEFT", 0, -50); hline:SetPoint("TOPRIGHT", 0, -50); hline:SetHeight(1); Tint(hline, C.edge, 1)

    local fbox, fedit = Field(pane, 300, "Search this chat")
    fbox:SetPoint("TOPLEFT", 10, -54)
    fbox:Hide()
    fedit:SetScript("OnTextChanged", function(self, user)
        self.hint:SetShown((self:GetText() or "") == "")
        if user then findQ = self:GetText() or ""; RenderMessages() end
    end)
    f.findBox, f.findEdit = fbox, fedit

    f.scroll = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    f.scroll:SetPoint("TOPLEFT", 8, -56); f.scroll:SetPoint("BOTTOMRIGHT", -26, 112)
    f.msgHolder = CreateFrame("Frame", nil, f.scroll)
    f.msgHolder:SetSize(410, 100)
    f.scroll:SetScrollChild(f.msgHolder)
    f.empty = Fnt(pane:CreateFontString(nil, "OVERLAY"), 13, C.muted)
    f.empty:SetPoint("CENTER", pane, "CENTER", 0, 20); f.empty:SetWidth(300); f.empty:SetJustifyH("CENTER")
    f.empty:SetText("Pick a chat on the left, or type a name in the search box and press Enter.")
    f.divider = CreateFrame("Frame", nil, f.msgHolder)
    f.divider:SetHeight(14)
    local dl, dr = f.divider:CreateTexture(nil, "BACKGROUND"), f.divider:CreateTexture(nil, "BACKGROUND")
    local dt = Fnt(f.divider:CreateFontString(nil, "OVERLAY"), 10, C.teal)
    dt:SetPoint("CENTER"); dt:SetText("New")
    dl:SetPoint("LEFT"); dl:SetPoint("RIGHT", dt, "LEFT", -8, 0); dl:SetHeight(1); Tint(dl, C.teal, 0.5)
    dr:SetPoint("RIGHT"); dr:SetPoint("LEFT", dt, "RIGHT", 8, 0); dr:SetHeight(1); Tint(dr, C.teal, 0.5)
    f.divider:Hide()
    local tb = CreateFrame("Button", nil, f.msgHolder)
    tb.bg = RoundBg(tb, 13); tb.bg:SetTail("l")
    tb.text = Fnt(tb:CreateFontString(nil, "OVERLAY"), 13, C.text); tb.text:SetPoint("TOPLEFT", 8, -6)
    tb.quote = Fnt(tb:CreateFontString(nil, "OVERLAY"), 10, C.muted)
    tb.time = Fnt(tb:CreateFontString(nil, "OVERLAY"), 9, C.muted); tb.time:SetPoint("BOTTOMRIGHT", -8, 4)
    tb.r1 = tb:CreateTexture(nil, "OVERLAY"); tb.r2 = tb:CreateTexture(nil, "OVERLAY")
    tb.card = CreateFrame("Button", nil, tb); tb.card.icon = tb.card:CreateTexture(nil, "ARTWORK"); tb.card.name = tb.card:CreateFontString(nil, "OVERLAY"); tb.card.bg = tb.card:CreateTexture(nil, "BACKGROUND")
    tb:SetScript("OnUpdate", function(self)
        local step = math.floor((GetTime and GetTime() or 0) * 3) % 3
        if self.dotStep == step then return end
        self.dotStep = step
        local function Dot(i) return (i == step) and "|cffffffff\226\128\162|r" or "|cff6f7a90\226\128\162|r" end
        self.text:SetText(Dot(0) .. "  " .. Dot(1) .. "  " .. Dot(2))
    end)
    tb:Hide()
    f.typingBubble = tb

    -- quick replies, the reply box and Send
    local qx = 12
    for _, spec in ipairs({ { "/omw", 46 }, { "/price", 54 }, { "/thanks", 62 }, { "/loc", 42 } }) do
        local chip = Chip(pane, spec[1], spec[2], false, function()
            local c = selected and Chat(selected); if not c then return end
            local text, missing = Store.Expand(spec[1], Context(c))
            if not text then addon.Print("Can't fill in {" .. missing .. "} right now."); return end
            f.edit:SetText(text); f.edit.hint:Hide()
            UpdateCounter(); Draft(); f.edit:SetFocus()
        end)
        chip:SetPoint("BOTTOMLEFT", qx, 50)
        qx = qx + spec[2] + 6
    end
    f.smart = {}
    for i = 1, 3 do
        local chip = Chip(pane, "", 100, false, function(self)
            if type(self.reply) ~= "string" then return end
            f.edit:SetText(self.reply); f.edit.hint:Hide()
            UpdateCounter(); Draft(); f.edit:SetFocus()
        end)
        chip:Hide()
        f.smart[i] = chip
    end
    f.replyChip = Chip(pane, "", 150, false, function()
        if editing then editing = nil; f.edit:SetText(""); f.edit.hint:Show() end
        replyTo = nil; UpdateReplyChip()
    end)
    f.replyChip:SetPoint("BOTTOMLEFT", qx + 4, 50)
    f.replyChip.light(true)
    f.replyChip:Hide()
    f.counter = Fnt(pane:CreateFontString(nil, "OVERLAY"), 10, C.muted)
    f.counter:SetPoint("BOTTOMRIGHT", -12, 56); f.counter:SetText("0 / " .. Store.LIMIT)

    local rbox, edit = Field(pane, 330, "Pick a chat first")
    rbox:SetPoint("BOTTOMLEFT", 10, 14)
    edit:SetMaxBytes(Store.LIMIT)
    f.edit = edit
    edit:SetScript("OnTextChanged", function(self, user)
        self.hint:SetShown((self:GetText() or "") == "")
        UpdateCounter()
        if user then Draft() end
    end)
    edit:SetScript("OnEnterPressed", function() SendNow() end)
    edit:SetScript("OnTabPressed", function(self)
        local c = selected and Chat(selected)
        if c and Store.IsShortcut(self:GetText()) then
            local text = Store.Expand(self:GetText(), Context(c))
            if text then self:SetText(text); self:SetCursorPosition(#text); Draft() end
        end
    end)
    local face = Chip(pane, ":)", 32, false, function()
        if f.picker:IsShown() then f.picker:Hide(); f.catcher:Hide() else f.catcher:Show(); f.picker:Show() end
    end)
    face:SetPoint("BOTTOMRIGHT", -70, 15); face:SetHeight(26)
    local send = Chip(pane, "Send", 54, true, function(self, btn)
        if btn == "RightButton" then UI.EffectMenu(self) else SendNow() end   -- right-click Send: send with an effect
    end)
    if send.RegisterForClicks then send:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    send:SetPoint("BOTTOMRIGHT", -10, 15)
    send:SetHeight(26)

    f.panel = UI.BuildPanel(f, pane)

    -- popups: they sit above everything, with a clear sheet behind that closes them on a click elsewhere
    f.catcher = CreateFrame("Button", nil, f)
    f.catcher:SetAllPoints()
    f.catcher:SetFrameLevel(f:GetFrameLevel() + 25)
    f.catcher:SetScript("OnClick", CloseMenus)
    f.catcher:Hide()

    f.menu = CreateFrame("Frame", nil, f)
    f.menu:SetFrameLevel(f:GetFrameLevel() + 30)
    Shell(f.menu, C.pop, 0.99, C.gold)
    f.menu.chips = {}
    f.menu:Hide()

    -- a click on a bubble: react with a sticker, or reply to it
    f.bmenu = CreateFrame("Frame", nil, f)
    f.bmenu:SetSize(5 * 30 + 6 + 54 + 12, 124)
    f.bmenu.reacts = {}
    f.bmenu:SetFrameLevel(f:GetFrameLevel() + 30)
    Shell(f.bmenu, C.pop, 0.99, C.gold)
    for i, code in ipairs(Store.REACTIONS) do
        local rb = CreateFrame("Button", nil, f.bmenu)
        rb:SetSize(26, 26); rb:SetPoint("TOPLEFT", 6 + (i - 1) * 30, -4)
        f.bmenu.reacts[i] = rb
        rb:SetFrameLevel(f.bmenu:GetFrameLevel() + 2)
        rb.hl = rb:CreateTexture(nil, "BACKGROUND"); rb.hl:SetAllPoints(); Tint(rb.hl, { 1, 1, 1 }, 0)
        local art = rb:CreateTexture(nil, "ARTWORK"); art:SetAllPoints(); art:SetTexture(ART .. "stickers\\" .. code)
        rb:SetScript("OnEnter", function() Tint(rb.hl, { 1, 1, 1 }, 0.2) end)
        rb:SetScript("OnLeave", function() Tint(rb.hl, { 1, 1, 1 }, 0) end)
        rb:SetScript("OnClick", function()
            local c = selected and Chat(selected)
            local m = f.bmenu.target
            CloseMenus()
            if c and type(m) == "table" and type(m.h) == "string" then addon.React(c, m, code); RenderMessages() end
        end)
    end
    local reply = Chip(f.bmenu, "Reply", 54, false, function()
        local m = f.bmenu.target
        CloseMenus()
        if type(m) == "table" and type(m.h) == "string" then replyTo = m; UpdateReplyChip(); f.edit:SetFocus() end
    end)
    reply:SetPoint("TOPRIGHT", -6, -5)
    f.bmenu.reply = reply
    f.bmenu.pin = Chip(f.bmenu, "Pin", 62, false, function()
        local c, m = selected and Chat(selected), f.bmenu.target
        CloseMenus()
        if c and type(m) == "table" then Store.TogglePin(m); RenderMessages() end
    end)
    f.bmenu.pin:SetPoint("BOTTOMLEFT", 6, 5)
    f.bmenu.unsend = Chip(f.bmenu, "Unsend", 66, false, function()
        local c, m = selected and Chat(selected), f.bmenu.target
        CloseMenus()
        if c and type(m) == "table" and addon.Unsend(c, m) then RenderMessages(); RefreshList() end
    end)
    f.bmenu.unsend:SetPoint("BOTTOMLEFT", 74, 5)
    f.bmenu.go = Chip(f.bmenu, "Go there", 70, false, function()
        local m = f.bmenu.target
        CloseMenus()
        if type(m) == "table" and m.loc then addon.GoTo(m.loc) end
    end)
    f.bmenu.go:SetPoint("BOTTOMRIGHT", -6, 5)
    f.bmenu.remind10 = Chip(f.bmenu, "Remind 10 min", 100, false, function()
        local c, m = selected and Chat(selected), f.bmenu.target
        CloseMenus()
        if c and type(m) == "table" then addon.Remind(c, m, 10) end
    end)
    f.bmenu.remind10:SetPoint("BOTTOMLEFT", 6, 33)
    f.bmenu.remind60 = Chip(f.bmenu, "Remind 1 hour", 100, false, function()
        local c, m = selected and Chat(selected), f.bmenu.target
        CloseMenus()
        if c and type(m) == "table" then addon.Remind(c, m, 60) end
    end)
    f.bmenu.remind60:SetPoint("BOTTOMLEFT", 112, 33)
    f.bmenu.edit = Chip(f.bmenu, "Edit", 56, false, function()
        local c, m = selected and Chat(selected), f.bmenu.target
        CloseMenus()
        if c and type(m) == "table" and Store.CanEdit(m, addon.Now()) then
            editing = m; replyTo = nil
            f.edit:SetText(m.text); f.edit.hint:Hide(); f.edit:SetFocus()
            UpdateReplyChip(); UpdateCounter()
        end
    end)
    f.bmenu.edit:SetPoint("BOTTOMLEFT", 6, 61)
    f.bmenu.forward = Chip(f.bmenu, "Forward", 70, false, function()
        local c, m, anchor = selected and Chat(selected), f.bmenu.target, f.bmenu.bubble
        CloseMenus()
        if not (c and type(m) == "table" and m.text and anchor) then return end
        local entries = {}
        for _, other in ipairs(Store.List(DB(), "all", "", "all")) do
            if other.key ~= c.key and #entries < 8 then
                entries[#entries + 1] = { label = Store.Display(other), fn = function()
                    addon.SendChat(other, m.text)
                    addon.Print("Forwarded to " .. Store.Display(other) .. ".")
                end }
            end
        end
        if #entries == 0 then addon.Print("No other chats to forward to yet."); return end
        ShowMenu(anchor, entries)
    end)
    f.bmenu.forward:SetPoint("BOTTOMLEFT", 66, 61)
    f.bmenu.copy = Chip(f.bmenu, "Copy text", 76, false, function()
        local m = f.bmenu.target
        CloseMenus()
        if type(m) == "table" and m.text and not m.unsent then UI.CopyText(m.text) end
    end)
    f.bmenu.copy:SetPoint("BOTTOMLEFT", 142, 61)
    f.bmenu:Hide()

    -- stickers, faces and raid icons for the message
    f.picker = CreateFrame("Frame", nil, f)
    f.picker:SetSize(300, 156)
    f.picker:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -10, 48)
    f.picker:SetFrameLevel(f:GetFrameLevel() + 30)
    Shell(f.picker, C.pop, 0.99, C.gold)
    local function Insert(text)
        f.edit:Insert(text)
        Draft(); UpdateCounter(); f.edit:SetFocus()
        CloseMenus()
    end
    for i, code in ipairs(Store.STICKERS) do
        local sb = CreateFrame("Button", nil, f.picker)
        sb:SetSize(34, 34); sb:SetPoint("TOPLEFT", 10 + (i - 1) * 40, -10)
        sb:SetFrameLevel(f.picker:GetFrameLevel() + 2)
        sb.hl = sb:CreateTexture(nil, "BACKGROUND"); sb.hl:SetAllPoints(); Tint(sb.hl, { 1, 1, 1 }, 0)
        local art = sb:CreateTexture(nil, "ARTWORK"); art:SetAllPoints(); art:SetTexture(ART .. "stickers\\" .. code)
        sb:SetScript("OnEnter", function() Tint(sb.hl, { 1, 1, 1 }, 0.2) end)
        sb:SetScript("OnLeave", function() Tint(sb.hl, { 1, 1, 1 }, 0) end)
        sb:SetScript("OnClick", function() Insert(":" .. code .. ":") end)
    end
    local function Grid(list, w, top, per)
        for i, text in ipairs(list) do
            local chip = Chip(f.picker, text, w, false, function() Insert(text .. " ") end)
            chip:SetFrameLevel(f.picker:GetFrameLevel() + 2)
            chip:SetPoint("TOPLEFT", 10 + ((i - 1) % per) * (w + 4), -(top + math.floor((i - 1) / per) * 28))
        end
    end
    Grid(EMOTICONS, 44, 54, 6)
    Grid(RAID, 64, 114, 4)
    f.picker:Hide()

    f:SetScript("OnHide", function()
        CloseMenus()
        local c = selected and Chat(selected)
        if c then addon.TypingOut(c.name, false) end
        for _, k in ipairs(Store.PruneEmpty(DB(), nil)) do if selected == k then selected = nil end end
    end)
    f:SetScript("OnShow", function() RefreshList() end)
    if UISpecialFrames then table.insert(UISpecialFrames, ADDON .. "_Window") end
    f:Hide()
    return f
end

--------------------------------------------------------------------------------
-- More: location, send later, shared items, contact card, groups
--------------------------------------------------------------------------------
function UI.MoreMenu(anchor)
    local c = selected and Chat(selected)
    if not (c and win) then return end
    local entries = {}
    local function Later(minutes)
        return function()
            local text = win.edit:GetText() or ""
            if text == "" then addon.Print("Type the message first, then pick a time."); return end
            local words = Store.Expand(text, Context(c))
            if not words then addon.Print("Can't fill in that message right now."); return end
            addon.Schedule(c, words, minutes)
            win.edit:SetText(""); win.edit.hint:Show()
            Store.SetDraft(DB(), c.name, "")
            UpdateCounter(); RefreshList()
        end
    end
    if not c.group then
        entries[#entries + 1] = { label = "Share my location", fn = function() addon.ShareLocation(c) end }
        if addon.LiveActive(c) then
            entries[#entries + 1] = { label = "|cffff6b6bStop live location|r", fn = function() addon.LiveStop(c) end }
        else
            entries[#entries + 1] = { label = "Share live location", fn = function()
                local list = {}
                for _, o in ipairs({ { "for 15 minutes", 15 }, { "for 1 hour", 60 }, { "for 8 hours", 480 } }) do
                    list[#list + 1] = { label = o[1], fn = function() addon.LiveStart(c, o[2]) end }
                end
                ShowMenu(anchor, list, true)
            end }
        end
        entries[#entries + 1] = { label = "Send with effect", fn = function() UI.EffectMenu(anchor, true) end }
    end
    entries[#entries + 1] = { label = "My photo", fn = function()
        local cur = addon.Opt("photo") or "class"
        local list = {
            { label = Chosen("Class icon", cur == "class"), fn = function() addon.SetMyPhoto("class"); UI.Changed(nil, false) end },
            { label = Chosen("Just my initial", cur == "none"), fn = function() addon.SetMyPhoto("none"); UI.Changed(nil, false) end },
        }
        for _, code in ipairs(Store.STICKERS) do
            list[#list + 1] = { label = Chosen("Sticker: " .. code, cur == code), fn = function() addon.SetMyPhoto(code); UI.Changed(nil, false) end }
        end
        ShowMenu(anchor, list, true)
    end }
    entries[#entries + 1] = { label = "Send in 10 minutes", fn = Later(10) }
    entries[#entries + 1] = { label = "Send in 1 hour", fn = Later(60) }
    entries[#entries + 1] = { label = "Send in 8 hours", fn = Later(480) }
    local n = Store.Later.Count(DB(), c.name)
    if n > 0 then
        entries[#entries + 1] = { label = "Cancel scheduled (" .. n .. ")", fn = function()
            addon.Print("Cancelled " .. Store.Later.Cancel(DB(), c.name) .. " scheduled message(s).")
        end }
    end
    entries[#entries + 1] = { label = "Shared items", fn = function() UI.ShowPanel("shared") end }
    entries[#entries + 1] = { label = c.group and "Group info" or "Contact card", fn = function() UI.ShowPanel("card") end }
    if c.group then
        entries[#entries + 1] = { label = "Rename group", fn = function()
            win.edit:SetText("/rename "); win.edit.hint:Hide(); win.edit:SetFocus(); addon.Print("Type the new name after /rename and press Enter.")
        end }
        entries[#entries + 1] = { label = "Add person", fn = function()
            win.edit:SetText("/add "); win.edit.hint:Hide(); win.edit:SetFocus(); addon.Print("Type their name after /add and press Enter. They need Heyo.")
        end }
        entries[#entries + 1] = { label = "Leave group", confirm = true, fn = function()
            addon.LeaveGroup(c)
            if selected == c.key then selected = nil end
            UI.Changed(nil, false)
            UI.Select(nil)
        end }
    end
    ShowMenu(anchor, entries, true)
end

-- the effects list: right-click Send, or More > Send with effect. Pick one and the message in the box goes with it
function UI.EffectMenu(anchor, fromMore)
    local c = selected and Chat(selected)
    if not (c and win) then return end
    if c.group then addon.Print("Message effects work in whisper chats."); return end
    if (win.edit:GetText() or "") == "" then addon.Print("Type your message first, then pick an effect."); return end
    local list = {}
    for _, k in ipairs(Store.EFFECTS) do
        list[#list + 1] = { label = Store.EFFECT_NAMES[k], fn = function() SendNow(k) end }
    end
    ShowMenu(anchor, list, true, not fromMore)
end

-- a sheet over the messages
local PANEL_ROWS = 10
function UI.BuildPanel(f, pane)
    local p = CreateFrame("Frame", nil, pane)
    p:SetPoint("TOPLEFT", 8, -56); p:SetPoint("BOTTOMRIGHT", -8, 50)
    p:SetFrameLevel(f:GetFrameLevel() + 12)
    p.bg = p:CreateTexture(nil, "BACKGROUND"); p.bg:SetAllPoints(); Tint(p.bg, C.panel, 1)
    p:EnableMouse(true)
    p.title = Fnt(p:CreateFontString(nil, "OVERLAY"), 14, C.gold, "OUTLINE"); p.title:SetPoint("TOPLEFT", 6, -6)
    p.close = Chip(p, "Close", 54, false, function() p:Hide() end)
    p.close:SetPoint("TOPRIGHT", -2, -2)
    p.rows = {}
    for i = 1, PANEL_ROWS do
        local r = CreateFrame("Button", nil, p)
        r:SetSize(390, 25); r:SetPoint("TOPLEFT", 4, -32 - (i - 1) * 26)
        r:SetFrameLevel(p:GetFrameLevel() + 2)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); Tint(r.bg, { 1, 1, 1 }, 0.04)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 4, 0)
        r.text = Fnt(r:CreateFontString(nil, "OVERLAY"), 12, C.text)
        r.text:SetPoint("LEFT", 30, 0); r.text:SetWidth(350); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
        r:SetScript("OnEnter", function(self)
            if self.link and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetHyperlink, GameTooltip, self.link); GameTooltip:Show() end
        end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        r:SetScript("OnClick", function(self) if self.loc then addon.GoTo(self.loc) end end)
        r:Hide()
        p.rows[i] = r
    end
    p.f1box, p.f1 = Field(p, 300, "")
    p.f2box, p.f2 = Field(p, 300, "")
    p.act = Chip(p, "Save", 64, true, function() UI.PanelAction() end)
    p.f1:SetScript("OnEnterPressed", function() UI.PanelAction() end)
    p.f2:SetScript("OnEnterPressed", function() UI.PanelAction() end)
    p:Hide()
    return p
end

function UI.PanelAction()
    local p = win and win.panel
    if not p then return end
    if p.kind == "card" then
        local c = selected and Chat(selected)
        if not c then return end
        local nick = (p.f1:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 20)
        c.nick = nick ~= "" and nick or nil
        p.f1:ClearFocus()
        RenderMessages(); RefreshList()
        UI.ShowPanel("card")
    elseif p.kind == "newgroup" then
        local list = {}
        for who in (p.f2:GetText() or ""):gmatch("[^%s,]+") do list[#list + 1] = who end
        local c = addon.NewGroup(p.f1:GetText() or "", list)
        if c then
            p.f1:SetText(""); p.f2:SetText(""); p:Hide()
            UI.Select(c.key)
        end
    end
end

function UI.ShowPanel(kind)
    if not win then return end
    local p = win.panel
    local c = selected and Chat(selected)
    if kind ~= "newgroup" and not c then return end
    CloseMenus()
    p.kind = kind
    for _, r in ipairs(p.rows) do r:Hide(); r.link = nil; r.loc = nil end
    p.f1box:Hide(); p.f2box:Hide(); p.act:Hide()
    local function Line(i, text, icon)
        local r = p.rows[i]
        if not r then return nil end
        r.icon:SetTexture(icon); r.text:SetText(text); r:Show()
        return r
    end
    if kind == "shared" then
        p.title:SetText("Shared in " .. Store.Display(c))
        local list = Store.Shared(c)
        if #list == 0 then Line(1, "Nothing yet. Item links, places and stickers show up here.", nil) end
        for i = 1, math.min(#list, PANEL_ROWS) do
            local s = list[i]
            local r
            if s.kind == "item" then
                r = Line(i, s.name .. (s.out and "   (you)" or ""), ItemIcon(tonumber(s.link:match("item:(%d+)")) or 0)); r.link = s.link
            elseif s.kind == "place" then
                r = Line(i, s.name .. "   - click to set a waypoint", "Interface\\Icons\\INV_Misc_Map_01"); r.loc = s.loc
            else
                Line(i, s.name .. (s.out and "   (you)" or ""), ART .. "stickers\\" .. s.code)
            end
        end
    elseif kind == "card" then
        p.title:SetText(c.group and ("Group: " .. Store.Display(c)) or Store.Display(c))
        local n = 0
        local function Add(text) n = n + 1; Line(n, text, nil) end
        if c.group then
            Add("Members: " .. #c.group.members)
            for _, who in ipairs(c.group.members) do Add("  " .. who) end
        else
            Add("Name: " .. (Store.Short(c.name):gsub("#%d+$", "")))
            if c.class then Add("Class: " .. c.class:sub(1, 1) .. c.class:sub(2):lower()) end
            if c.first and c.first > 0 and date then Add("First message: " .. date("%b %d, %Y", c.first)) end
            Add("Messages: " .. (c.total or #c.msgs))
            if c.last and c.last > 0 then Add("Last message: " .. Store.Ago(addon.Now(), c.last) .. " ago") end
            Add("Folder: " .. (c.folder or "Other") .. (c.pinned and ", pinned" or "") .. (c.muted and ", muted" or ""))
            local on = Online(c.name)
            if on ~= nil then Add("Friends list: " .. (on and "online" or "offline")) end
            if addon.IsGuildmate(c.name) then Add("In your guild") end
            p.f1box:ClearAllPoints(); p.f1box:SetPoint("BOTTOMLEFT", 6, 6)
            p.f1box:Show(); p.f1:SetText(c.nick or ""); p.f1.hint:SetText("Nickname (only you see it)"); p.f1.hint:SetShown((c.nick or "") == "")
            p.act:ClearAllPoints(); p.act:SetPoint("LEFT", p.f1box, "RIGHT", 6, 0); p.act.setText("Save"); p.act:Show()
        end
    elseif kind == "newgroup" then
        p.title:SetText("New group")
        Line(1, "Everyone needs Heyo. Members get an invite and can say yes.", nil)
        p.f1box:ClearAllPoints(); p.f1box:SetPoint("TOPLEFT", 6, -66)
        p.f2box:ClearAllPoints(); p.f2box:SetPoint("TOPLEFT", 6, -100)
        p.f1box:Show(); p.f2box:Show()
        p.f1:SetText(""); p.f1.hint:SetText("Group name"); p.f1.hint:Show()
        p.f2:SetText(""); p.f2.hint:SetText("Members, e.g. Alice Bob Cara"); p.f2.hint:Show()
        p.act:ClearAllPoints(); p.act:SetPoint("TOPLEFT", 6, -134); p.act.setText("Create"); p.act:Show()
    end
    p:Show()
end

--------------------------------------------------------------------------------
-- Quick switch: a small box to jump to a chat by typing a few letters
--------------------------------------------------------------------------------
local pal
local function PaletteFill()
    local text = (pal.edit:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local list = Store.List(DB(), "all", text, "all")
    local n = 0
    for _, chip in ipairs(pal.rows) do chip:Hide(); chip.target = nil end
    for i = 1, math.min(#list, 6) do
        local c = list[i]
        n = n + 1
        local chip = pal.rows[n]
        chip.target = { key = c.key }
        chip.setText(Store.Display(c) .. ((c.unread or 0) > 0 and ("  (" .. c.unread .. ")") or ""))
        chip:Show()
    end
    if text ~= "" and n < 6 and not Store.Chat(DB(), text) then
        n = n + 1
        local chip = pal.rows[n]
        chip.target = { name = text }
        chip.setText("Start a chat with " .. text)
        chip:Show()
    end
end
local function PalettePick(t)
    if type(t) ~= "table" then return end
    pal:Hide()
    if type(t.key) == "string" then UI.OpenKey(t.key) elseif type(t.name) == "string" then UI.Open(t.name) end
end
function UI.Palette()
    if not pal then
        pal = CreateFrame("Frame", ADDON .. "_Palette", UIParent)
        pal:SetSize(300, 54 + 6 * 28)
        pal:SetPoint("TOP", UIParent, "TOP", 0, -160)
        pal:SetFrameStrata("FULLSCREEN_DIALOG")
        pal:SetClampedToScreen(true)
        Shell(pal, C.panel, 0.98, C.gold)
        local box, edit = Field(pal, 280, "Jump to a chat")
        box:SetPoint("TOPLEFT", 10, -10)
        pal.edit = edit
        pal.rows = {}
        for i = 1, 6 do
            local chip = Chip(pal, "", 280, false, function(self) PalettePick(self.target) end)
            chip:SetPoint("TOPLEFT", 10, -44 - (i - 1) * 28)
            pal.rows[i] = chip
        end
        edit:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == ""); PaletteFill() end)
        edit:SetScript("OnEnterPressed", function() PalettePick(pal.rows[1].target) end)
        edit:SetScript("OnEscapePressed", function() pal:Hide() end)
        pal:Hide()
    end
    if pal:IsShown() then pal:Hide(); return end
    pal:Show()
    pal.edit:SetText("")
    PaletteFill()
    pal.edit:SetFocus()
end

--------------------------------------------------------------------------------
-- Effects: stickers float up the window for gg, <3 and lol
--------------------------------------------------------------------------------
local EFFECT_ART = { hearts = "heart", stars = "gg", laugh = "laugh" }
local function Burst(frame, kind)
    local fx = frame.fx
    if not fx then
        fx = CreateFrame("Frame", nil, frame)
        fx:SetAllPoints()
        fx:SetFrameLevel(frame:GetFrameLevel() + 40)
        fx.p = {}
        for i = 1, 14 do fx.p[i] = fx:CreateTexture(nil, "OVERLAY") end
        fx:SetScript("OnUpdate", function(self, dt)
            self.t = (self.t or 0) + (dt or 0)
            local life = 1.8
            if self.t >= life then self:Hide(); return end
            local k = self.t / life
            for _, tex in ipairs(self.p) do
                tex:ClearAllPoints()
                tex:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", tex.x0 + math.sin(self.t * tex.sway + tex.ph) * 14, tex.y0 + k * tex.rise)
                tex:SetAlpha(k < 0.7 and 1 or (1 - k) / 0.3)
            end
        end)
        frame.fx = fx
    end
    local w, h = frame:GetWidth() or 300, frame:GetHeight() or 300
    for _, tex in ipairs(fx.p) do
        tex:SetTexture(ART .. "stickers\\" .. (EFFECT_ART[kind] or "heart"))
        local s = 18 + math.random(0, 16)
        tex:SetSize(s, s)
        tex.x0, tex.y0 = math.random(10, math.max(11, math.floor(w) - 40)), math.random(0, 40)
        tex.rise = h * (0.6 + math.random() * 0.5)
        tex.sway, tex.ph = 2 + math.random() * 3, math.random() * 6
    end
    fx.t = 0
    fx:Show()
end

--------------------------------------------------------------------------------
-- Message effects the sender picked (Send with effect): slam, loud and gentle play on the bubble, confetti over the window
--------------------------------------------------------------------------------
local fxActive, fxDriver = {}, nil

local function FxScale(b, s)
    Note(b).scale = s
    b:SetScale(s)
    local a = Note(b).anchor
    if a and win then
        b:ClearAllPoints()
        b:SetPoint(a[1], win.msgHolder, a[1], a[2] / s, a[3] / s)   -- the top corner stays where it was
    end
end

function UI.FxStop(b)
    local st = Note(b)
    if st.anim then
        for i = #fxActive, 1, -1 do if fxActive[i] == st.anim then table.remove(fxActive, i) end end
        st.anim = nil
    end
    st.scale = nil
    b:SetAlpha(1)
    if st.flash then st.flash:SetAlpha(0) end
    b:SetScale(1)
    local a = st.anchor
    if a and win then b:ClearAllPoints(); b:SetPoint(a[1], win.msgHolder, a[1], a[2], a[3]) end
end

-- the numbers for each effect at time t: scale, alpha and a flash of colour over the bubble
local FX_LENGTH = { slam = 0.55, loud = 1.2, gentle = 1.4, confetti = 0.6 }
local function FxPose(kind, t)
    if kind == "slam" then
        if t < 0.16 then local k = t / 0.16; return 2.0 - k, math.min(1, t / 0.06), 0 end
        local k = (t - 0.16) / 0.39
        return 1 + 0.07 * math.sin(k * 25) * (1 - k), 1, 0.4 * (1 - k)
    elseif kind == "loud" then
        local k = t / 1.2
        local p = math.abs(math.sin(k * math.pi * 2.5))
        return 1 + 0.28 * p * (1 - k), 1, 0.3 * p * (1 - k)
    elseif kind == "gentle" then
        local k = math.min(1, t / 1.2); k = k * k * (3 - 2 * k)
        return 0.78 + 0.22 * k, 0.2 + 0.8 * k, 0
    end
    local k = math.min(1, t / 0.3)
    return 0.85 + 0.15 * k, 1, 0
end

local FX_FLASH = { slam = { 1, 1, 1 }, loud = { 0.96, 0.78, 0.38 }, gentle = { 1, 1, 1 }, confetti = { 1, 1, 1 } }

local function FxDrive(_, dt)
    for i = #fxActive, 1, -1 do
        local a = fxActive[i]
        local b = a.b
        a.t = a.t + (dt or 0)
        if a.t >= (FX_LENGTH[a.kind] or 1) or b.m ~= a.m or not b:IsShown() then
            table.remove(fxActive, i)
            Note(b).anim = nil
            UI.FxStop(b)
        else
            local s, alpha, flash = FxPose(a.kind, a.t)
            FxScale(b, s)
            b:SetAlpha(alpha)
            if Note(b).flash then Note(b).flash:SetAlpha(flash) end
        end
    end
    if #fxActive == 0 and fxDriver then fxDriver:Hide() end
end

function UI.FxTick(dt) FxDrive(nil, dt) end   -- the tests step the animations by hand

-- coloured paper falling over the window
local CONFETTI = { { 1, 0.4, 0.4 }, { 1, 0.8, 0.3 }, { 0.4, 0.9, 0.5 }, { 0.4, 0.7, 1 }, { 0.8, 0.5, 1 }, { 1, 0.6, 0.8 } }
local function Confetti(frame)
    local cf = Note(frame).confetti
    if not cf then
        cf = CreateFrame("Frame", nil, frame)
        cf:SetAllPoints()
        cf:SetFrameLevel(frame:GetFrameLevel() + 40)
        cf.p = {}
        for i = 1, 40 do cf.p[i] = cf:CreateTexture(nil, "OVERLAY") end
        cf:SetScript("OnUpdate", function(self, dt)
            self.t = (self.t or 0) + (dt or 0)
            local life = 2.2
            if self.t >= life then self:Hide(); return end
            local k = self.t / life
            local h = self:GetHeight() or 300
            for _, tex in ipairs(self.p) do
                tex:ClearAllPoints()
                tex:SetPoint("TOPLEFT", self, "TOPLEFT", tex.x0 + math.sin(self.t * tex.sway + tex.ph) * 16, -(tex.y0 + k * k * h * tex.fall))
                tex:SetAlpha(k < 0.75 and 1 or (1 - k) / 0.25)
            end
        end)
        Note(frame).confetti = cf
    end
    local w = frame:GetWidth() or 300
    for i, tex in ipairs(cf.p) do
        local col = CONFETTI[(i % #CONFETTI) + 1]
        tex:SetColorTexture(col[1], col[2], col[3], 1)
        tex:SetSize(5 + math.random(0, 4), 8 + math.random(0, 5))
        tex.x0, tex.y0 = math.random(8, math.max(9, math.floor(w) - 14)), math.random(0, 60)
        tex.fall = 0.8 + math.random() * 0.6
        tex.sway, tex.ph = 2 + math.random() * 3, math.random() * 6
    end
    cf.t = 0
    cf:Show()
end

function UI.PlayFx(b, m)
    if not (b and m and m.fx and FX_LENGTH[m.fx]) then return end
    local st = Note(b)
    if not st.flash then
        st.flash = b:CreateTexture(nil, "OVERLAY")
        st.flash:SetAllPoints()
    end
    local col = FX_FLASH[m.fx]
    st.flash:SetColorTexture(col[1], col[2], col[3], 1)
    st.flash:SetAlpha(0)
    UI.FxStop(b)
    local a = { b = b, m = m, kind = m.fx, t = 0 }
    st.anim = a
    fxActive[#fxActive + 1] = a
    if not fxDriver then
        fxDriver = CreateFrame("Frame")
        fxDriver:SetScript("OnUpdate", FxDrive)
    end
    fxDriver:Show()
    if m.fx == "confetti" and win then pcall(Confetti, win) end
end

function UI.Effect(text, key)
    if not addon.Opt("effects") then return end
    local kind = Store.Effect(text)
    if not kind then return end
    local target
    if win and win:IsShown() and selected == key then target = win
    elseif UI.pops[key] and UI.pops[key]:IsShown() then target = UI.pops[key] end
    if target then pcall(Burst, target, kind) end
end
--------------------------------------------------------------------------------
-- What's new: a card that opens once after an update (and with /heyo new)
--------------------------------------------------------------------------------
local wn, wnIndex = nil, 1
local function WNRender()
    local data = ns.WhatsNew or {}
    local r = data[wnIndex]
    if not (wn and r) then return end
    wn.sub:SetText(#r.changes .. (#r.changes == 1 and " change" or " changes") .. (wnIndex == 1 and " in this release" or " in this version"))
    wn.ver:SetText("v" .. r.version)
    wn.latest:SetShown(wnIndex == 1)
    wn.date:SetText(r.date or "")
    local lines = {}
    for _, c in ipairs(r.changes) do lines[#lines + 1] = "-  " .. c end
    wn.body:SetText(table.concat(lines, "\n\n"))
    wn.holder:SetHeight(math.max(10, (tonumber(wn.body:GetStringHeight()) or 100) + 8))
    if wn.scroll.SetVerticalScroll then wn.scroll:SetVerticalScroll(0) end
    wn.older:SetAlpha(wnIndex < #data and 1 or 0.4)
    wn.newer:SetAlpha(wnIndex > 1 and 1 or 0.4)
end

function UI.WhatsNew(index)
    local data = ns.WhatsNew or {}
    if #data == 0 then return end
    -- one What's new window for all of the addons: Heyo's words are in its list
    local family = _G.LazyFamilyNews
    if family and family.Open and family.list and family.list.Heyo and family.Open("Heyo", index) then return end
    if not wn then
        wn = CreateFrame("Frame", ADDON .. "_WhatsNew", UIParent)
        wn:SetSize(480, 340)
        wn:SetPoint("CENTER", 0, 40)
        wn:SetFrameStrata("FULLSCREEN_DIALOG")
        wn:SetClampedToScreen(true)
        wn:SetMovable(true); wn:EnableMouse(true); wn:RegisterForDrag("LeftButton")
        wn:SetScript("OnDragStart", wn.StartMoving); wn:SetScript("OnDragStop", wn.StopMovingOrSizing)
        Shell(wn, C.pop, 0.99, C.edge)
        local icon = wn:CreateTexture(nil, "OVERLAY")
        icon:SetSize(46, 46); icon:SetPoint("TOPLEFT", 20, -16); icon:SetTexture(ART .. "icon")
        local title = Fnt(wn:CreateFontString(nil, "OVERLAY"), 20, C.text)
        title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 14, -2); title:SetText("What's new in Heyo")
        wn.sub = Fnt(wn:CreateFontString(nil, "OVERLAY"), 13, C.teal)
        wn.sub:SetPoint("TOPLEFT", icon, "BOTTOMRIGHT", 14, 12)
        local close = Chip(wn, "x", 26, false, function() wn:Hide() end)
        close:SetPoint("TOPRIGHT", -12, -12)
        local line = wn:CreateTexture(nil, "BORDER")
        line:SetPoint("TOPLEFT", 18, -76); line:SetPoint("TOPRIGHT", -18, -76); line:SetHeight(1); Tint(line, C.edge, 1)
        wn.ver = Fnt(wn:CreateFontString(nil, "OVERLAY"), 17, C.text)
        wn.ver:SetPoint("TOPLEFT", 22, -90)
        wn.latest = CreateFrame("Frame", nil, wn)
        wn.latest:SetSize(54, 20); wn.latest:SetPoint("LEFT", wn.ver, "RIGHT", 12, 0)
        wn.latest.bg = wn.latest:CreateTexture(nil, "BACKGROUND"); wn.latest.bg:SetAllPoints(); Tint(wn.latest.bg, C.teal, 0.22)
        local lt = Fnt(wn.latest:CreateFontString(nil, "OVERLAY"), 11, C.teal); lt:SetPoint("CENTER"); lt:SetText("Latest")
        wn.date = Fnt(wn:CreateFontString(nil, "OVERLAY"), 12, C.muted)
        wn.date:SetPoint("TOPRIGHT", -24, -94)
        wn.scroll = CreateFrame("ScrollFrame", nil, wn, "UIPanelScrollFrameTemplate")
        wn.scroll:SetPoint("TOPLEFT", 18, -122); wn.scroll:SetPoint("BOTTOMRIGHT", -36, 66)
        wn.holder = CreateFrame("Frame", nil, wn.scroll)
        wn.holder:SetSize(416, 100)
        wn.scroll:SetScrollChild(wn.holder)
        wn.body = Fnt(wn.holder:CreateFontString(nil, "OVERLAY"), 13, C.text)
        wn.body:SetPoint("TOPLEFT", 4, -2); wn.body:SetWidth(408); wn.body:SetJustifyH("LEFT")
        local line2 = wn:CreateTexture(nil, "BORDER")
        line2:SetPoint("BOTTOMLEFT", 18, 58); line2:SetPoint("BOTTOMRIGHT", -18, 58); line2:SetHeight(1); Tint(line2, C.edge, 1)
        wn.older = Chip(wn, "< Older", 90, false, function()
            if wnIndex < #(ns.WhatsNew or {}) then wnIndex = wnIndex + 1; WNRender() end
        end)
        wn.older:SetPoint("BOTTOMLEFT", 18, 18); wn.older:SetHeight(28)
        wn.newer = Chip(wn, "Newer >", 90, false, function()
            if wnIndex > 1 then wnIndex = wnIndex - 1; WNRender() end
        end)
        wn.newer:SetPoint("LEFT", wn.older, "RIGHT", 8, 0); wn.newer:SetHeight(28)
        local done = Chip(wn, "Done", 100, true, function() wn:Hide() end)
        done:SetPoint("BOTTOMRIGHT", -18, 18); done:SetHeight(28)
        if UISpecialFrames then table.insert(UISpecialFrames, ADDON .. "_WhatsNew") end
    end
    wnIndex = math.min(math.max(tonumber(index) or 1, 1), #data)
    WNRender()
    wn:Show()
end
--------------------------------------------------------------------------------
-- Pop-out windows: one small window for one chat (up to three), plain text, with its own reply box
--------------------------------------------------------------------------------
local pops, popOrder = {}, {}
UI.pops = pops
local MAX_POPS = 3

local function Hex(c) return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end

local function PopRender(p)
    local c = Chat(p.key)
    if not c then p:Hide(); return end
    local nc = NameColour(c)
    p.name:SetText(Store.Display(c)); p.name:SetTextColor(nc[1], nc[2], nc[3])
    if IsTyping(c.key) then p.sub:SetText("typing..."); p.sub:SetTextColor(C.teal[1], C.teal[2], C.teal[3])
    elseif c.away then p.sub:SetText("Away: " .. Store.Snippet(c.away)); p.sub:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    else p.sub:SetText(""); end
    p.log:Clear()
    local who = Hex(nc) .. Store.Display(c) .. "|r"
    for i = math.max(1, #c.msgs - 39), #c.msgs do
        local m = c.msgs[i]
        p.log:AddMessage("|cff6b7490" .. Store.Clock(m.t) .. "|r " .. (m.out and "|cfff5c761You|r" or ((m.from and (Hex(C.teal) .. m.from .. "|r")) or who)) .. ": " .. Store.Stickerize(m.text, 16))
    end
    local last = c.msgs[#c.msgs]
    if last and last.out and last.status == "failed" then p.log:AddMessage("|cffff7a6aNot delivered - they are offline|r") end
end

local function PopSend(p)
    local c = Chat(p.key)
    if not c then return end
    local raw = p.edit:GetText() or ""
    if raw == "" then return end
    local text, missing = Store.Expand(raw, Context(c))
    if not text then addon.Print("Can't fill in {" .. missing .. "} right now."); return end
    if #text > Store.LIMIT then addon.Print("That's over " .. Store.LIMIT .. " characters. Shorten it and send again."); return end
    p.edit:SetText(""); p.edit.hint:Show()
    Store.SetDraft(DB(), c.name, "")
    addon.Send(c.name, text)
    p.edit:SetFocus()
end

local function ClosePop(p)
    p:Hide()
    local c = Chat(p.key)
    if c then addon.TypingOut(c.name, false) end
    for i, k in ipairs(popOrder) do if k == p.key then table.remove(popOrder, i); break end end
end

local function BuildPop(key)
    local p = CreateFrame("Frame", nil, UIParent)
    p.key = key
    p:SetSize(310, 270)
    p:SetFrameStrata("DIALOG")
    p:SetClampedToScreen(true)
    p:SetMovable(true); p:EnableMouse(true); p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", p.StartMoving)
    p:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local pt, _, _, x, y = self:GetPoint()
        DB().pop = DB().pop or {}
        DB().pop[key] = { pt, x, y }
    end)
    local saved = DB().pop and DB().pop[key]
    local n = #popOrder
    if saved then p:SetPoint(saved[1], UIParent, saved[1], saved[2], saved[3]) else p:SetPoint("CENTER", UIParent, "CENTER", 60 + n * 34, -30 - n * 34) end
    Shell(p, C.panel, 0.97, C.edge)
    local inset = 4
    local bar = p:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", inset, -inset); bar:SetPoint("TOPRIGHT", -inset, -inset); bar:SetHeight(37 - inset); Tint(bar, C.bar, 1)
    p.name = Fnt(p:CreateFontString(nil, "OVERLAY"), 14, C.text, "OUTLINE")
    p.name:SetPoint("TOPLEFT", 10, -7)
    p.sub = Fnt(p:CreateFontString(nil, "OVERLAY"), 10, C.muted)
    p.sub:SetPoint("TOPLEFT", 10, -23)
    local close = Chip(p, "x", 24, false, function() ClosePop(p) end)
    close:SetPoint("TOPRIGHT", -6, -6)
    local dock = Chip(p, "Dock", 44, false, function()
        local k = p.key
        ClosePop(p)
        local c = Chat(k)
        if c then UI.Open(c.name) end
    end)
    dock:SetPoint("RIGHT", close, "LEFT", -4, 0)
    p.log = CreateFrame("ScrollingMessageFrame", nil, p)
    p.log:SetPoint("TOPLEFT", 8, -42); p.log:SetPoint("BOTTOMRIGHT", -8, 44)
    p.log:SetFont(fontPath or "Fonts\\FRIZQT__.TTF", 12, "")
    p.log:SetJustifyH("LEFT"); p.log:SetFading(false); p.log:SetMaxLines(200)
    p.log:EnableMouseWheel(true)
    p.log:SetScript("OnMouseWheel", function(self, delta) if delta > 0 then self:ScrollUp() else self:ScrollDown() end end)
    local box, edit = Field(p, 294, "Write a message")
    box:SetPoint("BOTTOMLEFT", 8, 10)
    p.edit = edit
    edit:SetScript("OnTextChanged", function(self, user)
        local text = self:GetText() or ""
        self.hint:SetShown(text == "")
        if not user then return end
        local c = Chat(p.key)
        if c then Store.SetDraft(DB(), c.name, text); addon.TypingOut(c.name, text ~= "") end
    end)
    edit:SetScript("OnEnterPressed", function() PopSend(p) end)
    p:SetScript("OnHide", function()
        local c = Chat(p.key)
        if c then addon.TypingOut(c.name, false) end
    end)
    return p
end

function UI.Popout(name)
    name = addon.Canon(name)
    local key = Store.Key(name)
    local c = Chat(key)
    if not c then addon.Print("No chat with " .. tostring(name) .. " yet. /heyo " .. tostring(name) .. " starts one."); return end
    local p = pops[key]
    if not p then p = BuildPop(key); pops[key] = p end
    local listed = false
    for _, k in ipairs(popOrder) do if k == key then listed = true end end
    if not listed then
        popOrder[#popOrder + 1] = key
        if #popOrder > MAX_POPS then local old = pops[popOrder[1]]; if old then ClosePop(old) end end
    end
    p:Show()
    Store.Read(DB(), c.name)
    addon.Receipt(c)
    p.edit:SetText(c.draft or ""); p.edit.hint:SetShown((c.draft or "") == "")
    PopRender(p)
    UpdateButton()
    if win and win:IsShown() then RefreshList() end
end

function PopsChanged(key)
    for k, p in pairs(pops) do
        if p:IsShown() and (key == nil or key == k) then PopRender(p) end
    end
end
function UI.Start()
    -- shift-clicking an item in the game's own bags goes through ChatFrameUtil.InsertLink, other addons through
    -- ChatEdit_InsertLink: ask Heyo first, and let the game have the link if Heyo's box is not the one in use
    if not UI.hookedInsert then
        UI.hookedInsert = true
        local function Wrap(owner, name)
            local orig = owner and owner[name]
            if type(orig) ~= "function" then return end
            owner[name] = function(link, ...)
                if InsertIntoHeyo(link) then return true end
                return orig(link, ...)
            end
        end
        Wrap(_G, "ChatEdit_InsertLink")
        Wrap(ChatFrameUtil, "InsertLink")
    end
    if not button then button = BuildButton() end
    UpdateButton()
end
