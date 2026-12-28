-- The level-up card: when I ding, a card says how that level went (time, quests handed in, distance walked, money, deaths, dungeons),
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
        if r.money and money > r.money then r.earned = r.earned + (money - r.money) end      -- what came in
        if r.money and money < r.money then r.spent = (r.spent or 0) + (r.money - money) end      -- and what went out, kept apart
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

-- the same on the card, each coin in its own colour
local function Coins(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local text = "|cffeda55f" .. c .. "c|r"
    if g > 0 or s > 0 then text = "|cffc7c7cf" .. s .. "s|r " .. text end
    if g > 0 then text = "|cffffd100" .. g .. "g|r " .. text end
    return text
end

-- the game says when a boss falls, not when a dungeon is done: a dungeon counts as cleared when its last boss does. The
-- newer dungeons, whose last boss is not listed here, show how many bosses fell instead
local LAST = {}
for _, name in ipairs({
    "Taragaman the Hungerer", "Bazzalan", "Edwin VanCleef", "Mutanus the Devourer", "Archmage Arugal", "Aku'mai", "Bazil Thredd",
    "Mekgineer Thermaplugg", "Charlga Razorflank", "Bloodmage Thalnos", "Arcanist Doan", "Herod", "High Inquisitor Whitemane",
    "Amnennar the Coldbringer", "Archaedas", "Chief Ukorz Sandscalp", "Princess Theradras", "Shade of Eranikus",
    "Emperor Dagran Thaurissan", "Overlord Wyrmthalak", "General Drakkisath", "Alzzin the Wildshaper", "Prince Tortheldrin",
    "King Gordok", "Balnazzar", "Baron Rivendare", "Lord Aurius Rivendare", "Darkmaster Gandling",
}) do LAST[name] = true end
local AGAIN = 600          -- seconds: two "last bosses" in one run are one clear
local SHOWN = 3            -- dungeons listed on the card

local function Cleared(card)
    local n = 0
    for _, d in ipairs(card.dungeons or {}) do n = n + (d.cleared or 0) end
    return n
end

local function Boss(name, success)
    if success ~= 1 or (issecretvalue and issecretvalue(name)) or type(name) ~= "string" then return end
    local _, kind = (IsInInstance or function() end)()
    if kind ~= "party" then return end
    local where = GetInstanceInfo and GetInstanceInfo()
    if type(where) ~= "string" or where == "" or (issecretvalue and issecretvalue(where)) then return end
    local r = Count()
    if not r then return end
    r.dungeons = r.dungeons or {}
    local d
    for _, have in ipairs(r.dungeons) do if have.name == where then d = have end end
    if not d then d = { name = where, bosses = 0, cleared = 0 }; r.dungeons[#r.dungeons + 1] = d end
    d.bosses = d.bosses + 1
    if LAST[name] and not (d.at and GetTime() - d.at < AGAIN and GetTime() >= d.at) then
        d.cleared, d.at = d.cleared + 1, GetTime()
    end
end

local ICONS = "Interface\\Icons\\"
local ICON = { time = "INV_Misc_PocketWatch_01", quests = "INV_Misc_Note_01", walk = "INV_Boots_05", money = "INV_Misc_Coin_01", spent = "INV_Misc_Coin_03",
               deaths = "INV_Misc_Bone_HumanSkull_01", dungeon = "INV_Misc_Key_03", more = "INV_Misc_Map_01" }

-- the rows of a card: { label, value, picture }
function addon.LevelCardRows(card)
    local rows = { { L("Time played"), Duration(card.played or 0), ICONS .. ICON.time },
                   { L("Quests handed in"), tostring(card.quests or 0), ICONS .. ICON.quests } }
    if card.yards and card.yards >= 1 and addon.PedometerFormat then
        rows[#rows + 1] = { L("Distance walked"), addon.PedometerFormat(card.yards), ICONS .. ICON.walk }
    end
    rows[#rows + 1] = { L("Money made"), Coins(card.earned or 0), ICONS .. ICON.money }
    rows[#rows + 1] = { L("Money spent"), Coins(card.spent or 0), ICONS .. ICON.spent }
    rows[#rows + 1] = { L("Deaths"), tostring(card.deaths or 0), ICONS .. ICON.deaths }
    local dungeons = card.dungeons or {}
    for i = 1, math.min(#dungeons, SHOWN) do
        local d = dungeons[i]
        local how
        if (d.cleared or 0) > 1 then how = L("cleared") .. " x" .. d.cleared
        elseif d.cleared == 1 then how = L("cleared")
        else how = d.bosses .. " " .. (d.bosses == 1 and L("boss") or L("bosses")) end
        rows[#rows + 1] = { d.name, how, ICONS .. ICON.dungeon }
    end
    if #dungeons > SHOWN then rows[#rows + 1] = { L("More dungeons"), tostring(#dungeons - SHOWN), ICONS .. ICON.more } end
    return rows
end

-- one line for the chat
function addon.LevelCardLine(card)
    local parts = { Duration(card.played or 0), (card.quests or 0) .. " " .. (card.quests == 1 and L("quest") or L("quests")) }
    if card.yards and card.yards >= 1 and addon.PedometerFormat then parts[#parts + 1] = addon.PedometerFormat(card.yards) .. " " .. L("walked") end
    parts[#parts + 1] = (card.deaths or 0) .. " " .. (card.deaths == 1 and L("death") or L("deaths"))
    local done = Cleared(card)
    if done > 0 then parts[#parts + 1] = done .. " " .. (done == 1 and L("dungeon cleared") or L("dungeons cleared")) end
    local head = card.done and (L("Ding! Level") .. " " .. card.level) or (L("Level") .. " " .. card.level .. " " .. L("so far"))
    return head .. ": " .. table.concat(parts, ", ")
end

--------------------------------------------------------------------------------
-- The card on screen
--------------------------------------------------------------------------------
local STAY, FADE = 8, 2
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
        if self.stay then return end          -- a milestone card: the everyday spot stays put
        local point, _, _, x, y = self:GetPoint()
        DB().pos = DB().pos or {}
        DB().pos.levelcard = { point = point, x = x, y = y }
    end)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    f.title:SetPoint("TOP", 0, -16)
    f.under = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.under:SetPoint("TOP", 0, -42)
    f.rows = {}
    for i = 1, 10 do
        local a = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        a:SetPoint("TOPLEFT", 40, -42 - i * 18)
        local b = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b:SetPoint("TOPRIGHT", -24, -42 - i * 18)
        local icon = f:CreateTexture(nil, "OVERLAY")
        icon:SetSize(14, 14)
        icon:SetPoint("RIGHT", a, "LEFT", -5, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f.rows[i] = { a, b, icon }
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
        if self.IsMouseOver and self:IsMouseOver() then self.age = math.min(self.age, (self.stay or STAY) - 2) end
        self.age = self.age + dt
        local stay = self.stay or STAY
        if self.age >= stay + FADE then self:Hide(); return end
        self:SetAlpha(self.age < 0.5 and self.age * 2 or (self.age > stay and (stay + FADE - self.age) / FADE or 1))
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
        if rows[i] then line[3]:SetTexture(rows[i][3]); line[3]:Show() else line[3]:Hide() end
    end
    frame:SetHeight(190 + math.max(0, #rows - 5) * 18)          -- dungeons make it taller
    if addon.DressLevelCard then addon.DressLevelCard(frame, card, rows) end      -- BoxerUI puts its dog on it
    if _G.PillboxSparkle then _G.PillboxSparkle(frame, card.done and "level" or "soft") end      -- drifting stars
    frame.age = 0
    frame:SetAlpha(0)
    frame:Show()
end

-- how this level is going
local function SoFar()
    local r = Count()
    if not r then return nil end
    local p = DB().pedo
    return { level = r.level, played = r.played, quests = r.quests, deaths = r.deaths, earned = r.earned, spent = r.spent, dungeons = r.dungeons,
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
                   deaths = r.deaths, earned = r.earned, spent = r.spent, whole = r.whole, dungeons = r.dungeons }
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
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_LEVEL_UP", "QUEST_TURNED_IN", "PLAYER_DEAD", "PLAYER_MONEY", "ENCOUNTER_END" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg1, arg2, _, _, arg5)
    if not DB() then return end
    if event == "ENCOUNTER_END" then Boss(arg2, arg5); return end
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
            local preview = tonumber(a)
            if preview and preview >= 2 and preview <= 60 then
                card = SoFar()
                if card then card.done, card.level = true, preview end
            end
            if card then addon.ShowLevelCard(card) end
        end
        if addon.RefreshOptions then addon.RefreshOptions() end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["LevelCard.lua"] = true end end
