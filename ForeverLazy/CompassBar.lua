-- The compass bar itself: the frame, and putting markers on it. Shared with the ForeverLazyCompass addon (this file, CompassExtras.lua
-- and the tombstone picture are copied there by tools/sync_compass.ps1), so a fix here is a fix in both.
--   addon.CompassMake(frameName)                            the bar
--   addon.CompassPlace(bar, sources, pinst, px, py, facing) markers for sources, most important first
-- a source is { instance, x, y, colour, letter, raid icon, { who =, name =, wp =, kind = } }
local ADDON, ns = ...
local addon = ns.addon

local MARKERS = 8
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"           -- a white disc: the round ends of the pill and the dots
local PILL_H = 24
-- the soft pill look (options: compassPill): a rounded outlined bar, a pointer in the middle, markers that fade and shrink towards
-- the edges, round dots instead of blocks and a different picture for each kind of marker. Off, the bar looks as it always did.

function addon.CompassMake(frameName)
    local f = CreateFrame("Frame", frameName, UIParent)
    f:SetSize(360, 18)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not (addon.CompassLocked and addon.CompassLocked()) then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        addon.GetDB().pos.compass = { point = point, x = x, y = y }
    end)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); if EverydayKit and EverydayKit.Soften then EverydayKit.Soften(bg) end bg:SetColorTexture(0, 0, 0, 0.45)
    local tick = f:CreateTexture(nil, "ARTWORK")
    tick:SetSize(2, 18); tick:SetPoint("CENTER"); tick:SetColorTexture(1, 1, 1, 0.5)
    f.bg, f.tick = bg, tick
    -- the pill, made now and shown only when asked for: an outline underneath, the fill on it, a thin line and a dot above the middle
    local function Disc(sub, size, side, x, r, g, b, a)
        local d = f:CreateTexture(nil, "BACKGROUND", nil, sub)
        d:SetTexture(DISC); d:SetVertexColor(r, g, b, a); d:SetSize(size, size); d:SetPoint(side, f, side, x, 0)
        return d
    end
    local function Strip(sub, grow, inset, r, g, b, a)
        local s = f:CreateTexture(nil, "BACKGROUND", nil, sub)
        s:SetColorTexture(r, g, b, a)
        s:SetPoint("TOPLEFT", f, "TOPLEFT", inset, grow); s:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, -grow)
        return s
    end
    local half = PILL_H / 2
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetSize(1, 14); line:SetPoint("CENTER"); line:SetColorTexture(1, 1, 1, 0.7)
    local dot = f:CreateTexture(nil, "ARTWORK")
    dot:SetTexture(DISC); dot:SetVertexColor(1, 1, 1, 0.95); dot:SetSize(6, 6); dot:SetPoint("BOTTOM", f, "TOP", 0, 2)
    f.pillParts = {
        Disc(-2, PILL_H + 2, "LEFT", -1, 0.56, 0.63, 0.70, 0.55), Disc(-2, PILL_H + 2, "RIGHT", 1, 0.56, 0.63, 0.70, 0.55),
        Strip(-2, 1, half, 0.56, 0.63, 0.70, 0.55),
        Disc(-1, PILL_H, "LEFT", 0, 0.04, 0.06, 0.08, 0.62), Disc(-1, PILL_H, "RIGHT", 0, 0.04, 0.06, 0.08, 0.62),
        Strip(-1, 0, half, 0.04, 0.06, 0.08, 0.62),
        line, dot,
    }
    for _, p in ipairs(f.pillParts) do p:Hide() end
    f.markers = {}
    for i = 1, MARKERS do
        local m = CreateFrame("Frame", nil, f)
        m:SetSize(10, 18)
        m.tex = m:CreateTexture(nil, "OVERLAY")
        m.tex:SetAllPoints()
        m.icon = m:CreateTexture(nil, "OVERLAY")
        m.icon:SetSize(16, 16)
        m.icon:SetPoint("CENTER")
        m.icon:Hide()
        m.letter = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        m.letter:SetPoint("CENTER", 0, 0)
        m.letter:SetShadowOffset(1, -1)
        m:Hide()
        f.markers[i] = m
    end
    f:Hide()
    return f
end

-- Skins (db.compassSkin): a picture behind the markers, drawn by tools/make_compass_skins.ps1, with its own letter colours.
-- The markers behave as on the pill. "usual" (the default) is the classic or pill bar.
local SKIN_PATH = "Interface\\AddOns\\" .. tostring(ADDON) .. "\\media\\skins\\skin_"
-- the gryphon end caps are the game's own action bar art
local GRYPHON = "Interface\\MainMenuBar\\UI-MainMenuBar-EndCap-Human"
local SKINS = {
    { key = "usual", name = "Usual" },
    { key = "parchment", name = "Parchment", letter = { 0.23, 0.15, 0.06 }, north = { 0.6, 0.12, 0.08 }, font = "Fonts\\MORPHEUS.TTF", flags = "", dim = 0.55 },
    { key = "gold", name = "Gold trim", letter = { 0.95, 0.84, 0.54 }, north = { 1, 0.82, 0 } },
    { key = "minimal", name = "Minimal", letter = { 1, 1, 1 }, north = { 1, 0.4, 0.35 } },
    { key = "neon", name = "Neon", letter = { 0.62, 0.96, 1 }, north = { 1, 0.31, 0.85 } },
    { key = "banner", name = "Faction banner", letter = { 1, 1, 1 }, north = { 1, 0.82, 0 } },
    { key = "ruler", name = "Ruler", letter = { 0.91, 0.94, 0.86 }, north = { 1, 0.42, 0.29 }, degrees = true },
    { key = "frost", name = "Snowstorm", letter = { 1, 1, 1 }, north = { 1, 0.9, 0.45 }, dim = 0.6 },
    { key = "gryphon", name = "Gryphons", letter = { 1, 0.82, 0 }, north = { 1, 0.4, 0.3 }, caps = true },
    { key = "class", name = "My class", letter = { 1, 1, 1 }, north = { 1, 0.82, 0 } },       -- one picture for each class
}
addon.CompassSkins = SKINS

-- the skin picked, or nil for the usual look (also when a saved name is not one of ours)
function addon.CompassSkin(db)
    local key = db and db.compassSkin
    for i = 2, #SKINS do if SKINS[i].key == key then return SKINS[i], i end end
    return nil, 1
end

-- for the right-click menu and the settings button: on to the next one, round again after the last
function addon.CompassNextSkin()
    local db = addon.GetDB()
    local _, i = addon.CompassSkin(db)
    local nxt = SKINS[i % #SKINS + 1]
    db.compassSkin = nxt.key ~= "usual" and nxt.key or nil
    return nxt.name
end

function addon.CompassSkinName()
    local _, i = addon.CompassSkin(addon.GetDB())
    return SKINS[i].name
end

local function SkinFile(skin)
    if skin.key == "class" then
        local _, class = UnitClass("player")
        return SKIN_PATH .. (class and ("class_" .. class:lower()) or "gold") .. ".tga"
    end
    if skin.key ~= "banner" then return SKIN_PATH .. skin.key .. ".tga" end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return SKIN_PATH .. (faction == "Horde" and "banner_h" or "banner_a") .. ".tga"
end

-- picking a skin: every one shown as it looks, click it and the compass changes at once
function addon.CompassSetSkin(key)
    local db = addon.GetDB()
    db.compassSkin = key ~= "usual" and key or nil
    if addon.RefreshOptions then addon.RefreshOptions() end
end

local picker
local ROW, WIDE = 40, 300
local function PickerMarks()
    local _, at = addon.CompassSkin(addon.GetDB())
    for i, row in ipairs(picker.rows) do
        row:SetBackdropBorderColor(0.31, 0.82, 0.77, i == at and 1 or 0)
        row.name:SetText(SKINS[i].name)
        if i == at then row.name:SetTextColor(0.31, 0.82, 0.77) else row.name:SetTextColor(0.85, 0.87, 0.92) end
    end
end
local function BuildPicker()
    local white = "Interface\\Buttons\\WHITE8X8"
    local f = CreateFrame("Frame", "ForeverCompassSkins", UIParent, "BackdropTemplate")
    f:SetSize(WIDE, 34 + #SKINS * ROW + 8)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({ bgFile = white, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(0.04, 0.05, 0.09, 0.95); f:SetBackdropBorderColor(0.31, 0.82, 0.77, 0.6)
    f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10); title:SetText("Compass skin")
    local x = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    x:SetPoint("TOPRIGHT", 0, 0); x:SetScript("OnClick", function() f:Hide() end)
    f.rows = {}
    for i, skin in ipairs(SKINS) do
        local row = CreateFrame("Button", nil, f, "BackdropTemplate")
        row:SetSize(WIDE - 16, ROW - 4)
        row:SetPoint("TOPLEFT", 8, -34 - (i - 1) * ROW)
        row:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
        local art = row:CreateTexture(nil, "BACKGROUND")
        art:SetPoint("TOPLEFT", 3, -3); art:SetSize(170, ROW - 10)
        if i == 1 then art:SetColorTexture(0.12, 0.14, 0.2, 0.9) else art:SetTexture(SkinFile(skin)) end
        local c = skin.letter or { 1, 0.82, 0 }
        for n, letter in ipairs({ "W", "N", "E" }) do
            local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            fs:SetPoint("CENTER", art, "LEFT", 40 + (n - 1) * 45, 0); fs:SetText(letter)
            local col = (letter == "N" and skin.north) or c
            fs:SetTextColor(col[1], col[2], col[3])
        end
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", art, "RIGHT", 10, 0)
        local over = row:CreateTexture(nil, "HIGHLIGHT"); over:SetAllPoints(); over:SetColorTexture(0.31, 0.82, 0.77, 0.15)
        row:SetScript("OnClick", function() addon.CompassSetSkin(skin.key); PickerMarks() end)
        f.rows[i] = row
    end
    -- Escape closes it
    if UISpecialFrames then
        local n, sc = "ForeverCompassSkins", securecallfunction or function(fn, ...) return fn(...) end
        if _G[n] then sc(rawset, _G, n, _G[n]) end
        sc(table.insert, UISpecialFrames, n)
    end
    return f
end
function addon.CompassSkinPicker()
    picker = picker or BuildPicker()
    picker:Show()
    PickerMarks()
    return picker
end

local function ShowSkin(bar, skin)    if skin then
        if not bar.art then
            bar.art = bar:CreateTexture(nil, "BACKGROUND")
            bar.art:SetPoint("TOPLEFT", bar, "TOPLEFT", -20, 12)
            bar.art:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 20, -12)
        end
        bar.art:SetTexture(SkinFile(skin))
    end
    if bar.art then bar.art:SetShown(skin ~= nil) end
    local caps = skin ~= nil and skin.caps == true
    if caps and not bar.caps then
        bar.caps = {}
        for i, side in ipairs({ "LEFT", "RIGHT" }) do
            local cap = bar:CreateTexture(nil, "ARTWORK")
            cap:SetTexture(GRYPHON)
            cap:SetSize(64, 64)
            cap:SetPoint("CENTER", bar, side, i == 1 and -20 or 20, 10)
            if i == 2 then cap:SetTexCoord(1, 0, 0, 1) end       -- the same gryphon, facing the other way
            bar.caps[i] = cap
        end
    end
    for _, cap in ipairs(bar.caps or {}) do cap:SetShown(caps) end
end

-- the look the bar has now; changes the bar when the options were switched. Returns true when markers go the pill's way
local function StyleBar(bar)
    local db = addon.GetDB()
    local skin = addon.CompassSkin(db)
    local pill = skin ~= nil or (db ~= nil and db.compassPill == true)
    local look = skin and skin.key or (pill and "pill" or "plain")
    if bar.look ~= look then
        bar.look, bar.skin, bar.pillOn = look, skin, pill
        bar:SetHeight(pill and PILL_H or 18)
        if bar.bg then bar.bg:SetShown(not pill) end
        if bar.tick then bar.tick:SetShown(not pill) end
        for _, part in ipairs(bar.pillParts or {}) do part:SetShown(pill and not skin) end
        ShowSkin(bar, skin)
    end
    return pill
end
addon.CompassStyleBar = StyleBar
-- how far a marker at this distance from the middle (0 to 1) fades and shrinks
function addon.CompassEdge(t) return 1 - 0.55 * t * t, 1 - 0.25 * t * t end

function addon.CompassPlace(bar, sources, pinst, px, py, facing)
    local hbd = ns.api.hbd
    local pill = StyleBar(bar)
    if not px or not facing then
        for _, m in ipairs(bar.markers) do m:Hide() end
        return
    end
    -- redrawn twenty times a second: the lists are kept and filled again, not made anew
    local drawn, pool = bar.placed, bar.placedPool
    if not drawn then drawn, pool = {}, {}; bar.placed, bar.placedPool = drawn, pool end
    local half = bar:GetWidth() / 2 - 8
    local n = 0
    for _, s in ipairs(sources) do
        if s[1] == pinst and n < #bar.markers then
            local angle = hbd:GetWorldVector(pinst, px, py, s[2], s[3])
            if angle then
                local rel = (angle - facing + math.pi) % (2 * math.pi) - math.pi
                if math.abs(rel) <= math.pi / 2 then
                    n = n + 1
                    local m = bar.markers[n]
                    local off = -rel / (math.pi / 2) * half
                    local alpha, scale = 1, 1
                    if pill then alpha, scale = addon.CompassEdge(math.abs(off) / half) end
                    m:SetAlpha(alpha); m:SetScale(scale)
                    m:ClearAllPoints()
                    m:SetPoint("CENTER", bar, "CENTER", off / scale, 0)
                    local d = pool[n]
                    if not d then d = {}; pool[n] = d end
                    d.marker, d.source, d.offset = m, s, off
                    drawn[n] = d
                    m.icon:Hide()
                    m.letter:SetText("")
                    -- what the last time left on the picture goes: it is the same marker frame again
                    m.tex:ClearAllPoints(); m.tex:SetAllPoints(); m.tex:SetVertexColor(1, 1, 1, 1)
                    if s[6] then
                        -- a person: a raid target marker instead of a block
                        m.tex:SetColorTexture(0, 0, 0, 0)
                        m.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
                        if SetRaidTargetIconTexture then SetRaidTargetIconTexture(m.icon, s[6]) end
                        m.icon:Show()
                        m:SetSize(16, 18)
                    elseif s[5] then
                        if pill then
                            -- a person: a dot in their class colour with the first letter on it
                            m.tex:SetTexture(DISC); m.tex:SetVertexColor(s[4][1], s[4][2], s[4][3], 0.95)
                            m.tex:ClearAllPoints(); m.tex:SetSize(16, 16); m.tex:SetPoint("CENTER")
                            m.letter:SetText(s[5]); m.letter:SetTextColor(0.05, 0.06, 0.08)
                            m:SetSize(17, 18)
                        else
                            m.tex:SetColorTexture(0, 0, 0, 0)
                            m.letter:SetText(s[5])
                            m.letter:SetTextColor(s[4][1], s[4][2], s[4][3])
                            m:SetSize(14, 18)
                        end
                    elseif pill then
                        local k = bar.skin and bar.skin.dim or 1          -- darker dots on the pale skins
                        m.tex:SetTexture(DISC); m.tex:SetVertexColor(s[4][1] * k, s[4][2] * k, s[4][3] * k, 1)
                        m.tex:ClearAllPoints(); m.tex:SetSize(10, 10); m.tex:SetPoint("CENTER")
                        m:SetSize(12, 18)
                    else
                        m.tex:SetColorTexture(unpack(s[4]))
                        m:SetSize(10, 18)
                    end
                    -- sources come most important first: where two meet, the more important one is the one on top
                    if m.SetFrameLevel and bar.GetFrameLevel then m:SetFrameLevel((bar:GetFrameLevel() or 1) + #bar.markers - n + 1) end
                    m:Show()
                end
            end
        end
    end
    for i = n + 1, #bar.markers do bar.markers[i]:Hide() end
    for i = #drawn, n + 1, -1 do drawn[i] = nil end
    if addon.CompassDraw then addon.CompassDraw(bar, drawn, facing, px, py) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["CompassBar.lua"] = true end end
