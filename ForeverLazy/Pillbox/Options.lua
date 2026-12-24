-- Made from PillboxUF\Options.lua by tools/sync_pillbox.ps1: change it there, not here.
-- The options window: three pages (party and raid, unit frames, extras). The party and raid page has a big sample square with
-- a button at each spot to pick what shows there, and the size switches.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local WIDTH, HEIGHT = 820, 660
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
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", click)
    if b.GetFontString then Size(b:GetFontString(), SMALL + 1) end
    return b
end

local function Check(parent, text, key, y, after, x, where, tip)
    where = where or F.DB
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x or 14, y)
    cb:SetSize(24, 24)
    local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    Size(fs, TEXT)
    fs:SetText(text)
    if tip then
        Tip(cb, text, tip)
        -- the words count as part of the box, for hovering and clicking
        local wide = fs.GetStringWidth and fs:GetStringWidth()
        if cb.SetHitRectInsets then cb:SetHitRectInsets(0, -((wide or 200) + 6), 0, 0) end
    end
    cb:SetScript("OnClick", function(self)
        where()[key] = self:GetChecked() and true or false
        if after then after() end
        Changed()
    end)
    cb.Refresh = function() cb:SetChecked(where()[key] == true) end
    return cb
end

local function Stepper(parent, text, key, low, high, step, y, tip)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 20, y - 5)
    Size(fs, TEXT)
    local over = CreateFrame("Frame", nil, parent)         -- the words alone take no mouse: a frame over them does
    over:SetPoint("TOPLEFT", 20, y)
    over:SetSize(146, 22)
    over:EnableMouse(true)
    Tip(over, text, tip)
    local function move(by)
        local db = Profile()
        db[key] = math.max(low, math.min(high, db[key] + by))
        Changed()
    end
    local less = Button(parent, "-", 26, function() move(-step) end)
    less:SetPoint("TOPLEFT", 170, y)
    local more = Button(parent, "+", 26, function() move(step) end)
    more:SetPoint("LEFT", less, "RIGHT", 4, 0)
    Tip(less, text, tip)
    Tip(more, text, tip)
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
    topleft = { -140, -62 }, topright = { 140, -62 }, center = { -140, -102 }, border = { 140, -102 },
    bottomleft = { -140, -142 }, bottomright = { 140, -142 },
}

local PAGES = { "Party and raid", "Unit frames", "Extras" }

local function Build()
    local w = CreateFrame("Frame", "PillboxUFOptions", UIParent, "BackdropTemplate")
    w:SetSize(WIDTH, HEIGHT)
    w:SetPoint("CENTER", 0, 60)
    w:SetFrameStrata("DIALOG")
    w:SetClampedToScreen(true)
    w:SetMovable(true); w:EnableMouse(true); w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", function(self) self:StartMoving() end)
    w:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    w:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    w:SetBackdropColor(0.04, 0.04, 0.06, 0.96)
    w:SetBackdropBorderColor(0.6, 0.6, 0.7, 1)
    if UISpecialFrames then do local n = "PillboxUFOptions"; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end end

    local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    -- the controls sit on their own frame, so the same ones can show in the game's AddOns options
    body = CreateFrame("Frame", nil, w)
    local title = body:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Pillbox UF")
    Size(title, 20)

    -- three pages, one showing at a time; what is on each keeps the same coordinates, measured from the page's top left
    local PAGE_TOP = -30
    local pages = {}
    for i = 1, #PAGES do
        local p = CreateFrame("Frame", nil, body)
        p:SetPoint("TOPLEFT", 0, PAGE_TOP)
        p:SetSize(WIDTH, HEIGHT + PAGE_TOP)
        pages[i] = p
    end
    local raid, units, extra = pages[1], pages[2], pages[3]
    local tabButtons = {}
    local function ShowPage(i)
        F.optionsPage = i
        for n, p in ipairs(pages) do p:SetShown(n == i) end
        for n, b in ipairs(tabButtons) do b:SetEnabled(n ~= i) end
    end
    for i, name in ipairs(PAGES) do
        local b = Button(body, name, 170, function() ShowPage(i) end)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 174, -40)
        tabButtons[i] = b
    end

    local hint = raid:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOP", raid, "TOPLEFT", 220, -34)
    Size(hint, SMALL)
    hint:SetText("Click a spot to change what it shows (right-click goes back).")

    local big = CreateFrame("Frame", nil, raid)
    big:SetSize(144, 84)
    big:SetPoint("TOP", raid, "TOPLEFT", 220, -76)
    big.face = F.MakeFace(big)

    local widgets, spots = {}, {}
    for spot, at in pairs(AT) do
        local b = Button(raid, "", 130, function(_, which)
            local db = F.DB()
            db.spots[spot] = F.NextStatus(db.spots[spot], which == "RightButton")
            Changed()
        end)
        b:SetPoint("TOP", raid, "TOPLEFT", 220 + at[1], at[2])
        local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("BOTTOM", b, "TOP", 0, 0)
        Size(label, SMALL)
        label:SetText(F.SPOT_NAMES[spot])
        Tip(b, F.SPOT_NAMES[spot], "What shows at this spot on every party and raid square. Click for the next choice, right-click to go back.")
        spots[spot] = b
    end

    -- page 1: party and raid
    local y = -180
    local sizeLabel = raid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sizeLabel:SetPoint("TOPLEFT", 20, y - 5)
    Size(sizeLabel, TEXT)
    sizeLabel:SetText("Set up for:")
    local sizeButtons = {}
    for i, size in ipairs(F.SIZES) do
        local b = Button(raid, size .. "-man", 70, function() F.EditSize(size); Changed() end)
        b:SetPoint("TOPLEFT", 110 + (i - 1) * 74, y)
        Tip(b, size .. "-man layout", "Set up the squares and their place for " .. size .. "-man raids. The width, height, space and direction below belong to this size.")
        sizeButtons[size] = b
    end
    local sizeNote = raid:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sizeNote:SetPoint("TOPLEFT", 20, y - 27)
    Size(sizeNote, SMALL)
    sizeNote:SetText("Each size keeps its own squares and place. A party uses 10-man.")
    y = y - 44
    widgets[#widgets + 1] = Stepper(raid, "Width", "width", 40, 160, 4, y, "How wide each party and raid square is.")
    widgets[#widgets + 1] = Stepper(raid, "Height", "height", 24, 90, 2, y - 26, "How tall each party and raid square is.")
    widgets[#widgets + 1] = Stepper(raid, "Space between", "spacing", 0, 12, 1, y - 52, "The gap between one square and the next.")
    widgets[#widgets + 1] = Check(raid, "Groups run across instead of down", "horizontal", y - 80, nil, nil, Profile,
        "Ticked, each group of five is a row. Unticked, each group is a column.")
    y = y - 114     -- the rest is the same for every size
    for _, row in ipairs({
        { "Use Pillbox's party and raid frames", "group", "Unticked, you keep the game's own party and raid frames and Pillbox's are put away. The unit frames are not touched. /reload after changing it." },
        { "Show heals on the way (all frames)", "heals", "A pale green stretch past the end of a health bar: the heals being cast on that unit, yours and everyone else's." },
        { "Mana bar", "mana", "A thin mana bar along the bottom of each party and raid square." },
        { "Light red outline on anyone with aggro", "aggroTint", "Outlines a square in light red while something is attacking that player. The square itself is left alone." },
        { "Fade players out of range", "rangeFade", "Players too far away to reach are drawn faded." },
        { "Show when I am alone", "solo", "Keep your own square up when you are not in a group." },
        { "Hide the game's party and raid frames", "hideGame", "Puts the game's own party and raid frames away. After unticking, /reload to get them back." },
    }) do
        local after
        if row[2] == "hideGame" then
            after = function() F.Print(F.DB().hideGame and "type /reload to hide the game's frames" or "type /reload to get the game's frames back") end
        elseif row[2] == "group" then
            after = function() F.Print(F.DB().group and "Pillbox's party and raid frames are on: type /reload" or "type /reload to get the game's party and raid frames back") end
        end
        widgets[#widgets + 1] = Check(raid, row[1], row[2], y, after, nil, nil, row[3])
        y = y - 24
    end
    -- the squares' own extras sit on the right of this page
    local rx = 470
    local rhead = raid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rhead:SetPoint("TOPLEFT", rx + 4, -46)
    Size(rhead, HEAD); rhead:SetTextColor(1, 0.82, 0); rhead:SetText("On the squares")
    widgets[#widgets + 1] = Check(raid, "Missing class buffs on the squares", "missingBuffs", -72, nil, rx, nil,
        "A small icon along the bottom of a square for each long buff (Fortitude, Intellect, Mark of the Wild, a blessing) that player lacks and someone in your group can cast. Hidden while the game keeps buff names from addons.")
    widgets[#widgets + 1] = Check(raid, "Res on the way (all frames)", "resComing", -96, nil, rx, nil,
        "A dead player someone is already raising says 'res coming', with an icon on party and raid squares, so two of you do not cast one.")

    -- page 2: unit frames, two columns
    local colX, ry = 16, -40
    local function Head(text)
        local head = units:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        head:SetPoint("TOPLEFT", colX + 4, ry - 6)
        Size(head, HEAD)
        head:SetTextColor(1, 0.82, 0)
        head:SetText(text)
        ry = ry - 24
    end
    local function Row(text, key, tip, after)
        widgets[#widgets + 1] = Check(units, text, key, ry, after, colX, nil, tip)
        ry = ry - 24
    end
    local function Back(key, what)
        return function() if not F.DB()[key] then F.Print("type /reload to get the game's " .. what .. " back") end end
    end
    Head("All unit frames")
    Row("3D portraits", "player3d", "Moving 3D faces on the player, target and target of target. Unticked, flat round pictures.")
    Row("Lively 3D portraits", "playerLively", "The 3D faces talk, laugh and nod now and then, roar as a fight starts, cheer when you level and lie down when dead.")
    Row("Class coloured health bars", "classColor", "Health bars take the class colour, on the unit frames and the raid squares.")
    Head("Player frame")
    Row("Show it", "player", "Pillbox's own frame for you.")
    Row("Experience and rested strip", "playerXP", "A thin strip under the bars: experience, with rested experience behind it.")
    Row("Experience as a ring round the portrait", "playerXPRing", "Shows the experience (purple) and the rested part (blue) as a ring round your portrait instead of the strip, so the bars have the room.")
    if _G.BoxerUIOwns then
        Row("Keep BoxerUI's bottom experience bar as well", "keepXPBar", "With the ring on, BoxerUI puts away its experience bar along the bottom. Tick this to have both.")
    end
    Row("Mana tick spark (MP5)", "playerTick", "For mana users: a spark on the mana bar that times your mana ticks, and the pause after casting.")
    Row("Energy tick spark", "energyTick", "For rogues, and druids in cat form: a spark on the energy bar that times your energy ticks.")
    Row("Crests on elite, rare and boss targets", "eliteLook", "A gold crest and rim for elites, silver for rares, and a red iron crest with a skull for bosses, on the frame of whatever you target.")
    Row("Zzz while gaining rested", "playerResting", "Shows Zzz on your portrait while rested experience is building up.")
    Row("Cast bar in the mana bar", "playerCast", "Your casts and channels fill the mana bar, with the spell's name and time.")
    Row("Flight in the mana bar", "playerFlight", "On a flight path the mana bar fills as the ride goes and shows the time left. Point at it for the details. The first time you fly a route it is timed, so the bar can fill from then on. Forever Lazy's flight timer is used when you have it.")
    Row("Hide the game's cast bar", "hideGameCast", "Puts the game's own cast bar away. After unticking, /reload to get it back.", Back("hideGameCast", "cast bar"))
    Row("My buffs", "playerBuffs", "Your buffs, with a clock sweep for time left. Right-click one to drop it.")
    Row("My debuffs", "playerDebuffs", "The harmful effects on you.")
    Row("Reverse: debuffs above", "playerFlip", "Swaps the two rows: debuffs above the frame and buffs under it.")
    Row("Hide the game's player frame", "hideGamePlayer", "Puts the game's own player frame away. After unticking, /reload to get it back.", Back("hideGamePlayer", "player frame"))
    colX, ry = 420, -40
    Head("Target")
    Row("Show it", "target", "Pillbox's own frame for your target.")
    Row("Debuffs", "targetDebuffs", "The harmful effects on your target.")
    Row("Buffs", "targetBuffs", "The helpful effects on your target.")
    Row("Reverse: debuffs above", "targetFlip", "Swaps the two rows: debuffs above the frame and buffs under it.")
    Row("Big buffs I can dispel", "targetDispel", "Buffs you can strip off an enemy show large with a gold ring. Click one to cast your dispel.")
    Row("Hide the game's target frame", "hideGameTarget", "Puts the game's own target frame away. After unticking, /reload to get it back.", Back("hideGameTarget", "target frame"))
    Head("Target of target")
    Row("Show it", "targettarget", "A small frame for whoever your target is targeting.")
    Row("Debuffs", "totDebuffs", "The harmful effects on them.")
    Row("Buffs", "totBuffs", "The helpful effects on them.")
    Row("Reverse: debuffs above", "totFlip", "Swaps the two rows: debuffs above the frame and buffs under it.")
    Head("Skin")
    local skinMenu = SkinPicker(units, colX + 4, ry - 6, widgets)

    -- page 3: extras
    local ey = -44
    local extras = extra:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    extras:SetPoint("TOPLEFT", 20, ey)
    Size(extras, HEAD)
    extras:SetTextColor(1, 0.82, 0)
    extras:SetText("Extras")
    ey = ey - 28
    for _, row in ipairs({
        { "Swing timer (melee)", "swing", "A bar that fills between your auto attacks, with a second one for an off hand. It shows while you are swinging; drag it where you like. The game has a swing timer of its own: switch that off if you see two." },
        { "Target's cast bar", "targetCast", "What your target is casting or channelling fills their mana bar, with the spell's name." },
        { "My interrupt on that cast bar", "interrupt", "Tick the target's cast bar too. Your class's interrupt shows beside the bar when the cast can be stopped, with its cooldown on it. For a paladin that is Hammer of Justice, left out on raid bosses." },
        { "Combo points on the target", "combo", "Five pips on the target frame for rogues, and druids in cat form. It also puts the game's own away; after unticking, /reload to get those back." },
        { "Focus frame", "focus", "A small frame for your focus. Click it to target them. After unticking, /reload to get the game's focus frame back." },
        { "Pet frame, with a hunter pet's mood", "pet", "A small frame for your pet, with a face showing how happy a hunter pet is. After unticking, /reload to get the game's pet frame back." },
    }) do
        local after = row[2] == "swing" and function() if F.Swing then F.Swing.Preview() end end or nil
        widgets[#widgets + 1] = Check(extra, row[1], row[2], ey, after, nil, nil, row[3])
        ey = ey - 24
    end

    -- the mana call-out
    widgets[#widgets + 1] = Check(extra, "Tell my party when I'm low on mana", "manaCall", ey, nil, nil, nil,
        "In a five man party, out of combat: says so when you sit to drink, or when a fight leaves you short of mana for the spell picked below, and says go when you stop drinking.")
    ey = ey - 24
    local spell = Button(extra, "", 260, function(_, which)
        F.Mana.NextSpell(which == "RightButton")
        Changed()
    end)
    spell:SetPoint("TOPLEFT", 40, ey - 1)
    Tip(spell, "Low means short of mana for this", "Click for your next spell, right-click to go back. A dearer spell warns you sooner. Kept for each class.")
    widgets[#widgets + 1] = { Refresh = function()
        local yard = F.Mana.Yardstick()
        spell:SetText(yard and ("Low: " .. yard.name .. " (" .. yard.percent .. "%)") or "Low: pick a spell")
    end }

    -- the sample squares and the lock, on every page
    local x = 16
    for _, n in ipairs({ 0, 5, 10, 25, 40 }) do
        local b = Button(body, n == 0 and "Preview off" or ("Preview " .. n), n == 0 and 96 or 76, function() F.SetTest(n); Changed() end)
        b:SetPoint("BOTTOMLEFT", x, 40)
        Tip(b, n == 0 and "Preview off" or ("Preview " .. n),
            n == 0 and "Put the sample players away." or ("Fill the grid with " .. n .. " sample players, to set it up without a group."))
        x = x + (n == 0 and 100 or 80)
    end
    local lock = Button(body, "", 160, function()
        local db = F.DB()
        db.locked = not db.locked
        Changed()
    end)
    lock:SetPoint("BOTTOMLEFT", 16, 12)
    Tip(lock, "Lock or unlock", "Unlocked, drag any frame to where you want it. Locked, nothing can be dragged by accident.")

    w.Refresh = function()
        local db = F.DB()
        for spot, b in pairs(spots) do b:SetText(F.StatusName(db.spots[spot])) end
        for _, widget in ipairs(widgets) do widget.Refresh() end
        for size, b in pairs(sizeButtons) do b:SetEnabled(size ~= F.editing) end
        lock:SetText(db.locked and "Unlock the frames" or "Lock the frames")
        -- the big sample is a double-size square with everything on it at once
        local sample = { noCover = true, width = 144, height = 84, mana = db.mana, aggroTint = db.aggroTint, classColor = db.classColor, spots = db.spots, heals = db.heals }
        F.SizeFace(big.face, sample)
        F.Paint(big.face, { name = "Sample", class = "PALADIN", hp = 70, hpMax = 100, heals = 18,mp = 60, mpMax = 100, aggro = true,
            leader = true, mark = 8, ready = "ready", role = "TANK",
            dispel = { icon = "Interface\\Icons\\Spell_Shadow_CurseOfTounges", kind = "Magic" } }, sample)
    end
    local how = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    how:SetPoint("LEFT", lock, "RIGHT", 10, 0)
    Size(how, SMALL)
    how:SetText("Unlocked, drag any frame. The gray box and target frames show while this is open.")
    -- which version is running, and whether a newer one has been seen (standalone only: Forever Lazy has its own line)
    if ns.UpdateShort then
        local version = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        version:SetPoint("BOTTOMLEFT", 16, 68)
        Size(version, SMALL)
        version:SetText(ns.UpdateShort())
        body:HookScript("OnShow", function() version:SetText(ns.UpdateShort()) end)
        ns.UpdateOnChange = function() version:SetText(ns.UpdateShort()) end
    end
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

-- move the controls onto whichever of the two is showing
local function AttachTo(parent, scale)
    body:SetParent(parent)
    body:SetScale(scale)
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", parent, "TOPLEFT")
    body:SetSize(WIDTH, HEIGHT)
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
    AttachTo(win, 1)
    win:Show()
    win.Refresh()
end

-- the page under Options > AddOns, shrunk to fit it
local function AddPage()
    panel = CreateFrame("Frame", "PillboxUF_OptionsPanel")
    panel:Hide()
    panel.name = "Pillbox UF"
    panel:SetScript("OnShow", function()
        Opening()
        if win:IsShown() then win:Hide() end
        local w, h = panel:GetWidth() or 0, panel:GetHeight() or 0
        local scale = (w > 0 and h > 0) and math.min(1, w / WIDTH, h / HEIGHT) or 0.8
        AttachTo(panel, scale)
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
