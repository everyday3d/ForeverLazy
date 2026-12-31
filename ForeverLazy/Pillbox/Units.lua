-- Made from PillboxUF\Units.lua by tools/sync_pillbox.ps1: change it there, not here.
-- The pill shaped unit frames: me, my target and my target's target. A round portrait caps one end, with name and level,
-- health, mana (or rage or energy), and then what each one needs: experience and rested for me, buffs and debuffs.
-- Hidden values go straight to the bars and texts, never into sums or comparisons.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local Units = {}
F.Units = Units

local WHITE = "Interface\\Buttons\\WHITE8X8"
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"          -- a white disc
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local MARKS_FILE = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local RIM = { 0.56, 0.63, 0.7 }
local ICONS, ICON = 9, 20
local BIG, BIGS = 30, 4          -- buffs I can strip off my target: their size, and how many places

-- width/height: the whole frame (the portrait circle is as tall as it); bodyX/bodyW/bodyH: the bars (tools/make_pill.lua);
-- right: the portrait caps the right end instead of the left
local SPECS = {
    { key = "player", unit = "player", on = "player", title = "You", pos = "player", hide = "hideGamePlayer", game = "PlayerFrame",
      width = 240, height = 60, bodyX = 30, bodyW = 210, bodyH = 46, healthH = 27, powerH = 13, model = 40,
      xp = true, flip = "playerFlip", rows = { { filter = "HELPFUL", option = "playerBuffs", cancel = true }, { filter = "HARMFUL", option = "playerDebuffs" } } },
    { key = "target", unit = "target", on = "target", title = "Target", pos = "target", hide = "hideGameTarget", game = "TargetFrame",
      width = 240, height = 60, bodyX = 0, bodyW = 210, bodyH = 46, healthH = 28, powerH = 17, model = 40, right = true,
      watch = true, strip = true, flip = "targetFlip", rows = { { filter = "HARMFUL", option = "targetDebuffs" }, { filter = "HELPFUL", option = "targetBuffs" } } },
    { key = "targettarget", unit = "targettarget", on = "targettarget", title = "Target of target", pos = "tot",
      width = 150, height = 36, bodyX = 18, bodyW = 132, bodyH = 28, healthH = 20, powerH = 7, model = 24,
      watch = true, small = true, flip = "totFlip", icon = 14, icons = 6,
      rows = { { filter = "HELPFUL", option = "totBuffs" }, { filter = "HARMFUL", option = "totDebuffs" } } },
    { key = "focus", unit = "focus", on = "focus", title = "Focus", pos = "focus", hide = "hideGameFocus", game = "FocusFrame",
      width = 150, height = 36, bodyX = 18, bodyW = 132, bodyH = 28, healthH = 20, powerH = 7, model = 24,
      watch = true, small = true, flip = "focusFlip", icon = 14, icons = 6,
      rows = { { filter = "HELPFUL", option = "focusBuffs" }, { filter = "HARMFUL", option = "focusDebuffs" } } },
    { key = "pet", unit = "pet", on = "pet", title = "Pet", pos = "pet", hide = "hideGamePet", game = "PetFrame",
      width = 150, height = 36, bodyX = 18, bodyW = 132, bodyH = 28, healthH = 20, powerH = 7, model = 24,
      watch = true, small = true, flip = "petFlip", icon = 14, icons = 6,
      rows = { { filter = "HELPFUL", option = "petBuffs" }, { filter = "HARMFUL", option = "petDebuffs" } } },
}
Units.SPECS = SPECS

local frames = {}                 -- key -> frame
Units.frames = frames
local pending = false
local gameHidden = {}

local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function Has(v) return type(v) ~= "nil" end       -- allowed even on a hidden value

local function Get(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return v end
end

-- a value that can be tested and compared, or nil
local function Plain(fn, ...)
    local v = Get(fn, ...)
    if F.Hidden(v) then return nil end
    return v
end

-- keep a texture inside a shape; the mask is made by the same frame as the texture
local function Mask(owner, texture, file, over)
    local m = owner:CreateMaskTexture()
    m:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(over)
    texture:AddMaskTexture(m)
end

local function Disc(owner, layer, size, r, g, b)
    local t = owner:CreateTexture(nil, layer)
    t:SetTexture(DISC)
    t:SetVertexColor(r, g, b, 1)
    t:SetSize(size, size)
    return t
end

local function Fill(bar, value, top)
    if Has(value) and Has(top) then
        bar:SetMinMaxValues(0, top)
        bar:SetValue(value)
    else
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
    end
end

-- a number on a bar; if the game will not let it be written, the bar is simply left without one
local function Number(fs, value)
    if not fs then return end
    if not (Has(value) and pcall(fs.SetText, fs, value)) then fs:SetText("") end
end

-- the target frames can only be placed when they are on screen: while the options are open and nothing is locked
local function Arranging()
    return not F.DB().locked and F.OptionsOpen and F.OptionsOpen() and true or false
end

-- arranging with nobody there: stand-in text, so the frame can be placed
local function Placing(f)
    return f.spec.watch and Arranging() and not Plain(UnitExists, f.spec.unit)
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------
local function Portrait(f)
    local unit = f.spec.unit
    -- a unit too far away to be drawn has no model: the flat picture stands in
    local three = F.DB().player3d == true and Plain(UnitIsVisible, unit) ~= false and not Placing(f)
    f.model:SetShown(three)
    f.flat:SetShown(not three)
    if three then
        f.model:SetUnit(unit)
        f.model:SetPortraitZoom(1)
        f.life = nil            -- a fresh model starts from standing still
    elseif SetPortraitTexture then
        pcall(SetPortraitTexture, f.flat, unit)
    end
end

--------------------------------------------------------------------------------
-- A lively portrait: every few seconds the face talks, laughs and so on; the dead lie dead, a fight brings a roar
--------------------------------------------------------------------------------
local STAND, DEAD, ROAR, CHEER = 0, 6, 77, 68
local GESTURES = { 60, 64, 65, 70, 66 }          -- talk, exclaim, ask, laugh, bow
local GESTURE_TIME = 2.4

local function Play(model, id)
    if not model.SetAnimation then return false end
    -- not every creature knows every gesture
    if id ~= STAND and model.HasAnimation and not model:HasAnimation(id) then return false end
    model:SetAnimation(id)
    return true
end

-- one look at one frame; "now" in seconds
function F.Liven(f, now)
    local model = f.model
    if not (model and model:IsShown()) then return end
    if F.DB().playerLively == false then
        if f.life then Play(model, STAND); f.life = nil end
        return
    end
    local life = f.life
    if not life then
        life = { next = now + 2 + math.random() * 5 }
        f.life = life
    end
    if Plain(UnitIsDeadOrGhost, f.spec.unit) then
        if not life.dead then life.dead = Play(model, DEAD); life.ends = nil end
        return
    end
    if life.dead then life.dead = nil; Play(model, STAND) end
    if life.ends then
        if now >= life.ends then
            life.ends, life.next = nil, now + 5 + math.random() * 7
            Play(model, STAND)
        end
    elseif now >= life.next then
        if Play(model, GESTURES[math.random(#GESTURES)]) then life.ends = now + GESTURE_TIME else life.next = now + 4 end
    end
end

-- something worth a reaction: play it at once
local function React(key, id)
    local f = frames[key]
    if not (f and f.model and f.model:IsShown()) or F.DB().playerLively == false or Plain(UnitIsDeadOrGhost, f.spec.unit) then return end
    local now = GetTime and GetTime() or 0
    if Play(f.model, id) then f.life = { next = now + 8, ends = now + GESTURE_TIME } end
end
F.On("PLAYER_REGEN_DISABLED", function() React("player", ROAR) end)
F.On("PLAYER_LEVEL_UP", function() React("player", CHEER) end)

local heart, beat = CreateFrame("Frame"), 0
heart:SetScript("OnUpdate", function(_, elapsed)
    beat = beat + (elapsed or 0)
    if beat < 0.25 then return end
    beat = 0
    local now = GetTime and GetTime() or 0
    for _, f in pairs(frames) do if f:IsShown() then F.Liven(f, now) end end
end)

-- class colour for players (plain green when that is unticked), friendly / neutral / hostile for everything else, grey when someone else has the kill
-- a real player, not a townsfolk or guard that happens to have a class: the unit's id says which
local function RealPlayer(unit)
    if unit == "player" then return true end
    local guid = Plain(UnitGUID, unit)
    if type(guid) == "string" then return guid:find("^Player") ~= nil end
    return Plain(UnitIsPlayer, unit) and true or false
end

function F.UnitColor(unit)
    if unit ~= "player" and Plain(UnitIsTapDenied, unit) then return 0.45, 0.45, 0.45 end
    if RealPlayer(unit) then
        if F.DB().classColor == false then return 0.35, 0.7, 0.35 end
        local ok, _, class = pcall(UnitClass, unit)
        local c = ok and not F.Hidden(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
    else
        local reaction = Plain(UnitReaction, unit, "player")
        if reaction then
            if reaction <= 3 then return 0.85, 0.2, 0.2 end
            if reaction == 4 then return 0.9, 0.75, 0.15 end
            return 0.25, 0.7, 0.3
        end
    end
    return 0.35, 0.7, 0.35
end

-- The name and the health number share the health bar: the name gets what the number leaves. A width the game hides
-- counts as five digits.
local function FitName(f)
    if f.spec.small or not (f.hpText and f.hpText.GetStringWidth) then return end
    local w = f.hpText:GetStringWidth()
    if F.Hidden(w) or type(w) ~= "number" then w = 56 end
    local room = f.spec.bodyW - f.spec.height / 2 - 6 - 18 - w - 8
    f.name:SetWidth(math.max(60, math.min(130, room)))
end

local function Health(f)
    local unit = f.spec.unit
    if Placing(f) then
        Fill(f.health, 1, 1)
        if f.hpText then f.hpText:SetText("") end
        F.ShowHeals(f.health, nil)
        f.health:SetStatusBarColor(0.25, 0.35, 0.5)
        return
    end
    local dead = Plain(UnitIsDeadOrGhost, unit)
    local gone = Plain(UnitIsConnected, unit) == false
    local hp = Get(UnitHealth, unit)
    local most = Get(UnitHealthMax, unit)
    Fill(f.health, hp, most)
    if F.DB().heals ~= false and not gone and not dead then F.ShowHeals(f.health, Get(UnitGetIncomingHeals, unit), most)
    else F.ShowHeals(f.health, nil) end
    if gone or dead then
        local res = not gone and F.DB().resComing == true and Plain(UnitHasIncomingResurrection, unit)
        if f.hpText then f.hpText:SetText(gone and "offline" or (res and "res coming" or "dead")) end
    else
        Number(f.hpText, hp)
    end
    FitName(f)
    local r, g, b = F.UnitColor(unit)
    f.health:SetStatusBarColor(r * 0.75, g * 0.75, b * 0.75)
end

local function Power(f)
    local unit = f.spec.unit
    local kind, token
    if UnitPowerType then
        local ok, k, t = pcall(UnitPowerType, unit)
        if ok and not F.Hidden(k) then kind, token = k, t end
    end
    local value = Get(UnitPower, unit, kind)
    local top = Get(UnitPowerMax, unit, kind)
    if Placing(f) then value, top = nil, nil end
    Fill(f.power, value, top)
    -- a creature with no mana at all: leave the number off
    if F.Hidden(top) or (top and top > 0) then Number(f.mpText, value) elseif f.mpText then f.mpText:SetText("") end
    local c = PowerBarColor and token and not F.Hidden(token) and PowerBarColor[token]
    if c and token ~= "MANA" then f.power:SetStatusBarColor(c.r, c.g, c.b)
    else f.power:SetStatusBarColor(0.17, 0.38, 0.84) end
end

-- "24", "??" for far above me, "+" for elites
function F.LevelText(level, kind)
    if not level then return "" end
    local s = level < 0 and "??" or tostring(level)
    if kind == "elite" then s = s .. "+" elseif kind == "rareelite" then s = s .. "+ rare" elseif kind == "rare" then s = s .. " rare"
    elseif kind == "worldboss" then s = "boss" end
    return s
end

-- what kind of creature this is, for the crest on its frame: "boss" (a world boss, or a skull-level creature that is not a plain
-- enemy of my level), "elite", "rareelite", "rare", or nil for everything else
function F.DecoKind(kind, level)
    if kind == "worldboss" then return "boss" end
    if (kind == "elite" or kind == "rareelite") and level == -1 then return "boss" end
    if kind == "elite" then return "elite" end
    if kind == "rareelite" then return "rare" end
    if kind == "rare" then return "rare" end
    return nil
end
local DECO_RIM = { boss = { 0.85, 0.16, 0.16 }, elite = { 1, 0.78, 0.2 }, rare = { 0.82, 0.88, 0.98 } }
local function Deco(f)
    local spec = f.spec
    if not (spec.key == "target" or spec.key == "focus" or spec.key == "targettarget") then return end
    local kind
    if F.DB().eliteLook ~= false and UnitExists and UnitExists(spec.unit) and not Placing(f) and not (UnitIsPlayer and UnitIsPlayer(spec.unit)) then
        local level = Get(UnitLevel, spec.unit)
        kind = F.DecoKind(Plain(UnitClassification, spec.unit), (not F.Hidden(level)) and level or nil)
    end
    if not f.crest then
        if not kind then return end
        local holder = CreateFrame("Frame", nil, f)
        holder:SetFrameLevel(f:GetFrameLevel() + 7)
        local w = spec.bodyW * 0.8
        holder:SetSize(w, w / 4)
        holder:SetPoint("BOTTOM", f.body, "TOP", 0, 1)
        f.crest = holder
        f.crest.tex = holder:CreateTexture(nil, "ARTWORK")
        f.crest.tex:SetAllPoints()
    end
    if kind then
        f.crest.tex:SetTexture(MEDIA .. "deco_" .. kind .. ".tga")
        f.crest:Show()
        local c = DECO_RIM[kind]
        f.rim:SetVertexColor(c[1], c[2], c[3], 1)
    else
        f.crest:Hide()
        f.rim:SetVertexColor(RIM[1], RIM[2], RIM[3], 1)
    end
end

local function Name(f)
    local unit = f.spec.unit
    if Placing(f) then
        f.name:SetText(f.spec.title)
        if f.level then f.level:SetText("") end
        return
    end
    f.name:SetText(Get(UnitName, unit))
    pcall(Deco, f)
    if not f.level then return end
    local level = Get(UnitLevel, unit)
    if F.Hidden(level) then Number(f.level, level)
    else f.level:SetText(F.LevelText(level, Plain(UnitClassification, unit))) end
end

-- how far the bar would reach with the rested bonus added, or nil when it cannot be worked out
function F.RestedReach(xp, rested, top)
    if not (xp and rested and top) or F.Hidden(xp) or F.Hidden(rested) or F.Hidden(top) then return nil end
    if rested <= 0 or top <= 0 then return nil end
    return math.min(top, xp + rested)
end

-- the zzz: resting, with rested experience still to be gained (not at the top level, not already full at 150%)
function F.Gaining(resting, level, cap, rested, top)
    if not resting then return false end
    if level and cap and level >= cap then return false end
    if rested and top and top > 0 and rested >= top * 1.5 then return false end
    return true
end

local function Resting(f)
    if not f.zzz then return end
    local show = F.DB().playerResting ~= false
        and F.Gaining(Plain(IsResting), Plain(UnitLevel, "player"), Plain(GetMaxPlayerLevel), Plain(GetXPExhaustion), Plain(UnitXPMax, "player"))
    f.zzz:SetShown(show and true or false)
end

-- the green arrow: finished quests are waiting with enough experience to make the next level
function F.LevelReady(xp, top, waiting)
    if not (xp and top and waiting) or top <= 0 or waiting <= 0 then return false end
    return xp + waiting >= top
end

-- what the finished quests in the log would pay, by the game's figure or else Questie's
function F.WaitingXP()
    local Q, sum = C_QuestLog, 0
    if not (Q and Q.GetNumQuestLogEntries and Q.GetInfo) then return 0 end
    local data = _G.QuestieLoader and Get(_G.QuestieLoader.ImportModule, _G.QuestieLoader, "QuestXP")
    for i = 1, Plain(Q.GetNumQuestLogEntries) or 0 do
        local info = Get(Q.GetInfo, i)
        local id = info and not info.isHeader and info.questID
        if id and Plain(Q.ReadyForTurnIn or Q.IsComplete, id) then
            local give = Plain(GetQuestLogRewardXP, id)
            if not (type(give) == "number" and give > 0) and type(data) == "table" and data.GetQuestLogRewardXP then
                give = Plain(data.GetQuestLogRewardXP, data, id)
            end
            if type(give) == "number" then sum = sum + give end
        end
    end
    return sum
end

local function Ready(f)
    if not f.levelUp then return end
    local level, cap = Plain(UnitLevel, "player"), Plain(GetMaxPlayerLevel)
    local show = F.DB().playerLevelReady ~= false and not (level and cap and level >= cap)
        and F.LevelReady(Plain(UnitXP, "player"), Plain(UnitXPMax, "player"), F.WaitingXP())
    f.levelUp:SetShown(show and true or false)
end

-- fill the xp ring to a fraction (0 to 1): the cooldown clock swept that far, however long it is left to run
local RING_SPAN = 100      -- short, so the start time (now minus the part swept) is never before the game clock began
local function RingTo(cd, frac)
    if frac and frac > 0 then
        cd:SetCooldown((GetTime and GetTime() or 0) - math.min(frac, 0.999) * RING_SPAN, RING_SPAN)
        if cd.Pause then cd:Pause() end
        cd:Show()
    else
        if cd.Clear then cd:Clear() end
        cd:Hide()
    end
end

local function Experience(f)
    if not f.xp then return end
    local xp, top = Get(UnitXP, "player"), Get(UnitXPMax, "player")
    local level = Plain(UnitLevel, "player")
    local cap = Plain(GetMaxPlayerLevel)
    local maxed = level and cap and level >= cap
    local show = F.DB().playerXP ~= false and Has(xp) and Has(top) and not maxed
    local ring = F.DB().playerXPRing == true and f.xpRing
    local strip = show and not ring
    f.xp:SetShown(strip and true or false)
    f.power:SetHeight(strip and f.spec.powerH or f.spec.powerH + 5)     -- the mana bar takes the strip's room when there is none
    if f.xpRing then f.xpRing:SetShown((show and ring) and true or false) end
    if not show then return end
    local reach = F.RestedReach(xp, Get(GetXPExhaustion), top)
    if ring then
        local frac = (type(xp) == "number" and type(top) == "number" and top > 0) and (xp / top) or 0
        RingTo(f.xpRing.rested, reach and (reach / top) or 0)
        RingTo(f.xpRing.fill, frac)
        return
    end
    Fill(f.xp, xp, top)
    Fill(f.xp.rested, reach or 0, reach and top or 1)
end

-- the clock sweep over an icon: the part of the aura that has run out goes dark
local function Sweep(cd, unit, a)
    -- the game can hand the timing straight to the sweep, which works even when it hides the numbers from addons
    if C_UnitAuras.GetAuraDuration and cd.SetCooldownFromDurationObject and Has(a.auraInstanceID) then
        local ok, timing = pcall(C_UnitAuras.GetAuraDuration, unit, a.auraInstanceID)
        if ok and Has(timing) and pcall(cd.SetCooldownFromDurationObject, cd, timing, true) then cd:Show(); return end
    end
    local length, ends = a.duration, a.expirationTime
    if Has(length) and Has(ends) and not F.Hidden(length) and not F.Hidden(ends) and length > 0 then
        cd:SetCooldown(ends - length, length)
        cd:Show()
    else
        cd:Hide()          -- no end to it
    end
end

-- the game's own tooltip for the aura at that place in the row
local function Tip(owner, t, unit, filter, i)
    if not (GameTooltip and t:IsShown()) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
    local set = GameTooltip.SetUnitAura
    if not (set and pcall(set, GameTooltip, unit, i, filter)) then
        set = filter == "HARMFUL" and GameTooltip.SetUnitDebuff or GameTooltip.SetUnitBuff
        if not (set and pcall(set, GameTooltip, unit, i)) then GameTooltip:Hide(); return end
    end
    GameTooltip:Show()
end

local function Hover(area, t, unit, filter, i)
    area:SetScript("OnEnter", function(self) Tip(self, t, unit, filter, t.index or i) end)
    area:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- the spell that takes a buff off an enemy, by class: which kinds of buff it removes
local STRIP = {
    PRIEST = { id = 527, kinds = { Magic = true } },                     -- Dispel Magic
    SHAMAN = { id = 370, kinds = { Magic = true } },                     -- Purge
    WARLOCK = { id = 19505, kinds = { Magic = true }, pet = true },      -- Devour Magic (felhunter)
    HUNTER = { id = 19801, kinds = { Enrage = true, [""] = true } },     -- Tranquilizing Shot
}

-- my dispel as { name, kinds }, or nil when I have none (yet)
function F.StripSpell()
    local class = UnitClass and select(2, UnitClass("player"))
    local s = class and STRIP[class]
    if not s then return nil end
    local info = C_Spell and C_Spell.GetSpellInfo
    local name = info and (Plain(info, s.id) or {}).name or Plain(GetSpellInfo, s.id)
    if not name then return nil end
    -- asked by name, the game only answers for what is in my spellbook (any rank)
    local mine = (info and Plain(info, name)) or (not info and Plain(GetSpellInfo, name))
    if s.pet then mine = Plain(IsSpellKnown, s.id, true) end
    if not mine then return nil end
    return { name = name, kinds = s.kinds }
end

local strip                     -- found when the frames are placed

-- a buff on an enemy that my dispel removes (never claimed when the game hides the kind)
local function CanStrip(unit, a)
    if not (strip and F.DB().targetDispel ~= false and Plain(UnitCanAttack, "player", unit)) then return false end
    local kind = a.dispelName
    return Has(kind) and not F.Hidden(kind) and strip.kinds[kind] == true
end

local function Show(icon, unit, a, i)
    icon.index = i
    icon:SetTexture(a.icon)
    icon:Show()
    icon.ring:Show()
    if icon.hover then icon.hover:Show() end
    Sweep(icon.sweep, unit, a)
end

local function Clear(icon)
    icon.index = nil
    icon:Hide(); icon.ring:Hide(); icon.sweep:Hide()
    if icon.hover then icon.hover:Hide() end
end

-- the game's Bonus XP effect is not shown as an icon: it is built into the player frame (a small gold +XP with the time left,
-- just above the experience bar)
local function Ignored(a)
    local ok, hide = pcall(function()
        local n = a.name
        if type(n) ~= "string" then return false end
        n = n:lower()
        if n == "boosted rest" then return true end              -- what the game calls it here
        return n:find("bonus", 1, true) ~= nil and (n:find("xp", 1, true) ~= nil or n:find("experience", 1, true) ~= nil)
    end)
    return ok and hide or false
end

local function BonusXP(f, a)
    if not f.level then return end
    if not a then
        if f.bonusBadge then f.bonusBadge:Hide() end
        f.bonusEnds = nil
        return
    end
    if not f.bonusBadge then
        -- part of the frame itself: beside your level, on the mana bar, in bright green so it stands out from the gold and blue
        local fs = f.power:CreateFontString(nil, "OVERLAY")
        fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
        fs:SetPoint("LEFT", f.level, "RIGHT", 10, 0)
        fs:SetTextColor(0.35, 1, 0.45)
        f.bonusBadge = fs
        local ticker = CreateFrame("Frame", nil, f)
        ticker.acc = 1
        ticker:SetScript("OnUpdate", function(self, e)
            self.acc = self.acc + e
            if self.acc < 1 or not f.bonusEnds then return end
            self.acc = 0
            local left = f.bonusEnds - GetTime()
            if left >= 3600 then fs:SetText(string.format("+XP %dh", math.ceil(left / 3600)))
            elseif left > 0 then fs:SetText(string.format("+XP %dm", math.ceil(left / 60)))
            else fs:SetText("+XP") end
        end)
    end
    local ends
    pcall(function() if type(a.expirationTime) == "number" and a.expirationTime > 0 then ends = a.expirationTime end end)
    f.bonusEnds = ends
    local left = ends and (ends - GetTime()) or 0
    f.bonusBadge:SetText(left >= 3600 and string.format("+XP %dh", math.ceil(left / 3600)) or left > 0 and string.format("+XP %dm", math.ceil(left / 60)) or "+XP")
    f.bonusBadge:Show()
end
-- the rows of round icons above or under a frame
local function Auras(f)
    local big = 0
    local bonus
    for r, row in ipairs(f.spec.rows) do
        local icons, n = f.rows[r], 0
        if F.DB()[row.option] ~= false and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and not Placing(f) then
            for i = 1, 40 do
                local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, f.spec.unit, i, row.filter)
                if ok and not a then break end              -- the end of the list
                if not ok then a = nil end                  -- one the game would not hand over: skip it, keep the rest
                if not a then
                elseif Ignored(a) then
                    bonus = a
                elseif f.strip and row.filter == "HELPFUL" and big < BIGS and CanStrip(f.spec.unit, a) then
                    big = big + 1
                    Show(f.strip[big], f.spec.unit, a, i)
                elseif n < #icons then
                    n = n + 1
                    Show(icons[n], f.spec.unit, a, i)
                end
            end
        end
        for i = n + 1, #icons do Clear(icons[i]) end
    end
    if f.strip then
        for i = big + 1, BIGS do Clear(f.strip[i]) end
    end
    BonusXP(f, bonus)
end
--------------------------------------------------------------------------------
-- The cast bar, over the mana bar while casting or channelling: mine, and the target's
--------------------------------------------------------------------------------
-- what the unit is casting: name, start and end in seconds (nil when the game hides them), channelled
local function Casting(unit)
    if UnitCastingInfo then
        local ok, name, _, _, start, finish = pcall(UnitCastingInfo, unit)
        if ok and Has(name) then return name, start, finish, false end
    end
    if UnitChannelInfo then
        local ok, name, _, _, start, finish = pcall(UnitChannelInfo, unit)
        if ok and Has(name) then return name, start, finish, true end
    end
end

-- A flight path (Forever Lazy knows it, see ForeverLazyFlightStatus): the mana bar fills as the ride goes and the time left is on it.
-- A route not flown before has no known length: the bar glows slowly and counts up instead.
-- Forever Lazy, when it is there, keeps the clock. On its own Pillbox times the rides itself and learns each route the first time
-- it is flown (the game does not say how long a flight takes): the length is kept in Pillbox's own settings.
local ride, pending          -- ride: { start, origin, dest, lostAt }; pending: where I clicked to fly { origin, dest, t }

local function Short(name) return name and (name:match("^[^,]+") or name) or nil end

local function CurrentNode()
    if not (NumTaxiNodes and TaxiNodeGetType and TaxiNodeName) then return nil end
    for i = 1, NumTaxiNodes() do
        if TaxiNodeGetType(i) == "CURRENT" then return TaxiNodeName(i) end
    end
end

if hooksecurefunc and _G.TakeTaxiNode then
    pcall(hooksecurefunc, "TakeTaxiNode", function(index)
        pending = { origin = CurrentNode(), dest = TaxiNodeName and TaxiNodeName(index), t = GetTime() }
    end)
end

local function RouteKey(o, d) return (o or "?") .. "->" .. (d or "?") end

local function Times()
    local db = F.DB()
    db.flightTimes = db.flightTimes or {}
    return db.flightTimes
end

local function FinishRide()
    local r = ride
    ride = nil
    if not (r and r.origin and r.dest) then return end
    local dur = (r.lostAt or GetTime()) - r.start
    if dur < 8 then return end
    local t, key = Times(), RouteKey(r.origin, r.dest)
    local rec = t[key]
    if rec then
        if dur < rec.avg * 0.8 then return end         -- cut short: do not learn from it
        if dur < rec.avg then rec.avg = dur             -- landing early is the one thing the bar must not do: take the shorter ride
        else rec.avg = (rec.avg * rec.n + dur) / (rec.n + 1); rec.n = math.min(rec.n + 1, 5) end
    else
        t[key] = { avg = dur, n = 1 }
    end
end

-- once a quarter second: is there a ride, and has it ended
local function RideStep()
    local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
    if onTaxi then
        if not ride then
            local p = pending and (GetTime() - pending.t < 90) and pending or nil
            ride = { start = GetTime(), origin = p and p.origin, dest = p and p.dest }
        end
        ride.lostAt = nil
    elseif ride then
        ride.lostAt = ride.lostAt or GetTime()            -- a short gap between two legs is not the end
        if GetTime() - ride.lostAt > 3 then FinishRide() end
    end
end

local function OwnStatus()
    if not (ride and not ride.lostAt) then return nil end
    local rec = ride.origin and ride.dest and Times()[RouteKey(ride.origin, ride.dest)]
    return { start = ride.start, total = rec and rec.avg or nil, origin = Short(ride.origin), dest = Short(ride.dest) }
end

local function FlightStatus()
    local get = _G.ForeverLazyFlightStatus
    if get then
        local ok, s = pcall(get)
        if ok and type(s) == "table" and s.start then return s end
        return nil
    end
    return OwnStatus()
end
F.RideStep = RideStep

function F.Clock(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- the words for the mouse-over: what the flight is, how long is left, and why a bar may not fill
function F.FlightLines(s, now)
    local lines = { s.dest and ("Flying to " .. s.dest) or "Flying" }
    if s.origin then lines[#lines + 1] = "From " .. s.origin end
    local elapsed = now - s.start
    if s.total then
        lines[#lines + 1] = "Time left: " .. (s.total - elapsed > 1 and F.Clock(s.total - elapsed) or "arriving")
        lines[#lines + 1] = "A usual ride on this route takes " .. F.Clock(s.total)
    else
        lines[#lines + 1] = "Flying for " .. F.Clock(elapsed)
        lines[#lines + 1] = "This route is new, so the bar cannot fill yet. It is being timed, and the next flight on it will fill the bar."
    end
    return lines
end

local function FlightTip(cast)
    if not (GameTooltip and cast.flight) then return end
    local lines = F.FlightLines(cast.flight, GetTime())
    GameTooltip:SetOwner(cast, "ANCHOR_TOP")
    GameTooltip:SetText(lines[1], 1, 0.82, 0)
    for i = 2, #lines do GameTooltip:AddLine(lines[i], 1, 1, 1, true) end
    GameTooltip:AddLine("Flight timer, from Forever Lazy", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

F.FlightTip = FlightTip

-- how strong the fill is, without touching the words on top of it
function F.FillGlow(cast, a)
    local tex = cast.GetStatusBarTexture and cast:GetStatusBarTexture()
    if tex and tex.SetAlpha then tex:SetAlpha(a) end
end

-- The flight look: twelve glowing cells that light one by one as the ride goes, the next one pulsing, on a dark backing.
-- A route not flown before has no length to count against: one bright cell sweeps to and fro instead.
local CELLS, GAP = 12, 3
local LIT, OFF = { 0.3, 0.92, 0.45 }, { 0.1, 0.14, 0.2 }

-- each cell's strength from 0 (dark) to 1 (lit); frac is how far along the ride, nil when the length is not known
function F.CellLevels(frac, now)
    local levels = {}
    if frac then
        local k = math.min(1, math.max(0, frac)) * CELLS
        for i = 1, CELLS do
            if i <= math.floor(k) then levels[i] = 1
            elseif i == math.floor(k) + 1 then levels[i] = 0.45 + 0.45 * math.sin(now * 7)      -- the one being flown through
            else levels[i] = 0 end
        end
    else
        local at = 1 + math.floor((0.5 + 0.5 * math.sin(now * 1.7)) * (CELLS - 0.001))
        for i = 1, CELLS do levels[i] = math.max(0, 1 - math.abs(i - at) * 0.5) end
    end
    return levels
end

local function PaintCells(cast, frac, now)
    local w, h = cast.GetWidth and cast:GetWidth(), cast.GetHeight and cast:GetHeight()
    if type(w) ~= "number" or type(h) ~= "number" then w, h = 0, 0 end
    cast.cells = cast.cells or {}
    local fresh = cast.cellsW ~= w or cast.cellsH ~= h
    cast.cellsW, cast.cellsH = w, h
    local each = (w - 4 - GAP * (CELLS - 1)) / CELLS
    local levels = F.CellLevels(frac, now)
    for i = 1, CELLS do
        local t = cast.cells[i]
        if not t then
            t = cast:CreateTexture(nil, "OVERLAY", nil, -3)      -- under the words
            cast.cells[i] = t
            fresh = true
        end
        if fresh and w > 0 then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", cast, "TOPLEFT", 2 + (i - 1) * (each + GAP), -2)
            t:SetSize(each, math.max(1, h - 4))
        end
        local v = levels[i]
        t:SetColorTexture(OFF[1] + (LIT[1] - OFF[1]) * v, OFF[2] + (LIT[2] - OFF[2]) * v, OFF[3] + (LIT[3] - OFF[3]) * v, 1)
        t:Show()
    end
end

local function FlightLook(cast, on)
    if cast.dim then cast.dim:SetShown(on) end
    F.FillGlow(cast, on and 0 or 1)                  -- the cells are the picture; the plain fill stays out of sight
    if not on and cast.cells then for _, t in ipairs(cast.cells) do t:Hide() end end
end

local function CastStep(cast, elapsed)
    local fl = cast.flight
    if fl then
        local now = GetTime()
        local gone = now - fl.start
        if fl.total then
            cast:SetValue(math.min(gone, fl.total))
            local left = fl.total - gone
            cast.time:SetText(left > 1 and F.Clock(left) or "")
            PaintCells(cast, math.min(1, gone / fl.total), now)
        else
            cast:SetValue(1)
            cast.time:SetText(F.Clock(gone))
            PaintCells(cast, nil, now)
        end        -- the tip is words that change: say them again while the mouse stays on the bar
        cast.tipWait = (cast.tipWait or 0) + (elapsed or 0)
        if cast.tipWait >= 0.5 then
            cast.tipWait = 0
            if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == cast then FlightTip(cast) end
        end
        return
    end
    if not cast.finish then return end            -- the game is timing this one itself
    local now = GetTime()
    if now >= cast.finish then cast:Hide(); return end
    -- a cast fills up, a channel drains. Counted from the start of the cast: the clock itself is a huge number, too coarse
    -- for a bar to hold, and it would move in jumps
    cast:SetValue(math.max(0, cast.channel and (cast.finish - now) or (now - cast.start)))
    cast.time:SetText(string.format("%.1f", cast.finish - now))
end

local function Cast(f)
    local cast = f.cast
    if not cast then return end
    -- flying: the ride takes the bar (nothing is being cast on a taxi)
    local ride = f.spec.key == "player" and F.DB().playerFlight ~= false and FlightStatus() or nil
    cast.flight = ride
    cast:EnableMouse(ride ~= nil)            -- the tip needs the mouse; otherwise the strip stays out of the way of clicks
    if f.spec.key == "player" and F.CastFlight then
        if ride and F.FancyCast() then          -- the themed bar draws the ride
            cast.finish = nil
            cast:Hide()
            F.CastFlight(ride)
            return
        end
        F.CastFlight(nil)
    end
    if ride then
        cast.name:SetText(ride.dest and ("Flying to " .. ride.dest) or "Flying")
        cast.channel, cast.finish = nil, nil
        cast:SetStatusBarColor(0.12, 0.62, 0.22)     -- green: blue is the mana bar's own colour, and the ride vanished into it
        FlightLook(cast, true)
        cast:SetMinMaxValues(0, ride.total or 1)
        cast:Show()
        CastStep(cast, 0)
        return
    end
    cast:SetAlpha(1)
    FlightLook(cast, false)
    local name, start, finish, channel
    local db, wanted = F.DB(), nil
    if f.spec.key == "player" then wanted = db.playerCast ~= false and not (F.FancyCast and F.FancyCast()) else wanted = db.targetCast == true and not Placing(f) end
    if wanted then name, start, finish, channel = Casting(f.spec.unit) end
    if not Has(name) then cast.finish = nil; cast:Hide(); return end
    if f.spec.key == "target" and F.Kick then F.Kick.Show(cast, channel) end
    cast.name:SetText(name)
    cast.time:SetText("")
    cast.channel, cast.finish = channel, nil
    cast:SetStatusBarColor(channel and 0.2 or 0.95, channel and 0.75 or 0.68, channel and 0.4 or 0.15)
    if Has(start) and Has(finish) and not F.Hidden(start) and not F.Hidden(finish) then
        cast.start, cast.finish = start / 1000, finish / 1000
        cast:SetMinMaxValues(0, cast.finish - cast.start)
        cast:Show()
        CastStep(cast)
    else
        -- hidden times: the game can still run the bar from its own timing, when this client has that
        local get = channel and UnitChannelDuration or UnitCastingDuration
        local ok, timing = pcall(get or error, f.spec.unit)
        if ok and Has(timing) and cast.SetTimerDuration and pcall(cast.SetTimerDuration, cast, timing) then cast:Show()
        else cast:Hide() end
    end
end

-- the ride starts and ends without any game event Pillbox could hear: look a few times a second
do
    local since = 0
    local watcher = CreateFrame("Frame")
    watcher:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.25 then return end
        since = 0
        if not _G.ForeverLazyFlightStatus then pcall(RideStep) end
        local f = frames.player
        if not (f and f.cast) then return end
        local s = F.DB().playerFlight ~= false and FlightStatus() or nil
        local old = f.cast.flight
        if (s == nil) ~= (old == nil) or (s and old and (s.start ~= old.start or s.dest ~= old.dest or s.total ~= old.total)) then Cast(f) end
    end)
end

for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
                     "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START",
                     "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
                     "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" }) do
    F.On(e, function(_, unit)
        local f = (unit == "player" or unit == "target") and frames[unit]
        if f then Cast(f) end
    end)
end

-- a new target may be half way through a cast already: no cast event comes for that, so look as the target changes
F.On("PLAYER_TARGET_CHANGED", function()
    local f = frames.target
    if f then Cast(f) end
end)

-- the game's own cast bar, which mine replaces
local castHidden = false
local function HideGameCast()
    if castHidden then return end
    for _, name in ipairs({ "PlayerCastingBarFrame", "CastingBarFrame" }) do
        local bar = _G[name]
        if bar then
            if securecallfunction then securecallfunction(bar.UnregisterAllEvents, bar); securecallfunction(bar.Hide, bar)
            else bar:UnregisterAllEvents(); bar:Hide() end
            castHidden = true
        end
    end
end

-- my combo points on the target (rogues, and druids as a cat): five pips on the target frame's lower edge
local function Combo(f)
    if not f.combo then return end
    local n = 0
    if F.DB().combo == true and not Placing(f) then n = Plain(GetComboPoints, "player", "target") or 0 end
    for i, pip in ipairs(f.combo) do pip:SetShown(i <= n) end
end

-- a hunter pet's mood: 1 unhappy, 2 content, 3 happy
local MOOD = { { 0.375, 0.5625 }, { 0.1875, 0.375 }, { 0, 0.1875 } }
local function Mood(f)
    if not f.mood then return end
    local get = (C_PetInfo and C_PetInfo.GetPetHappiness) or GetPetHappiness
    local m = MOOD[Plain(get) or 0]
    if m then f.mood.picture:SetTexCoord(m[1], m[2], 0, 0.359375) end
    f.mood:SetShown(m ~= nil)
end

-- the skull, cross and the rest, on the top of the portrait
local function Mark(f)
    if not f.mark then return end
    local index
    if not Placing(f) then index = Get(GetRaidTargetIndex, f.spec.unit) end
    local shown = false
    -- even a hidden number can be handed to the game to pick the picture, never worked on here
    if Has(index) then shown = pcall(SetRaidTargetIconTexture, f.mark, index) end
    f.mark:SetShown(shown)
end

-- a ready check over my own frame
local function Ready(f)
    if f.spec.key ~= "player" or not f.readyCover then return end
    local status
    if not Placing(f) then status = F.ReadyStatus("player") end
    F.ShowReady(f.readyCover, status, f.spec.height)
end

local function Cure(f)
    if f.cure and f.cure:IsShown() then F.PaintCure(f.cure, F.CurePick("player", F.cures)) end
end

local function Update(f)
    Cure(f)
    Ready(f); Name(f); Cast(f); Portrait(f); Health(f); Power(f); Experience(f); Resting(f); Auras(f); Combo(f); Mood(f); Mark(f)
end

F.On("RAID_TARGET_UPDATE", function() for _, f in pairs(frames) do Mark(f) end end)
local function ReadyAll() if frames.player then Ready(frames.player) end end
for _, e in ipairs({ "READY_CHECK", "READY_CHECK_CONFIRM" }) do F.On(e, ReadyAll) end
F.On("READY_CHECK_FINISHED", function()
    ReadyAll()
    if C_Timer then C_Timer.After(6, ReadyAll) end
end)

for _, e in ipairs({ "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_COMBO_POINTS", "PLAYER_COMBO_POINTS" }) do
    F.On(e, function() if frames.target then Combo(frames.target) end end)
end
for _, e in ipairs({ "UNIT_HAPPINESS", "PET_UI_UPDATE" }) do
    F.On(e, function() if frames.pet then Mood(frames.pet) end end)
end

--------------------------------------------------------------------------------
-- The mana tick (MP5): after mana is spent, a spark crosses the bar in the five seconds before spirit regen starts again;
-- after that it crosses once for every two-second regen tick
--------------------------------------------------------------------------------
local WAIT, TICK = 5, 2
local mana = {}               -- spentAt, tickAt, last (the mana seen last, when the game lets it be read)

-- how far across the spark is (0-1) and "wait" or "tick"; nil before anything has happened
function F.TickSpot(now, spentAt, tickAt)
    if spentAt and now - spentAt < WAIT then return (now - spentAt) / WAIT, "wait" end
    local from = tickAt or (spentAt and spentAt + WAIT)
    if not from then return nil end
    return ((now - from) % TICK) / TICK, "tick"
end

-- does this spell cost mana?
local function CostsMana(spellId)
    local get = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
    local costs = Plain(get, spellId)
    for _, c in ipairs(type(costs) == "table" and costs or {}) do
        if not F.Hidden(c.type) and not F.Hidden(c.cost) and c.type == 0 and (c.cost or 0) > 0 then return true end
    end
    return false
end

local function UsesMana()
    return Plain(UnitPowerType, "player") == 0
end

-- Energy comes back every two seconds, full bar or not: the spark crosses once per tick, lined up with the last gain seen
local ENERGY = 3
local energy = {}             -- tickAt, last

local function UsesEnergy()
    return Plain(UnitPowerType, "player") == ENERGY
end

local function WatchEnergy()
    local v = Plain(UnitPower, "player", ENERGY)
    if v and energy.last and v > energy.last then energy.tickAt = GetTime() end
    energy.last = v
end

local function MoveSpark(f)
    local spark = f.tick
    if not spark then return end
    local at, phase
    if UsesEnergy() then
        if F.DB().energyTick == true and energy.tickAt then at, phase = ((GetTime() - energy.tickAt) % TICK) / TICK, "energy" end
    elseif F.DB().playerTick ~= false and UsesMana() then
        at, phase = F.TickSpot(GetTime(), mana.spentAt, mana.tickAt)
    end
    -- nothing to wait for with a full bar
    if phase == "tick" then
        local now, top = Plain(UnitPower, "player", 0), Plain(UnitPowerMax, "player", 0)
        if now and top and now >= top then at = nil end
    end
    if not at then spark:Hide(); return end
    local from, to = f.spec.height - f.spec.bodyX, f.spec.bodyW - 4      -- the part the portrait leaves in sight
    spark:ClearAllPoints()
    spark:SetPoint("CENTER", f.power, "LEFT", from + at * (to - from), 0)
    if phase == "wait" then spark:SetColorTexture(1, 0.82, 0.2, 0.95) else spark:SetColorTexture(1, 1, 1, 0.9) end
    spark:Show()
end

-- mana that goes up outside the wait is a regen tick: line the spark up with it
local function WatchMana()
    local v = Plain(UnitPower, "player", 0)
    local now = GetTime()
    if v and mana.last and v > mana.last and not (mana.spentAt and now - mana.spentAt < WAIT) then mana.tickAt = now end
    mana.last = v
end

F.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellId)
    if unit == "player" and CostsMana(spellId) then mana.spentAt, mana.tickAt = GetTime(), nil end
end)
F.On("UNIT_POWER_FREQUENT", function(_, unit) if unit == "player" then WatchMana(); WatchEnergy() end end)
-- changing form hands me a bar of energy that is not a tick
F.On("UNIT_DISPLAYPOWER", function(_, unit) if unit == "player" then energy.last = nil end end)

function Units.UpdateAll()
    for _, f in pairs(frames) do Update(f) end
end

--------------------------------------------------------------------------------
-- Building
--------------------------------------------------------------------------------
-- a bar inside the body: its outer end follows the body's round end
local function Bar(body, shape, width, height)
    local b = CreateFrame("StatusBar", nil, body)
    b:SetStatusBarTexture(WHITE)
    b:SetSize(width, height)
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints()
    b.back:SetColorTexture(0.12, 0.12, 0.15, 1)
    Mask(b, b.back, shape, body)
    Mask(b, b:GetStatusBarTexture(), shape, body)
    return b
end

local function Text(bar, side, x, font)
    local fs = bar:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetPoint(side, x, 0)
    return fs
end

local function NewSweep(parent, over)
    local cd = CreateFrame("Cooldown", nil, parent, "CooldownFrameTemplate")
    cd:SetAllPoints(over)
    cd:SetSwipeTexture(DISC)                  -- a round sweep for a round icon
    cd:SetSwipeColor(0, 0, 0, 0.7)
    cd:SetDrawEdge(false)
    cd:SetDrawBling(false)
    cd:SetReverse(true)
    cd:SetHideCountdownNumbers(true)
    cd:Hide()
    return cd
end

-- the big places above the target for buffs I can strip: each a secure button, set up once, that casts my dispel on the
-- target. The game itself picks which buff the dispel takes.
local function BuildStrip(f)
    f.strip = {}
    for i = 1, BIGS do
        local x = (i - 1) * (BIG + 4)
        local ring = Disc(f, "BORDER", BIG + 4, 1, 0.82, 0.1)
        ring:SetPoint("BOTTOMLEFT", f, "TOPLEFT", x, 2)
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetSize(BIG, BIG)
        t:SetPoint("CENTER", ring, "CENTER")
        Mask(f, t, DISC, t)
        t.ring = ring
        t.sweep = NewSweep(f, t)
        local b = CreateFrame("Button", "PillboxUF_Strip" .. i, f, "SecureActionButtonTemplate")
        b:SetSize(BIG, BIG)
        b:SetPoint("BOTTOMLEFT", f, "TOPLEFT", x + 2, 4)
        b:SetFrameLevel(f:GetFrameLevel() + 8)
        b:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
        b:SetAttribute("type1", "macro")
        t.cast = b
        Hover(b, t, f.spec.unit, "HELPFUL", i)
        ring:Hide(); t:Hide()
        f.strip[i] = t
    end
end

local function Build(spec)
    local f = CreateFrame("Button", "PillboxUF_" .. spec.key .. "Frame", UIParent, "SecureUnitButtonTemplate")
    f.spec = spec
    f:SetSize(spec.width, spec.height)
    f:SetAttribute("unit", spec.unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    ClickCastFrames = ClickCastFrames or {}
    ClickCastFrames[f] = true

    -- the body: a rim, a dark fill, and the bars on it
    local shape = MEDIA .. (spec.right and "pill_left.tga" or "pill.tga")
    local body = CreateFrame("Frame", nil, f)
    body:SetSize(spec.bodyW, spec.bodyH)
    body:SetPoint("TOPLEFT", spec.bodyX, -(spec.height - spec.bodyH) / 2)
    local rim = f:CreateTexture(nil, "BACKGROUND")
    rim:SetTexture(shape)
    rim:SetVertexColor(RIM[1], RIM[2], RIM[3], 1)
    rim:SetPoint("TOPLEFT", body, "TOPLEFT", -2, 2)
    rim:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 2, -2)
    local back = body:CreateTexture(nil, "BACKGROUND")
    back:SetTexture(shape)
    back:SetVertexColor(0.04, 0.04, 0.06, 1)
    back:SetAllPoints()
    f.body, f.rim = body, rim

    f.health = Bar(body, shape, spec.bodyW, spec.healthH)
    if F.TextureBar then F.TextureBar(f.health) end
    f.health:SetPoint("TOPLEFT")
    -- the target's portrait hides the right end of its bar, so its overheal mark sits left of that
    local heal = F.HealBar(f.health, spec.bodyW, spec.small and 16 or 24, spec.right and spec.height / 2 or 0)
    Mask(heal, heal:GetStatusBarTexture(), shape, body)      -- the heals keep to the pill too
    Mask(heal.over, heal.over:GetStatusBarTexture(), shape, body)
    f.power = Bar(body, shape, spec.bodyW, spec.powerH)
    f.power:SetPoint("TOPLEFT", f.health, "BOTTOMLEFT", 0, -1)
    if spec.xp then
        f.xp = Bar(body, shape, spec.bodyW, 5)
        f.xp:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT")
        f.xp.back:SetColorTexture(0.02, 0.02, 0.04, 1)      -- a dark track, so the purple stands out
        f.xp:SetStatusBarColor(0.78, 0.45, 1)
        -- rested reaches further than the experience, drawn behind it
        f.xp.rested = CreateFrame("StatusBar", nil, f.xp)
        f.xp.rested:SetStatusBarTexture(WHITE)
        f.xp.rested:SetAllPoints()
        f.xp.rested:SetStatusBarColor(0.15, 0.95, 0.55, 1)      -- green: blue read as the same as the purple
        Mask(f.xp.rested, f.xp.rested:GetStatusBarTexture(), shape, body)
    end

    -- the portrait: a round cap over one end
    local face = CreateFrame("Frame", nil, f)
    face:SetSize(spec.height, spec.height)
    face:SetPoint(spec.right and "TOPRIGHT" or "TOPLEFT")
    face:SetFrameLevel(f:GetFrameLevel() + 6)
    f.face = face
    if spec.xp then
        -- the experience as a ring round the portrait (an option): a dark track, rested behind, experience in front
        local xr = CreateFrame("Frame", nil, f)
        xr:SetPoint("CENTER", face, "CENTER")
        xr:SetSize(spec.height + 12, spec.height + 12)
        xr:SetFrameLevel(f:GetFrameLevel() + 7)
        local track = xr:CreateTexture(nil, "BACKGROUND")
        track:SetAllPoints()
        track:SetTexture(MEDIA .. "xp_ring.tga")
        track:SetVertexColor(0.10, 0.11, 0.16, 0.95)      -- a dark track; the gold marks show how many bubbles are still to earn
        -- each arc on a level of its own: on the same one the game may draw the rested over the experience and hide it
        local function Clock(layer, r, g, b, a)
            local cd = CreateFrame("Cooldown", nil, xr, "CooldownFrameTemplate")
            cd:SetAllPoints()
            cd:SetFrameLevel(xr:GetFrameLevel() + layer)
            cd:SetSwipeTexture(MEDIA .. "xp_ring.tga")
            cd:SetSwipeColor(r, g, b, a)
            cd:SetDrawEdge(false); cd:SetDrawBling(false)
            cd:SetReverse(true)
            cd:SetHideCountdownNumbers(true)
            cd.noCooldownCount = true
            cd:Hide()
            return cd
        end
        xr.rested = Clock(1, 0.15, 0.95, 0.55, 1)
        xr.fill = Clock(2, 0.78, 0.45, 1, 1)
        -- the marks: twenty little dividers across the ring, like the notches on the game's experience bar (a bubble is 5%)
        local marks = CreateFrame("Frame", nil, xr)
        marks:SetAllPoints()
        marks:SetFrameLevel(xr:GetFrameLevel() + 6)
        local mid = (spec.height + 2.5) / 2            -- the middle of the ring's band
        for i = 0, 19 do
            local ang = math.rad(i * 18)
            local m = marks:CreateTexture(nil, "OVERLAY")
            m:SetColorTexture(0.96, 0.78, 0.38, 0.95)
            m:SetSize(1.6, 6)
            m:SetPoint("CENTER", marks, "CENTER", mid * math.sin(ang), mid * math.cos(ang))
            if m.SetRotation then m:SetRotation(-ang) end
        end
        xr.marks = marks
        xr:Hide()
        f.xpRing = xr
    end
    Disc(face, "BACKGROUND", spec.height, RIM[1], RIM[2], RIM[3]):SetPoint("CENTER")
    Disc(face, "BORDER", spec.height - 4, 0.14, 0.14, 0.18):SetPoint("CENTER")
    f.flat = face:CreateTexture(nil, "ARTWORK")
    f.flat:SetSize(spec.height - 4, spec.height - 4)
    f.flat:SetPoint("CENTER")
    Mask(face, f.flat, DISC, f.flat)
    -- a 3D model cannot be cut round, so it is the largest square that stays inside the circle
    f.model = CreateFrame("PlayerModel", nil, face)
    f.model:SetSize(spec.model, spec.model)
    f.model:SetPoint("CENTER")

    -- the raid mark sits over the portrait, above the 3D model
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(f:GetFrameLevel() + 11)
    f.mark = top:CreateTexture(nil, "OVERLAY")
    f.mark:SetTexture(MARKS_FILE)
    f.mark:SetSize(spec.small and 18 or 26, spec.small and 18 or 26)
    f.mark:SetPoint("CENTER", face, "TOP", 0, -2)
    f.mark:Hide()
    f.readyCover = F.ReadyCover(f, 12)

    -- texts: the name by the portrait, the numbers at the round end
    local covered = spec.height / 2                -- how much of the bars the portrait hides
    local near, far = spec.right and "RIGHT" or "LEFT", spec.right and "LEFT" or "RIGHT"
    local into = spec.right and -1 or 1
    -- what is written on the health bar stands on a frame of its own, above the heals on the way
    local words = CreateFrame("Frame", nil, f.health)
    words:SetAllPoints()
    words:SetFrameLevel(f.health:GetFrameLevel() + 3)
    f.name = Text(words, near, into * (covered + 6))
    f.name:SetWidth(spec.small and (spec.bodyW - covered - 14) or 100)
    f.name:SetJustifyH(near)
    f.name:SetWordWrap(false)
    if not spec.small then
        -- the name of the player and the target: bigger, so it reads at a glance
        pcall(f.name.SetFont, f.name, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
        f.name:SetWidth(130)
        f.hpText = Text(words, far, -into * 18)
        -- health is the number to read from across the room: bigger and outlined, the others stay small
        pcall(f.hpText.SetFont, f.hpText, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 18, "OUTLINE")
        f.mpText = Text(f.power, far, -into * 14)
        f.level = Text(f.power, near, into * (covered + 6), "GameFontNormalSmall")
    end

    -- the icons; Arrange() puts each row above or under the frame
    local size = spec.icon or ICON
    f.rows = {}
    for r, row in ipairs(spec.rows) do
        f.rows[r] = {}
        for i = 1, spec.icons or ICONS do
            local x = (spec.right and 0 or spec.height) + (i - 1) * (size + 3)
            local ring = Disc(f, "BORDER", size + 2, RIM[1], RIM[2], RIM[3])
            if row.filter == "HARMFUL" then ring:SetVertexColor(0.9, 0.2, 0.2, 1) end
            local t = f:CreateTexture(nil, "ARTWORK")
            t:SetSize(size, size)
            t:SetPoint("CENTER", ring, "CENTER")
            Mask(f, t, DISC, t)
            t.ring, t.x = ring, x
            t.sweep = NewSweep(f, t)
            -- right-click to drop a buff: a secure button that always stands for the same place in the row, so it works
            -- without being changed in combat
            if row.cancel then
                local b = CreateFrame("Button", "PillboxUF_Cancel" .. i, f, "SecureActionButtonTemplate")
                b:SetSize(size, size)
                b:SetFrameLevel(f:GetFrameLevel() + 8)
                b:RegisterForClicks("RightButtonUp", "RightButtonDown")
                b:SetAttribute("type2", "cancelaura")
                b:SetAttribute("unit", "player")
                b:SetAttribute("filter", row.filter)
                b:SetAttribute("index", i)
                t.cancel = b
                Hover(b, t, spec.unit, row.filter, i)     -- the button takes the mouse, so it shows the tooltip too
            else
                local area = CreateFrame("Frame", nil, f)
                area:SetAllPoints(t)
                area:SetFrameLevel(f:GetFrameLevel() + 8)
                area:EnableMouse(true)
                area:Hide()
                t.hover = area
                Hover(area, t, spec.unit, row.filter, i)
            end
            ring:Hide(); t:Hide()
            f.rows[r][i] = t
        end
    end
    if spec.strip then BuildStrip(f) end
    if spec.key == "player" and F.MakeCure then              -- my own dispel button, at the right end of my frame
        f.cure = F.MakeCure(f, "PillboxUF_Cure_self", "player")
        f.cure:SetSize(28, spec.bodyH)
        f.cure:SetPoint("LEFT", f, "RIGHT", 4, 0)
        f.cure.icon:SetSize(24, 24)
    end

    F.Draggable(f, f, spec.pos .. "X", spec.pos .. "Y")
    f:SetScript("OnShow", function() Update(f) end)

    if spec.key == "player" then
        -- the zzz sits over the top of the portrait, above the 3D model
        local over = CreateFrame("Frame", nil, f)
        over:SetAllPoints()
        over:SetFrameLevel(f:GetFrameLevel() + 12)
        f.zzz = over:CreateTexture(nil, "OVERLAY")
        f.zzz:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
        f.zzz:SetTexCoord(0, 0.5, 0, 0.421875)          -- the game's own resting picture
        f.zzz:SetSize(26, 26)
        f.zzz:SetPoint("CENTER", f, "TOPLEFT", 8, -6)
        f.zzz:Hide()
        -- a green arrow on the portrait: hand your quests in and you level
        f.levelUp = over:CreateTexture(nil, "OVERLAY")
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("bags-greenarrow") then
            f.levelUp:SetAtlas("bags-greenarrow")
        else
            f.levelUp:SetTexture("Interface\\Buttons\\Arrow-Up-Up")
            f.levelUp:SetDesaturated(true)
            f.levelUp:SetVertexColor(0.2, 1, 0.3)
        end
        f.levelUp:SetSize(30, 33)
        f.levelUp:SetPoint("CENTER", face, "TOPRIGHT", -5, -7)
        f.levelUp:Hide()
        -- the spark sits on its own layer over the mana bar
        local layer = CreateFrame("Frame", nil, f.power)
        layer:SetAllPoints()
        f.tick = layer:CreateTexture(nil, "OVERLAY")
        f.tick:SetSize(3, spec.powerH + 2)
        f.tick:Hide()
        layer:SetScript("OnUpdate", function() MoveSpark(f) end)
        f.tickLayer = layer
    end

    if spec.key == "target" then
        local over = CreateFrame("Frame", nil, f)
        over:SetAllPoints()
        over:SetFrameLevel(f:GetFrameLevel() + 7)
        f.combo = {}
        for i = 1, 5 do
            local pip = CreateFrame("Frame", nil, over)
            pip:SetSize(12, 12)
            pip:SetPoint("CENTER", body, "BOTTOMLEFT", 22 + (i - 1) * 14, 0)
            Disc(pip, "BACKGROUND", 12, 0.05, 0.05, 0.07):SetPoint("CENTER")
            -- the fifth is red: time to finish
            Disc(pip, "ARTWORK", 8, 1, i == 5 and 0.25 or 0.78, i == 5 and 0.2 or 0.1):SetPoint("CENTER")
            pip:Hide()
            f.combo[i] = pip
        end
    end

    if spec.key == "pet" then
        local mood = CreateFrame("Frame", nil, f)
        mood:SetSize(15, 15)
        mood:SetPoint("CENTER", f, "BOTTOMLEFT", 5, 5)
        mood:SetFrameLevel(f:GetFrameLevel() + 9)
        mood.picture = mood:CreateTexture(nil, "OVERLAY")
        mood.picture:SetTexture("Interface\\PetPaperDollFrame\\UI-PetHappiness")
        mood.picture:SetAllPoints()
        mood:Hide()
        f.mood = mood
    end

    if spec.key == "player" or spec.key == "target" then
        local cast = Bar(body, shape, spec.bodyW, spec.powerH)
        cast:ClearAllPoints()
        cast:SetAllPoints(f.power)                 -- it grows and shrinks with the mana bar
        cast:SetFrameLevel(f.power:GetFrameLevel() + 3)     -- over the numbers and the tick spark
        -- keep the words clear of the portrait, whichever end it caps
        local covered = spec.height - (spec.right and 0 or spec.bodyX) + 6
        if spec.right then covered = spec.height - (spec.width - spec.bodyW - spec.bodyX) + 6 end
        cast.name = Text(cast, "LEFT", spec.right and 14 or covered)
        cast.name:SetWidth(120); cast.name:SetJustifyH("LEFT"); cast.name:SetWordWrap(false)
        cast.time = Text(cast, "RIGHT", spec.right and -covered or -14)
        -- a dark outline round the words, so they read on any colour of bar; and a dark backing used while flying
        for _, fs in ipairs({ cast.name, cast.time }) do
            local font, size = fs:GetFont()
            if font then fs:SetFont(font, math.max(size or 10, 11), "OUTLINE") end
        end
        cast.dim = cast:CreateTexture(nil, "BACKGROUND")
        cast.dim:SetAllPoints()
        cast.dim:SetColorTexture(0, 0, 0, 0.8)
        cast.dim:Hide()
        cast:SetScript("OnUpdate", CastStep)
        cast:SetScript("OnEnter", FlightTip)
        cast:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        cast:Hide()
        f.cast = cast
    end

    -- the target's target has no news of its own, so it is looked at a few times a second while shown
    if spec.key == "targettarget" then
        local since = 0
        f:SetScript("OnUpdate", function(_, elapsed)
            since = since + elapsed
            if since < 0.2 then return end
            since = 0
            Name(f); Health(f); Power(f); Auras(f); Mark(f)
            local who = Plain(UnitGUID, spec.unit)
            if who ~= f.who then f.who = who; Portrait(f) end
        end)
    end
    return f
end

--------------------------------------------------------------------------------
-- Skins: a picture behind the bars, a shine over them and a ring round the portrait (drawn for a portrait at the left,
-- mirrored where it caps the right end). Sizes are the player frame's: a 210 x 46 body and a 60 portrait.
--------------------------------------------------------------------------------
local function Skin(f)
    local key = F.DB().skin
    if key == nil or F.SkinName(key) == "Classic" then
        if f.skin then f.skin.body:Hide(); f.skin.over:Hide(); f.skin.cap:Hide() end
        f.rim:Show()
        return
    end
    local spec, s = f.spec, f.skin
    if not s then
        s = {}
        local sx, sy = spec.bodyW / 210, spec.bodyH / 46
        s.body = f:CreateTexture(nil, "BACKGROUND")
        s.body:SetPoint("TOPLEFT", f.body, "TOPLEFT", spec.right and -14 * sx or 0, 22 * sy)
        s.body:SetPoint("BOTTOMRIGHT", f.body, "BOTTOMRIGHT", spec.right and 0 or 14 * sx, -22 * sy)
        local shine = CreateFrame("Frame", nil, f.body)
        shine:SetAllPoints()
        shine:SetFrameLevel(f.health:GetFrameLevel() + 2)          -- over the bars, under the words and the cast bar
        s.over = shine:CreateTexture(nil, "OVERLAY")
        s.over:SetAllPoints()
        local ring = CreateFrame("Frame", nil, f)
        ring:SetAllPoints(f.face)
        ring:SetFrameLevel(f:GetFrameLevel() + 8)                  -- over the 3D model, under the raid mark
        s.cap = ring:CreateTexture(nil, "ARTWORK")
        s.cap:SetSize(spec.height * 1.8, spec.height * 1.8)
        s.cap:SetPoint("CENTER", f.face, "CENTER")
        f.skin = s
    end
    for part, texture in pairs(s) do
        texture:SetTexture(MEDIA .. "skin_" .. key .. "_" .. part .. ".tga")
        if spec.right then texture:SetTexCoord(1, 0, 0, 1) else texture:SetTexCoord(0, 1, 0, 1) end
        texture:Show()
    end
    f.rim:Hide()
end

--------------------------------------------------------------------------------
-- Showing and placing (never in combat)
--------------------------------------------------------------------------------
local function Pin(region, f, above, x, y)
    region:ClearAllPoints()
    region:SetPoint(above and "BOTTOMLEFT" or "TOPLEFT", f, above and "TOPLEFT" or "BOTTOMLEFT", x, above and y or -y)
end

-- buffs above and debuffs under, or the other way round; the big dispel places go on top of whatever is above
local function Arrange(f)
    local db, spec = F.DB(), f.spec
    local flipped = db[spec.flip] == true
    local lift = 0
    -- the player's debuffs stack above the buffs, clear of the action bars under the frame
    local stacked = spec.key == "player" and not flipped
    local rowH = (spec.icon or ICON) + 4
    for r, row in ipairs(spec.rows) do
        local above = (row.filter == "HELPFUL") ~= flipped
        if stacked then above = true end
        local shown = db[row.option] ~= false
        local up = 0
        if stacked and row.filter == "HARMFUL" and db[spec.rows[1].option] ~= false then up = rowH end
        if above and shown and not (stacked and row.filter == "HARMFUL") then lift = rowH end
        if stacked and row.filter == "HARMFUL" and shown then lift = lift + rowH end
        for _, t in ipairs(f.rows[r]) do
            Pin(t.ring, f, above, t.x - 1, 1 + up)
            if t.cancel then
                Pin(t.cancel, f, above, t.x, 2 + up)
                t.cancel:SetShown(shown)
            end
        end
    end
    for i, t in ipairs(f.strip or {}) do
        local x = (i - 1) * (BIG + 4)
        Pin(t.ring, f, true, x, 2 + lift)
        Pin(t.cast, f, true, x + 2, 4 + lift)
    end
end

function Units.Apply()
    if InCombat() then pending = true; return end
    pending = false
    local db = F.DB()
    for _, spec in ipairs(SPECS) do
        local on = db[spec.on] ~= false
        local f = frames[spec.key]
        if not f and on then
            f = Build(spec)
            frames[spec.key] = f
        end
        if f then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "CENTER", db[spec.pos .. "X"], db[spec.pos .. "Y"])
            if f.strip then
                strip = F.StripSpell()
                local use = strip ~= nil and db.targetDispel ~= false
                for _, slot in ipairs(f.strip) do
                    if use then slot.cast:SetAttribute("macrotext", "/cast [@target,harm,nodead] " .. strip.name) end
                    slot.cast:SetShown(use)
                end
            end
            Arrange(f)
            if f.cure then
                F.cures = F.Cures()
                F.ArmSquare(f, db.cureButtons)
                if F.ArmCure(f.cure, db.cureButtons) then Cure(f) end
            end
            Skin(f)

            -- target frames come and go with the unit; while being arranged they stay up
            if spec.watch and on and not Arranging() then
                RegisterUnitWatch(f)
            else
                if spec.watch and UnregisterUnitWatch then UnregisterUnitWatch(f) end
                f:SetShown(on)
            end
            Update(f)
        end
        if spec.key == "player" and on and db.playerCast ~= false and db.hideGameCast then HideGameCast() end
        -- the game's own combo points float where its target frame was: put them away with it
        if spec.key == "target" and on and db.combo == true and db.hideGameTarget and not gameHidden.ComboFrame and ComboFrame then
            if securecallfunction then securecallfunction(ComboFrame.UnregisterAllEvents, ComboFrame); securecallfunction(ComboFrame.Hide, ComboFrame)
            else ComboFrame:UnregisterAllEvents(); ComboFrame:Hide() end
            gameHidden.ComboFrame = true
        end
        if on and spec.hide and db[spec.hide] and not gameHidden[spec.game] and _G[spec.game] and RegisterStateDriver then
            (securecallfunction or function(fn, ...) return fn(...) end)(RegisterStateDriver, _G[spec.game], "visibility", "hide")
            gameHidden[spec.game] = true
        end
    end
end

local applyRest = F.Apply
F.Apply = function()
    if applyRest then applyRest() end
    Units.Apply()
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
F.On("PLAYER_LOGIN", function() Units.Apply() end)
F.On("PLAYER_REGEN_ENABLED", function() if pending then Units.Apply() end end)
F.On("PLAYER_ENTERING_WORLD", function() Units.UpdateAll() end)
F.On("SPELLS_CHANGED", function() Units.Apply() end)      -- a dispel just learned

local function About(events, fn)
    for _, e in ipairs(events) do
        F.On(e, function(_, unit)
            local f = unit and frames[unit]
            if f then fn(f) end
        end)
    end
end
About({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_FACTION" }, Health)
About({ "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }, Power)
About({ "UNIT_AURA" }, Auras)
About({ "UNIT_AURA" }, Cure)
-- and look again every couple of seconds, so a missed or half-done aura update can never leave the icons blank for long
do
    local tick, acc = CreateFrame("Frame"), 0
    tick:SetScript("OnUpdate", function(_, e)
        acc = acc + e
        if acc < 2 then return end
        acc = 0
        local f = frames.player
        if f and f.rows and not InCombatLockdown() then Auras(f) end
    end)
end
F.On("PLAYER_REGEN_ENABLED", function() local f = frames.player; if f and f.rows then Auras(f) end end)
About({ "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" }, Portrait)
About({ "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED" }, Name)

-- hover the experience bar or the ring round the portrait for the details. It watches the cursor instead of taking the mouse,
-- so it never gets in the way of clicking the frame.
local function Thousands(n)
    local s = tostring(math.floor((n or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

-- the quests in the journal that are finished but not handed in: how many, and the experience they would give
local function DoneQuests()
    local count, xp = 0, 0
    local Q = C_QuestLog
    if not (Q and Q.GetNumQuestLogEntries and Q.GetInfo) then return 0, 0 end
    local ok, n = pcall(Q.GetNumQuestLogEntries)
    if not ok or type(n) ~= "number" then return 0, 0 end
    for i = 1, n do
        local ok2, info = pcall(Q.GetInfo, i)
        if ok2 and type(info) == "table" and not info.isHeader and info.questID then
            local id = info.questID
            local ready = false
            pcall(function()
                if Q.ReadyForTurnIn then ready = Q.ReadyForTurnIn(id) and true or false
                elseif Q.IsComplete then ready = Q.IsComplete(id) and true or false end
            end)
            if ready then
                count = count + 1
                local give
                pcall(function()
                    if GetQuestLogRewardXP then give = GetQuestLogRewardXP(id) end
                    if (type(give) ~= "number" or give == 0) and SelectQuestLogEntry and GetRewardXP then
                        SelectQuestLogEntry(info.questLogIndex or i); give = GetRewardXP()
                    end
                end)
                if type(give) == "number" then xp = xp + give end
            end
        end
    end
    return count, xp
end

local function XPTip(f)
    local xp, top = Get(UnitXP, "player"), Get(UnitXPMax, "player")
    if not (Has(xp) and Has(top) and type(xp) == "number" and type(top) == "number" and top > 0) then return false end
    local owner = (f.xp and f.xp:IsShown()) and f.xp or f.face
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    local level = Plain(UnitLevel, "player")
    GameTooltip:AddLine("Experience" .. (level and ("  -  level " .. level) or ""), 1, 0.82, 0.3)
    local pct = xp / top * 100
    GameTooltip:AddDoubleLine("This level", string.format("%s / %s  (%.1f%%)", Thousands(xp), Thousands(top), pct), 0.8, 0.8, 0.85, 1, 1, 1)
    GameTooltip:AddDoubleLine("To go", string.format("%s  (%.1f%%)", Thousands(top - xp), 100 - pct), 0.8, 0.8, 0.85, 1, 1, 1)
    GameTooltip:AddDoubleLine("Bubbles left", string.format("%d of 20", math.ceil((top - xp) / top * 20 - 0.0001)), 0.8, 0.8, 0.85, 0.96, 0.78, 0.38)
    local rested = Get(GetXPExhaustion)
    if Has(rested) and type(rested) == "number" and rested > 0 then
        GameTooltip:AddDoubleLine("Rested", string.format("%s  (%.0f%% of a level)", Thousands(rested), rested / top * 100), 0.15, 0.95, 0.55, 1, 1, 1)
        GameTooltip:AddLine("Kills give double experience until it runs out.", 0.6, 0.6, 0.65, true)
    else
        GameTooltip:AddDoubleLine("Rested", "none", 0.15, 0.95, 0.55, 0.7, 0.7, 0.7)
    end
    local done, doneXP = DoneQuests()
    if done > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Finished quests to hand in", tostring(done), 1, 0.82, 0.3, 1, 1, 1)
        if doneXP > 0 then
            local after = xp + doneXP
            GameTooltip:AddDoubleLine("They would give", string.format("%s  (%.1f%% of a level)", Thousands(doneXP), doneXP / top * 100), 1, 0.82, 0.3, 1, 1, 1)
            if after >= top then GameTooltip:AddLine("Enough to take you to the next level!", 0.35, 1, 0.45, true)
            else GameTooltip:AddDoubleLine("You would be at", string.format("%.1f%% of this level", after / top * 100), 0.8, 0.8, 0.85, 1, 1, 1) end
        end
    else
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Finished quests to hand in", "none", 1, 0.82, 0.3, 0.7, 0.7, 0.7)
    end
    if Plain(IsResting) then GameTooltip:AddLine("You are resting: rested experience is building.", 0.6, 0.9, 0.6, true) end
    if f.bonusEnds and f.bonusEnds - GetTime() > 0 then
        local left = f.bonusEnds - GetTime()
        GameTooltip:AddDoubleLine("Bonus XP", left >= 3600 and string.format("%.1f hours left", left / 3600) or string.format("%d min left", math.ceil(left / 60)), 0.35, 1, 0.45, 1, 1, 1)
    end
    GameTooltip:Show()
    return true
end

do
    local watch, acc, shown = CreateFrame("Frame"), 0, false
    watch:SetScript("OnUpdate", function(_, e)
        acc = acc + e
        if acc < 0.1 then return end
        acc = 0
        local f = frames.player
        local over = false
        if f and f.face and GameTooltip and f:IsVisible() then
            local cx, cy = GetCursorPosition()
            local s = f:GetEffectiveScale()
            cx, cy = cx / s, cy / s
            if f.xp and f.xp:IsShown() then
                local l, r, t, b = f.xp:GetLeft(), f.xp:GetRight(), f.xp:GetTop(), f.xp:GetBottom()
                if l and cx >= l - 2 and cx <= r + 2 and cy >= b - 3 and cy <= t + 3 then over = true end
            end
            if not over and f.xpRing and f.xpRing:IsShown() then
                local mx, my = f.face:GetCenter()
                if mx then
                    local d = math.sqrt((cx - mx) ^ 2 + (cy - my) ^ 2)
                    local half = f.spec.height / 2
                    if d >= half - 2 and d <= half + 7 then over = true end
                end
            end
        end
        if over then
            -- redraw about once a second so the numbers keep up
            watch.n = ((watch.n or 0) + 1) % 10
            if not shown or watch.n == 0 then shown = XPTip(f) end
        elseif shown then
            shown = false
            if GameTooltip then GameTooltip:Hide() end
        end
    end)
end
F.On("INCOMING_RESURRECT_CHANGED", function() for _, f in pairs(frames) do Health(f) end end)

local function Refresh(key) local f = frames[key]; if f then Update(f) end end
F.On("PLAYER_TARGET_CHANGED", function() Refresh("target"); Refresh("targettarget") end)
F.On("UNIT_TARGET", function(_, unit) if unit == "target" then Refresh("targettarget") end end)

local function Mine() local f = frames.player; if f then Experience(f); Resting(f); Ready(f) end end
for _, e in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING" }) do F.On(e, Mine) end
F.On("PLAYER_LEVEL_UP", function() Refresh("player"); Mine() end)
-- the quest log changes in bursts: look once, half a second after the first of them
local asked
local function Quests()
    if asked then return end
    if not (C_Timer and C_Timer.After) then return Mine() end
    asked = true
    C_Timer.After(0.5, function() asked = false; Mine() end)
end
F.On("QUEST_LOG_UPDATE", Quests)
F.On("PLAYER_ENTERING_WORLD", Quests)
F.On("PLAYER_FOCUS_CHANGED", function() Refresh("focus") end)
F.On("UNIT_PET", function(_, unit) if unit == "player" then Refresh("pet") end end)
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Units.lua"] = true end end
