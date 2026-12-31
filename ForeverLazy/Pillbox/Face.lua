-- Made from PillboxUF\Face.lua by tools/sync_pillbox.ps1: change it there, not here.
-- The look of one unit square, and the statuses that can be put on its corners, centre and border. Raid frames use it
-- today; unit frames can use the same pieces.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local WHITE = "Interface\\Buttons\\WHITE8X8"
local MARKS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local READY = {
    ready = "Interface\\RaidFrame\\ReadyCheck-Ready",
    notready = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting",
}
local KIND = { Magic = { 0.2, 0.6, 1 }, Curse = { 0.65, 0.2, 1 }, Disease = { 0.65, 0.45, 0.1 }, Poison = { 0.1, 0.8, 0.2 } }
local UNKNOWN_KIND = { 1, 0.2, 0.8 }
F.RES_ICON = "Interface\\RaidFrame\\Raid-Icon-Rez"

--------------------------------------------------------------------------------
-- Statuses: each says what to show for a unit, or nil
--   { color = {r,g,b} }  a coloured square or border      { icon = texture, coords = {..} }  a picture
--------------------------------------------------------------------------------
F.STATUSES = {
    { id = "none", name = "Nothing", get = function() return nil end },
    { id = "dispel", name = "Debuff I can remove", get = function(d)
        if d.dispel then return { color = KIND[d.dispel.kind or ""] or UNKNOWN_KIND, icon = d.dispel.icon } end
    end },
    { id = "debuff", name = "Any debuff", get = function(d)
        local a = d.dispel or d.debuff
        if a then return { color = { 0.9, 0.15, 0.15 }, icon = a.icon } end
    end },
    { id = "aggro", name = "Has aggro", get = function(d) if d.aggro then return { color = { 1, 0.1, 0.1 } } end end },
    { id = "mark", name = "Raid mark", get = function(d)
        local m = d.mark
        if m and m >= 1 and m <= 8 then
            local col, row = (m - 1) % 4, math.floor((m - 1) / 4)
            return { color = { 1, 0.9, 0.3 }, icon = MARKS, coords = { col * 0.25, (col + 1) * 0.25, row * 0.25, (row + 1) * 0.25 } }
        end
    end },
    { id = "ready", name = "Ready check", get = function(d)
        local t = READY[d.ready or ""]
        if t then return { color = d.ready == "ready" and { 0.2, 0.9, 0.2 } or { 0.9, 0.3, 0.2 }, icon = t } end
    end },
    { id = "leader", name = "Group leader", get = function(d)
        if d.leader then return { color = { 1, 0.8, 0.1 }, icon = "Interface\\GroupFrame\\UI-Group-LeaderIcon" } end
    end },
    { id = "tank", name = "Tank role", get = function(d) if d.role == "TANK" then return { color = { 0.3, 0.6, 1 } } end end },
    { id = "healer", name = "Healer role", get = function(d) if d.role == "HEALER" then return { color = { 0.3, 1, 0.5 } } end end },
}

local byId = {}
for _, s in ipairs(F.STATUSES) do byId[s.id] = s end

function F.StatusName(id) return (byId[id] or byId.none).name end

function F.Status(id, d)
    local s = byId[id] or byId.none
    return s.get(d)
end

-- the status after this one, for a button that steps through them
function F.NextStatus(id, back)
    local n = #F.STATUSES
    for i, s in ipairs(F.STATUSES) do
        if s.id == id then return F.STATUSES[(i - 1 + (back and -1 or 1)) % n + 1].id end
    end
    return F.STATUSES[1].id
end

F.SPOTS = { "topleft", "topright", "center", "bottomleft", "bottomright", "border" }
F.SPOT_NAMES = { topleft = "Top left", topright = "Top right", center = "Centre", bottomleft = "Bottom left",
                 bottomright = "Bottom right", border = "Border" }
local CORNER = { topleft = "TOPLEFT", topright = "TOPRIGHT", bottomleft = "BOTTOMLEFT", bottomright = "BOTTOMRIGHT" }

--------------------------------------------------------------------------------
-- A ready check covers the whole frame: a wash of colour and a big tick, cross or question mark
--------------------------------------------------------------------------------
local WASH = { ready = { 0.1, 0.65, 0.15 }, notready = { 0.8, 0.08, 0.08 }, waiting = { 0.85, 0.65, 0.05 } }

function F.ReadyCover(parent, above)
    local c = CreateFrame("Frame", nil, parent)
    c:SetAllPoints()
    c:SetFrameLevel(parent:GetFrameLevel() + above)
    c.wash = c:CreateTexture(nil, "BACKGROUND")
    c.wash:SetAllPoints()
    c.icon = c:CreateTexture(nil, "OVERLAY")
    c.icon:SetPoint("CENTER")
    c:Hide()
    return c
end

-- status as the game words it; anything else takes the cover away
function F.ShowReady(c, status, size)
    local picture = READY[status or ""]
    if not picture then c:Hide(); return false end
    local colour = WASH[status]
    c.wash:SetColorTexture(colour[1], colour[2], colour[3], 0.55)
    c.icon:SetTexture(picture)
    c.icon:SetSize(size, size)
    c:Show()
    return true
end

--------------------------------------------------------------------------------
-- Building and painting
--------------------------------------------------------------------------------
local function Bar(parent)
    local b = CreateFrame("StatusBar", nil, parent)
    b:SetStatusBarTexture(WHITE)
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints()
    b.back:SetColorTexture(0.08, 0.08, 0.1, 0.95)
    return b
end

-- Heals on the way: a pale bar that starts where the health ends. The amount may be hidden from addons, so nothing is
-- added up: the bar hangs off the end of the health fill, and whatever would stick out past a full bar is cut off. It sits
-- one level above the health bar (on the same level the bar's dark backing is painted over it), so names and numbers have
-- to be written on a frame three levels up or more.
--
-- Overheal: the same trick again. A second, red bar is hung "over" pixels (plus "inset") to the left, behind a window that
-- wide at the right end of the health bar. Only what would stick out past a full bar lands in the window, so the mark
-- grows with the amount wasted, up to the window's width, and nothing is ever compared. inset: how much of the right end
-- is covered (by a portrait)
function F.HealBar(health, width, over, inset)
    local clip = CreateFrame("Frame", nil, health)
    clip:SetAllPoints()
    clip:SetFrameLevel(health:GetFrameLevel() + 1)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local b = CreateFrame("StatusBar", nil, clip)
    b:SetFrameLevel(health:GetFrameLevel() + 1)
    b:SetStatusBarTexture(WHITE)
    b:SetStatusBarColor(0.45, 1, 0.55, 0.6)
    local fill = health:GetStatusBarTexture()
    b:SetPoint("TOPLEFT", fill, "TOPRIGHT")
    b:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT")
    if width then b:SetWidth(width) end         -- as wide as the health bar, so the two share one scale
    b:Hide()
    over, inset = over or 12, inset or 0
    local window = CreateFrame("Frame", nil, health)
    window:SetPoint("TOPRIGHT", health, "TOPRIGHT", -inset, 0)
    window:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", -inset, 0)
    window:SetWidth(over)
    window:SetFrameLevel(health:GetFrameLevel() + 2)
    if window.SetClipsChildren then window:SetClipsChildren(true) end
    local o = CreateFrame("StatusBar", nil, window)
    o:SetFrameLevel(health:GetFrameLevel() + 2)
    o:SetStatusBarTexture(WHITE)
    o:SetStatusBarColor(1, 0.3, 0.2, 0.9)
    o:SetPoint("TOPLEFT", fill, "TOPRIGHT", -(over + inset), 0)
    o:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", -(over + inset), 0)
    if width then o:SetWidth(width) end
    o:Hide()
    b.over = o
    health.heal = b
    return b
end

-- amount nil: nothing to show (switched off, dead, offline, or the game has no such call)
function F.ShowHeals(health, amount, hpMax)
    local b = health.heal
    if not b then return end
    if type(amount) ~= "nil" and type(hpMax) ~= "nil" then      -- type() is allowed on a hidden value
        b:SetMinMaxValues(0, hpMax)
        b:SetValue(amount)
        b:Show()
        b.over:SetMinMaxValues(0, hpMax)
        b.over:SetValue(amount)
        b.over:Show()
    else
        b:Hide()
        b.over:Hide()
    end
end

-- the face sits on a frame of its own, so fading it never touches the secure button under it
function F.MakeFace(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f.health = Bar(f)
    if F.TextureBar then F.TextureBar(f.health) end
    F.HealBar(f.health)
    f.power = Bar(f)
    f.power:SetStatusBarColor(0.15, 0.4, 0.95)

    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(f:GetFrameLevel() + 4)
    f.top = top
    f.readyCover = F.ReadyCover(f, 6)

    -- a light red outline round the square while something is attacking them (an outline, so the square itself is not covered)
    f.tint = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = top:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetColorTexture(1, 0.35, 0.35, 0.95)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(3)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(3)
        end
        t:Hide()
        f.tint[#f.tint + 1] = t
    end

    f.name = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("CENTER", 0, 8)
    f.name:SetWordWrap(false)
    f.state = top:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.state:SetPoint("BOTTOM", 0, 6)

    f.border = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = top:CreateTexture(nil, "BORDER")
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(2)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(2)
        end
        f.border[#f.border + 1] = t
    end

    f.spot = {}
    for spot, point in pairs(CORNER) do
        local t = top:CreateTexture(nil, "OVERLAY")
        local x = point:find("LEFT") and 2 or -2
        local y = point:find("TOP") and -2 or 2
        t:SetPoint(point, x, y)
        f.spot[spot] = t
    end
    local c = top:CreateTexture(nil, "OVERLAY")
    c:SetPoint("CENTER", 0, -6)
    f.spot.center = c
    -- missing class buffs: a small row along the bottom of the health bar
    f.missing = {}
    for i = 1, 4 do
        local t = top:CreateTexture(nil, "ARTWORK")
        t:Hide()
        f.missing[i] = t
    end
    return f
end

function F.SizeFace(f, db)
    local mana = db.mana and 4 or 0
    f.health:ClearAllPoints()
    f.health:SetPoint("TOPLEFT")
    f.health:SetPoint("BOTTOMRIGHT", 0, mana)
    f.power:ClearAllPoints()
    f.power:SetPoint("BOTTOMLEFT")
    f.power:SetPoint("BOTTOMRIGHT")
    f.power:SetHeight(4)
    f.power:SetShown(mana > 0)
    f.health.heal:SetWidth(db.width)
    f.health.heal.over:SetWidth(db.width)
    f.name:SetWidth(db.width - 6)
    local corner = math.max(7, math.floor(db.height * 0.24))
    for spot in pairs(CORNER) do f.spot[spot]:SetSize(corner, corner) end
    local middle = math.max(10, math.floor(db.height * 0.4))
    f.spot.center:SetSize(middle, middle)
    f.readySize = math.max(18, db.height - 4)
    f.missingSize = math.max(8, math.floor(db.height * 0.22))
    for _, t in ipairs(f.missing) do t:SetSize(f.missingSize, f.missingSize) end
end

-- icons: textures of the buffs to show, or nil
local function PaintMissing(f, icons)
    local n = icons and math.min(#icons, #f.missing) or 0
    local step = (f.missingSize or 9) + 1
    for i, t in ipairs(f.missing) do
        if i <= n then
            t:ClearAllPoints()
            t:SetPoint("BOTTOM", f.health, "BOTTOM", (i - (n + 1) / 2) * step, 1)
            t:SetTexture(icons[i])
            t:Show()
        else
            t:Hide()
        end
    end
end

local function PaintSpot(t, v)
    if not v then t:Hide(); return end
    if v.icon then
        t:SetTexture(v.icon)
        local c = v.coords
        if c then t:SetTexCoord(c[1], c[2], c[3], c[4]) else t:SetTexCoord(0, 1, 0, 1) end
    else
        t:SetTexCoord(0, 1, 0, 1)
        t:SetColorTexture(v.color[1], v.color[2], v.color[3], 1)
    end
    t:Show()
end

local function ClassColor(class, on)
    if on == false then return 0.35, 0.7, 0.35 end
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.35, 0.7, 0.35
end

-- a thin line along the top of the health bar. percent may be hidden: it is never compared then, only drawn
function F.PaintThreat(f, percent)
    local bar = f.threatLine
    if type(percent) == "nil" then
        if bar then bar:Hide() end
        return
    end
    if not bar then
        bar = CreateFrame("StatusBar", nil, f.health)
        bar:SetPoint("TOPLEFT", f.health, "TOPLEFT", 0, 0)
        bar:SetPoint("TOPRIGHT", f.health, "TOPRIGHT", 0, 0)
        bar:SetHeight(4)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetMinMaxValues(0, 100)
        local back = bar:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0, 0, 0, 0.7)
        local level = f.health.GetFrameLevel and f.health:GetFrameLevel()
        if type(level) == "number" then bar:SetFrameLevel(level + 3) end
        f.threatLine = bar
    end
    local r, g, b = 1, 0.6, 0.1
    if not F.Hidden(percent) then
        if percent >= 100 then r, g, b = 1, 0.1, 0.1
        elseif percent < 80 then r, g, b = 1, 0.9, 0.3 end
    end
    bar:SetStatusBarColor(r, g, b)
    bar:SetValue(percent)
    bar:Show()
end

-- d: what F.Read gives (or a sample for the preview)
function F.Paint(f, d, db)
    f.name:SetText(d.name)
    local r, g, b = ClassColor(d.class, db.classColor)
    if d.offline then r, g, b = 0.35, 0.35, 0.35 elseif d.dead then r, g, b = 0.4, 0.1, 0.1 end
    f.health:SetStatusBarColor(r * 0.75, g * 0.75, b * 0.75)
    if d.offline or d.dead then
        f.health:SetMinMaxValues(0, 1)
        f.health:SetValue(1)
    elseif type(d.hpMax) ~= "nil" and type(d.hp) ~= "nil" then      -- type() is allowed on a hidden value
        f.health:SetMinMaxValues(0, d.hpMax)       -- may be hidden values: the bar draws them anyway
        f.health:SetValue(d.hp)
    end
    -- the amount is never tested with and/or: it may be hidden
    if db.heals ~= false and not d.offline and not d.dead then F.ShowHeals(f.health, d.heals, d.hpMax)
    else F.ShowHeals(f.health, nil) end
    local res = db.resComing and d.res and d.dead and not d.offline and true or false
    f.state:SetText(d.offline and "offline" or (res and "res coming" or (d.dead and "dead" or "")))
    -- tank mode: only a mob on someone who should not have it counts, and it shows in the whole bar
    local loose = db.tankMode and d.aggro and not d.me and d.role ~= "TANK" and not d.dead and not d.offline and true or false
    if loose then f.health:SetStatusBarColor(0.95, 0.12, 0.08) end
    local outline = db.aggroTint ~= false and d.aggro and not d.dead and not d.offline and true or false
    if db.tankMode then outline = loose end
    if d.dead or d.offline then F.PaintThreat(f, nil) else F.PaintThreat(f, d.threat) end
    for _, t in ipairs(f.tint) do t:SetShown(outline) end
    f.tint.shown = outline

    local showMana = db.mana and type(d.mpMax) ~= "nil" and type(d.mp) ~= "nil" and not d.offline
    if showMana then
        f.power:SetMinMaxValues(0, d.mpMax)
        f.power:SetValue(d.mp)
    else
        f.power:SetMinMaxValues(0, 1)
        f.power:SetValue(0)
    end

    -- a debuff in the middle, or "dead" and "offline", matter more than a missing buff
    local busy = d.dead or d.offline or F.Status(db.spots.center, d) ~= nil
    PaintMissing(f, db.missingBuffs and not busy and d.missing or nil)

    -- noCover: the options' sample square, which has everything else to show
    local covered = not db.noCover and F.ShowReady(f.readyCover, d.ready, f.readySize or 32)
    if db.noCover then f.readyCover:Hide() end

    for _, spot in ipairs(F.SPOTS) do
        local v = F.Status(db.spots[spot], d)
        -- the small tick would only double the big one
        if covered and db.spots[spot] == "ready" and spot ~= "border" then v = nil end
        if spot == "border" then
            for _, t in ipairs(f.border) do
                if v then t:SetColorTexture(v.color[1], v.color[2], v.color[3], 1) else t:SetColorTexture(0, 0, 0, 1) end
            end
        else
            -- a res on the way takes the middle: nobody else need cast one
            if spot == "center" and res then v = { icon = F.RES_ICON } end
            PaintSpot(f.spot[spot], v)
        end
    end
end

-- fade a unit that is out of range; the answer may be hidden, in which case the game does the fading
function F.Range(f, unit, db)
    if not (db.rangeFade and UnitInRange) or (UnitIsUnit and F.Hidden(UnitIsUnit(unit, "player")) == false and UnitIsUnit(unit, "player")) then
        f:SetAlpha(1)
        return
    end
    local ok, inRange, checked = pcall(UnitInRange, unit)
    if not ok then f:SetAlpha(1); return end
    if F.Hidden(inRange) then
        if f.SetAlphaFromBoolean then f:SetAlphaFromBoolean(inRange, 1, 0.4) else f:SetAlpha(1) end
    elseif not F.Hidden(checked) and checked and not inRange then
        f:SetAlpha(0.4)
    else
        f:SetAlpha(1)
    end
end
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Face.lua"] = true end end
