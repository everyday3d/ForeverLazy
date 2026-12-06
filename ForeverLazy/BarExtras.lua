-- The rest of LazyBars: an experience bar with skins, the bag buttons and the menu buttons. Bars.lua places, moves and
-- hides them like the other bars; this file knows what goes inside each one.
-- XP bar pictures: tools/make_xp_skins.ps1
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon

local function DB() return addon.GetDB() end

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

addon.ExtraKeys = { "xp", "bags", "menu" }

addon.XPSKINS = {
    { key = "classic", name = "Classic", back = { 0.04, 0.04, 0.06 } },
    { key = "capsule", name = "Liquid capsule", back = { 0.03, 0.06, 0.14 } },
    { key = "royal", name = "Royal gryphon", back = { 0.12, 0.02, 0.04 } },
    { key = "dragon", name = "Dragonfire", back = { 0.08, 0.03, 0.02 } },
    { key = "frost", name = "Frostbound", back = { 0.03, 0.09, 0.15 } },
    { key = "arcane", name = "Arcane", back = { 0.06, 0.02, 0.12 } },
    { key = "tavern", name = "Tavern oak", back = { 0.12, 0.07, 0.03 } },
    { key = "kinison", name = "Sam Kinison", back = { 0.08, 0.01, 0.02 } },
}

function addon.XPSkinPick()
    local key = DB() and DB().xpSkin
    for _, s in ipairs(addon.XPSKINS) do if s.key == key then return s end end
    return addon.XPSKINS[1]
end

-- where they start: the menu and bags where the game has them, experience along the bottom
function addon.ExtraDefaults()
    return {
        xp = { on = true, scale = 1, width = 800, height = 12, point = "BOTTOM", x = 0, y = 4 },
        bags = { on = true, scale = 1, spacing = 2, point = "BOTTOMRIGHT", x = -4, y = 42 },
        menu = { on = true, scale = 1, point = "BOTTOMRIGHT", x = -4, y = 2 },
    }
end

-- Dominos calls these "exp", "bags" and "menu", and leaves a setting out when it is the usual one
function addon.ExtraFromDominos(frames, layout)
    local usual = { xp = { "exp", "BOTTOM", 0, 0 }, bags = { "bags", "BOTTOMRIGHT", 0, 40 }, menu = { "menu", "BOTTOMRIGHT", 0, 0 } }
    for key, u in pairs(usual) do
        local f = frames[u[1]]
        if f and layout[key] then
            local c = layout[key]
            c.on = not f.hidden and f.alpha ~= 0
            c.scale = f.scale or 1
            c.point, c.relPoint = f.point or u[2], f.relPoint
            c.x = f.x or (f.point and 0 or u[3])
            c.y = f.y or (f.point and 0 or u[4])
            if key == "xp" then c.width, c.height = f.width or 1024, f.height or 12 end
            if key == "bags" then c.spacing, c.keyRing = f.spacing or 2, f.keyRing end
        end
    end
end

--------------------------------------------------------------------------------
-- The experience bar
--------------------------------------------------------------------------------
local xpBar

local function Secret(v) return issecretvalue and issecretvalue(v) end

local function Commas(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

function addon.XPText(level, xp, max, rested)
    local text = string.format(L("Level %d  -  %s / %s  (%d%%)"), level, Commas(xp), Commas(max), math.floor(xp * 100 / max))
    if rested and rested > 0 then text = text .. string.format(L("  -  rested %d%%"), math.floor(rested / max * 100 + 0.5)) end
    return text
end

local function AtMaxLevel()
    local max = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    return UnitLevel("player") >= max
end

local function Watched()
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local d = C_Reputation.GetWatchedFactionData()
        if d and d.name then return d.name, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding end
        return nil
    end
    if GetWatchedFactionInfo then
        local name, _, low, high, value = GetWatchedFactionInfo()
        return name, low, high, value
    end
    return nil
end

local function UpdateXP()
    local f = xpBar
    if not f then return end
    local xp, max, rested, text
    if not AtMaxLevel() then
        xp, max = UnitXP("player"), UnitXPMax("player")
        rested = GetXPExhaustion and GetXPExhaustion() or 0
        if not (Secret(xp) or Secret(max)) and max > 0 then
            if Secret(rested) then rested = 0 end
            text = addon.XPText(UnitLevel("player"), xp, max, rested)
        end
    else
        -- no more levels: show the reputation being watched, if there is one
        local name, low, high, value = Watched()
        if name and not (Secret(value) or Secret(high)) then
            xp, max, rested = value - low, math.max(1, high - low), 0
            text = string.format("%s  -  %s / %s", name, Commas(xp), Commas(max))
        else
            xp, max, rested = 1, 1, 0
            text = L("Level") .. " " .. UnitLevel("player")
        end
    end
    f.fill:SetMinMaxValues(0, max)
    f.fill:SetValue(xp)
    f.rest:SetMinMaxValues(0, max)
    local share = 0
    if not (Secret(xp) or Secret(max)) and max > 0 then
        share = math.min(1, xp / max)
        f.rest:SetValue(rested > 0 and math.min(max, xp + rested) or 0)
    else
        f.rest:SetValue(0)
    end
    f.spark:ClearAllPoints()
    f.spark:SetPoint("CENTER", f.fill, "LEFT", share * (f.long or 800), 0)
    f.spark:SetShown(share > 0 and share < 1)
    f.text:SetText(text or "")
    f.text:SetShown(DB().xpText ~= false)
end
addon.XPRefresh = UpdateXP

local function MakeXP(holder)
    local f = {}
    f.back = holder:CreateTexture(nil, "BACKGROUND")
    f.back:SetAllPoints()
    local function Bar(level)
        local b = CreateFrame("StatusBar", nil, holder)
        b:SetAllPoints()
        b:SetFrameLevel(holder:GetFrameLevel() + level)
        return b
    end
    f.rest = Bar(1)
    f.fill = Bar(2)
    local over = CreateFrame("Frame", nil, holder)
    over:SetAllPoints()
    over:SetFrameLevel(holder:GetFrameLevel() + 3)
    f.ticks = {}
    for i = 1, 19 do
        local t = over:CreateTexture(nil, "BACKGROUND")
        t:SetTexture(WHITE)
        t:SetVertexColor(0, 0, 0, 0.45)
        f.ticks[i] = t
    end
    f.mid = over:CreateTexture(nil, "ARTWORK")
    f.capLeft = over:CreateTexture(nil, "OVERLAY")
    f.capRight = over:CreateTexture(nil, "OVERLAY")
    f.capRight:SetTexCoord(1, 0, 0, 1)
    f.spark = over:CreateTexture(nil, "OVERLAY", nil, 2)
    f.text = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall", 3)
    f.text:SetPoint("CENTER", holder, "CENTER", 0, 0)
    holder:EnableMouse(true)
    holder:SetScript("OnEnter", function(self)
        if not (GameTooltip and not AtMaxLevel()) then return end
        local xp, max = UnitXP("player"), UnitXPMax("player")
        if Secret(xp) or Secret(max) or max <= 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(addon.XPText(UnitLevel("player"), xp, max, GetXPExhaustion and GetXPExhaustion() or 0), 1, 0.82, 0)
        GameTooltip:AddLine(string.format(L("%s to go"), Commas(max - xp)), 1, 1, 1)
        GameTooltip:Show()
    end)
    holder:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return f
end

local function DressXP(holder, c)
    local f = xpBar
    local width, height = c.width or 800, c.height or 12
    local skin = addon.XPSkinPick()
    local base = MEDIA .. "xp_" .. skin.key .. "_"
    holder:SetSize(width, height)
    f.long = width
    f.back:SetColorTexture(skin.back[1], skin.back[2], skin.back[3], 0.92)
    f.fill:SetStatusBarTexture(base .. "fill")
    f.rest:SetStatusBarTexture(WHITE)
    f.rest:SetStatusBarColor(0.2, 0.5, 0.95, 0.5)
    for i, t in ipairs(f.ticks) do
        t:SetSize(1, height)
        t:ClearAllPoints()
        t:SetPoint("LEFT", holder, "LEFT", width * i / 20, 0)
    end
    f.mid:SetTexture(base .. "mid")
    f.mid:ClearAllPoints()
    f.mid:SetPoint("LEFT", holder, "LEFT", 0, 0)
    f.mid:SetSize(width, height * 2)
    f.capLeft:SetTexture(base .. "cap")
    f.capRight:SetTexture(base .. "cap")
    f.capLeft:SetSize(height * 4, height * 4)
    f.capRight:SetSize(height * 4, height * 4)
    f.capLeft:ClearAllPoints()
    f.capLeft:SetPoint("CENTER", holder, "LEFT", 0, 0)
    f.capRight:ClearAllPoints()
    f.capRight:SetPoint("CENTER", holder, "RIGHT", 0, 0)
    f.spark:SetTexture(base .. "spark")
    f.spark:SetSize(height * 2.8, height * 2.8)
    UpdateXP()
end

-- (calls on the game's own frames go through Bars.lua's Sec, so what the game's layout code writes is not marked as mine)
local function Sec(obj, name, ...)
    if addon.BarsSec then return addon.BarsSec(obj, name, ...) end
    return obj[name](obj, ...)
end

local gameHushed = false
local function HushGameXP()
    local bar = _G.StatusTrackingBarManager
    if gameHushed or not bar then return end
    gameHushed = true
    Sec(bar, "UnregisterAllEvents")
    Sec(bar, "Hide")
    if hooksecurefunc then hooksecurefunc(bar, "Show", function(self) Sec(self, "Hide") end) end
end

--------------------------------------------------------------------------------
-- The bag buttons
--------------------------------------------------------------------------------
local bagHolder, bagSettings
local bagSeating = false
local BAGS = { "KeyRingButton", "CharacterReagentBag0Slot", "CharacterBag3Slot", "CharacterBag2Slot", "CharacterBag1Slot",
    "CharacterBag0Slot", "MainMenuBarBackpackButton" }

local function SeatBags()
    local holder = bagHolder
    if not holder or bagSeating then return end
    if InCombatLockdown() and _G.MainMenuBarBackpackButton:IsProtected() then return end
    bagSeating = true
    local spacing = bagSettings.spacing or 2
    local x, tall = 2, 0
    for _, name in ipairs(BAGS) do
        local b = _G[name]
        if b then
            if name == "KeyRingButton" and bagSettings.keyRing == false then
                Sec(b, "Hide")
            else
                Sec(b, "SetParent", holder)
                Sec(b, "ClearAllPoints")
                Sec(b, "SetPoint", "LEFT", holder, "LEFT", x, 0)
                Sec(b, "Show")
                x = x + b:GetWidth() + spacing
                tall = math.max(tall, b:GetHeight())
            end
        end
    end
    holder:SetSize(x - spacing + 2, tall + 4)
    bagSeating = false
end

local function MakeBags(holder)
    bagHolder = holder
    local own = _G.BagsBar
    if own then
        if EventRegistry then EventRegistry:UnregisterCallback("MainMenuBarManager.OnExpandChanged", own) end
        Sec(own, "SetParent", addon.BarsHidden)
        if hooksecurefunc and own.Layout then hooksecurefunc(own, "Layout", SeatBags) end
    end
    if _G.BagBarExpandToggle then Sec(_G.BagBarExpandToggle, "Hide") end
end

--------------------------------------------------------------------------------
-- The menu buttons
--------------------------------------------------------------------------------
local menuHolder
local menuSeating = false

local function SeatMenu()
    local menu = _G.MicroMenu
    if not (menuHolder and menu) or menuSeating then return end
    if InCombatLockdown() and menu.IsProtected and menu:IsProtected() then return end
    menuSeating = true
    Sec(menu, "SetParent", menuHolder)
    Sec(menu, "ClearAllPoints")
    Sec(menu, "SetPoint", "CENTER", menuHolder, "CENTER", 0, 0)
    local s = menu.GetScale and menu:GetScale() or 1
    menuHolder:SetSize(menu:GetWidth() * s + 4, menu:GetHeight() * s + 4)
    menuSeating = false
end

local function MakeMenu(holder)
    menuHolder = holder
    local menu = _G.MicroMenu
    if hooksecurefunc then
        -- the game takes the menu for vehicles and the like, then hands it back to its own frame: take it from there
        hooksecurefunc(menu, "SetParent", function(_, parent) if parent == _G.MicroMenuContainer then SeatMenu() end end)
        hooksecurefunc(menu, "SetPoint", function(self) if self:GetParent() == menuHolder then SeatMenu() end end)
    end
end

--------------------------------------------------------------------------------
-- Called by Bars.lua each time the bars are applied. False when the game here has nothing to put in that bar
--------------------------------------------------------------------------------
function addon.ExtraBuild(key, holder, c)
    if key == "xp" then
        if not UnitXP then return false end
        HushGameXP()
        xpBar = xpBar or MakeXP(holder)
        DressXP(holder, c)
    elseif key == "bags" then
        if not _G.MainMenuBarBackpackButton then return false end
        bagSettings = c
        if not bagHolder then MakeBags(holder) end
        SeatBags()
    elseif key == "menu" then
        if not _G.MicroMenu then return false end
        if not menuHolder then MakeMenu(holder) end
        SeatMenu()
    end
    return true
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "UPDATE_FACTION", "PLAYER_ENTERING_WORLD" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function() UpdateXP() end)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["BarExtras.lua"] = true end end
