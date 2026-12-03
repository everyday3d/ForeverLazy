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
    bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.45)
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

-- the look the bar has now; changes the bar when the option was switched. Returns true for the pill
local function StyleBar(bar)
    local db = addon.GetDB()
    local pill = db ~= nil and db.compassPill == true
    if bar.pillOn ~= pill then
        bar.pillOn = pill
        bar:SetHeight(pill and PILL_H or 18)
        if bar.bg then bar.bg:SetShown(not pill) end
        if bar.tick then bar.tick:SetShown(not pill) end
        for _, part in ipairs(bar.pillParts or {}) do part:SetShown(pill) end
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
                        m.tex:SetTexture(DISC); m.tex:SetVertexColor(s[4][1], s[4][2], s[4][3], 1)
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
