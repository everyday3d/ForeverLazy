-- The looks for LazyBars: a tray behind each bar, a frame round each button and ornaments at the ends of wide bars.
-- Same names as the Pillbox UF skins. Classic is the game's own button art with no tray. Pictures: tools/make_bar_skins.ps1
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local Print = addon.Print

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local GROW = 10          -- how far the tray reaches past the bar

addon.BARSKINS = {
    { key = "classic", name = "Classic" },
    { key = "capsule", name = "Liquid capsule", round = true, slice = 63 / 128 },
    { key = "royal", name = "Royal gryphon", ends = true },
    { key = "dragon", name = "Dragonfire", ends = true },
    { key = "tavern", name = "Tavern oak", ends = true },
    { key = "frost", name = "Frostbound", ends = true },
    { key = "arcane", name = "Arcane", round = true, slice = 63 / 128, ends = true },
}

local function Find(key)
    for i, s in ipairs(addon.BARSKINS) do
        if s.key == key or s.name:lower() == key then return s, i end
    end
    return addon.BARSKINS[1], 1
end

function addon.BarSkinName(key) return Find(key or (addon.GetDB() and addon.GetDB().barsSkin)).name end

function addon.BarSkinNext(back)
    local db = addon.GetDB()
    local _, i = Find(db.barsSkin)
    local s = addon.BARSKINS[(i - 1 + (back and -1 or 1)) % #addon.BARSKINS + 1]
    db.barsSkin = s.key ~= "classic" and s.key or nil
    if addon.BarsRefresh then addon.BarsRefresh() end
end

function addon.BarSkinPick(name)
    local names = {}
    for _, s in ipairs(addon.BARSKINS) do
        names[#names + 1] = s.key
        if name and name ~= "" and (s.key == name or s.name:lower() == name) then
            addon.GetDB().barsSkin = s.key ~= "classic" and s.key or nil
            Print(L("bar skin: ") .. s.name)
            return true
        end
    end
    Print(L("bar skin: ") .. addon.BarSkinName() .. ". /lazy bars skin <" .. table.concat(names, "|") .. ">")
    return false
end

-- the nine pieces of the tray: texture cut at k from each side, corners drawn d wide
local function Tray(f, s)
    local t = f.tray
    if not t then
        t = {}
        for i = 1, 9 do t[i] = f:CreateTexture(nil, "BACKGROUND") end
        f.tray = t
    end
    local w, h = f:GetWidth() + GROW * 2, f:GetHeight() + GROW * 2
    local k = s.slice or 0.375
    local d = s.slice and math.min(w, h) / 2 or math.min(23, w / 2, h / 2)
    local u = { 0, k, 1 - k, 1 }
    local xs = { -GROW, -GROW + d, -GROW + w - d, -GROW + w }
    local ys = { -GROW, -GROW + d, -GROW + h - d, -GROW + h }
    for row = 1, 3 do
        for col = 1, 3 do
            local piece = t[(row - 1) * 3 + col]
            local pw, ph = xs[col + 1] - xs[col], ys[row + 1] - ys[row]
            if pw > 0.01 and ph > 0.01 then
                piece:SetTexture(MEDIA .. "bar_" .. s.key .. "_tray.tga")
                piece:SetTexCoord(u[col], u[col + 1], u[row], u[row + 1])
                piece:ClearAllPoints()
                piece:SetPoint("TOPLEFT", f, "TOPLEFT", xs[col], -ys[row])
                piece:SetSize(pw, ph)
                piece:Show()
            else
                piece:Hide()
            end
        end
    end
end

local function Ends(f, s)
    local wide = s.ends and (f.cols or 1) > (f.rows or 1) and (f.rows or 1) <= 3
    if not wide then
        if f.ends then f.ends[1]:Hide(); f.ends[2]:Hide() end
        return
    end
    if not f.ends then f.ends = { f:CreateTexture(nil, "BORDER"), f:CreateTexture(nil, "BORDER") } end
    local size = math.min((f:GetHeight() + GROW * 2) * 1.25, 90)
    for i, tex in ipairs(f.ends) do
        tex:SetTexture(MEDIA .. "bar_" .. s.key .. "_end.tga")
        tex:SetSize(size, size)
        tex:ClearAllPoints()
        if i == 1 then
            tex:SetTexCoord(0, 1, 0, 1)
            tex:SetPoint("RIGHT", f, "LEFT", -GROW + 10, 0)
        else
            tex:SetTexCoord(1, 0, 0, 1)
            tex:SetPoint("LEFT", f, "RIGHT", GROW - 10, 0)
        end
        tex:Show()
    end
end

local function Quiet(texture, alpha)
    if texture and texture.SetAlpha then texture:SetAlpha(alpha) end
end

local function Pieces(b)
    local list = {}
    for _, get in ipairs({ "GetHighlightTexture", "GetPushedTexture", "GetCheckedTexture" }) do
        local tex = b[get] and b[get](b)
        if tex then list[#list + 1] = tex end
    end
    if b.icon then list[#list + 1] = b.icon end
    return list
end

local function Round(b, on)
    local art = b.lazyArt
    if on == (art.round == true) then return end
    if on then
        if not art.mask then
            art.mask = b:CreateMaskTexture()
            art.mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            art.mask:SetPoint("TOPLEFT", b.icon, "TOPLEFT", 1, -1)
            art.mask:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", -1, 1)
        end
        if b.IconMask then pcall(b.icon.RemoveMaskTexture, b.icon, b.IconMask) end
        for _, tex in ipairs(Pieces(b)) do pcall(tex.AddMaskTexture, tex, art.mask) end
        if b.cooldown and b.cooldown.SetSwipeTexture then b.cooldown:SetSwipeTexture(CIRCLE) end
        if b.lazyCooldown and b.lazyCooldown.SetSwipeTexture then b.lazyCooldown:SetSwipeTexture(CIRCLE) end
    else
        for _, tex in ipairs(Pieces(b)) do pcall(tex.RemoveMaskTexture, tex, art.mask) end
        if b.IconMask then pcall(b.icon.AddMaskTexture, b.icon, b.IconMask) end
        if b.cooldown and b.cooldown.SetSwipeTexture then b.cooldown:SetSwipeTexture("Interface\\Buttons\\WHITE8X8") end
        if b.lazyCooldown and b.lazyCooldown.SetSwipeTexture then b.lazyCooldown:SetSwipeTexture("Interface\\Buttons\\WHITE8X8") end
    end
    if b.cooldown and b.cooldown.SetSwipeColor then b.cooldown:SetSwipeColor(0, 0, 0, 0.7) end
    if b.lazyCooldown and b.lazyCooldown.SetSwipeColor then b.lazyCooldown:SetSwipeColor(0, 0, 0, 0.7) end
    art.round = on
end

local function Button(b, s)
    -- a button Masque styles (its group switched on there) is left to Masque
    if b.lazyMasque and not (b.lazyMasque.db and b.lazyMasque.db.Disabled) then return end
    if s.key == "classic" and not b.lazyArt then return end          -- never touched: leave the game's art alone
    b.lazyArt = b.lazyArt or {}
    local art = b.lazyArt
    local classic = s.key == "classic"
    Quiet(b.GetNormalTexture and b:GetNormalTexture(), classic and 1 or 0)
    Quiet(b.SlotBackground, classic and 1 or 0)
    Quiet(b.SlotArt, classic and 1 or 0)
    if not art.ring then art.ring = b:CreateTexture(nil, "OVERLAY", nil, -1) end
    if classic then
        art.ring:Hide()
    else
        local out = b:GetWidth() * 3 / 45
        art.ring:ClearAllPoints()
        art.ring:SetPoint("TOPLEFT", b, "TOPLEFT", -out, out)
        art.ring:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", out, -out)
        art.ring:SetTexture(MEDIA .. "bar_" .. s.key .. "_button.tga")
        art.ring:Show()
    end
    if b.icon and b.CreateMaskTexture then Round(b, (not classic and s.round) and true or false) end
end

function addon.BarSkinApply(f)
    local s = Find(addon.GetDB().barsSkin)
    if s.key == "classic" then
        if f.tray then for _, piece in ipairs(f.tray) do piece:Hide() end end
        if f.ends then f.ends[1]:Hide(); f.ends[2]:Hide() end
    else
        Tray(f, s)
        Ends(f, s)
    end
    for _, b in ipairs(f.buttons) do Button(b, s) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["BarSkins.lua"] = true end end
