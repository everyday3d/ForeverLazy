-- One look for every options screen of ours: headings, and a switch for each thing with what it does under it.
-- The same file sits in each add-on (master: shared\OptionsKit.lua); the newest copy loaded is the one used.
local VERSION = 1
if EverydayKit and (EverydayKit.version or 0) >= VERSION then return end
local K = EverydayKit or {}
EverydayKit = K
K.version = VERSION

local function Accent() return BoxerUIAccent or { 0.31, 0.82, 0.77 } end       -- BoxerUI's theme where it is installed
local function Paint(f, layer, r, g, b, a)
    local t = f:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a)
    return t
end
local function Words(f, font, text, x, y, width, wrap)
    local s = f:CreateFontString(nil, "ARTWORK", font)
    s:SetPoint("TOPLEFT", x, y)
    if width then
        s:SetWidth(width); s:SetJustifyH("LEFT"); s:SetJustifyV("TOP")
        if s.SetWordWrap then s:SetWordWrap(wrap and true or false) end
    end
    s:SetText(text or "")
    return s
end
local function Tall(s, least)
    local h = s.GetStringHeight and s:GetStringHeight()
    if type(h) ~= "number" or h < least then return least end
    return h
end

-- Dress a plain CheckButton (no template) as a row with its name, what it does, and a switch at the right. It stays a
-- CheckButton: SetChecked, GetChecked and OnClick work as before. Gives back the row's height.
function K.Row(box, width, name, desc)
    local c = Accent()
    box.tile = true                                     -- BoxerUI's own skin leaves it alone
    Paint(box, "BACKGROUND", 1, 1, 1, 0.04):SetAllPoints()
    Paint(box, "HIGHLIGHT", c[1], c[2], c[3], 0.10):SetAllPoints()
    box.Text = Words(box, "GameFontHighlight", name, 10, -7, width - 66, true)
    local h = 14 + Tall(box.Text, 14)
    if desc then
        box.About = Words(box, "GameFontDisableSmall", desc, 10, -(h - 3), width - 66, true)
        h = h + Tall(box.About, 12) + 4
    end
    box:SetSize(width, h)
    local track = Paint(box, "ARTWORK", 1, 1, 1, 0.15)
    track:SetSize(36, 16); track:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    local knob = Paint(box, "OVERLAY", 0.92, 0.94, 0.96, 1)
    knob:SetSize(12, 12)
    local function Draw()
        local on = box:GetChecked() and true or false
        if on then track:SetColorTexture(c[1], c[2], c[3], 0.85) else track:SetColorTexture(1, 1, 1, 0.15) end
        knob:ClearAllPoints()
        if on then knob:SetPoint("RIGHT", track, "RIGHT", -2, 0) else knob:SetPoint("LEFT", track, "LEFT", 2, 0) end
        if box.IsEnabled and box.SetAlpha then box:SetAlpha(box:IsEnabled() == false and 0.4 or 1) end
    end
    if hooksecurefunc then
        for _, m in ipairs({ "SetChecked", "SetEnabled", "Enable", "Disable" }) do
            if box[m] then hooksecurefunc(box, m, Draw) end
        end
    end
    if box.HookScript then box:HookScript("OnClick", Draw); box:HookScript("OnShow", Draw) end
    box.kitDraw = Draw
    Draw()
    return h
end

-- The same row look for a CheckButton that already has its own words: a stripe the whole width and the switch at the right.
-- For a page with its own layout; the page sizes the box and keeps the words clear of the switch.
function K.Inline(box)
    local c = Accent()
    box.tile = true
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetCheckedTexture", "GetDisabledCheckedTexture" }) do
        local t = box[getter] and box[getter](box)
        if type(t) == "table" and t.SetAlpha then t:SetAlpha(0) end
    end
    Paint(box, "BACKGROUND", 1, 1, 1, 0.04):SetAllPoints()
    Paint(box, "HIGHLIGHT", c[1], c[2], c[3], 0.10):SetAllPoints()
    local track = Paint(box, "ARTWORK", 1, 1, 1, 0.15)
    track:SetSize(36, 16); track:SetPoint("RIGHT", box, "RIGHT", -8, 0)
    local knob = Paint(box, "OVERLAY", 0.92, 0.94, 0.96, 1)
    knob:SetSize(12, 12)
    local function Draw()
        local on = box:GetChecked() and true or false
        if on then track:SetColorTexture(c[1], c[2], c[3], 0.85) else track:SetColorTexture(1, 1, 1, 0.15) end
        knob:ClearAllPoints()
        if on then knob:SetPoint("RIGHT", track, "RIGHT", -2, 0) else knob:SetPoint("LEFT", track, "LEFT", 2, 0) end
    end
    if hooksecurefunc then hooksecurefunc(box, "SetChecked", Draw) end
    if box.HookScript then box:HookScript("OnShow", Draw) end
    box.kitDraw = Draw
    Draw()
    return box
end

-- a small switch over a CheckButton that stays where it is, its words beside it
function K.Tick(box)
    local c = Accent()
    box.tile = true
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetCheckedTexture", "GetDisabledCheckedTexture" }) do
        local t = box[getter] and box[getter](box)
        if type(t) == "table" and t.SetAlpha then t:SetAlpha(0) end
    end
    local track = Paint(box, "ARTWORK", 1, 1, 1, 0.15)
    track:SetSize(24, 14); track:SetPoint("CENTER")
    local knob = Paint(box, "OVERLAY", 0.92, 0.94, 0.96, 1)
    knob:SetSize(10, 10)
    local function Draw()
        local on = box:GetChecked() and true or false
        if on then track:SetColorTexture(c[1], c[2], c[3], 0.85) else track:SetColorTexture(1, 1, 1, 0.18) end
        knob:ClearAllPoints()
        if on then knob:SetPoint("RIGHT", track, "RIGHT", -2, 0) else knob:SetPoint("LEFT", track, "LEFT", 2, 0) end
    end
    if hooksecurefunc then hooksecurefunc(box, "SetChecked", Draw) end
    if box.HookScript then box:HookScript("OnClick", Draw); box:HookScript("OnShow", Draw) end
    Draw()
    return box
end

-- a flat square ground (and its thin edge, if it has one) drawn as a rounded panel instead. The texture handed in
-- still takes colours, Show, Hide and SetAlpha: they land on the panel
function K.Soften(ground, edge)
    local f = ground and ground.GetParent and ground:GetParent()
    if not (f and Mixin and BackdropTemplateMixin) or f.softened then return end
    if not f.SetBackdrop then
        Mixin(f, BackdropTemplateMixin)
        if f.HookScript and f.OnBackdropSizeChanged then f:HookScript("OnSizeChanged", f.OnBackdropSizeChanged) end
    end
    f.softened = true
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    local look = { ground = { 0, 0, 0, 0 }, alpha = 1, on = true }
    local function Draw()
        local a = look.on and look.alpha or 0
        local c, r = look.ground, look.edge or look.ground
        f:SetBackdropColor(c[1], c[2], c[3], c[4] * a)
        f:SetBackdropBorderColor(r[1], r[2], r[3], r[4] * a)
    end
    ground:Hide()
    ground.SetColorTexture = function(_, r, g, b, a) look.ground = { r, g, b, a or 1 }; Draw() end
    ground.Show = function() look.on = true; Draw() end
    ground.Hide = function() look.on = false; Draw() end
    ground.SetShown = function(_, on) look.on = on and true or false; Draw() end
    ground.IsShown = function() return look.on end
    ground.SetAlpha = function(_, a) look.alpha = a; Draw() end
    if edge then
        edge:Hide()
        edge.SetColorTexture = function(_, r, g, b, a) look.edge = { r, g, b, a or 1 }; Draw() end
        edge.Show = function() end
    end
    Draw()
end
function K.Button(parent, text, width, fn)
    local c = Accent()
    local b = CreateFrame("Button", nil, parent)
    b.tile = true
    b:SetSize(width, 26)
    if Mixin and BackdropTemplateMixin then     -- rounded corners
        Mixin(b, BackdropTemplateMixin)
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                        insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        b:SetBackdropColor(c[1], c[2], c[3], 0.22)
        b:SetBackdropBorderColor(c[1], c[2], c[3], 0.6)
    else
        Paint(b, "BACKGROUND", c[1], c[2], c[3], 0.22):SetAllPoints()
    end
    local over = Paint(b, "HIGHLIGHT", c[1], c[2], c[3], 0.18)
    over:SetPoint("TOPLEFT", 2, -2); over:SetPoint("BOTTOMRIGHT", -2, 2)
    local s = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    s:SetPoint("CENTER")
    b:SetFontString(s)
    b:SetText(text)
    if fn then b:SetScript("OnClick", fn) end
    return b
end

-- A page inside an options panel: a title and a line of words, then two columns (or one, with wide) that fill downwards.
-- It scrolls when there is more than fits.
local Page = {}
Page.__index = Page

-- each add-on's own picture for its title bar
local ICONS = {
    TrueNorth = "INV_Misc_Map_01", Tipple = "INV_Misc_Note_01", Bagtastic = "INV_Misc_Bag_08", LazyBags = "INV_Misc_Bag_10",
    Pallyative = "Spell_Holy_FistOfJustice", Cubbyhole = "INV_Box_01", ["Forever Lazy"] = "INV_Misc_PocketWatch_01", ["Pillbox UF"] = "Spell_ChargePositive", Deepster = "Ability_DualWield",
    LazyRider = "Ability_Mount_RidingHorse", LazyShaman = "Spell_Nature_BloodLust", Gabby = "INV_Letter_15",
    GlassSkin = "INV_Misc_Gem_Diamond_01", ["Azeroth Aglow"] = "Spell_Fire_MasterOfElements",
}

-- the band across the top of a page: the picture in a frame, the name, a line of words under it, and speed stripes running
-- off to the right. Gives back the line of words, to set.
function K.TitleBar(parent, title, x, y, width, c, slim)
    c = c or Accent()
    local tall = slim and 32 or 56
    local function Box(layer, r, g, b, a, dx, dy, w, h)
        local t = Paint(parent, layer, r, g, b, a)
        t:SetPoint("TOPLEFT", x + dx, y - dy); t:SetSize(w, h)
        return t
    end
    Box("BACKGROUND", c[1], c[2], c[3], 0.12, 0, 0, width, tall)
    Box("BORDER", c[1], c[2], c[3], 1, 0, 0, 4, tall)
    Box("BORDER", c[1], c[2], c[3], 0.8, 0, tall, width, 2)
    -- stripes, fainter and shorter as they go down
    for i, s in ipairs({ { 8, 170, 0.22 }, { 18, 118, 0.16 }, { 28, 150, 0.11 }, { 38, 84, 0.08 }, { 46, 124, 0.05 } }) do
        Box("BORDER", c[1], c[2], c[3], s[3], width - s[2] - 8 - i * 7, slim and (i * 5 - 1) or s[1], s[2], slim and 2 or 3)
    end
    local size = slim and 24 or 40
    Box("BORDER", c[1], c[2], c[3], 0.9, 10, slim and 2 or 6, size + 4, size + 4)
    local art = parent:CreateTexture(nil, "ARTWORK")
    art:SetSize(size, size); art:SetPoint("TOPLEFT", x + 12, y - (slim and 4 or 8))
    art:SetTexture("Interface\\Icons\\" .. (ICONS[title] or "INV_Misc_Gear_01"))
    if art.SetTexCoord then art:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    if slim then
        Words(parent, "GameFontNormalLarge", title, x + 46, y - 8):SetTextColor(c[1], c[2], c[3])
        return
    end
    Words(parent, "GameFontNormalHuge", title, x + 66, y - 8):SetTextColor(c[1], c[2], c[3])
    return Words(parent, "GameFontHighlightSmall", "", x + 66, y - 35, width - 74, false)
end

function K.Page(panel, title, wide)
    local c = Accent()
    local name = panel.GetName and panel:GetName()
    if type(name) ~= "string" then name = "EverydayKit" end
    local scroll = CreateFrame("ScrollFrame", name .. "Scroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, 0); scroll:SetPoint("BOTTOMRIGHT", -26, 0)
    scroll.boxerClip = true
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(656, 400)
    scroll:SetScrollChild(body)
    local host = panel.GetParent and panel:GetParent()
    local inside = type(host) == "table" and rawget(host, "boxerHost")     -- BoxerUI shows its own title over the page
    local top = inside and -30 or -70
    local p = setmetatable({ body = body, scroll = scroll, wide = wide, x = { 10, wide and 10 or 336 },
                             w = wide and 636 or 310, y = { top, top }, top = top, row = {} }, Page)
    if inside then p.note = Words(body, "GameFontHighlightSmall", "", 10, -6, 636, false)
    else p.note = K.TitleBar(body, title, 10, -4, 636, c) end
    return p
end

-- the same two columns laid on a frame of your own (no title, no scrolling), from `top` downwards
function K.Sheet(frame, top, wide)
    return setmetatable({ body = frame, wide = wide, x = { 10, wide and 10 or 336 }, w = wide and 636 or 310,
                          y = { top, top }, top = top, row = {} }, Page)
end

-- the column's next free spot, taking `height` of it
function Page:Take(col, height, gap)
    if self.wide then col = 1 end
    local y = self.y[col]
    self.y[col] = y - height - (gap or 4)
    self.row[col] = nil
    return self.x[col], y
end

function Page:Heading(col, text)
    local c = Accent()
    if self.wide then col = 1 end
    if self.y[col] < self.top then self.y[col] = self.y[col] - 8 end
    local x, y = self:Take(col, 16)
    local s = Words(self.body, "GameFontNormal", text, x, y)
    s:SetTextColor(c[1], c[2], c[3])
    local line = Paint(self.body, "ARTWORK", c[1], c[2], c[3], 0.25)
    line:SetPoint("TOPLEFT", x, y - 16); line:SetSize(self.w, 1)
    return s
end

function Page:Switch(col, name, desc, click)
    local box = CreateFrame("CheckButton", nil, self.body)
    local h = K.Row(box, self.w, name, desc)
    local x, y = self:Take(col, h)
    box:SetPoint("TOPLEFT", x, y)
    if click then box:SetScript("OnClick", function(self) click(self); box.kitDraw() end) end
    return box
end

-- a button; the ones asked for one after another share a line while they fit
function Page:Button(col, text, width, fn)
    if self.wide then col = 1 end
    width = math.min(width or self.w, self.w)
    local b = K.Button(self.body, text, width, fn)
    local row = self.row[col]
    if row and row.used + 6 + width <= self.w then
        b:SetPoint("TOPLEFT", self.x[col] + row.used + 6, row.y)
        row.used = row.used + 6 + width
    else
        local x, y = self:Take(col, 26)
        b:SetPoint("TOPLEFT", x, y)
        self.row[col] = { y = y, used = width }
    end
    return b
end

-- words on the left with small buttons at the right: { { text, width, fn }, ... }. Gives back the words, to set later.
function Page:Line(col, text, buttons)
    local x, y = self:Take(col, 26)
    local s = Words(self.body, "GameFontHighlight", text, x + 10, y - 6)
    local right = x + self.w
    for i = #(buttons or {}), 1, -1 do
        local spec = buttons[i]
        right = right - spec[2]
        K.Button(self.body, spec[1], spec[2], spec[3]):SetPoint("TOPLEFT", right, y)
        right = right - 4
    end
    return s
end

function Page:Text(col, text)
    if self.wide then col = 1 end
    local s = Words(self.body, "GameFontHighlightSmall", text, self.x[col] + 10, self.y[col], self.w - 20, true)
    self:Take(col, Tall(s, 14), 8)
    return s
end

-- after the last thing: room for the update line if the add-on has one, and the page as tall as what is on it
function Page:Finish(update)
    local low = math.min(self.y[1], self.y[2])
    if update then update(self.body, 10, low - 8, 440); low = low - 60 end
    self.body:SetHeight(-low + 20)
end
