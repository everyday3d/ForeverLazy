-- Made from PillboxUF\CraftLooks.lua by tools/sync_pillbox.ps1: change it there, not here.
-- The professions' cast bars: what I craft or gather wears its trade's strip, shown as far as the cast has got, with the
-- trade's tool working at the edge of it. Only pictures on my own bar. Drawn by tools/make_craft_art.ps1.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local A = F.ArtKit

-- look: the colours and drifting bit (CastLooks does those). how: the tool's way of moving. spark: flies off the edge
local function T(dark, mid, hi, bit, drift, how, spark)
    local look = A.Look(dark, mid, hi, "dot", bit, drift)
    look.how, look.spark = how, spark
    return look
end
local TRADES = {
    smithing    = T("2a1208", "c85a20", "ffe08a", "dot", "twinkle", "strike", "ffd27a"),
    alchemy     = T("06281a", "2c9a58", "d2ffe2", "bubble", "rise", "tip"),
    cooking     = T("2e1606", "c9702a", "ffe0b0", "smoke", "rise", "stir"),
    tailoring   = T("2c2012", "b79f73", "fff4d6", "star", "twinkle", "stitch"),
    engineering = T("241a04", "d6a83c", "fbe7a2", "dot", "twinkle", "gears", "ff9c2e"),
    mining      = T("15171d", "b87040", "ffc290", "dot", "twinkle", "strike", "c9ced8"),
    herbalism   = T("0c2008", "5fb84a", "e6ffd0", "leaf", "rise", "sway"),
    skinning    = T("2a1a10", "c99a6b", "fbe3d4", "dot", "twinkle", "saw"),
    leather     = T("241206", "a86f3c", "f0d9ac", "dot", "twinkle", "stitch"),
    enchanting  = T("140a34", "8a5ce0", "f3e8ff", "star", "rise", "float", "e8d6ff"),
    firstaid    = T("2c2826", "c8b8a0", "ffffff", "cross", "rise", "spin"),
    fishing     = T("06202f", "2a8ac0", "d0f0ff", "bubble", "rise", "bob"),
}
for key, look in pairs(TRADES) do look.craft = key end

-- a profession by the name of its own spell (rank 1's id gives the name in my language)
local NAMES = {
    { 2018, "Blacksmithing", "smithing" }, { 2259, "Alchemy", "alchemy" }, { 2550, "Cooking", "cooking" },
    { 3908, "Tailoring", "tailoring" }, { 4036, "Engineering", "engineering" }, { 2575, "Mining", "mining" },
    { 2366, "Herbalism", "herbalism" }, { 2366, "Herb Gathering", "herbalism" }, { 8613, "Skinning", "skinning" },
    { 2108, "Leatherworking", "leather" }, { 7411, "Enchanting", "enchanting" }, { 3273, "First Aid", "firstaid" },
    { 7620, "Fishing", "fishing" },
}
-- the casts that are a gathering (or a bandaging) by themselves, with no profession window open
local DIRECT = { Mining = true, ["Herb Gathering"] = true, Skinning = true, Fishing = true, ["First Aid"] = true }

local byName, direct
local function Learn()
    if byName then return end
    byName, direct = {}, {}
    for _, n in ipairs(NAMES) do
        local mine
        if C_Spell and C_Spell.GetSpellName then local ok, v = pcall(C_Spell.GetSpellName, n[1]); mine = ok and v or nil end
        if not mine and GetSpellInfo then local ok, v = pcall(GetSpellInfo, n[1]); mine = ok and v or nil end
        byName[n[2]] = n[3]
        if DIRECT[n[2]] then direct[n[2]] = n[3] end
        if mine then
            byName[mine] = n[3]
            if DIRECT[n[2]] then direct[mine] = n[3] end
        end
    end
end

-- the profession whose window is open: that is what I am making something with
local function Open()
    local function Named(fn, pick)
        if not fn then return nil end
        local ok, a = pcall(fn)
        if not ok or F.Hidden(a) then return nil end
        if pick and type(a) == "table" then a = a[pick] end
        return type(a) == "string" and byName[a] or nil
    end
    local T_ = C_TradeSkillUI
    return Named(T_ and T_.GetBaseProfessionInfo, "professionName") or Named(GetTradeSkillLine) or Named(GetCraftDisplaySkillLine)
end

-- the look for a cast, or nothing when it is no profession's. made: the game says this cast is me making something
function F.CraftLook(name, made)
    if not name or F.Hidden(name) then return nil end
    Learn()
    local key = direct[name]
    if not key and made and not F.Hidden(made) then key = Open() end
    return key and TRADES[key]
end

local function Picture(parent, layer, sub)
    return parent:CreateTexture(nil, layer, nil, sub)
end

local function Parts(bar)
    if bar.craft then return bar.craft end
    local c = {}
    c.ahead = Picture(bar, "ARTWORK")                                 -- under the fill: what is still to do
    c.strip = Picture(bar.fill, "ARTWORK", 1)
    c.tool = Picture(bar.top, "ARTWORK", 3)
    c.tool2 = Picture(bar.top, "ARTWORK", 4)
    c.sparks = {}
    for i = 1, 8 do c.sparks[i] = Picture(bar.top, "OVERLAY"); c.sparks[i]:SetTexture(MEDIA .. "cast_dot.tga") end
    bar.craft = c
    return c
end

local function Show(c, on)
    c.strip:SetShown(on); c.tool:SetShown(on); c.ahead:SetShown(false); c.tool2:SetShown(false)
    for _, s in ipairs(c.sparks) do s:SetShown(false) end
end

-- dress the bar for a trade, or (no key) take the trade's things off it again
function F.CraftWear(bar, key)
    local look = key and TRADES[key]
    if not look then
        if bar.craft then
            Show(bar.craft, false)
            for _, s in ipairs(bar.fill.shapes) do s:Show() end
        end
        bar.craftKey = nil
        return
    end
    local c = Parts(bar)
    bar.craftKey = key
    for _, s in ipairs(bar.fill.shapes) do s:Hide() end
    Show(c, true)
    c.strip:SetTexture(MEDIA .. "craft_" .. key .. ".tga")
    c.strip:ClearAllPoints(); c.strip:SetPoint("LEFT", bar.fill, "LEFT", 0, 0); c.strip:SetSize(bar.iw, bar.ih)
    if key == "skinning" then
        c.ahead:SetTexture(MEDIA .. "craft_fur.tga")
        c.ahead:ClearAllPoints(); c.ahead:SetPoint("TOPLEFT", bar, "TOPLEFT", 3, -3); c.ahead:SetSize(bar.iw, bar.ih)
        c.ahead:Show()
    end
    c.tool:SetTexture(MEDIA .. "craft_tool_" .. key .. ".tga")
    if look.how == "gears" then c.tool2:SetTexture(MEDIA .. "craft_tool_engineering2.tga"); c.tool2:Show() end
    if look.spark then
        local r, g, b = A.RGB(look.spark)
        for _, s in ipairs(c.sparks) do s:SetVertexColor(r, g, b, 1); s:Show() end
    end
end

-- the tool's moment: how far off the edge across and up, how far turned, and its size against the bar's height
local function Move(how, t)
    if how == "strike" then
        local beat = (t * 1.6) % 1
        return 12, -2, beat < 0.12 and 1.45 - beat * 12 or math.min(1, (beat - 0.12) * 1.8) * 1.45, 1.8
    elseif how == "tip" then return 8, 4, 0.5 + math.sin(t * 3) * 0.25, 1.3
    elseif how == "stir" then return 6 + math.cos(t * 5) * 5, 4, math.sin(t * 5) * 0.3, 1.6
    elseif how == "stitch" then return 2, math.sin(t * 9) * 7, 0, 1.4
    elseif how == "gears" then return 0, 0, -t * 2.4, 1.25
    elseif how == "sway" then return 2, 1, math.sin(t * 2.5) * 0.25, 1.35
    elseif how == "saw" then return 6 + math.sin(t * 9) * 4, math.sin(t * 9) * 2, -1.1, 1.6
    elseif how == "float" then return 6, math.sin(t * 2.5) * 4, math.sin(t * 1.7) * 0.2, 1.3
    elseif how == "spin" then return 4, 0, -t * 3.8, 1.2
    end
    return 8, math.sin(t * 3) * 3, math.sin(t * 2.2) * 0.2, 1.3          -- bob
end

function F.CraftDraw(bar, share, now)
    local key = bar.craftKey
    if not key then return end
    local c, look = bar.craft, TRADES[key]
    local edge = 3 + math.max(1, bar.iw * share)
    local x, y, turn, big = Move(look.how, now)
    local size = bar.ih * big
    c.tool:SetSize(size, size)
    c.tool:ClearAllPoints(); c.tool:SetPoint("CENTER", bar, "LEFT", edge + x, y)
    c.tool:SetRotation(turn)
    if look.how == "gears" then
        c.tool2:SetSize(size * 0.68, size * 0.68)
        c.tool2:ClearAllPoints(); c.tool2:SetPoint("CENTER", bar, "LEFT", edge + size * 0.62, size * 0.42)
        c.tool2:SetRotation(now * 3.9 + 0.3)
    end
    if not look.spark then return end
    -- sparks leave the edge in a fan and drop; each blow (or tick) starts them again
    local beat = (now * (look.how == "gears" and 4 or 1.6)) % 1
    for i, s in ipairs(c.sparks) do
        local a = 0.35 + i * 0.3
        local far = beat * (18 + (i * 7) % 16)
        s:ClearAllPoints()
        s:SetPoint("CENTER", bar, "LEFT", edge + math.cos(a) * far, math.sin(a) * far - beat * beat * 22)
        s:SetSize(7, 7)
        s:SetAlpha(math.max(0, 1 - beat * 1.6))
    end
end
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\CraftLooks.lua"] = true end end
