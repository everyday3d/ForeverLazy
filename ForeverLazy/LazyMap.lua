-- LazyMap: dresses the game's minimap. Three looks, an experience ring, compass letters, an arrow to the next stop and a
-- single button that holds all the addon buttons. Every one is off until switched on, and the game's own minimap does the actual mapping.
--   /lazy map capsule|royal|dragon|off     the look
--   /lazy map ring|compass|arrow [on|off]
-- The button box has no commands: it is set up on the Minimap options page.
-- Pictures: tools/make_map_skins.ps1
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local api = ns.api
local Print = addon.Print

local function DB() return addon.GetDB() end

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local SEGMENTS = 90

addon.MAPLOOKS = {
    { key = "capsule", name = "Liquid capsule", text = { 0.9, 0.93, 1 } },
    { key = "royal", name = "Royal gryphon", square = true, text = { 1, 0.9, 0.55 } },
    { key = "dragon", name = "Dragonfire", text = { 1, 0.85, 0.63 } },
}

local function Look()
    local key = DB() and DB().mmLook
    for _, l in ipairs(addon.MAPLOOKS) do if l.key == key then return l end end
    return nil
end

local function Wanted()
    local db = DB()
    return db and (Look() or db.mmRing or db.mmCompass or db.mmArrow or db.mmBox) and true or false
end

-- a point on the rim: angle counted from north towards the west (the way the game counts facing)
function addon.MapRimPoint(angle, radius, square)
    local x, y = -math.sin(angle), math.cos(angle)
    if square then
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
    end
    return x * radius, y * radius
end

-- piece i of the ring, starting at the top and going clockwise: where it sits and how it is turned
function addon.MapRingPiece(i, count, radius, square)
    local t = (i - 0.5) / count
    if not square then
        local a = -t * 2 * math.pi
        local x, y = addon.MapRimPoint(a, radius)
        return x, y, a, 2 * math.pi * radius / count
    end
    local r, s = radius, t * 8 * radius
    local width = 8 * radius / count
    if s < r then return s, r, 0, width end
    if s < 3 * r then return r, r - (s - r), math.pi / 2, width end
    if s < 5 * r then return r - (s - 3 * r), -r, 0, width end
    if s < 7 * r then return -r, -r + (s - 5 * r), math.pi / 2, width end
    return -r + (s - 7 * r), r, 0, width
end

-- how many pieces are lit for experience, and up to which one the rested part reaches
function addon.MapRingFill(xp, max, rested, count)
    if not max or max <= 0 then return nil end
    local lit = math.floor(xp / max * count + 0.5)
    local blue = math.floor(math.min(max, xp + (rested or 0)) / max * count + 0.5)
    return lit, blue
end

--------------------------------------------------------------------------------
-- Experience pace, from what I have gained since logging in
--------------------------------------------------------------------------------
local gained, since, lastXP, lastMax = 0, nil, nil, nil

local function Now() return GetTime and GetTime() or 0 end

local function CountXP()
    if not UnitXP then return end
    local xp, max = UnitXP("player"), UnitXPMax("player")
    if lastXP then
        if max ~= lastMax then gained = gained + (lastMax - lastXP) + xp
        elseif xp > lastXP then gained = gained + (xp - lastXP) end
    else
        since = Now()
    end
    lastXP, lastMax = xp, max
end

function addon.MapTimeToLevel(left, got, seconds)
    if not (got and got > 0 and seconds and seconds >= 60) then return nil end
    local mins = math.ceil(left / (got / seconds) / 60)
    if mins >= 60 then return string.format("%dh %02dm", math.floor(mins / 60), mins % 60) end
    return mins .. "m"
end

--------------------------------------------------------------------------------
-- Pieces, each made the first time it is wanted
--------------------------------------------------------------------------------
local art, pills, ring, letters, arrow, stop, badge
local running = false

local function Size()
    local d = Minimap:GetWidth()
    if not d or d <= 0 then d = 198 end
    return d, d / 2
end

local function Layer(name, above)
    local f = CreateFrame("Frame", name, Minimap)
    f:SetAllPoints(Minimap)
    f:SetFrameLevel(Minimap:GetFrameLevel() + above)
    return f
end

local function Plate(width)
    local f = CreateFrame("Button", nil, Minimap)
    f:SetFrameLevel(Minimap:GetFrameLevel() + 20)
    f:SetSize(width, width / 4)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.text:SetPoint("CENTER")
    return f
end

local function PillArt() return MEDIA .. "mm_" .. (Look() and Look().key or "capsule") .. "_pill" end

-- how far out the pills sit: further when the ring takes the room next to the map
local function PillOffset(half) return half * (DB().mmRing and 1.42 or 1.12) end

local function ShowAll(list, on)
    for _, f in ipairs(list) do if on then f:Show() else f:Hide() end end
end

-- the game's own frame art, zone text and clock give way to a look
local hushed = {}
local function Hush(f)
    if not f then return end
    if not hushed[f] then
        hushed[f] = true
        if hooksecurefunc then hooksecurefunc(f, "Show", function(self) if running and Look() then self:Hide() end end) end
    end
    f:Hide()
end

-- The game's own tracking, mail and calendar buttons go with the frame art a look puts away, or end up under the new one:
-- they are brought onto the rim, where they can be dragged round it. Angles count from north towards the west; the game
-- still decides when each one shows
local GAME_BUTTONS = {
    { key = "tracking", angle = 45, find = function() return (MinimapCluster and MinimapCluster.Tracking) or MiniMapTracking or MiniMapTrackingFrame end },
    { key = "mail", angle = -42, find = function()
        local c = MinimapCluster
        return (c and c.IndicatorFrame and c.IndicatorFrame.MailFrame) or MiniMapMailFrame
    end },
    { key = "calendar", angle = -68, find = function() return GameTimeFrame end },
}
local seatingGame = false

local function SeatGameButton(b)
    if seatingGame or not (running and Look() and b.lazyAngle) then return end
    seatingGame = true
    local _, half = Size()
    local mine = DB().mmSpots and DB().mmSpots[b.lazyKey]
    local x, y = addon.MapRimPoint(math.rad(mine or b.lazyAngle), half * 1.02, Look().square)
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", x, y)
    seatingGame = false
end

-- dragging one round the rim: it follows the pointer's direction from the middle of the map
local dragged
local atan2 = math.atan2 or math.atan

function addon.MapRimAngle(dx, dy) return math.floor(math.deg(atan2(-dx, dy)) + 0.5) end

local function DragGameButton()
    if not (dragged and GetCursorPosition) then return end
    local x, y = GetCursorPosition()
    local s = Minimap:GetEffectiveScale()
    local mx, my = Minimap:GetCenter()
    if not mx then return end
    local db = DB()
    db.mmSpots = db.mmSpots or {}
    db.mmSpots[dragged.lazyKey] = addon.MapRimAngle(x / s - mx, y / s - my)
    SeatGameButton(dragged)
end

local function Draggable(b)
    -- the tracking button's own clickable part lies over its frame, so that is what gets held
    local handle = b.Button or b
    if not (handle.RegisterForDrag and handle.HookScript) then return end
    if handle.EnableMouse then handle:EnableMouse(true) end
    handle:RegisterForDrag("LeftButton")
    handle:HookScript("OnDragStart", function()
        dragged = b
        -- holding the button down may have opened its menu
        if Menu and Menu.GetManager then Menu.GetManager():CloseMenus() end
        if GameTooltip then GameTooltip:Hide() end
    end)
    handle:HookScript("OnDragStop", function() DragGameButton(); dragged = nil end)
end

local function KeepGameButtons()
    for _, spec in ipairs(GAME_BUTTONS) do
        local b = spec.find()
        if b then
            if not b.lazyAngle then
                b.lazyAngle, b.lazyKey = spec.angle, spec.key
                Draggable(b)
                -- the game lays these out again now and then
                if hooksecurefunc then hooksecurefunc(b, "SetPoint", SeatGameButton) end
            end
            b:SetParent(Minimap)
            b:SetFrameLevel(Minimap:GetFrameLevel() + 23)
            SeatGameButton(b)
        end
    end
end

local function ApplyLook()
    local look = Look()
    if not look then
        if art then art:Hide(); ShowAll({ pills.top, pills.bottom }, false) end
        return
    end
    local d, half = Size()
    Hush(_G.MinimapBackdrop)
    Hush(_G.MinimapCompassTexture)
    Hush(_G.MinimapBorder)
    Hush(_G.MinimapBorderTop)
    Hush(_G.MinimapZoneTextButton)
    Hush(_G.TimeManagerClockButton)
    if _G.MinimapCluster then
        Hush(_G.MinimapCluster.BorderTop)
        Hush(_G.MinimapCluster.ZoneTextButton)
    end
    Minimap:SetMaskTexture(look.square and WHITE or CIRCLE)
    if not art then
        art = Layer("ForeverLazyMapArt", 1)
        art.frame = art:CreateTexture(nil, "ARTWORK")
        art.frame:SetPoint("CENTER", Minimap, "CENTER")
        pills = { top = Plate(d * 0.8), bottom = Plate(d * 0.75) }
        pills.bottom:SetScript("OnClick", function() if _G.ToggleTimeManager then _G.ToggleTimeManager() end end)
    end
    art.frame:SetSize(d * 1.6, d * 1.6)
    art.frame:SetTexture(MEDIA .. "mm_" .. look.key)
    for _, p in pairs(pills) do p.bg:SetTexture(PillArt()) end
    pills.top:ClearAllPoints()
    pills.top:SetPoint("CENTER", Minimap, "CENTER", 0, PillOffset(half))
    pills.bottom:ClearAllPoints()
    pills.bottom:SetPoint("CENTER", Minimap, "CENTER", 0, -PillOffset(half))
    pills.bottom.text:SetTextColor(look.text[1], look.text[2], look.text[3])
    art:Show()
    ShowAll({ pills.top, pills.bottom }, true)
    KeepGameButtons()
end

local ZONE_COLOURS = { sanctuary = { 0.4, 0.8, 0.94 }, friendly = { 0.1, 1, 0.1 }, hostile = { 1, 0.2, 0.2 }, contested = { 1, 0.7, 0 }, arena = { 1, 0.2, 0.2 }, combat = { 1, 0.2, 0.2 } }
local function ZoneText()
    if not (pills and Look()) then return end
    pills.top.text:SetText(GetMinimapZoneText and GetMinimapZoneText() or "")
    local kind = (C_PvP and C_PvP.GetZonePVPInfo and C_PvP.GetZonePVPInfo()) or (GetZonePVPInfo and GetZonePVPInfo())
    local c = ZONE_COLOURS[kind] or { 1, 0.82, 0 }
    pills.top.text:SetTextColor(c[1], c[2], c[3])
end

local function ClockText()
    if not (pills and Look()) then return end
    local text = date and date("%I:%M %p"):gsub("^0", ""):lower() or ""
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if pos then
        local x, y = pos:GetXY()
        text = text .. string.format("    %.1f, %.1f", x * 100, y * 100)
    end
    pills.bottom.text:SetText(text)
end

-- Something besides us can write coordinates under the map, right over the ones on our bottom pill. While a look is on,
-- any other text on the minimap that reads as coordinates is made invisible, and its name is noted
local function ReadsAsCoords(s)
    if type(s) == "nil" or (issecretvalue and issecretvalue(s)) or type(s) ~= "string" then return false end
    return s:find("%d%.%d%s*,%s*%d+%.%d") ~= nil
end

local function HushCoordsIn(frame, depth)
    if type(frame) ~= "table" or (pills and frame == pills.bottom) then return end
    if frame.IsForbidden and frame:IsForbidden() then return end
    if frame.GetRegions then
        for _, r in ipairs({ frame:GetRegions() }) do
            if r.GetText and r.SetAlpha and ReadsAsCoords(r:GetText()) then
                r:SetAlpha(0)
                DB().mmStray = r.GetDebugName and r:GetDebugName() or "unnamed"
            end
        end
    end
    if depth > 0 and frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do HushCoordsIn(child, depth - 1) end
    end
end

-- It need not hang from the map at all, so for the first while every frame is looked through for coordinates lying
-- over my pill, wherever it belongs
local sweeps = 0
local function Over(r)
    local pill = pills and pills.bottom
    if not (pill and pill.GetCenter and r.GetCenter and r.IsVisible and r:IsVisible()) then return false end
    local px, py = pill:GetCenter()
    local x, y = r:GetCenter()
    if not (px and x) then return false end
    local ps, rs = pill:GetEffectiveScale(), r:GetEffectiveScale()
    return math.abs(x * rs - px * ps) < pill:GetWidth() * ps / 2 and math.abs(y * rs - py * ps) < pill:GetHeight() * ps / 2
end

local function SweepScreen()
    local frame = EnumerateFrames()
    while frame do
        pcall(function()
            if frame == (pills and pills.bottom) or (frame.IsForbidden and frame:IsForbidden()) then return end
            for _, r in ipairs({ frame:GetRegions() }) do
                if r.GetText and ReadsAsCoords(r:GetText()) and Over(r) then
                    r:SetAlpha(0)
                    DB().mmStray = r.GetDebugName and r:GetDebugName() or "unnamed"
                end
            end
        end)
        frame = EnumerateFrames(frame)
    end
end

function addon.MapHushCoords()
    if not (running and Look()) then return end
    for _, root in ipairs({ _G.MinimapCluster or false, Minimap, _G.MinimapBackdrop or false }) do
        if root then HushCoordsIn(root, 4) end
    end
    if EnumerateFrames and sweeps < 15 then
        sweeps = sweeps + 1
        SweepScreen()
    end
end

local function MakeRing()
    ring = Layer("ForeverLazyMapRing", 2)
    ring.pieces = {}
    for i = 1, SEGMENTS do
        local t = ring:CreateTexture(nil, "ARTWORK")
        t:SetTexture(WHITE)
        ring.pieces[i] = t
    end
    badge = CreateFrame("Frame", nil, Minimap)
    badge:SetFrameLevel(Minimap:GetFrameLevel() + 21)
    badge.bg = badge:CreateTexture(nil, "BACKGROUND")
    badge.bg:SetAllPoints()
    badge.bg:SetTexture(MEDIA .. "mm_badge")
    badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    badge.text:SetPoint("CENTER")
    badge.left = Plate(Size() * 0.72)
    badge.left.bg:SetTexture(MEDIA .. "mm_capsule_pill")
end

local function ArrangeRing()
    local d, half = Size()
    local square = Look() and Look().square
    for i, t in ipairs(ring.pieces) do
        local x, y, turn, width = addon.MapRingPiece(i, SEGMENTS, half * 1.25, square)
        t:SetSize(width * 0.92, half * 0.075)
        t:ClearAllPoints()
        t:SetPoint("CENTER", Minimap, "CENTER", x, y)
        t:SetRotation(turn)
    end
    badge:SetSize(d * 0.2, d * 0.2)
    badge:ClearAllPoints()
    badge:SetPoint("CENTER", Minimap, "CENTER", -half * 0.98, -half * 0.98)
    badge.left:ClearAllPoints()
    badge.left:SetPoint("TOP", Minimap, "CENTER", 0, -(PillOffset(half) + d * 0.11))
end

local function XPText()
    if not (ring and ring:IsShown() and UnitXP) then return end
    local xp, max = UnitXP("player"), UnitXPMax("player")
    local rested = GetXPExhaustion and GetXPExhaustion() or 0
    local lit, blue = addon.MapRingFill(xp, max, rested, SEGMENTS)
    badge.text:SetText(tostring(UnitLevel("player")))
    if not lit then
        for _, t in ipairs(ring.pieces) do t:SetVertexColor(0.6, 0.5, 0.2, 0.9) end
        badge.left:Hide()
        return
    end
    for i, t in ipairs(ring.pieces) do
        if i <= lit then t:SetVertexColor(0.62, 0.3, 1, 1)
        elseif i <= blue then t:SetVertexColor(0.2, 0.5, 0.9, 1)
        else t:SetVertexColor(0.1, 0.11, 0.15, 0.85) end
    end
    local togo = addon.MapTimeToLevel(max - xp, gained, since and (Now() - since) or 0)
    badge.left.text:SetText(string.format("%d%%", math.floor(xp / max * 100)) .. (togo and ("  -  " .. togo .. " " .. L("to go")) or ""))
    badge.left:Show()
end

local function ApplyRing()
    if not DB().mmRing then
        if ring then ring:Hide(); badge:Hide(); badge.left:Hide() end
        return
    end
    if not ring then MakeRing() end
    ArrangeRing()
    ring:Show()
    badge:Show()
    XPText()
end

local function ApplyCompass()
    if not DB().mmCompass then
        if letters then letters:Hide() end
        return
    end
    local d = Size()
    if not letters then
        letters = Layer("ForeverLazyMapCompass", 15)
        letters.list = {}
        for i, name in ipairs({ "N", "W", "S", "E" }) do          -- in the order the angle grows
            local f = CreateFrame("Frame", nil, letters)
            f.bg = f:CreateTexture(nil, "BACKGROUND")
            f.bg:SetAllPoints()
            f.bg:SetTexture(MEDIA .. "mm_dot")
            f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            f.text:SetPoint("CENTER")
            f.text:SetText(name)
            if name == "N" then f.text:SetTextColor(1, 0.35, 0.3) end
            f.angle = (i - 1) * math.pi / 2
            letters.list[i] = f
        end
    end
    for _, f in ipairs(letters.list) do f:SetSize(d * 0.1, d * 0.1) end
    -- the game's own north mark would double up
    if _G.MinimapNorthTag then _G.MinimapNorthTag:Hide() end
    letters:Show()
end

local function ApplyArrow()
    if not DB().mmArrow then
        if arrow then arrow:Hide(); stop:Hide() end
        return
    end
    local d = Size()
    if not arrow then
        arrow = Layer("ForeverLazyMapArrow", 17)
        arrow.tex = arrow:CreateTexture(nil, "OVERLAY")
        arrow.tex:SetTexture(MEDIA .. "mm_arrow")
        stop = Plate(d * 0.95)
        stop.bg:SetTexture(MEDIA .. "mm_capsule_pill")
    end
    arrow.tex:SetSize(d * 0.13, d * 0.13)
    local _, half = Size()
    stop.bg:SetTexture(PillArt())
    stop:ClearAllPoints()
    stop:SetPoint("TOP", Minimap, "CENTER", 0, -(PillOffset(half) + d * (DB().mmRing and 0.31 or 0.11)))
    arrow:Show()
end

local function Facing() return GetPlayerFacing and GetPlayerFacing() or nil end
local function Rotating() return GetCVar and GetCVar("rotateMinimap") == "1" end

local function Clean(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- where the rim things point right now
local function Turn()
    local d, half = Size()
    local square = Look() and Look().square
    local spin = Rotating() and (Facing() or 0) or 0
    if letters and letters:IsShown() then
        for _, f in ipairs(letters.list) do
            local x, y = addon.MapRimPoint(f.angle - spin, half * 1.1, square)
            f:ClearAllPoints()
            f:SetPoint("CENTER", Minimap, "CENTER", x, y)
        end
    end
    if not (arrow and arrow:IsShown()) then return end
    local wp = addon.CompassTarget and addon.CompassTarget()
    local hbd = api and api.hbd
    local px, py, inst
    if wp and hbd then px, py, inst = hbd:GetPlayerWorldPosition() end
    if not (px and inst == wp.instance) then
        arrow.tex:Hide(); stop:Hide()
        return
    end
    local angle, dist = hbd:GetWorldVector(inst, px, py, wp.x, wp.y)
    if not angle then arrow.tex:Hide(); stop:Hide(); return end
    local a = angle - spin
    local x, y = addon.MapRimPoint(a, half * 1.14, square)
    arrow.tex:ClearAllPoints()
    arrow.tex:SetPoint("CENTER", Minimap, "CENTER", x, y)
    arrow.tex:SetRotation(a)
    arrow.tex:Show()
    local name = Clean(wp.name or wp.label or L("your next stop"))
    if #name > 22 then name = name:sub(1, 21) .. "..." end
    local units = DB().units or "yd"
    local far = addon.CompassDistance and addon.CompassDistance(dist or 0, units) or (math.floor(dist or 0) .. " yd")
    stop.text:SetText(name .. "  -  " .. far)
    stop:Show()
end

-- skins for the button box: the button picture (media\mm_box_<key>) and the colours of the box that opens
addon.BOXSKINS = {
    { key = "gold", name = "Gem box", back = { 0.06, 0.07, 0.1 }, edge = { 0.9, 0.72, 0.3 } },
    { key = "capsule", name = "Liquid capsule", back = { 0.05, 0.08, 0.17 }, edge = { 0.82, 0.87, 0.95 } },
    { key = "royal", name = "Royal gryphon", back = { 0.25, 0.03, 0.07 }, edge = { 1, 0.82, 0.35 } },
    { key = "dragon", name = "Dragonfire", back = { 0.1, 0.04, 0.03 }, edge = { 1, 0.45, 0.1 } },
    { key = "frost", name = "Frostbound", back = { 0.04, 0.13, 0.22 }, edge = { 0.72, 0.92, 1 } },
    { key = "arcane", name = "Arcane", back = { 0.1, 0.04, 0.19 }, edge = { 0.75, 0.5, 1 } },
    { key = "tavern", name = "Tavern oak", back = { 0.18, 0.11, 0.06 }, edge = { 0.72, 0.5, 0.3 } },
    { key = "kinison", name = "Sam Kinison", back = { 0.1, 0.02, 0.03 }, edge = { 0.95, 0.2, 0.18 } },
}

function addon.MapBoxSkinPick()
    local key = DB() and DB().mmBoxSkin
    for _, s in ipairs(addon.BOXSKINS) do if s.key == key then return s end end
    return addon.BOXSKINS[1]
end

--------------------------------------------------------------------------------
-- The button box: one button that holds every addon's minimap button
--------------------------------------------------------------------------------
local box
local seating = false
local STEP = 36
local PINS = { "^HandyNotes", "^TomTom", "^HereBeDragons", "^Questie", "^GatherMate", "^EasyFind", "^[Pp]in", "Pin%d*$" }

function addon.MapIsAddonButton(name)
    if not name then return false end
    if name:find("^LibDBIcon10_") then return true end            -- made by the usual library, whatever it is called
    if name:find("%d$") then return false end                     -- numbered frames are map pins
    for _, p in ipairs(PINS) do if name:find(p) then return false end end
    return (name:find("MinimapButton") or name:find("MinimapIcon") or name:find("MinimapFrame") or name:find("[-_]Minimap[-_]") or name:find("Minimap$")) and true or false
end

local function Seat1(b)
    if seating or not b.lazyX then return end
    seating = true
    b:ClearAllPoints()
    b:SetPoint("CENTER", box.panel, "TOPLEFT", b.lazyX, b.lazyY)
    seating = false
end

local function Seat()
    if not box then return end
    local shown = {}
    for _, b in ipairs(box.buttons) do if b:IsShown() then shown[#shown + 1] = b end end
    local perRow = DB().mmBoxRow or 5
    local columns = math.max(1, math.min(#shown, perRow))
    local rows = math.max(1, math.ceil(#shown / perRow))
    if #shown == 0 then
        box.panel:SetSize(170, 30)
        box.panel.empty:Show()
    else
        box.panel:SetSize(columns * STEP + 8, rows * STEP + 8)
        box.panel.empty:Hide()
    end
    for i, b in ipairs(shown) do
        b.lazyX = 22 + ((i - 1) % perRow) * STEP
        b.lazyY = -(22 + math.floor((i - 1) / perRow) * STEP)
        if b.fadeOut and b.fadeOut.Stop then b.fadeOut:Stop() end
        b:SetAlpha(1)
        Seat1(b)
    end
end

local function Take(b)
    if box.has[b] or b == box.button then return false end
    if (b.IsForbidden and b:IsForbidden()) or (b.IsProtected and b:IsProtected()) then return false end
    box.has[b] = true
    box.buttons[#box.buttons + 1] = b
    b:SetParent(box.panel)
    -- the usual library pins its buttons to one layer, which would leave them behind the box
    if b.SetFixedFrameStrata then b:SetFixedFrameStrata(false) end
    if b.SetFixedFrameLevel then b:SetFixedFrameLevel(false) end
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(15)
    b:SetScript("OnDragStart", nil)
    b:SetScript("OnDragStop", nil)
    if hooksecurefunc then
        -- addons keep putting their buttons back on the rim: put them back in the box
        hooksecurefunc(b, "SetPoint", Seat1)
        local function Reflow() if box.panel:IsShown() then Seat() end end
        hooksecurefunc(b, "Show", Reflow)
        hooksecurefunc(b, "Hide", Reflow)
    end
    return true
end

local function IconLibrary() return LibStub and LibStub("LibDBIcon-1.0", true) end

-- OneForAll can collect the minimap buttons itself (its bar opens from a "1" button): it gets them, this box steps aside
local function OneForAllHasThem()
    local c = _G.OneForAllMinimapCollector
    return c ~= nil and c.IsShown ~= nil and c:IsShown() and true or false
end

local function Collect()
    if not (box and running and DB().mmBox) then return end
    if OneForAllHasThem() then
        for _, b in ipairs(box.buttons) do b.boxX, b.boxY = nil, nil end
        box.buttons, box.has = {}, {}
        box.panel:Hide(); box.button:Hide()
        return
    end
    box.button:Show()
    local found = false
    local lib = IconLibrary()
    if lib and lib.GetButtonList then
        for _, id in ipairs(lib:GetButtonList()) do
            local b = lib:GetMinimapButton(id)
            if b and Take(b) then found = true end
        end
    end
    for _, parent in ipairs({ Minimap, _G.MinimapBackdrop }) do
        for _, b in ipairs({ parent:GetChildren() }) do
            local name = b.GetName and b:GetName()
            -- the game's own buttons stay where they are
            if addon.MapIsAddonButton(name) and not (issecurevariable and issecurevariable(name)) and Take(b) then found = true end
        end
    end
    if found then table.sort(box.buttons, function(a, b) return (a:GetName() or "") < (b:GetName() or "") end) end
    Seat()
end

-- the box opens towards the middle of the screen, wherever the button has been put
function addon.MapBoxCorner(x, y, width, height)
    local right, top = x > width / 2, y > height / 2
    local v = top and "TOP" or "BOTTOM"
    return v .. (right and "RIGHT" or "LEFT"), v .. (right and "LEFT" or "RIGHT"), right and -3 or 3
end

local function PlaceBox()
    local b = box.button
    b:ClearAllPoints()
    local pos = DB().mmBoxPos
    if pos then
        b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    else
        local _, half = Size()
        b:SetPoint("CENTER", Minimap, "CENTER", half * 0.98, -half * 0.98)
    end
end

local function OpenBox(open)
    if open then
        Collect()
        local x, y = box.button:GetCenter()
        local point, relative, gap = addon.MapBoxCorner(x or 0, y or 0, UIParent:GetWidth(), UIParent:GetHeight())
        box.panel:ClearAllPoints()
        box.panel:SetPoint(point, box.button, relative, gap, 0)
    end
    box.away = 0
    box.panel:SetShown(open)
end

local function MakeBox()
    local button = CreateFrame("Button", "ForeverLazyButtonBox", UIParent)
    button:SetSize(34, 34)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(10)
    button:SetClampedToScreen(true)
    button:SetMovable(true)
    button:RegisterForDrag("LeftButton")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    local panel = CreateFrame("Frame", "ForeverLazyButtonBoxPanel", button, "BackdropTemplate")
    panel:SetFrameStrata("MEDIUM")
    panel:SetFrameLevel(5)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    panel.empty:SetPoint("CENTER")
    panel.empty:SetText(L("No addon buttons yet"))
    panel:Hide()
    box = { button = button, panel = panel, buttons = {}, has = {}, away = 0 }
    button:SetScript("OnClick", function() OpenBox(not panel:IsShown()) end)
    button:SetScript("OnDragStart", function(self)
        if DB().mmBoxLock then return end
        OpenBox(false)
        self.moving = true
        self:StartMoving()
    end)
    button:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = false
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        local x, y = self:GetCenter()
        if x then DB().mmBoxPos = { x, y } end
        PlaceBox()
    end)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L("Addon buttons"))
        GameTooltip:AddLine(DB().mmBoxLock and L("Click to open or close.") or L("Click to open or close. Drag to move."), 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- close by itself shortly after the mouse leaves, if asked for
    panel:SetScript("OnUpdate", function(self, elapsed)
        if not DB().mmBoxClose or self:IsMouseOver() or button:IsMouseOver() then box.away = 0; return end
        box.away = box.away + elapsed
        if box.away >= 1 then self:Hide() end
    end)
    local lib = IconLibrary()
    if lib and lib.RegisterCallback then
        pcall(lib.RegisterCallback, "ForeverLazyButtonBox", "LibDBIcon_IconCreated", function() Collect() end)
    end
end

local function DressBox()
    local skin = addon.MapBoxSkinPick()
    box.button.icon:SetTexture(MEDIA .. "mm_box_" .. skin.key)
    box.panel:SetBackdropColor(skin.back[1], skin.back[2], skin.back[3], 0.95)
    box.panel:SetBackdropBorderColor(skin.edge[1], skin.edge[2], skin.edge[3], 1)
end

function addon.MapBoxSkin(key)
    DB().mmBoxSkin = key ~= "gold" and key or nil
    if box then DressBox() end
end

local boxTold = false
local function ApplyBox()
    if not DB().mmBox then
        if box then box.button:Hide(); box.panel:Hide() end
        return
    end
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("MinimapButtonButton") then
        if not boxTold then Print(L("The button box is staying out of the way while MinimapButtonButton is on.")) end
        boxTold = true
        return
    end
    if OneForAllHasThem() then
        if not boxTold then Print(L("The button box is staying out of the way while OneForAll collects the minimap buttons.")) end
        boxTold = true
        if box then box.button:Hide(); box.panel:Hide() end
        return
    end
    if not box then MakeBox() end
    DressBox()
    PlaceBox()
    box.button:Show()
    Collect()
end

function addon.MapBoxRefresh() if box then Seat() end end

function addon.MapBoxReset()
    DB().mmBoxPos = nil
    if box then PlaceBox() end
end
--------------------------------------------------------------------------------
-- Putting it together
--------------------------------------------------------------------------------
local ticker, fast, slow, rare = nil, 0, 0, 0

local function Tick(_, elapsed)
    if not running then return end
    if dragged then DragGameButton() end
    fast, slow = fast + elapsed, slow + elapsed
    if fast >= 0.05 then fast = 0; Turn() end
    if slow >= 0.5 then
        slow, rare = 0, rare + 1
        ClockText(); XPText()
        if rare >= 4 then rare = 0; addon.MapHushCoords() end
    end
end

local function Apply()
    local db = DB()
    if not (db and Minimap) then return end
    if not running then
        if not Wanted() then return end
        if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("SexyMap") then
            Print(L("The minimap extras are staying out of the way while SexyMap is on."))
            return
        end
        running = true
        -- addons that put things round the rim ask what shape the map is
        local before = _G.GetMinimapShape
        _G.GetMinimapShape = function()
            if Look() then return Look().square and "SQUARE" or "ROUND" end
            return before and before() or "ROUND"
        end
        ticker = CreateFrame("Frame")
        ticker:SetScript("OnUpdate", Tick)
        CountXP()
    end
    ApplyLook()
    ApplyRing()
    ApplyCompass()
    ApplyArrow()
    ApplyBox()
    ZoneText()
    ClockText()
    Turn()
    addon.MapHushCoords()
end
addon.MapRefresh = Apply
function addon.MapRunning() return running end

-- changing a setting: taking a look or the button box away needs a /reload to give the game its own back
function addon.MapSet(what, value)
    local db = DB()
    if what == "look" then
        local had = Look()
        db.mmLook = value ~= "off" and value or nil
        if had and not Look() then Print(L("type /reload to get the game's own minimap back")) end
    else
        local key = ({ ring = "mmRing", compass = "mmCompass", arrow = "mmArrow", box = "mmBox" })[what]
        if not key then return end
        db[key] = value and true or nil
        if what == "box" and not value and box then Print(L("type /reload to put the buttons back round the map")) end
    end
    Apply()
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if not (C_Timer and C_Timer.After) then Apply(); return end
        -- the settings and other addons' buttons are there a moment after logging in
        C_Timer.After(1, Apply)
        C_Timer.After(3, Collect)
        C_Timer.After(8, Collect)
        return
    end
    if event == "PLAYER_XP_UPDATE" then CountXP() end
    if not running then return end
    if event == "PLAYER_ENTERING_WORLD" then ApplyLook(); ZoneText()
    elseif event:find("^ZONE") then ZoneText()
    else XPText() end
end)

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "map" then
        local a, b = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
        local db = DB()
        local key = ({ ring = "mmRing", compass = "mmCompass", arrow = "mmArrow" })[a]
        if key then
            local on
            if b == "on" then on = true elseif b == "off" then on = false else on = not db[key] end
            addon.MapSet(a, on)
            Print(string.format(L("minimap %s: %s"), a, on and "on" or "off"))
        elseif a == "capsule" or a == "royal" or a == "dragon" or a == "off" then
            addon.MapSet("look", a)
            Print(L("minimap look: ") .. (Look() and Look().name or L("the game's own")))
        else
            Print(L("/lazy map capsule|royal|dragon|off, or /lazy map ring|compass|arrow [on|off]"))
        end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["LazyMap.lua"] = true end end
