-- Made from PillboxUF\Options.lua by tools/sync_pillbox.ps1: change it there, not here.
-- The options window: three pages (party and raid, unit frames, extras). The party and raid page has a big sample square with
-- a button at each spot to pick what shows there, and the size switches.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local WIDTH, HEIGHT = 660, 640
local win, body, panel     -- my own window, everything on it, and the page in the game's AddOns options

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"          -- a white disc

-- the size profile the steppers work on
local function Profile() return F.DB().sizes[F.editing] end

local function Changed()
    if F.Apply then F.Apply() end
    if win and win.Refresh then win.Refresh() end
end

-- the options' letters, a size up from the game's usual small ones
local TEXT, SMALL, HEAD = 14, 12, 16
local function Size(fs, size)
    if fs and fs.SetFont then pcall(fs.SetFont, fs, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "") end
    return fs
end

-- hovering says what the thing does
local function Tip(frame, title, text)
    frame:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return frame
end

local function Button(parent, text, w, click)
    local b = EverydayKit.Button(parent, text, w)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", click)
    return b
end

-- a switch row in a column of the sheet
local function Check(sheet, col, text, key, after, where, tip)
    where = where or F.DB
    local cb = sheet:Switch(col, text, nil, function(self)
        where()[key] = self:GetChecked() and true or false
        if after then after() end
        Changed()
    end)
    if tip then Tip(cb, text, tip) end
    cb.Refresh = function() cb:SetChecked(where()[key] == true) end
    return cb
end

local function Stepper(sheet, col, text, key, low, high, step, tip)
    local function move(by)
        local db = Profile()
        db[key] = math.max(low, math.min(high, db[key] + by))
        Changed()
    end
    local fs = sheet:Line(col, text, { { "-", 30, function() move(-step) end }, { "+", 30, function() move(step) end } })
    return { Refresh = function() fs:SetText(text .. ": " .. Profile()[key]) end }
end

-- a picture of the player frame in a skin, made of the skin's own pictures (the same way the unit frames put them together)
local function SkinPreview(parent)
    local pv = CreateFrame("Frame", nil, parent)
    pv:SetSize(290, 108)
    local ground = pv:CreateTexture(nil, "BACKGROUND")
    ground:SetAllPoints()
    ground:SetColorTexture(0.1, 0.12, 0.15, 1)
    local f = CreateFrame("Frame", nil, pv)                  -- a 240 x 60 frame, like the player frame
    f:SetSize(240, 60)
    f:SetPoint("LEFT", pv, "LEFT", 28, 0)
    local body = CreateFrame("Frame", nil, f)
    body:SetFrameLevel(f:GetFrameLevel() + 1)
    body:SetSize(210, 46)
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 30, -7)
    local function Shaped(owner, tex)
        local m = owner:CreateMaskTexture()
        m:SetTexture(MEDIA .. "pill.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(body)
        tex:AddMaskTexture(m)
    end
    local s = {}
    s.body = f:CreateTexture(nil, "BACKGROUND")
    s.body:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 22)
    s.body:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 14, -22)
    local rim = f:CreateTexture(nil, "BACKGROUND")
    rim:SetTexture(MEDIA .. "pill.tga")
    rim:SetVertexColor(0.56, 0.63, 0.7, 1)
    rim:SetPoint("TOPLEFT", body, "TOPLEFT", -2, 2)
    rim:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 2, -2)
    local back = body:CreateTexture(nil, "BACKGROUND")
    back:SetTexture(MEDIA .. "pill.tga")
    back:SetVertexColor(0.04, 0.04, 0.06, 1)
    back:SetAllPoints()
    local hp = body:CreateTexture(nil, "ARTWORK")
    hp:SetTexture(WHITE); hp:SetVertexColor(0.18, 0.62, 0.27, 1)
    hp:SetSize(168, 27); hp:SetPoint("TOPLEFT")
    Shaped(body, hp)
    local mp = body:CreateTexture(nil, "ARTWORK")
    mp:SetTexture(WHITE); mp:SetVertexColor(0.17, 0.38, 0.85, 1)
    mp:SetSize(138, 13); mp:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -28)
    Shaped(body, mp)
    local name = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("TOPLEFT", body, "TOPLEFT", 36, -6)
    Size(name, 13); name:SetText("Tankhanks")
    local num = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    num:SetPoint("TOPRIGHT", body, "TOPRIGHT", -14, -5)
    Size(num, 16); num:SetText("1,240")
    local shine = CreateFrame("Frame", nil, body)
    shine:SetAllPoints()
    shine:SetFrameLevel(body:GetFrameLevel() + 3)
    s.over = shine:CreateTexture(nil, "OVERLAY")
    s.over:SetAllPoints()
    local face = CreateFrame("Frame", nil, f)
    face:SetSize(60, 60)
    face:SetPoint("TOPLEFT")
    face:SetFrameLevel(f:GetFrameLevel() + 6)
    local disc = face:CreateTexture(nil, "BACKGROUND")
    disc:SetTexture(DISC); disc:SetVertexColor(0.16, 0.17, 0.24, 1); disc:SetAllPoints()
    local head = face:CreateTexture(nil, "ARTWORK")
    head:SetTexture(DISC); head:SetVertexColor(0.66, 0.7, 0.78, 1); head:SetSize(22, 22); head:SetPoint("CENTER", 0, 7)
    local ring = CreateFrame("Frame", nil, f)
    ring:SetAllPoints(face)
    ring:SetFrameLevel(f:GetFrameLevel() + 8)
    s.cap = ring:CreateTexture(nil, "ARTWORK")
    s.cap:SetSize(108, 108)
    s.cap:SetPoint("CENTER", face, "CENTER")
    -- show one skin (a key from F.SKINS); Classic is the plain rim
    pv.Set = function(key)
        if key == nil or F.SkinName(key) == "Classic" then
            for _, t in pairs(s) do t:Hide() end
            rim:Show()
            return
        end
        for part, t in pairs(s) do
            t:SetTexture(MEDIA .. "skin_" .. key .. "_" .. part .. ".tga")
            t:SetTexCoord(0, 1, 0, 1)
            t:Show()
        end
        rim:Hide()
    end
    return pv
end

-- a button that opens a list; pointing at a name shows that skin in the picture, clicking it picks it
local function SkinPicker(parent, x, y, widgets)
    local pv = SkinPreview(parent)
    pv:SetPoint("TOPLEFT", x, y)
    local pick = Button(parent, "", 290, function() end)
    pick:SetPoint("TOPLEFT", x, y - 116)
    Tip(pick, "Unit frame skin", "The look of the player, target, target of target and pet frames. Point at a name to see it, click to choose it.")
    local menu = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    menu:SetSize(290, #F.SKINS * 24 + 8)
    menu:SetPoint("TOPLEFT", pick, "BOTTOMLEFT", 0, -2)
    menu:SetFrameStrata("DIALOG")
    menu:SetFrameLevel(parent:GetFrameLevel() + 40)
    menu:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                       insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    menu:SetBackdropColor(0.04, 0.04, 0.06, 0.98)
    menu:SetBackdropBorderColor(0.6, 0.6, 0.7, 1)
    menu:Hide()
    menu:SetScript("OnHide", function() pv.Set(F.DB().skin) end)
    for i, skin in ipairs(F.SKINS) do
        local row = CreateFrame("Button", nil, menu)
        row:SetSize(280, 24)
        row:SetPoint("TOPLEFT", 5, -4 - (i - 1) * 24)
        local light = row:CreateTexture(nil, "BACKGROUND")
        light:SetAllPoints(); light:SetColorTexture(1, 1, 1, 0.12); light:Hide()
        local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", 8, 0)
        Size(label, TEXT)
        label:SetText(skin.name)
        row:SetScript("OnEnter", function() light:Show(); pv.Set(skin.key) end)
        row:SetScript("OnLeave", function() light:Hide() end)
        row:SetScript("OnClick", function()
            F.DB().skin = skin.key
            menu:Hide()
            Changed()
        end)
    end
    pick:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) end)
    widgets[#widgets + 1] = { Refresh = function()
        pick:SetText("Skin: " .. F.SkinName(F.DB().skin) .. "   v")
        if not menu:IsShown() then pv.Set(F.DB().skin) end
    end }
    return menu
end

-- where each spot's button sits around the big sample (from the page's top middle)
local AT = {
    topleft = { -200, -52 }, topright = { 200, -52 }, center = { -200, -100 }, border = { 200, -100 },
    bottomleft = { -200, -148 }, bottomright = { 200, -148 },
}

local PAGES = { "Party and raid", "Unit frames", "Extras" }
local MID = WIDTH / 2
local TOP = -124        -- where the pages start, under the tabs and the preview buttons

-- the setup as text: copy it out, or paste another one in and load it
local shareWin
function F.ShareWindow()
    if not shareWin then
        local w = CreateFrame("Frame", "PillboxUFShare", UIParent, "BackdropTemplate")
        w:SetSize(520, 250)
        w:SetPoint("CENTER", 0, 60)
        w:SetFrameStrata("FULLSCREEN_DIALOG")
        w:SetClampedToScreen(true)
        w:SetMovable(true); w:EnableMouse(true); w:RegisterForDrag("LeftButton")
        w:SetScript("OnDragStart", function(self) self:StartMoving() end)
        w:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        w:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        w:SetBackdropColor(0.04, 0.045, 0.065, 0.98)
        w:SetBackdropBorderColor(0.31, 0.82, 0.77, 1)
        local title = w:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -14); title:SetText("Share your setup")
        local hint = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", 16, -38); hint:SetText("Ctrl+C copies the line. To use another, paste it over this one and press Load.")
        local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
        local scroll = CreateFrame("ScrollFrame", "PillboxUFShareScroll", w, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 16, -60); scroll:SetPoint("BOTTOMRIGHT", -36, 48)
        local box = CreateFrame("EditBox", "PillboxUFShareBox", scroll)
        box:SetMultiLine(true); box:SetAutoFocus(false); box:SetFontObject("GameFontHighlightSmall")
        box:SetWidth(460)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scroll:SetScrollChild(box)
        w.box = box
        local function Show(text) box:SetText(text); box:HighlightText(); box:SetFocus() end
        local load = Button(w, "Load", 130, function()
            local ok, why = F.Import(box:GetText())
            if ok then F.Print("setup loaded. Type /reload if you changed which of the game's frames are hidden.")
            else F.Print(why) end
            if win and win:IsShown() then win.Refresh() end
        end)
        load:SetPoint("BOTTOMLEFT", 16, 14)
        local mine = Button(w, "Show mine", 130, function() Show(F.Export()) end)
        mine:SetPoint("BOTTOM", 0, 14)
        local undo = Button(w, "Undo last load", 130, function()
            local back = F.DB().beforeShare
            if not back then F.Print("nothing to undo"); return end
            local ok, why = F.Import(back)
            F.Print(ok and "your setup is back as it was" or why)
            Show(F.Export())
            if win and win:IsShown() then win.Refresh() end
        end)
        undo:SetPoint("BOTTOMRIGHT", -16, 14)
        w.Show_ = Show
        w:Hide()
        shareWin = w
    end
    shareWin:Show()
    shareWin.Show_(F.Export())
    return shareWin
end

local function Build()
    local w = CreateFrame("Frame", "PillboxUFOptions", UIParent, "BackdropTemplate")
    w:SetSize(WIDTH + 36, HEIGHT)
    w:SetPoint("CENTER", 0, 40)
    w:SetFrameStrata("DIALOG")
    w:SetClampedToScreen(true)
    w:SetMovable(true); w:EnableMouse(true); w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", function(self) self:StartMoving() end)
    w:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    w:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    w:SetBackdropColor(0.04, 0.045, 0.065, 0.97)
    w:SetBackdropBorderColor(0.31, 0.82, 0.77, 1)
    if UISpecialFrames then do local n = "PillboxUFOptions"; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end end
    local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    local scroll = CreateFrame("ScrollFrame", "PillboxUFOptionsScroll", w, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -30); scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    w.scroll = scroll

    -- the controls sit on their own frame, so the same ones can show in the game's AddOns options and in BoxerUI
    body = CreateFrame("Frame", nil, scroll)
    body:SetSize(WIDTH, HEIGHT)
    body.title = CreateFrame("Frame", nil, body)        -- BoxerUI shows its own title over the page: this one hides there
    body.title:SetPoint("TOPLEFT"); body.title:SetSize(WIDTH, 60)
    EverydayKit.TitleBar(body.title, "Pillbox UF", 10, -4, 636):SetText("Your unit frames, party and raid squares, and the helpers that go with them.")
    body.inner = CreateFrame("Frame", nil, body)
    body.inner:SetPoint("TOPLEFT", 0, -66); body.inner:SetSize(WIDTH, HEIGHT)
    local inner = body.inner

    local pages, sheets, tabButtons = {}, {}, {}
    for i = 1, #PAGES do
        local p = CreateFrame("Frame", nil, inner)
        p:SetPoint("TOPLEFT", 0, TOP)
        p:SetSize(WIDTH, 100)
        pages[i] = p
    end
    local raid, units, extra = pages[1], pages[2], pages[3]
    local function Tall(i)
        local s = sheets[i]
        return s and (-math.min(s.y[1], s.y[2]) + 20) or HEIGHT
    end
    local function ShowPage(i)
        F.optionsPage = i
        for n, p in ipairs(pages) do p:SetShown(n == i) end
        for n, b in ipairs(tabButtons) do b:SetEnabled(n ~= i); b:SetAlpha(n == i and 1 or 0.55) end
        local h = -TOP + Tall(i)
        inner:SetHeight(h); body:SetHeight(h + 66)
        if scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
    end
    for i, name in ipairs(PAGES) do
        local b = Button(inner, name, 208, function() ShowPage(i) end)
        b:SetPoint("TOPLEFT", 10 + (i - 1) * 214, -2)
        tabButtons[i] = b
    end

    -- the sample players and the lock, on every page
    local x = 10
    for _, n in ipairs({ 0, 5, 10, 25, 40 }) do
        local b = Button(inner, n == 0 and "Preview off" or ("Preview " .. n), n == 0 and 100 or 84, function() F.SetTest(n); Changed() end)
        b:SetPoint("TOPLEFT", x, -38)
        Tip(b, n == 0 and "Preview off" or ("Preview " .. n),
            n == 0 and "Put the sample players away." or ("Fill the grid with " .. n .. " sample players, to set it up without a group."))
        x = x + (n == 0 and 106 or 90)
    end
    local lock = Button(inner, "", 160, function()
        local db = F.DB()
        db.locked = not db.locked
        Changed()
    end)
    lock:SetPoint("TOPRIGHT", inner, "TOPLEFT", 646, -38)
    Tip(lock, "Lock or unlock", "Unlocked, drag any frame to where you want it. Locked, nothing can be dragged by accident.")
    local how = inner:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    how:SetPoint("TOPLEFT", 10, -72)
    Size(how, SMALL)
    how:SetText("Unlocked, drag any frame. The gray box and target frames show while this is open.")
    -- which version is running, and whether a newer one has been seen (standalone only: Forever Lazy has its own line)
    if ns.UpdateShort then
        local version = inner:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        version:SetPoint("TOPLEFT", 10, -92)
        Size(version, SMALL)
        version:SetText(ns.UpdateShort())
        body:HookScript("OnShow", function() version:SetText(ns.UpdateShort()) end)
        ns.UpdateOnChange = function() version:SetText(ns.UpdateShort()) end
    end

    local widgets, spots = {}, {}
    local function Keep(widget) widgets[#widgets + 1] = widget end

    -- page 1: the big sample with what each spot shows, then size and switches in two columns
    local hint = raid:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOP", raid, "TOPLEFT", MID, -4)
    Size(hint, SMALL)
    hint:SetText("Click a spot to change what it shows (right-click goes back).")
    local big = CreateFrame("Frame", nil, raid)
    big:SetSize(144, 84)
    big:SetPoint("TOP", raid, "TOPLEFT", MID, -76)
    big.face = F.MakeFace(big)
    for spot, at in pairs(AT) do
        local b = Button(raid, "", 180, function(_, which)
            local db = F.DB()
            db.spots[spot] = F.NextStatus(db.spots[spot], which == "RightButton")
            Changed()
        end)
        b:SetPoint("TOP", raid, "TOPLEFT", MID + at[1], at[2])
        local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("BOTTOM", b, "TOP", 0, 2)
        Size(label, SMALL)
        label:SetText(F.SPOT_NAMES[spot])
        Tip(b, F.SPOT_NAMES[spot], "What shows at this spot on every party and raid square. Click for the next choice, right-click to go back.")
        spots[spot] = b
    end

    local one = EverydayKit.Sheet(raid, -192)
    sheets[1] = one
    one:Heading(1, "Size")
    local sizeButtons = {}
    for _, size in ipairs(F.SIZES) do
        local b = one:Button(1, size .. "-man", 98, function() F.EditSize(size); Changed() end)
        Tip(b, size .. "-man layout", "Set up the squares and their place for " .. size .. "-man raids. The width, height, space and direction below belong to this size.")
        sizeButtons[size] = b
    end
    one:Text(1, "Each size keeps its own squares and place. A party uses 10-man.")
    Keep(Stepper(one, 1, "Width", "width", 40, 160, 4, "How wide each party and raid square is."))
    Keep(Stepper(one, 1, "Height", "height", 24, 90, 2, "How tall each party and raid square is."))
    Keep(Stepper(one, 1, "Space between", "spacing", 0, 12, 1, "The gap between one square and the next."))
    Keep(Check(one, 1, "Groups run across instead of down", "horizontal", nil, Profile,
        "On, each group of five is a row. Off, each group is a column."))
    one:Heading(1, "On the squares")
    Keep(Check(one, 1, "Missing class buffs on the squares", "missingBuffs", nil, nil,
        "A small icon along the bottom of a square for each long buff (Fortitude, Intellect, Mark of the Wild, a blessing) that player lacks and someone in your group can cast. Hidden while the game keeps buff names from addons."))
    Keep(Check(one, 1, "Res on the way (all frames)", "resComing", nil, nil,
        "A dead player someone is already raising says 'res coming', with an icon on party and raid squares, so two of you do not cast one."))

    one:Heading(2, "Party and raid frames")
    for _, row in ipairs({
        { "Use Pillbox's party and raid frames", "group", "Off, you keep the game's own party and raid frames and Pillbox's are put away. The unit frames are not touched. /reload after changing it." },
        { "Show heals on the way (all frames)", "heals", "A pale green stretch past the end of a health bar: the heals being cast on that unit, yours and everyone else's." },
        { "Dispel buttons", "cureButtons", "For classes that can remove a curse, poison, disease or magic. Ctrl + right-click a square or your own frame to take it off, Shift + right-click for your second removal. Plain right-click opens the menu. In a party, and by your own frame, a button also lights up when that player has one. A raid has no buttons, to save room." },
        { "Dispel key: mouse over only", "cureMouseOnly", "On, the dispel key below only casts on whoever your mouse is over. Off, with nobody under the mouse it goes to your friendly target, then to you." },
        { "Mana bar", "mana", "A thin mana bar along the bottom of each party and raid square." },
        { "Light red outline on anyone with aggro", "aggroTint", "Outlines a square in light red while something is attacking that player. The square itself is left alone." },
        { "Tank mode", "tankMode", "For tanks. A player who pulls a mob off you turns bright red, and your own square stays as it is. Middle-click their square to taunt what they are targeting." },
        { "Main tank frames", "mainTanks", "Squares of their own for up to four tanks, each with what they are targeting beside it. Alt + right-click a player's square to set them as main tank, or type /pb mt add with them targeted; raid main tanks and the Tank role show by themselves. Drag them where you want them." },
        { "Threat line", "threatLine", "A thin line along the top of each square: how close that player is to taking your target off whoever has it. Yellow, then orange from 80 percent, red with aggro. Tank mode shows it too. The game can hide threat, mostly on bosses." },
        { "Fade players out of range", "rangeFade", "Players too far away to reach are drawn faded." },
        { "Show when I am alone", "solo", "Keep your own square up when you are not in a group." },
        { "Hide the game's party and raid frames", "hideGame", "Puts the game's own party and raid frames away. After turning it off, /reload to get them back." },
    }) do
        local after
        if row[2] == "hideGame" then
            after = function() F.Print(F.DB().hideGame and "type /reload to hide the game's frames" or "type /reload to get the game's frames back") end
        elseif row[2] == "tankMode" or row[2] == "threatLine" or row[2] == "mainTanks" then
            after = function() if F.Apply then F.Apply() end end
        elseif row[2] == "cureMouseOnly" then
            after = function() if F.ApplyCureKey then F.ApplyCureKey() end end
        elseif row[2] == "group" then
            after = function() F.Print(F.DB().group and "Pillbox's party and raid frames are on: type /reload" or "type /reload to get the game's party and raid frames back") end
        end
        Keep(Check(one, 2, row[1], row[2], after, nil, row[3]))
    end

    -- a key for the dispel: click, then press it
    local listening
    local key
    local function Label()
        local now = F.DB().cureKey
        key:SetText(listening and "Press a key (Esc cancels)" or ("Dispel key: " .. (now or "not set")))
    end
    local function Stop()
        listening = false
        key:EnableKeyboard(false)
        Label()
    end
    local function Take(pressed)
        local mods = (IsAltKeyDown and IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown and IsControlKeyDown() and "CTRL-" or "")
            .. (IsShiftKeyDown and IsShiftKeyDown() and "SHIFT-" or "")
        F.DB().cureKey = mods .. pressed
        Stop()
        if F.ApplyCureKey then F.ApplyCureKey() end
    end
    key = one:Button(2, "", 310, function() end)
    key:RegisterForClicks("AnyUp")
    key:SetScript("OnClick", function(_, which)
        if InCombatLockdown and InCombatLockdown() then F.Print("setting the key waits until combat is over"); return end
        if listening then
            local extra = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
            if extra[which] then Take(extra[which]) else Stop() end
        elseif which == "RightButton" then
            F.DB().cureKey = nil
            if F.ApplyCureKey then F.ApplyCureKey() end
            Label()
        else
            listening = true
            key:EnableKeyboard(true)
            Label()
        end
    end)
    key:SetScript("OnKeyDown", function(_, pressed)
        if not listening or pressed:find("SHIFT") or pressed:find("CTRL") or pressed:find("ALT") then return end
        if pressed == "ESCAPE" then Stop() else Take(pressed) end
    end)
    key:EnableKeyboard(false)
    key:HookScript("OnHide", Stop)
    Tip(key, "Dispel key", "Click, then press a key or a side mouse button. It dispels whoever your mouse is over, else your friendly target, else you. Shift + the key casts your second removal. Right-click here to clear it.")
    Keep({ Refresh = Label })

    -- page 2: unit frames
    local two = EverydayKit.Sheet(units, -4)
    sheets[2] = two
    local col = 1
    local function Head(text) two:Heading(col, text) end
    local function Row(text, key, tip, after) Keep(Check(two, col, text, key, after, nil, tip)) end
    local function Back(key, what)
        return function() if not F.DB()[key] then F.Print("type /reload to get the game's " .. what .. " back") end end
    end
    Head("All unit frames")
    Row("3D portraits", "player3d", "Moving 3D faces on the player, target and target of target. Off, flat round pictures.")
    Row("Lively 3D portraits", "playerLively", "The 3D faces talk, laugh and nod now and then, roar as a fight starts, cheer when you level and lie down when dead.")
    Row("Class coloured health bars", "classColor", "Health bars take the class colour, on the unit frames and the raid squares.")
    Head("Player frame")
    Row("Show it", "player", "Pillbox's own frame for you.")
    Row("Experience and rested strip", "playerXP", "A thin strip under the bars: experience, with rested experience behind it.")
    Row("Experience as a ring round the portrait", "playerXPRing", "Shows the experience (purple) and the rested part (green) as a ring round your portrait instead of the strip, so the bars have the room.")
    if _G.BoxerUIOwns then
        Row("Keep BoxerUI's bottom experience bar as well", "keepXPBar", "With the ring on, BoxerUI puts away its experience bar along the bottom. Turn this on to have both.")
    end
    Row("Mana tick spark (MP5)", "playerTick", "For mana users: a spark on the mana bar that times your mana ticks, and the pause after casting.")
    Row("Energy tick spark", "energyTick", "For rogues, and druids in cat form: a spark on the energy bar that times your energy ticks.")
    Row("Crests on elite, rare and boss targets", "eliteLook", "A gold crest and rim for elites, silver for rares, and a red iron crest with a skull for bosses, on the frame of whatever you target.")
    Row("Zzz while gaining rested", "playerResting", "Shows Zzz on your portrait while rested experience is building up.")
    Row("Arrow when you can level", "playerLevelReady", "A green arrow on your portrait when your finished quests hold enough experience for the next level.")
    Row("Cast bar in the mana bar", "playerCast", "Your casts and channels fill the mana bar, with the spell's name and time.")
    Row("Themed cast bar", "castFancy", "A taller cast bar over your mana bar with moving art: every class spell you cast or channel has its own look. Drag it off while this window is open and the frames are unlocked. Off, casts fill the mana bar as before.")
    Row("Cast bar on its own, movable", "castApart", "Puts the themed cast bar on its own, bigger, with the spell's picture. Dragging the bar off your frame ticks this. Untick to put it back.")
    Row("Breath and fatigue bars", "mirrorFancy", "Breath, fatigue and feign death get bars with moving art in place of the game's. Drag them while this window is open and the frames are unlocked.")
    Row("Art on mana, rage and energy", "powerArt", "Bubbles drift up your mana, embers rise in rage and sparks crackle on energy, on every Pillbox frame.")
    Row("Flight in the mana bar", "playerFlight", "On a flight path the mana bar fills as the ride goes and shows the time left. Point at it for the details. The first time you fly a route it is timed, so the bar can fill from then on. Forever Lazy's flight timer is used when you have it.")
    Row("Hide the game's cast bar", "hideGameCast", "Puts the game's own cast bar away. After turning it off, /reload to get it back.", Back("hideGameCast", "cast bar"))
    Row("My buffs", "playerBuffs", "Your buffs, with a clock sweep for time left. Right-click one to drop it.")
    Row("My debuffs", "playerDebuffs", "The harmful effects on you.")
    Row("Reverse: debuffs above", "playerFlip", "Swaps the two rows: debuffs above the frame and buffs under it.")
    Row("Hide the game's player frame", "hideGamePlayer", "Puts the game's own player frame away. After turning it off, /reload to get it back.", Back("hideGamePlayer", "player frame"))
    col = 2
    Head("Target")
    Row("Show it", "target", "Pillbox's own frame for your target.")
    Row("Debuffs", "targetDebuffs", "The harmful effects on your target.")
    Row("Buffs", "targetBuffs", "The helpful effects on your target.")
    Row("Reverse: debuffs above", "targetFlip", "Swaps the two rows: debuffs above the frame and buffs under it.")
    Row("Big buffs I can dispel", "targetDispel", "Buffs you can strip off an enemy show large with a gold ring. Click one to cast your dispel.")
    Row("Hide the game's target frame", "hideGameTarget", "Puts the game's own target frame away. After turning it off, /reload to get it back.", Back("hideGameTarget", "target frame"))
    Head("Target of target")
    Row("Show it", "targettarget", "A small frame for whoever your target is targeting.")
    Row("Debuffs", "totDebuffs", "The harmful effects on them.")
    Row("Buffs", "totBuffs", "The helpful effects on them.")
    Row("Reverse: debuffs above", "totFlip", "Swaps the two rows: debuffs above the frame and buffs under it.")
    Head("Skin")
    local sx, sy = two:Take(2, 116 + 30)
    local skinMenu = SkinPicker(units, sx + 10, sy - 2, widgets)
    local texture = two:Button(2, "", 310, function(_, which)
        local db = F.DB()
        db.barTexture = F.NextBar(db.barTexture, which == "RightButton")
        F.ApplyBarTexture()
        Changed()
    end)
    texture:RegisterForClicks("AnyUp")
    Tip(texture, "Health bar texture", "What the health bars are made of, on every Pillbox frame and square. Click for the next one, right-click to go back.")
    Keep({ Refresh = function() texture:SetText("Health bars: " .. F.BarName(F.DB().barTexture)) end })

    -- page 3: extras
    local three = EverydayKit.Sheet(extra, -4)
    sheets[3] = three
    three:Heading(1, "Extras")
    for _, row in ipairs({
        { "Swing timer (melee)", "swing", "A bar that fills between your auto attacks, with a second one for an off hand. It shows while you are swinging; drag it where you like. The game has a swing timer of its own: switch that off if you see two." },
        { "Target's cast bar", "targetCast", "What your target is casting or channelling fills their mana bar, with the spell's name." },
        { "My interrupt on that cast bar", "interrupt", "Turn the target's cast bar on too. Your class's interrupt shows beside the bar when the cast can be stopped, with its cooldown on it. For a paladin that is Hammer of Justice, left out on raid bosses." },
        { "Combo points on the target", "combo", "Five pips on the target frame for rogues, and druids in cat form. It also puts the game's own away; after turning it off, /reload to get those back." },
        { "Focus frame", "focus", "A small frame for your focus. Click it to target them. After turning it off, /reload to get the game's focus frame back." },
        { "Pet frame, with a hunter pet's mood", "pet", "A small frame for your pet, with a face showing how happy a hunter pet is. After turning it off, /reload to get the game's pet frame back." },
    }) do
        local after = row[2] == "swing" and function() if F.Swing then F.Swing.Preview() end end or nil
        Keep(Check(three, 1, row[1], row[2], after, nil, row[3]))
    end
    three:Heading(2, "Mana call-out")
    Keep(Check(three, 2, "Tell my party when I'm low on mana", "manaCall", nil, nil,
        "In a five man party, out of combat: says so when you sit to drink, or when a fight leaves you short of mana for the spell picked below, and says go when you stop drinking."))
    local spell = three:Button(2, "", 310, function(_, which)
        F.Mana.NextSpell(which == "RightButton")
        Changed()
    end)
    spell:RegisterForClicks("AnyUp")
    Tip(spell, "Low means short of mana for this", "Click for your next spell, right-click to go back. A dearer spell warns you sooner. Kept for each class.")
    Keep({ Refresh = function()
        local yard = F.Mana.Yardstick()
        spell:SetText(yard and ("Low: " .. yard.name .. " (" .. yard.percent .. "%)") or "Low: pick a spell")
    end })

    three:Heading(2, "Share your setup")
    local share = three:Button(2, "Share or load a setup", 310, function() F.ShareWindow() end)
    Tip(share, "Share your setup", "Your layout and switches as one line of text: copy it for a friend or another character, or paste one in.")

    w.Refresh = function()
        local db = F.DB()
        for spot, b in pairs(spots) do b:SetText(F.StatusName(db.spots[spot])) end
        for _, widget in ipairs(widgets) do widget.Refresh() end
        for size, b in pairs(sizeButtons) do b:SetEnabled(size ~= F.editing); b:SetAlpha(size == F.editing and 1 or 0.55) end
        lock:SetText(db.locked and "Unlock the frames" or "Lock the frames")
        -- the big sample is a double-size square with everything on it at once
        local sample = { noCover = true, width = 144, height = 84, mana = db.mana, aggroTint = db.aggroTint, classColor = db.classColor, spots = db.spots, heals = db.heals }
        F.SizeFace(big.face, sample)
        F.Paint(big.face, { name = "Sample", class = "PALADIN", hp = 70, hpMax = 100, heals = 18,mp = 60, mpMax = 100, aggro = true,
            leader = true, mark = 8, ready = "ready", role = "TANK",
            dispel = { icon = "Interface\\Icons\\Spell_Shadow_CurseOfTounges", kind = "Magic" } }, sample)
    end
    body.ShowPage = function() ShowPage(F.optionsPage or 1) end
    body.tallest = -TOP + math.max(Tall(1), Tall(2), Tall(3))
    ShowPage(F.optionsPage or 1)
    w:Hide()
    -- the target frames come up for arranging, and go again, with this window
    w:SetScript("OnShow", function() if F.Apply then F.Apply() end end)
    w:SetScript("OnHide", function()
        if skinMenu then skinMenu:Hide() end
        if F.Apply then F.Apply() end
    end)
    return w
end

-- move the controls onto whichever host is showing: our window, the game's options page, or BoxerUI's pane
local function AttachTo(host, scroller)
    local parent = host and host.GetParent and host:GetParent()
    local inside = type(parent) == "table" and rawget(parent, "boxerHost") and true or false
    local holder = (inside or not scroller) and host or scroller
    body:SetParent(holder)
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", holder, "TOPLEFT")
    if scroller and not inside then scroller:SetScrollChild(body); scroller:Show() elseif scroller then scroller:Hide() end
    body.title:SetShown(not inside)
    body.inner:ClearAllPoints()
    body.inner:SetPoint("TOPLEFT", 0, inside and -2 or -66)
    body.ShowPage()
    -- BoxerUI does the scrolling there, so give it the tallest page's height
    if inside then body:SetHeight(body.tallest) end
    body:Show()
end

function F.OptionsOpen()
    if not win then return false end
    return (win:IsShown() or (panel ~= nil and panel:IsVisible())) and true or false
end

-- start on the size of the group I am in
local function Opening()
    win = win or Build()
    if F.GroupSize and F.TestCount() == 0 then F.editing = F.GroupSize() end
end

function F.ToggleOptions()
    if win and win:IsShown() then win:Hide(); return end
    Opening()
    AttachTo(win, win.scroll)
    win:Show()
    win.Refresh()
end

-- the page under Options > AddOns
local function AddPage()
    panel = CreateFrame("Frame", "PillboxUF_OptionsPanel")
    panel:Hide()
    panel.name = "Pillbox UF"
    panel:SetScript("OnShow", function()
        Opening()
        if win:IsShown() then win:Hide() end
        if not panel.scroll then
            panel.scroll = CreateFrame("ScrollFrame", "PillboxUF_OptionsPanelScroll", panel, "UIPanelScrollFrameTemplate")
            panel.scroll:SetPoint("TOPLEFT", 0, 0); panel.scroll:SetPoint("BOTTOMRIGHT", -26, 0)
            panel.scroll.boxerClip = true
        end
        AttachTo(panel, panel.scroll)
        if F.Apply then F.Apply() end
        win.Refresh()
    end)
    panel:SetScript("OnHide", function() if F.Apply then F.Apply() end end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "Pillbox UF"))
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end
-- inside Forever Lazy the page appears only when the frames are switched on
if F.embedded then F.On("PLAYER_LOGIN", AddPage) else AddPage() end
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Options.lua"] = true end end
