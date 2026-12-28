-- One look for our windows and pop-up cards: a dark navy panel with a thin edge, gold for the thing to do, quiet text for the rest.
--   addon.Look.Panel(frame)                       dress a frame in it
--   addon.Look.Button(parent, text, kind, w, fn)  kind: "primary" (gold, filled) or "quiet" (text only); returns the button
--   addon.Card(spec)                              a pop-up card; see below
-- A card: addon.Card{ key = "zone", icon = texture, title = "...", sub = "gold line", text = "...", items = { { icon, count } },
--   primary = { "Show me", fn }, quiet = { { "Later", fn }, ... }, seconds = 30, onHide = fn }. One card per key: asking again
--   for the same key puts the new words in the card that is showing. Cards stack down from the top of the screen and can be dragged.
local ADDON, ns = ...
local addon = ns.addon

local Look = {
    navy = { 0.050, 0.068, 0.110, 0.97 },
    raised = { 0.085, 0.105, 0.160, 1 },
    edge = { 0.26, 0.31, 0.42, 1 },
    gold = { 0.96, 0.78, 0.38 },
    goldDark = { 0.10, 0.07, 0.02 },
    text = { 0.93, 0.94, 0.97 },
    muted = { 0.62, 0.66, 0.74 },
}
addon.Look = Look

local function Fill(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1) end

-- Properly round corners. The game's own backdrop edge only rounds by a few pixels, so a disc and a ring are cut into
-- corners and sides instead. SetBackdropColor and SetBackdropBorderColor go on working and colour these.
local ART = "Interface\\AddOns\\" .. tostring(ADDON) .. "\\" .. "media\\"
function Look.Round(f, radius)
    if not (f and f.CreateTexture and BackdropTemplateMixin) or f.roundKit then return f end
    if f.IsProtected and f:IsProtected() then return f end
    local r = radius or 12
    local tall = f.GetHeight and tonumber(f:GetHeight())
    if tall and tall > 0 then r = math.min(r, math.floor(tall / 2)) end
    local fill, ring = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
    local had = f.GetBackdrop and f:GetBackdrop()
    if had then
        -- a backdrop with an edge and no ground answers white when asked its colour: nothing to fill then
        if had.bgFile and had.bgFile ~= "" and f.GetBackdropColor then local a, b, c, d = f:GetBackdropColor(); if a then fill = { a, b, c, d or 1 } end end
        if had.edgeFile and f.GetBackdropBorderColor then local a, b, c, d = f:GetBackdropBorderColor(); if a then ring = { a, b, c, d or 1 } end end
        f:SetBackdrop(nil)
    end
    local function Set(file, layer, sub, middle)
        local parts = {}
        local function Part(l, rt, t, b)
            local x = f:CreateTexture(nil, layer, nil, sub)
            x:SetTexture(ART .. file); x:SetTexCoord(l, rt, t, b)
            parts[#parts + 1] = x
            return x
        end
        local tl = Part(0, 0.5, 0, 0.5); tl:SetSize(r, r); tl:SetPoint("TOPLEFT")
        local tr = Part(0.5, 1, 0, 0.5); tr:SetSize(r, r); tr:SetPoint("TOPRIGHT")
        local bl = Part(0, 0.5, 0.5, 1); bl:SetSize(r, r); bl:SetPoint("BOTTOMLEFT")
        local br = Part(0.5, 1, 0.5, 1); br:SetSize(r, r); br:SetPoint("BOTTOMRIGHT")
        local top = Part(0.5, 0.5, 0, 0.5); top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
        local bottom = Part(0.5, 0.5, 0.5, 1); bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
        local left = Part(0, 0.5, 0.5, 0.5); left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
        local right = Part(0.5, 1, 0.5, 0.5); right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
        if middle then
            local mid = Part(0.5, 0.5, 0.5, 0.5); mid:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); mid:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
        end
        return parts
    end
    local ground, rim = Set("round", "BACKGROUND", -8, true), Set("round_ring", "BORDER", -1, false)
    local function Tint(parts, c) for _, x in ipairs(parts) do x:SetVertexColor(c[1], c[2], c[3], c[4]) end end
    f.roundKit = true
    f.SetBackdrop = function() end
    f.SetBackdropColor = function(_, a, b, c, d) fill = { a, b, c, d or 1 }; Tint(ground, fill) end
    f.SetBackdropBorderColor = function(_, a, b, c, d) ring = { a, b, c, d or 1 }; Tint(rim, ring) end
    f.GetBackdropColor = function() return fill[1], fill[2], fill[3], fill[4] end
    f.GetBackdropBorderColor = function() return ring[1], ring[2], ring[3], ring[4] end
    Tint(ground, fill); Tint(rim, ring)
    return f
end
EverydayRound = Look.Round

-- the navy ground and a thin rounded edge
function Look.Panel(f)
    if f.look then return f end
    f.look = {}
    if not f.SetBackdrop and Mixin and BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) end
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                        insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        f:SetBackdropColor(Look.navy[1], Look.navy[2], Look.navy[3], Look.navy[4])
        f:SetBackdropBorderColor(Look.edge[1], Look.edge[2], Look.edge[3], 1)
        Look.Round(f, 14)
    else
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(); Fill(bg, Look.navy)
    end
    return f
end

-- a frame that already has a backdrop (BackdropTemplate): the navy ground and a thin edge instead of the game's border
function Look.Backdrop(f, alpha)
    if not (f and f.SetBackdrop) then return f end
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(Look.navy[1], Look.navy[2], Look.navy[3], tonumber(alpha) or Look.navy[4])
    f:SetBackdropBorderColor(Look.edge[1], Look.edge[2], Look.edge[3], 1)
    Look.Round(f, 14)
    return f
end

local function Font(fs, size, c)
    local path, _, flags = GameFontNormal:GetFont()
    fs:SetFont(path, size, flags)
    c = c or Look.text
    fs:SetTextColor(c[1], c[2], c[3])
    return fs
end
Look.Font = Font

function Look.Button(parent, text, kind, w, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(kind == "primary" and 28 or 22)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("CENTER")
    b.label = fs
    if kind == "primary" then
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(); if EverydayKit and EverydayKit.Soften then EverydayKit.Soften(bg) end Fill(bg, Look.gold, 1)
        b.bg = bg
        Font(fs, 13, Look.goldDark)
    else
        Font(fs, 13, Look.text)
    end
    fs:SetText(text or "")
    local width = w or (fs:GetStringWidth() + (kind == "primary" and 40 or 20))
    b:SetWidth(width)
    b:SetScript("OnEnter", function()
        if kind == "primary" then b.bg:SetColorTexture(1, 0.86, 0.5, 1) else Font(fs, 13, Look.gold) end
    end)
    b:SetScript("OnLeave", function()
        if kind == "primary" then Fill(b.bg, Look.gold, 1) else Font(fs, 13, Look.text) end
    end)
    if fn then b:SetScript("OnClick", fn) end
    function b:SetLabel(t) fs:SetText(t); if not w then b:SetWidth(fs:GetStringWidth() + (kind == "primary" and 40 or 20)) end end
    return b
end

--------------------------------------------------------------------------------
-- The game's own buttons, dressed in the same look (they keep every method they had)
--------------------------------------------------------------------------------
local function Quiet(region)
    if region and region.SetAlpha then region:SetAlpha(0) end
end
local function HidePieces(b)
    local name = b.GetName and b:GetName()
    for _, k in ipairs({ "Left", "Middle", "Right", "LeftSeparator", "RightSeparator", "Border" }) do
        local r = b[k] or (name and _G[name .. k])
        if r and r.Hide then r:Hide() end
    end
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        if b[g] then Quiet(b[g](b)) end
    end
end

function Look.Skin(b)
    if not b or b.lookSkin then return b end
    b.lookSkin = true
    pcall(HidePieces, b)
    if Mixin and BackdropTemplateMixin then     -- rounded corners
        if not b.SetBackdrop then Mixin(b, BackdropTemplateMixin) end
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                        insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        b:SetBackdropColor(Look.raised[1], Look.raised[2], Look.raised[3], 1)
        b:SetBackdropBorderColor(0.31, 0.82, 0.77, 0.6)
        Look.Round(b, 10)
    else
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(); Fill(bg, Look.raised, 1)
    end
    local fs = b.GetFontString and b:GetFontString()
    if fs then Font(fs, 12, Look.text) end
    b:HookScript("OnEnter", function() if fs and b:IsEnabled() then Font(fs, 12, Look.gold) end end)
    b:HookScript("OnLeave", function() if fs then Font(fs, 12, Look.text) end end)
    if hooksecurefunc then
        pcall(hooksecurefunc, b, "Disable", function(self) self:SetAlpha(0.5) end)
        pcall(hooksecurefunc, b, "Enable", function(self) self:SetAlpha(1) end)
    end
    return b
end

-- a typing box from the game's template: a rounded dark box in place of its three pieces
function Look.SkinEdit(e)
    if not e or e.lookSkin or not (Mixin and BackdropTemplateMixin) then return e end
    e.lookSkin = true
    Quiet(e.Left); Quiet(e.Middle); Quiet(e.Right)
    if not e.SetBackdrop then Mixin(e, BackdropTemplateMixin) end
    e:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    e:SetBackdropColor(0.02, 0.03, 0.06, 0.9)
    e:SetBackdropBorderColor(0.31, 0.82, 0.77, 0.5)
    Look.Round(e, 9)
    if e.SetTextInsets then e:SetTextInsets(5, 5, 0, 0) end
    return e
end

function Look.SkinClose(b)
    if not b or b.lookSkin then return b end
    b.lookSkin = true
    pcall(HidePieces, b)
    local x = Font(b:CreateFontString(nil, "OVERLAY"), 15, Look.muted)
    x:SetPoint("CENTER"); x:SetText("x")
    b:HookScript("OnEnter", function() Font(x, 15, Look.gold) end)
    b:HookScript("OnLeave", function() Font(x, 15, Look.muted) end)
    return b
end
--------------------------------------------------------------------------------
-- Cards
--------------------------------------------------------------------------------
local WIDTH = 470
local cards, order = {}, {}          -- key -> card; the keys showing, top first
local TOP, GAP = -90, 8

local function Stack()
    local y = TOP
    for _, key in ipairs(order) do
        local c = cards[key]
        if c and c:IsShown() and not c.moved then
            c:ClearAllPoints()
            c:SetPoint("TOP", UIParent, "TOP", 0, y)
        end
        if c and c:IsShown() then y = y - c:GetHeight() - GAP end
    end
end

local function Build(key)
    local f = CreateFrame("Frame", "ForeverLazy_Card_" .. key, UIParent)
    f:SetSize(WIDTH, 120)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self.moved = true; self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    Look.Panel(f)
    -- the icon in a round-looking frame
    f.ring = f:CreateTexture(nil, "ARTWORK")
    f.ring:SetSize(46, 46); f.ring:SetPoint("TOPLEFT", 16, -16)
    Fill(f.ring, Look.raised)
    f.icon = f:CreateTexture(nil, "OVERLAY")
    f.icon:SetSize(34, 34); f.icon:SetPoint("CENTER", f.ring)
    f.title = Font(f:CreateFontString(nil, "OVERLAY"), 14, Look.text)
    f.title:SetPoint("TOPLEFT", f.ring, "TOPRIGHT", 12, -2)
    f.title:SetPoint("RIGHT", f, "RIGHT", -34, 0)
    f.title:SetJustifyH("LEFT")
    f.sub = Font(f:CreateFontString(nil, "OVERLAY"), 12, Look.gold)
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
    f.sub:SetPoint("RIGHT", f, "RIGHT", -34, 0)
    f.sub:SetJustifyH("LEFT")
    f.text = Font(f:CreateFontString(nil, "OVERLAY"), 12, Look.muted)
    f.text:SetJustifyH("LEFT"); f.text:SetJustifyV("TOP")
    f.items = {}
    f.rule = f:CreateTexture(nil, "ARTWORK")
    Fill(f.rule, Look.edge, 0.6)
    f.rule:SetHeight(1)
    f.close = CreateFrame("Button", nil, f)
    f.close:SetSize(22, 22); f.close:SetPoint("TOPRIGHT", -8, -8)
    f.close.x = Font(f.close:CreateFontString(nil, "OVERLAY"), 15, Look.muted)
    f.close.x:SetPoint("CENTER"); f.close.x:SetText("x")
    f.close:SetScript("OnEnter", function() Font(f.close.x, 15, Look.gold) end)
    f.close:SetScript("OnLeave", function() Font(f.close.x, 15, Look.muted) end)
    f.close:SetScript("OnClick", function() f:Dismiss() end)
    f.buttons = {}
    function f:Dismiss()
        self.token = (self.token or 0) + 1
        self:Hide()
        local gone = self.onHide
        self.onHide = nil
        local at
        for i, k in ipairs(order) do if k == key then at = i end end
        if at then table.remove(order, at) end
        Stack()
        if gone then pcall(gone) end
    end
    f:Hide()
    return f
end

local function Item(f, i)
    local it = f.items[i]
    if it then return it end
    it = CreateFrame("Frame", nil, f)
    it:SetSize(34, 34)
    it.tex = it:CreateTexture(nil, "ARTWORK")
    it.tex:SetAllPoints()
    it.count = Font(it:CreateFontString(nil, "OVERLAY"), 12, Look.text)
    it.count:SetPoint("BOTTOMRIGHT", 0, 0)
    f.items[i] = it
    return it
end

local function Button(f, i, kind, text, w)
    local b = f.buttons[i]
    if b and b.kind ~= kind then b:Hide(); b = nil end
    if not b then
        b = Look.Button(f, text, kind, w)
        b.kind = kind
        f.buttons[i] = b
    end
    b:SetLabel(text)
    b:Show()
    return b
end

function addon.Card(spec)
    local key = spec.key or "card"
    local f = cards[key] or Build(key)
    cards[key] = f
    f.onHide = spec.onHide
    f.moved = f.moved and f:IsShown() or false
    if spec.icon then f.icon:SetTexture(spec.icon); f.icon:Show() else f.icon:Hide() end
    f.title:SetText(spec.title or "")
    f.sub:SetText(spec.sub or "")
    f.sub:SetShown(spec.sub ~= nil and spec.sub ~= "")
    -- text under the title and the gold line
    f.text:ClearAllPoints()
    f.text:SetPoint("TOPLEFT", f.ring, "TOPRIGHT", 12, spec.sub and -44 or -30)
    f.text:SetPoint("RIGHT", f, "RIGHT", -20, 0)
    f.text:SetText(spec.text or "")
    f.text:SetShown(spec.text ~= nil and spec.text ~= "")
    local y = 16 + math.max(46, (spec.sub and 44 or 30) + (spec.text and f.text:GetStringHeight() or 0))
    -- item icons
    local prev
    for i, entry in ipairs(spec.items or {}) do
        local it = Item(f, i)
        it.tex:SetTexture(entry[1])
        it.count:SetText(entry[2] and entry[2] > 1 and tostring(entry[2]) or "")
        it:ClearAllPoints()
        if prev then it:SetPoint("LEFT", prev, "RIGHT", 6, 0) else it:SetPoint("TOPLEFT", f, "TOPLEFT", 74, -(y + 8)) end
        it:Show()
        prev = it
    end
    for i = #(spec.items or {}) + 1, #f.items do f.items[i]:Hide() end
    if prev then y = y + 48 end
    -- the buttons: the main one in gold, the rest quiet
    local nb = 0
    local function Add(entry, kind)
        nb = nb + 1
        local b = Button(f, nb, kind, entry[1])
        b:SetScript("OnClick", function()
            f:Dismiss()
            if entry[2] then pcall(entry[2]) end
        end)
        return b
    end
    f.rule:ClearAllPoints()
    f.rule:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -(y + 10))
    f.rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -(y + 10))
    local left = 16
    if spec.primary then
        local b = Add(spec.primary, "primary")
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", f, "TOPLEFT", left, -(y + 22))
        left = left + b:GetWidth() + 14
    end
    for _, q in ipairs(spec.quiet or {}) do
        local b = Add(q, "quiet")
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", f, "TOPLEFT", left, -(y + 25))
        left = left + b:GetWidth() + 6
    end
    for i = nb + 1, #f.buttons do f.buttons[i]:Hide() end
    f:SetHeight(y + 22 + 28 + 14)
    f.token = (f.token or 0) + 1
    local token = f.token
    local seen
    for _, k in ipairs(order) do if k == key then seen = true end end
    if not seen then order[#order + 1] = key end
    f:Show()
    Stack()
    if spec.seconds and C_Timer and C_Timer.After then
        C_Timer.After(spec.seconds, function() if f:IsShown() and f.token == token then f:Dismiss() end end)
    end
    return f
end

function addon.CardHide(key)
    local f = cards[key]
    if f and f:IsShown() then f:Dismiss() end
end
function addon.CardShowing(key)
    local f = cards[key]
    return f and f:IsShown() or false
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Look.lua"] = true end end
