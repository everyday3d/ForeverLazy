-- The level-up card: when I ding, a card says how that level went (time, quests handed in, distance walked, money, deaths),
-- with a button that puts it in the chat box for me to send. On unless unticked (Options > Extras > Alerts).
--   /lazy levelcard           the last card again, or how this level is going so far
--   /lazy levelcard on|off    show it by itself when I level up, or not
-- The counting is a handful of events and runs either way, so a card ticked again part way through a level has its numbers.
local ADDON, ns = ...
if ns.addon and ns.addon.boxerExtras then return end   -- BoxerUI has this one
local L = ns.L
local addon = ns.addon
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local function LookClose(b) return addon.Look and addon.Look.SkinClose(b) or b end
local Print = addon.Print

local function DB() return addon.GetDB() end
local function Key() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?") end

local since                    -- GetTime() of the last moment counted

-- this character's numbers for the level they are on. whole: counted from the start of the level
local function Record()
    local root = addon.GetRoot and addon.GetRoot()
    if not root then return nil end
    root.levelCards = root.levelCards or {}
    local all, key = root.levelCards, Key()
    local r = all[key]
    if not r then
        r = { level = UnitLevel("player") or 1, played = 0, quests = 0, deaths = 0, earned = 0,
              whole = (UnitXP and UnitXP("player") == 0) or nil }
        all[key] = r
    end
    return r
end

-- at login: a level gained while I was not counting starts a fresh record, and money moved meanwhile is not mine to count
local function Start()
    local r = Record()
    if not r then return end
    if r.level ~= (UnitLevel("player") or r.level) then
        addon.GetRoot().levelCards[Key()] = nil
        r = Record()
    end
    r.money = GetMoney and GetMoney()
    since = GetTime()
end

-- add the time and the money since the last time this was asked
local function Count()
    local r = Record()
    if not r then return nil end
    local now = GetTime()
    if since then r.played = r.played + math.max(0, now - since) end
    since = now
    local money = GetMoney and GetMoney()
    if money then
        if r.money and money > r.money then r.earned = r.earned + (money - r.money) end      -- what came in; spending is not taken off
        r.money = money
    end
    return r
end

local function Duration(seconds)
    local m = math.floor(seconds / 60 + 0.5)
    if m < 1 then return L("under a minute") end
    local d, h = math.floor(m / 1440), math.floor(m / 60) % 24
    m = m % 60
    if d > 0 then return string.format("%dd %dh %dm", d, h, m) end
    if h > 0 then return string.format("%dh %dm", h, m) end
    return string.format("%dm", m)
end

local function Money(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return string.format("%dg %ds %dc", g, s, c) end
    if s > 0 then return string.format("%ds %dc", s, c) end
    return string.format("%dc", c)
end

-- the rows of a card: { label, value }
function addon.LevelCardRows(card)
    local rows = { { L("Time played"), Duration(card.played or 0) },
                   { L("Quests handed in"), tostring(card.quests or 0) } }
    if card.yards and card.yards >= 1 and addon.PedometerFormat then
        rows[#rows + 1] = { L("Distance walked"), addon.PedometerFormat(card.yards) }
    end
    if (card.earned or 0) > 0 then rows[#rows + 1] = { L("Money made"), Money(card.earned) } end
    rows[#rows + 1] = { L("Deaths"), tostring(card.deaths or 0) }
    return rows
end

-- one line for the chat
function addon.LevelCardLine(card)
    local parts = { Duration(card.played or 0), (card.quests or 0) .. " " .. (card.quests == 1 and L("quest") or L("quests")) }
    if card.yards and card.yards >= 1 and addon.PedometerFormat then parts[#parts + 1] = addon.PedometerFormat(card.yards) .. " " .. L("walked") end
    parts[#parts + 1] = (card.deaths or 0) .. " " .. (card.deaths == 1 and L("death") or L("deaths"))
    local head = card.done and (L("Ding! Level") .. " " .. card.level) or (L("Level") .. " " .. card.level .. " " .. L("so far"))
    return head .. ": " .. table.concat(parts, ", ")
end

--------------------------------------------------------------------------------
-- The card on screen
--------------------------------------------------------------------------------
local STAY, FADE = 20, 2
local frame

local function Make()
    local f = CreateFrame("Frame", "ForeverLazy_LevelCard", UIParent, "BackdropTemplate")
    f:SetSize(280, 190)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 20,
                    insets = { left = 5, right = 5, top = 5, bottom = 5 } })
    f:SetBackdropColor(0.05, 0.04, 0.08, 0.94)
    if addon.Look then addon.Look.Backdrop(f, 0.94) end
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        DB().pos = DB().pos or {}
        DB().pos.levelcard = { point = point, x = x, y = y }
    end)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    f.title:SetPoint("TOP", 0, -16)
    f.under = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.under:SetPoint("TOP", 0, -42)
    f.rows = {}
    for i = 1, 5 do
        local a = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        a:SetPoint("TOPLEFT", 24, -42 - i * 18)
        local b = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b:SetPoint("TOPRIGHT", -24, -42 - i * 18)
        f.rows[i] = { a, b }
    end
    local close = LookClose(CreateFrame("Button", nil, f, "UIPanelCloseButton"))
    close:SetPoint("TOPRIGHT", -2, -2)
    -- it only fills in the chat box: sending it is up to me
    local share = LookSkin(CreateFrame("Button", nil, f, "UIPanelButtonTemplate"))
    share:SetSize(150, 22)
    share:SetPoint("BOTTOM", 0, 14)
    share:SetText(L("Put it in chat"))
    share:SetScript("OnClick", function()
        if not (f.card and ChatFrame_OpenChat) then return end
        local channel = (IsInRaid and IsInRaid() and "/raid ") or (IsInGroup and IsInGroup() and "/p ") or ""
        ChatFrame_OpenChat(channel .. addon.LevelCardLine(f.card))
    end)
    f.share = share
    -- fades in, stays a while (longer while the mouse is on it), fades away
    f:SetScript("OnUpdate", function(self, dt)
        if self.IsMouseOver and self:IsMouseOver() then self.age = math.min(self.age, STAY - 5) end
        self.age = self.age + dt
        if self.age >= STAY + FADE then self:Hide(); return end
        self:SetAlpha(self.age < 0.5 and self.age * 2 or (self.age > STAY and (STAY + FADE - self.age) / FADE or 1))
    end)
    local pos = DB() and DB().pos and DB().pos.levelcard or { point = "TOP", x = 0, y = -150 }
    f:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)
    f:Hide()
    return f
end

function addon.ShowLevelCard(card)
    frame = frame or Make()
    frame.card = card
    frame.title:SetText(card.done and (L("LEVEL") .. " " .. card.level .. "!") or (L("Level") .. " " .. card.level))
    local under = card.done and (L("How level") .. " " .. (card.level - 1) .. " " .. L("went")) or L("So far")
    if not card.whole then under = under .. " " .. L("(counted for part of it)") end
    frame.under:SetText(under)
    -- a finished card's rows are about the level just done
    local rows = addon.LevelCardRows(card)
    for i, line in ipairs(frame.rows) do
        line[1]:SetText(rows[i] and rows[i][1] or "")
        line[2]:SetText(rows[i] and rows[i][2] or "")
    end
    if addon.DressLevelCard then addon.DressLevelCard(frame, card, rows) end      -- BoxerUI puts its dog on it
    frame.age = 0
    frame:SetAlpha(0)
    frame:Show()
end

-- how this level is going
local function SoFar()
    local r = Count()
    if not r then return nil end
    local p = DB().pedo
    return { level = r.level, played = r.played, quests = r.quests, deaths = r.deaths, earned = r.earned,
             yards = p and DB().pedometer ~= false and p.level or nil, whole = r.whole }
end

--------------------------------------------------------------------------------
-- Counting
--------------------------------------------------------------------------------
local function Ding(newLevel)
    local r = Record()
    if not r then return end
    Count()
    local card = { done = true, level = tonumber(newLevel) or (r.level + 1), played = r.played, quests = r.quests,
                   deaths = r.deaths, earned = r.earned, whole = r.whole }
    local fresh = { level = card.level, played = 0, quests = 0, deaths = 0, earned = 0, money = r.money, whole = true, last = card }
    addon.GetRoot().levelCards[Key()] = fresh
    local function Finish()
        -- the pedometer moves this level's walk aside as I ding: read it once that is done
        local p = DB().pedo
        if p and DB().pedometer ~= false then card.yards = p.lastLevel end
        if DB().levelCard ~= false then addon.ShowLevelCard(card) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(1, Finish) else Finish() end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_LEVEL_UP", "QUEST_TURNED_IN", "PLAYER_DEAD", "PLAYER_MONEY" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg1)
    if not DB() then return end
    if event == "PLAYER_LOGIN" then Start(); return end
    if event == "PLAYER_LEVEL_UP" then Ding(arg1); return end
    local r = Count()
    if not r then return end
    if event == "QUEST_TURNED_IN" then r.quests = r.quests + 1
    elseif event == "PLAYER_DEAD" then r.deaths = r.deaths + 1 end
end)

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "levelcard" then
        local a = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
        if a == "on" then DB().levelCard = true; Print(L("level-up card: on"))
        elseif a == "off" then DB().levelCard = false; Print(L("level-up card: off"))
        else
            local r = Record()
            local card = r and r.last and r.last.level == (UnitLevel("player") or 0) and r.last or nil
            if a == "now" or not card then card = SoFar() end
            if card then addon.ShowLevelCard(card) end
        end
        if addon.RefreshOptions then addon.RefreshOptions() end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["LevelCard.lua"] = true end end
