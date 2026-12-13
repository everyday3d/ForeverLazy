-- Tipple's look: a dark frosted panel with rounded corners and a thin edge, a bright line along the top and a soft glow under it.
-- The line and glow take a colour from what I point at: an item's quality, a player's class, a creature's attitude.
local ADDON, ns = ...
local addon = ns.tipple

local TIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "ItemRefShoppingTooltip1",
               "ItemRefShoppingTooltip2", "EmbeddedItemTooltip" }
local ACCENT = { 0.20, 0.84, 0.75 }
local WHITE = "Interface\\Buttons\\WHITE8X8"
local MEDIA = "Interface\\AddOns\\ForeverLazy\\media\\tipple\\"
local ROUND = 8             -- how far the corners curve
-- one quarter is drawn; the other three are it, mirrored
local CORNERS = { { "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 }, { "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 } }
local dressed = {}          -- tooltip -> my textures

local function Secret(v) return _G.issecretvalue and _G.issecretvalue(v) or false end

-- GlassSkin already dresses the tooltips: two looks on top of each other help nobody
function addon.LookTaken()
    if not addon.Loaded("GlassSkin") then return false end
    local db = _G.GlassSkinDB
    return not (db and db.windows and db.windows.tooltips == false)
end
local function Wanted() return addon.IsOn("look") and not addon.Quiet() and not addon.LookTaken() end

-- the colour for an item quality, a class or an attitude; nil means my own teal
function addon.TipColour(kind, value)
    if value == nil or Secret(value) then return nil end
    local c
    if kind == "quality" then c = value >= 2 and _G.ITEM_QUALITY_COLORS and _G.ITEM_QUALITY_COLORS[value]
    elseif kind == "class" then c = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[value]
    elseif kind == "reaction" then c = _G.FACTION_BAR_COLORS and _G.FACTION_BAR_COLORS[value] end
    if c then return c.r, c.g, c.b end
end

local function Paint(tip, r, g, b)
    local my = dressed[tip]
    if not my then return end
    local own = not r or not addon.IsOn("edges")
    if own then r, g, b = ACCENT[1], ACCENT[2], ACCENT[3] end
    my.top:SetColorTexture(r, g, b, 0.95)
    local edge = own and 0.22 or 0.45
    for _, side in ipairs(my.sides) do side:SetColorTexture(r, g, b, edge) end
    for i, arc in ipairs(my.arcs) do arc:SetVertexColor(r, g, b, i <= 2 and 0.95 or edge) end
    -- the glow comes in two bands, so it stays inside the curve
    local strong = own and 0.10 or 0.22
    local function Glow(t, low, high)
        if t.SetGradient and CreateColor then
            t:SetColorTexture(1, 1, 1, 1)
            t:SetGradient("VERTICAL", CreateColor(r, g, b, low), CreateColor(r, g, b, high))
        else
            t:SetColorTexture(r, g, b, (low + high) / 2)
        end
    end
    Glow(my.glowTop, strong * 0.8, strong)
    Glow(my.glow, 0, strong * 0.8)
end
local function HideGameArt(tip)
    if not (dressed[tip] and Wanted()) then return end
    if tip.NineSlice then tip.NineSlice:SetAlpha(0) end
end

local function Dress(tip)
    if dressed[tip] then return dressed[tip] end
    if not tip.CreateTexture then return nil end
    local my = {}
    local function Tex(layer, sub)
        local t = tip:CreateTexture(nil, layer, nil, sub)
        my[#my + 1] = t
        return t
    end
    -- a strip between two points, pulled in from each by (x, y)
    local function Strip(layer, sub, a, ax, ay, b, bx, by)
        local t = Tex(layer, sub)
        t:SetPoint(a, ax, ay); t:SetPoint(b, bx, by)
        return t
    end
    local function Corner(file, layer, sub, spot)
        local t = Tex(layer, sub)
        t:SetTexture(MEDIA .. file)
        t:SetTexCoord(spot[2], spot[3], spot[4], spot[5])
        t:SetSize(ROUND, ROUND)
        t:SetPoint(spot[1])
        return t
    end
    -- the panel: a middle band, a strip above and below it, and four round corners
    my.ground = {
        Strip("BACKGROUND", -8, "TOPLEFT", 0, -ROUND, "BOTTOMRIGHT", 0, ROUND),
        Strip("BACKGROUND", -8, "TOPLEFT", ROUND, 0, "TOPRIGHT", -ROUND, 0),
        Strip("BACKGROUND", -8, "BOTTOMLEFT", ROUND, 0, "BOTTOMRIGHT", -ROUND, 0),
    }
    my.ground[2]:SetHeight(ROUND); my.ground[3]:SetHeight(ROUND)
    for _, t in ipairs(my.ground) do t:SetColorTexture(0.040, 0.052, 0.078, 0.93) end
    for _, spot in ipairs(CORNERS) do
        Corner("corner", "BACKGROUND", -8, spot):SetVertexColor(0.040, 0.052, 0.078, 0.93)
    end
    my.glowTop = Strip("BACKGROUND", -7, "TOPLEFT", ROUND, -2, "TOPRIGHT", -ROUND, -2)
    my.glowTop:SetHeight(ROUND - 2)
    my.glow = Strip("BACKGROUND", -7, "TOPLEFT", 1, -ROUND, "TOPRIGHT", -1, -ROUND)
    my.glow:SetHeight(34 - ROUND)
    my.sides = { Strip("BORDER", 0, "TOPLEFT", 0, -ROUND, "BOTTOMLEFT", 0, ROUND),
                 Strip("BORDER", 0, "TOPRIGHT", 0, -ROUND, "BOTTOMRIGHT", 0, ROUND),
                 Strip("BORDER", 0, "BOTTOMLEFT", ROUND, 0, "BOTTOMRIGHT", -ROUND, 0) }
    my.sides[1]:SetWidth(1); my.sides[2]:SetWidth(1); my.sides[3]:SetHeight(1)
    my.top = Strip("BORDER", 1, "TOPLEFT", ROUND, 0, "TOPRIGHT", -ROUND, 0)
    my.top:SetHeight(2)
    -- the top two arcs carry the bright line round the corner
    my.arcs = {}
    for i, spot in ipairs(CORNERS) do my.arcs[i] = Corner(i <= 2 and "lip" or "rim", "BORDER", 1, spot) end    dressed[tip] = my
    Paint(tip)
    return my
end

local function Show(tip, on)
    local my = dressed[tip]
    if not my then return end
    for _, t in ipairs(my) do if on then t:Show() else t:Hide() end end
    if tip.NineSlice then tip.NineSlice:SetAlpha(on and 0 or 1) end
end

local barWas           -- the health bar under a tooltip, as the game had it
local function Bar(on)
    local bar = _G.GameTooltipStatusBar
    if not (bar and bar.SetStatusBarTexture) then return end
    if on then
        if not barWas then
            local t = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
            barWas = { texture = t and t.GetTexture and t:GetTexture(), height = bar.GetHeight and bar:GetHeight() }
        end
        bar:SetStatusBarTexture(WHITE); bar:SetHeight(4)
    elseif barWas then
        if barWas.texture then bar:SetStatusBarTexture(barWas.texture) end
        if barWas.height and barWas.height > 0 then bar:SetHeight(barWas.height) end
        barWas = nil
    end
end

local hooked = false
local function ItemColour(tip, data)
    local id = data and data.id
    if not id and tip.GetItem then
        local _, link = tip:GetItem()
        id = link and not Secret(link) and tonumber(link:match("item:(%d+)"))
    end
    if not id or Secret(id) then return end
    local get = C_Item and C_Item.GetItemQualityByID
    local quality
    if get then quality = get(id) elseif GetItemInfo then quality = select(3, GetItemInfo(id)) end
    Paint(tip, addon.TipColour("quality", quality))
end

local function UnitColour(tip)
    if not tip.GetUnit then return end
    local _, unit = tip:GetUnit()
    if Secret(unit) then unit = nil end
    unit = unit or "mouseover"
    if not UnitExists(unit) then return end
    local player = UnitIsPlayer(unit)
    if Secret(player) then return end
    if player then Paint(tip, addon.TipColour("class", select(2, UnitClass(unit))))
    else Paint(tip, addon.TipColour("reaction", UnitReaction and UnitReaction(unit, "player"))) end
end

local function Hook()
    if hooked then return end
    hooked = true
    for tip in pairs(dressed) do
        if tip.HookScript then
            pcall(tip.HookScript, tip, "OnShow", HideGameArt)
            pcall(tip.HookScript, tip, "OnTooltipCleared", function(self) Paint(self) end)
        end
    end
    local types = Enum and Enum.TooltipDataType
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and types then
        pcall(TooltipDataProcessor.AddTooltipPostCall, types.Item, function(tip, data) pcall(ItemColour, tip, data) end)
        pcall(TooltipDataProcessor.AddTooltipPostCall, types.Unit, function(tip) pcall(UnitColour, tip) end)
    else
        for tip in pairs(dressed) do
            pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self) pcall(ItemColour, self) end)
            pcall(tip.HookScript, tip, "OnTooltipSetUnit", function(self) pcall(UnitColour, self) end)
        end
    end
    -- the game puts its own border back whenever it restyles a tooltip
    if hooksecurefunc and _G.SharedTooltip_SetBackdropStyle then
        pcall(hooksecurefunc, "SharedTooltip_SetBackdropStyle", function(tip) HideGameArt(tip) end)
    end
end

function addon.ApplyLook()
    local on = Wanted()
    for _, name in ipairs(TIPS) do
        local tip = _G[name]
        if tip then
            if on then Dress(tip) end
            Show(tip, on)
            if on then Paint(tip) end
        end
    end
    if on then Hook() end
    Bar(on)
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["TipGlass.lua"] = true end end
