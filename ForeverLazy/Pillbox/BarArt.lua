-- Made from PillboxUF\BarArt.lua by tools/sync_pillbox.ps1: change it there, not here.
-- The same moving art elsewhere: the breath, fatigue and feign death bars (in place of the game's plain ones), bubbles,
-- embers and sparks on the mana, rage and energy bars, and drifting stars on the level up and new record cards.
-- The drawing comes from CastLooks.lua. Everything here is only for show: nothing casts, clicks or hooks the game.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F
local Kit = F.ArtKit
local MEDIA, L = Kit.MEDIA, Kit.Look

F.DEFAULTS.mirrorFancy, F.DEFAULTS.powerArt = true, true
F.DEFAULTS.mirrorX, F.DEFAULTS.mirrorY = -130, 300

local WIDE, TALL = 260, 26

--------------------------------------------------------------------------------
-- Breath, fatigue, feign death
--------------------------------------------------------------------------------
local MIRRORS = {
    BREATH = { name = "Breath", look = L("062c48", "1478b8", "c8f4ff", "wave", "bubble", "rise") },
    EXHAUSTION = { name = "Fatigue", look = L("1a1408", "7a6830", "e0d0a0", "smoke", "dot", "rise") },
    FEIGNDEATH = { name = "Feign death", look = L("221418", "804050", "f0c0c8", "skull", "smoke", "rise") },
}
F.MIRRORS = MIRRORS

local live = {}          -- which -> { value, max, scale, at, paused, label }
local bars = {}          -- place in the stack -> bar

local function Plain(v) return type(v) == "number" and not F.Hidden(v) end

local function On() return F.running ~= false and F.DB().mirrorFancy ~= false end

-- the game's own bars are only made see-through, and only while mine stand in for them
local faded = false
local function GameBars(hide)
    if faded == hide then return end
    faded = hide
    for _, name in ipairs({ "MirrorTimerContainer", "MirrorTimer1", "MirrorTimer2", "MirrorTimer3" }) do
        local g = _G[name]
        if g and g.SetAlpha then g:SetAlpha(hide and 0 or 1) end
    end
end

local function Place(i)
    local b = bars[i]
    if b then return b end
    b = Kit.Make("PillboxUF_MirrorBar" .. i)
    Kit.Fit(b, WIDE, TALL)
    b.icon:Hide()
    b:SetFrameStrata("MEDIUM")
    b.name:SetPoint("LEFT", b, "LEFT", 12, 0)
    b.time:SetPoint("RIGHT", b, "RIGHT", -10, 0)
    if i == 1 then
        if F.Draggable then F.Draggable(b, b, "mirrorX", "mirrorY") end
        b:SetPoint("TOPLEFT", UIParent, "CENTER", F.DB().mirrorX, F.DB().mirrorY)
    else
        b:SetPoint("TOP", Place(i - 1), "BOTTOM", 0, -4)
    end
    b:EnableMouse(false)
    b:Hide()
    bars[i] = b
    return b
end

-- what is left, in thousandths of a second: from the game, else counted on from the start
local function Left(which, t, now)
    if GetMirrorTimerProgress then
        local ok, v = pcall(GetMirrorTimerProgress, which)
        if ok and Plain(v) then return math.max(0, v) end
    end
    if t.paused then return t.value end
    return math.max(0, math.min(t.max, t.value + t.scale * (now - t.at) * 1000))
end

local driver = CreateFrame("Frame")
driver:Hide()

local function Paint()
    local now, i = GetTime(), 0
    for _, which in ipairs({ "BREATH", "EXHAUSTION", "FEIGNDEATH" }) do
        local t = live[which]
        if t then
            i = i + 1
            local b, look = Place(i), MIRRORS[which].look
            if b.wears ~= which then
                b.wears = which
                Kit.Wear(b, look)
                Kit.Words(b, t.label or MIRRORS[which].name, WIDE - 70)
            end
            local left = Left(which, t, now)
            local share = math.max(0, math.min(1, left / t.max))
            local low = share < 0.25 and math.sin(now * 8) > 0          -- running out: it beats red
            b:SetBackdropColor(low and 0.45 or 0.08, low and 0.03 or 0.11, low and 0.03 or 0.14, 0.95)
            b.time:SetText(string.format("%d", math.ceil(left / 1000)))
            b:Show()
            Kit.Draw(b, share, now)
        end
    end
    for n = i + 1, #bars do bars[n].wears = nil; bars[n]:Hide() end
    GameBars(i > 0)
    driver:SetShown(i > 0)
end
driver:SetScript("OnUpdate", Paint)

local function Start(which, value, max, scale, paused, label)
    if not (On() and MIRRORS[which]) then return end
    -- hidden numbers cannot be drawn: the game's own bar stays
    if not (Plain(value) and Plain(max) and max > 0 and Plain(scale)) then return end
    if type(label) ~= "string" or F.Hidden(label) then label = nil end
    live[which] = { value = value, max = max, scale = scale, at = GetTime(), paused = Plain(paused) and paused > 0 or false, label = label }
    for _, b in ipairs(bars) do b.wears = nil end
    Paint()
end

local function Stop(which)
    if live[which] then live[which] = nil; Paint() end
end

F.On("MIRROR_TIMER_START", function(_, ...) Start(...) end)
F.On("MIRROR_TIMER_STOP", function(_, which) Stop(which) end)
F.On("PLAYER_ENTERING_WORLD", function() for which in pairs(live) do live[which] = nil end; Paint() end)

--------------------------------------------------------------------------------
-- Mana, rage, energy
--------------------------------------------------------------------------------
local POWERS = {
    MANA = { bit = "bubble", hi = { 0.75, 0.93, 1 }, move = "rise" },
    RAGE = { bit = "flame", hi = { 1, 0.62, 0.2 }, move = "rise" },
    ENERGY = { bit = "bolt", hi = { 1, 1, 0.75 }, move = "twinkle" },
    FOCUS = { bit = "arrow", hi = { 1, 0.85, 0.55 }, move = "fly" },
}
F.POWERS = POWERS
local BITS = 9

-- the bits are drawn on the bar itself, under its numbers, and masked to the filled part: the game moves that mask
-- with the fill, so no amount is ever read (they can be hidden)
local function Dress(f)
    local power = f.power
    if f.powerArt then return f.powerArt end
    local fillTex = power.GetStatusBarTexture and power:GetStatusBarTexture()
    if not (fillTex and power.CreateMaskTexture) then return nil end
    local art = { bits = {} }
    local mask = power:CreateMaskTexture()
    mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(fillTex)
    local pill = power:CreateMaskTexture()          -- and to the pill shape, at the rounded end
    pill:SetTexture(MEDIA .. (f.spec.right and "pill_left.tga" or "pill.tga"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    pill:SetAllPoints(f.body)
    for i = 1, BITS do
        local t = power:CreateTexture(nil, "ARTWORK", nil, 3)
        t:AddMaskTexture(mask)
        t:AddMaskTexture(pill)
        t:Hide()
        art.bits[i] = t
    end
    art.driver = CreateFrame("Frame", nil, power)          -- it only runs while the bar shows
    art.driver:SetScript("OnUpdate", function()
        local kind = art.kind
        if not kind then return end
        local now, w, h = GetTime(), f.spec.bodyW, f.spec.powerH
        for i, t in ipairs(art.bits) do
            local phase = (now * 0.45 + i * 0.211) % 1
            local x, y, shine = (i * 71) % w, h / 2, math.sin(phase * math.pi)
            if kind.move == "rise" then y = phase * (h + 4); x = x + math.sin(now * 1.5 + i) * 3
            elseif kind.move == "fly" then x = (x + now * 40) % w; y = 3 + (i * 7) % math.max(1, h - 5); shine = 0.8
            else y = 3 + (i * 7) % math.max(1, h - 5); shine = math.max(0, math.sin(now * 4 + i * 2.3)) end
            t:ClearAllPoints()
            t:SetPoint("CENTER", power, "BOTTOMLEFT", x, y)
            t:SetAlpha(shine * 0.75)
        end
    end)
    f.powerArt = art
    return art
end

local function Token(unit)
    if not (UnitPowerType and unit) then return nil end
    local ok, _, token = pcall(UnitPowerType, unit)
    if ok and type(token) == "string" and not F.Hidden(token) then return token end
end

local function Powers()
    local frames = F.Units and F.Units.frames
    if not frames then return end
    local on = F.running ~= false and F.DB().powerArt ~= false
    for _, f in pairs(frames) do
        if f.power and f.spec then
            local kind = on and f:IsShown() and POWERS[Token(f.spec.unit) or ""] or nil
            local art = (kind and Dress(f)) or f.powerArt
            if art and art.kind ~= kind then
                art.kind = kind
                for _, t in ipairs(art.bits) do
                    if kind then
                        t:SetTexture(MEDIA .. "cast_" .. kind.bit .. ".tga")
                        t:SetVertexColor(kind.hi[1], kind.hi[2], kind.hi[3], 1)
                        local size = math.max(7, f.spec.powerH - 4)
                        t:SetSize(size, size)
                    end
                    t:SetShown(kind ~= nil)
                end
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Stars on the cards
--------------------------------------------------------------------------------
local CARDS = {
    level = { bit = "star", { 1, 0.86, 0.35 }, { 1, 1, 0.85 } },
    soft = { bit = "star", { 0.4, 0.85, 0.8 }, { 0.8, 0.95, 1 } },
    record = { bit = "star", { 1, 0.82, 0.25 }, { 0.45, 0.95, 0.85 } },
}

-- The level up card puts on a show: it pops in, light turns behind the dog, stars burst out, confetti falls, two lights
-- chase round the edge, a shine crosses the title and the numbers arrive one line at a time. "soft" (a level still
-- going) keeps it calm. The card's own scripts are left alone (they fade it in and out): a child frame does the moving.
local GOLD = { { 1, 0.82, 0.25 }, { 1, 0.95, 0.7 } }
local TEAL = { { 0.4, 0.85, 0.8 }, { 0.8, 0.95, 1 } }
local PARTY = { { 1, 0.82, 0.25 }, { 0.35, 0.85, 0.8 }, { 1, 0.45, 0.55 }, { 0.55, 0.65, 1 }, { 0.6, 0.95, 0.4 } }

local function Paint1(t, shape, c, blend)
    t:SetTexture(MEDIA .. "cast_" .. shape .. ".tga")
    t:SetVertexColor(c[1], c[2], c[3], 1)
    if blend and t.SetBlendMode then t:SetBlendMode("ADD") end
end

local function Many(card, n, layer, sub)
    local list = {}
    for i = 1, n do list[i] = card:CreateTexture(nil, layer, nil, sub); list[i]:Hide() end
    return list
end

local function At(t, card, x, y, size, alpha)
    t:ClearAllPoints()
    t:SetPoint("CENTER", card, "BOTTOMLEFT", x, y)
    t:SetSize(size, size)
    t:SetAlpha(math.max(0, math.min(1, alpha)))
    t:Show()
end

local function Turn(t, a) if t.SetRotation then t:SetRotation(a) end end

-- a place on the card's edge, p running 0 to 1 the whole way round
local function Edge(p, w, h)
    local d = (p % 1) * 2 * (w + h)
    if d < w then return d, h end
    d = d - w
    if d < h then return w, h - d end
    d = d - h
    if d < w then return w - d, 0 end
    return 0, d - w
end

local function Frame(s, card)
    local t = GetTime() - s.from
    local w, h = card:GetWidth() or 0, card:GetHeight() or 0
    if w < 40 or h < 40 then return end
    local big = s.big

    -- the pop: from small, a touch past full size, then settled
    if card.SetScale then
        local k = 1
        if big and t < 0.3 then k = 0.6 + 0.5 * (t / 0.3)
        elseif big and t < 0.5 then k = 1.1 - 0.1 * ((t - 0.3) / 0.2) end
        card:SetScale(s.scale * k)
    end

    -- light turning behind the top of the card
    for i, r in ipairs(s.rays) do
        At(r, card, w / 2, h - 4, (i == 1 and 250 or 180) + math.sin(t * 2 + i) * 8, (big and 0.55 or 0.25) * math.min(1, t * 2))
        Turn(r, t * (i == 1 and 0.35 or -0.55))
    end

    -- stars drifting up behind the words
    for i, p in ipairs(s.stars) do
        local phase = (t * (0.12 + (i % 5) * 0.03) + i * 0.173) % 1
        local x = 10 + (i * 97) % (w - 20) + math.sin(t + i) * 6
        At(p, card, x, 8 + phase * (h - 16), 7 + (i % 4) * 3, math.sin(phase * math.pi) * (0.35 + 0.35 * math.abs(math.sin(t * 3 + i))))
    end

    -- two lights chasing each other round the edge, each with a tail
    local per = #s.chase / 2
    for i, p in ipairs(s.chase) do
        local head = (i - 1) < per and 0 or 0.5
        local back = (i - 1) % per
        local x, y = Edge(t * 0.22 + head - back * 0.012, w, h)
        At(p, card, x, y, 26 - back * 2.4, 0.95 - back / per * 0.85)
    end

    -- a shine across the title every few seconds
    local sweep = (t - 0.6) % 3.2
    if t > 0.6 and sweep < 0.8 then
        At(s.shine, card, 20 + (w - 40) * sweep / 0.8, h - 46, 44, 0.8 * math.sin(sweep / 0.8 * math.pi))
    else s.shine:Hide() end

    -- the burst as it lands
    for i, p in ipairs(s.burst) do
        local age = t - 0.25
        if big and age > 0 and age < 1.3 then
            local a = i / #s.burst * math.pi * 2 + (i % 3) * 0.13
            local far = (70 + (i % 5) * 26) * (1 - (1 - age / 1.3) ^ 3)
            At(p, card, w / 2 + math.cos(a) * far, h - 40 + math.sin(a) * far - age * age * 30, 9 + (i % 4) * 4, 1 - age / 1.3)
            Turn(p, age * 4 + i)
        else p:Hide() end
    end

    -- confetti, for a while
    for i, p in ipairs(s.confetti) do
        local age = t - 0.35 - (i % 9) * 0.12
        local fall = age * (45 + (i % 6) * 14)
        if big and age > 0 and fall < h + 30 then
            At(p, card, 6 + (i * 53) % (w - 12) + math.sin(age * 3 + i) * 12, h + 10 - fall, 7 + (i % 3) * 2, math.min(1, (h + 30 - fall) / 60))
            Turn(p, age * (2 + i % 4) + i)
        else p:Hide() end
    end

    -- the lines arrive one after another, and the last words after them
    for i, line in ipairs(card.rows or {}) do
        local a = math.max(0, math.min(1, (t - 0.5 - i * 0.14) * 4))
        for _, region in ipairs(line) do region:SetAlpha(a) end
    end
    if card.cheer then card.cheer:SetAlpha(math.max(0, math.min(1, (t - 2) * 2))) end
end

local function Show(card, big)
    local s = card.pillboxShow
    if not s then
        s = { scale = card.GetScale and card:GetScale() or 1 }
        card.pillboxShow = s
        s.rays = Many(card, 2, "BORDER", 2)
        s.stars = Many(card, 22, "BORDER", 6)
        s.confetti = Many(card, 36, "BORDER", 7)
        s.shine = card:CreateTexture(nil, "ARTWORK", nil, 3)
        s.burst = Many(card, 30, "OVERLAY", 6)
        s.chase = Many(card, 16, "OVERLAY", 7)
        s.driver = CreateFrame("Frame", nil, card)          -- it only runs while the card shows
        s.driver:SetScript("OnUpdate", function() Frame(s, card) end)
    end
    s.from, s.big = GetTime(), big
    local two = big and GOLD or TEAL
    for i, r in ipairs(s.rays) do Paint1(r, "burst", two[i], true) end
    for i, p in ipairs(s.stars) do Paint1(p, "star", two[1 + i % 2]) end
    for i, p in ipairs(s.chase) do Paint1(p, "dot", two[1 + (i > #s.chase / 2 and 1 or 0)], true) end
    for i, p in ipairs(s.burst) do Paint1(p, i % 2 == 0 and "star" or "dot", PARTY[1 + i % #PARTY], true) end
    for i, p in ipairs(s.confetti) do Paint1(p, "confetti", PARTY[1 + i % #PARTY]) end
    Paint1(s.shine, "shine", { 1, 1, 1 }, true)
    Frame(s, card)
end

-- stars rising behind a card's words: the level up card gets the whole show
function F.Sparkle(card, what)
    if what == "level" or what == "soft" then return Show(card, what == "level") end
    local kind = CARDS[what] or CARDS.soft
    local s = card.pillboxSparkle
    if not s then
        s = { bits = {} }
        card.pillboxSparkle = s
        for i = 1, 22 do s.bits[i] = card:CreateTexture(nil, "BORDER", nil, 6) end
        s.driver = CreateFrame("Frame", nil, card)
        s.driver:SetScript("OnUpdate", function()
            local now = GetTime()
            local w, h = card:GetWidth() or 0, card:GetHeight() or 0
            if w < 40 or h < 40 then return end
            for i, t in ipairs(s.bits) do
                local phase = (now * (0.12 + (i % 5) * 0.03) + i * 0.173) % 1
                local x = 10 + (i * 97) % (w - 20) + math.sin(now + i) * 6
                t:ClearAllPoints()
                t:SetPoint("CENTER", card, "BOTTOMLEFT", x, 8 + phase * (h - 16))
                t:SetAlpha(math.sin(phase * math.pi) * (0.35 + 0.35 * math.abs(math.sin(now * 3 + i))))
            end
        end)
    end
    for i, t in ipairs(s.bits) do
        local c = kind[1 + i % 2]
        t:SetTexture(MEDIA .. "cast_" .. kind.bit .. ".tga")
        t:SetVertexColor(c[1], c[2], c[3], 1)
        local size = 7 + (i % 4) * 3
        t:SetSize(size, size)
    end
end
_G.PillboxSparkle = F.Sparkle          -- the cards live in other files (Forever Lazy, Brag Book, BoxerUI)

--------------------------------------------------------------------------------
-- A look round a few times a second: whose power is what, and the stand-in breath bar while arranging
--------------------------------------------------------------------------------
local since = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, elapsed)
    since = since + (elapsed or 0)
    if since < 0.3 then return end
    since = 0
    Powers()
    local arranging = F.running ~= false and F.OptionsOpen and F.OptionsOpen() and not F.DB().locked and F.DB().mirrorFancy ~= false
    local shown = bars[1]
    if arranging and not next(live) then
        local b = Place(1)
        if b.wears ~= "preview" then
            b.wears = "preview"
            Kit.Wear(b, MIRRORS.BREATH.look)
            Kit.Words(b, "Breath", WIDE - 70)
            b.time:SetText("45")
            b:EnableMouse(true)
            b:Show()
        end
        Kit.Draw(b, 0.7, GetTime())
    elseif shown and shown.wears == "preview" and not shown.moving then
        shown.wears = nil
        shown:EnableMouse(false)
        shown:Hide()
    end
    if not On() and next(live) then
        for which in pairs(live) do live[which] = nil end
        Paint()
    end
end)
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\BarArt.lua"] = true end end
