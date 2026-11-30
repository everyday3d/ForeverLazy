-- The compass bar itself: the frame, and putting markers on it. Shared with the ForeverLazyCompass addon (this file, CompassExtras.lua
-- and the tombstone picture are copied there by tools/sync_compass.ps1), so a fix here is a fix in both.
--   addon.CompassMake(frameName)                            the bar
--   addon.CompassPlace(bar, sources, pinst, px, py, facing) markers for sources, most important first
-- a source is { instance, x, y, colour, letter, raid icon, { who =, name =, wp =, kind = } }
local ADDON, ns = ...
local addon = ns.addon

local MARKERS = 8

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

function addon.CompassPlace(bar, sources, pinst, px, py, facing)
    local hbd = ns.api.hbd
    if not px or not facing then
        for _, m in ipairs(bar.markers) do m:Hide() end
        return
    end
    local drawn = {}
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
                    m:ClearAllPoints()
                    m:SetPoint("CENTER", bar, "CENTER", -rel / (math.pi / 2) * half, 0)
                    drawn[#drawn + 1] = { marker = m, source = s, offset = -rel / (math.pi / 2) * half }
                    m.icon:Hide()
                    m.letter:SetText("")
                    if s[6] then
                        -- a person: a raid target marker instead of a block
                        m.tex:SetColorTexture(0, 0, 0, 0)
                        m.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
                        if SetRaidTargetIconTexture then SetRaidTargetIconTexture(m.icon, s[6]) end
                        m.icon:Show()
                        m:SetSize(16, 18)
                    elseif s[5] then
                        m.tex:SetColorTexture(0, 0, 0, 0)
                        m.letter:SetText(s[5])
                        m.letter:SetTextColor(s[4][1], s[4][2], s[4][3])
                        m:SetSize(14, 18)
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
    if addon.CompassDraw then addon.CompassDraw(bar, drawn, facing, px, py) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["CompassBar.lua"] = true end end
