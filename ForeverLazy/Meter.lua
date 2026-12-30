-- A damage meter that lives in its own chat tab, so it is out of the way. It reads the game's built-in damage meter
-- (C_DamageMeter), the same source Details! uses on this client, and draws a bar and a number for each player.
--   /lazy meter                    make or show the tab (and turn the meter on)
--   /lazy meter off                turn it off
--   /lazy meter dps|damage|healing|hps|taken|interrupts|dispels|deaths     what to show
--   /lazy meter current|overall    this fight, or everything since the last reset
--   /lazy meter rows 8             how many players to list
--   /lazy meter reset              clear the game's meter data
--   /lazy meter debug              what the meter API gave back (for bug reports)
-- In combat the game hides the numbers from addons, so the tab keeps the last picture until the fight is over.
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
if addon.meterQuiet then return end       -- (standalone Deepster, when Forever Lazy is installed too)
local NAMES = addon.meterNames or "ForeverLazy_"
local function LookPanel(f) if addon.Look then addon.Look.Panel(f) end end
local api = ns.api
local Print = addon.Print

local function DB() return addon.GetDB() end

local TAB_NAME = "Meter"
local METRICS = {
    damage     = { enum = "DamageDone",   label = "Damage done" },
    dps        = { enum = "Dps",          label = "Damage per second" },
    healing    = { enum = "HealingDone",  label = "Healing done" },
    hps        = { enum = "Hps",          label = "Healing per second" },
    taken      = { enum = "DamageTaken",  label = "Damage taken" },
    interrupts = { enum = "Interrupts",   label = "Interrupts" },
    dispels    = { enum = "Dispels",      label = "Dispels" },
    deaths     = { enum = "Deaths",       label = "Deaths" },
}

local function IsSecret(v)
    return _G.issecretvalue and _G.issecretvalue(v) or false
end

local function Short(n)
    n = tonumber(n) or 0
    if n >= 1000000 then return string.format("%.2fM", n / 1000000) end
    if n >= 1000 then return string.format("%.1fK", n / 1000) end
    return tostring(math.floor(n + 0.5))
end

--------------------------------------------------------------------------------
-- Where it is drawn: a chat tab named "Meter", else a small window of its own
--------------------------------------------------------------------------------
local frame, usingTab
local lastDrawn            -- what was last drawn (declared up here so everything below shares ONE variable)
local problems = {}

local function FindTab()
    for i = 1, (_G.NUM_CHAT_WINDOWS or 10) do
        local name = GetChatWindowInfo and GetChatWindowInfo(i)
        if name == TAB_NAME then return _G["ChatFrame" .. i] end
    end
end

local function MakeFallback()
    local f = CreateFrame("ScrollingMessageFrame", NAMES .. "MeterWindow", UIParent)
    f:SetSize(340, 200)
    f:SetPoint("BOTTOMLEFT", 20, 200)
    f:SetFontObject(ChatFontNormal or GameFontHighlight)
    f:SetJustifyH("LEFT")
    f:SetFading(false)
    f:SetMaxLines(60)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); if EverydayKit and EverydayKit.Soften then EverydayKit.Soften(bg) end bg:SetColorTexture(0, 0, 0, 0.5)
    return f
end

local lastTabTry = 0
local cleaned = {}          -- chat tabs already stripped of message groups this session

-- a chat tab still counts only while it is still in the chat window list under our name
local function TabStillThere()
    local t = FindTab()
    return t ~= nil and t == frame
end

local function EnsureFrame()
    if frame then
        if usingTab then
            if TabStillThere() then
                -- other addons or the game may add message groups back: keep the tab ours (checked now and then)
                if not cleaned[frame] then
                    cleaned[frame] = true
                    if ChatFrame_RemoveAllMessageGroups then pcall(ChatFrame_RemoveAllMessageGroups, frame) end
                    if ChatFrame_RemoveAllChannels then pcall(ChatFrame_RemoveAllChannels, frame) end
                end
                return frame
            end
            -- the tab was closed or renamed: forget it and make (or find) one again
            frame = nil; usingTab = nil; lastDrawn = nil
        else
            -- in the small fallback window: try to get a real tab again once a minute (never in combat)
            if GetTime() - lastTabTry < 60 or (InCombatLockdown and InCombatLockdown()) then return frame end
            lastTabTry = GetTime()
            local t = FindTab()
            if not t and _G.FCF_OpenNewWindow then
                local ok, made = pcall(FCF_OpenNewWindow, TAB_NAME, true)
                if ok and made then t = made end
            end
            if not t then return frame end
            frame:Hide(); frame = nil; lastDrawn = nil
        end
    end
    local f = FindTab()
    if not f and _G.FCF_OpenNewWindow then
        local prev = _G.SELECTED_CHAT_FRAME
        local ok, made = pcall(FCF_OpenNewWindow, TAB_NAME, true)
        if ok and made then
            f = made
            -- nothing else should ever be written into this tab
            if ChatFrame_RemoveAllMessageGroups then pcall(ChatFrame_RemoveAllMessageGroups, f) end
            if ChatFrame_RemoveAllChannels then pcall(ChatFrame_RemoveAllChannels, f) end
            if prev and FCF_SelectDockFrame then pcall(FCF_SelectDockFrame, prev) end
        else
            problems.tab = "could not make a chat tab: " .. tostring(made)
        end
    end
    if f then
        usingTab = true
        cleaned[f] = true
        if f.SetFading then pcall(f.SetFading, f, false) end
        if f.SetMaxLines then pcall(f.SetMaxLines, f, 120) end
        frame = f
    else
        usingTab = false
        frame = MakeFallback()
    end
    return frame
end

-- How wide a line comes out in the tab's own font, or nil when that cannot be measured. A line wider than the tab wraps onto a
-- second one, and then the buttons at the top are pushed out of sight.
local ruler, rulerOn
local slack, slackWidth, unchecked = 0, nil, false      -- learnt from rows that came out wrapped all the same
local function TextWidth(text)
    if not (frame and frame.GetFont and frame.CreateFontString) then return nil end
    local ok, w = pcall(function()
        if rulerOn ~= frame or not (ruler and ruler.GetStringWidth and ruler:GetStringWidth()) then ruler, rulerOn = frame:CreateFontString(nil, "ARTWORK", "ChatFontNormal"), frame end
        local font, size, flags = frame:GetFont()
        if font then ruler:SetFont(font, size, flags) end
        -- the pictures in a line (icon, bar) are added up by their own widths: the game's measure comes out short of them
        local pictures = 0
        local words = text:gsub("|T[^:|]*:%d+:(%d+)[^|]*|t", function(n) pictures = pictures + tonumber(n); return "" end)
        ruler:SetText(words)
        local width = ruler:GetStringWidth() + pictures
        ruler:Hide()
        return width
    end)
    return ok and tonumber(w) or nil
end
local function TabWidth()
    local w = frame and frame.GetWidth and frame:GetWidth()
    w = tonumber(w)
    if w ~= slackWidth then slack, slackWidth = 0, w end                 -- the tab was resized: measure afresh
    return w and w > 50 and w - 50 - slack or nil      -- (a margin: rows come out wider in the tab than they measure)
end
local function Fits(text)
    local room, w = TabWidth(), TextWidth(text)
    return not (room and w) or w <= room
end

-- The sure test is what the game drew: a row on two lines means less room than was thought, so take some away and draw again.
local function CheckWraps()
    if not (unchecked and frame and type(frame.visibleLines) == "table") then return end
    local seen, wrapped = 0, 0
    pcall(function()
        for _, line in ipairs(frame.visibleLines) do
            if line:IsShown() and (line:GetText() or "") ~= "" then
                seen = seen + 1
                if (tonumber(line:GetNumLines()) or 1) > 1 then wrapped = wrapped + 1 end
            end
        end
    end)
    if seen == 0 then return end            -- not drawn yet: look again next time
    unchecked = false
    if wrapped > 0 then slack = math.min(160, slack + 16) end
    local db = DB()
    if db then db.meterFit = { width = slackWidth, slack = slack, rows = seen, wrapped = wrapped } end     -- (for bug reports)
end

--------------------------------------------------------------------------------
-- Reading the game's meter and drawing it
--------------------------------------------------------------------------------
local function GetSession()
    local DM = _G.C_DamageMeter
    if not (DM and DM.GetCombatSessionFromType and Enum and Enum.DamageMeterType and Enum.DamageMeterSessionType) then
        return nil, "this client has no built-in damage meter"
    end
    local db = DB()
    local metric = METRICS[db.meterMetric or "dps"] or METRICS.dps
    local mt = Enum.DamageMeterType[metric.enum]
    if mt == nil then return nil, "this client does not know " .. metric.label end
    local st = (db.meterSegment == "overall") and Enum.DamageMeterSessionType.Overall or Enum.DamageMeterSessionType.Current
    local ok, s = pcall(DM.GetCombatSessionFromType, st, mt)
    if not ok then return nil, tostring(s) end
    return s, nil, metric
end

local inCombat = false
local lastLines

local function ClassColour(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255), string.format("%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) end
    return 200, 200, 200, "c8c8c8"
end

--------------------------------------------------------------------------------
-- Hover a player: the moves they used and how much of the total each was
--------------------------------------------------------------------------------
local hovering = false      -- the mouse is on a name: do not redraw under it
local hoverSince = 0       -- when the hover started (a hover whose "leave" never came must not freeze the meter)
local scroll = 0            -- how many players are scrolled past at the top of the list (mouse wheel)
local rowInfo = {}          -- link number -> { guid, creatureID, name, class, amount, total, st, mt }

local function SpellLabel(id)
    local name, icon
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id); if ok then name = n end
        local ok2, t = pcall(C_Spell.GetSpellTexture, id); if ok2 then icon = t end
    elseif GetSpellInfo then
        local ok, n, _, t = pcall(GetSpellInfo, id); if ok then name, icon = n, t end
    end
    name = name or ("Spell " .. tostring(id))
    return (icon and ("|T" .. icon .. ":14:14:0:0|t ") or "") .. name
end

local function ShowRowTooltip(owner, link)
    local n = tonumber(tostring(link):match("^addon:flmeter:(%d+)"))
    local r = n and rowInfo[n]
    if not r then GameTooltip:Hide(); return end              -- that list has been replaced since: nothing stale on show
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    local _, _, _, hex = ClassColour(r.class)
    GameTooltip:AddLine("|cff" .. hex .. tostring(r.name) .. "|r")
    local pct = (r.total and r.total > 0) and (r.amount / r.total * 100) or 0
    GameTooltip:AddDoubleLine(r.label or "Total", string.format("%s  (%.1f%% of the group)", Short(r.amount), pct), 1, 0.82, 0, 1, 1, 1)
    if r.per and r.per > 0 then GameTooltip:AddDoubleLine("Per second", Short(r.per), 1, 0.82, 0, 1, 1, 1) end
    if inCombat then
        GameTooltip:AddLine(L("The moves are hidden while you fight"), 0.6, 0.6, 0.6)
    else
        local DM = _G.C_DamageMeter
        local ok, src = false, nil
        if DM and DM.GetCombatSessionSourceFromType then
            ok, src = pcall(DM.GetCombatSessionSourceFromType, r.st, r.mt, r.guid, r.creatureID)
        end
        local spells = ok and type(src) == "table" and src.combatSpells
        if type(spells) == "table" and #spells > 0 then
            local list = {}
            local sum = 0
            for _, sp in ipairs(spells) do
                if IsSecret(sp.totalAmount) or IsSecret(sp.spellID) then list = nil; break end
                list[#list + 1] = sp
                sum = sum + (tonumber(sp.totalAmount) or 0)
            end
            if list then
                table.sort(list, function(a, b) return (a.totalAmount or 0) > (b.totalAmount or 0) end)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(L("Moves used"), 0.7, 0.85, 1)
                for i = 1, math.min(12, #list) do
                    local sp = list[i]
                    local amt = tonumber(sp.totalAmount) or 0
                    local p = sum > 0 and (amt / sum * 100) or 0
                    local extra = (tonumber(sp.amountPerSecond) or 0) > 0 and (" " .. Short(sp.amountPerSecond) .. "/s") or ""
                    GameTooltip:AddDoubleLine(SpellLabel(sp.spellID), string.format("%s  %.1f%%%s", Short(amt), p, extra), 1, 1, 1, 0.8, 0.8, 0.8)
                end
                if #list > 12 then GameTooltip:AddLine(string.format("... and %d more", #list - 12), 0.5, 0.5, 0.5) end
            end
        else
            GameTooltip:AddLine(L("No move list for this one"), 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:Show()
end

local hooked = {}
local function HookTooltips(f)
    if not f or hooked[f] then return end
    hooked[f] = true
    if f.SetHyperlinksEnabled then pcall(f.SetHyperlinksEnabled, f, true) end
    pcall(f.HookScript, f, "OnHyperlinkEnter", function(self, link)
        if tostring(link):find("^addon:flmeter:%d") then hovering = true; hoverSince = GetTime(); pcall(ShowRowTooltip, self, link) end
    end)
    pcall(f.HookScript, f, "OnHyperlinkLeave", function(self, link)
        if tostring(link):find("^addon:flmeter:") then hovering = false; GameTooltip:Hide() end
    end)
    -- the choices under the list: this fight, or everything since the last reset
    pcall(f.HookScript, f, "OnHyperlinkClick", function(_, link)
        local segment = tostring(link):match("^addon:flmeter:show:(%a+)")
        if segment and addon.MeterShow then addon.MeterShow(segment) end
        if tostring(link) == "addon:flmeter:reset" and addon.MeterAskReset then addon.MeterAskReset() end
        if tostring(link) == "addon:flmeter:menu" and addon.MeterMenu then addon.MeterMenu() end
    end)
    -- the mouse wheel moves through the players; the choices and the heading stay where they are
    if f.EnableMouseWheel then pcall(f.EnableMouseWheel, f, true) end
    pcall(f.HookScript, f, "OnMouseWheel", function(self, delta)
        if addon.MeterScroll then addon.MeterScroll(delta > 0 and -1 or 1) end
        if self.ScrollToBottom then self:ScrollToBottom() end       -- the game's own scrolling must not move the picture
    end)
    -- a leave that never arrived (the mouse left the whole tab): hide the tooltip when the mouse is no longer over it
    pcall(f.HookScript, f, "OnUpdate", function(self)
        if not hovering then return end
        -- the mouse left the tab, or the hover has lasted so long a "leave" must have been missed: let the meter move again
        if not self:IsMouseOver() or GetTime() - hoverSince > 12 then hovering = false; GameTooltip:Hide() end
    end)
end

-- inside BoxerUI the choices are tabs standing on the panel the meter sits in, like the chat's tabs on the other side
local TABS = {
    { key = "damage", label = "Damage", tex = "Interface\\Icons\\Ability_DualWield", tip = "Show damage" },
    { key = "healing", label = "Healing", tex = "Interface\\Icons\\Spell_Holy_FlashHeal", tip = "Show healing" },
    { key = "total", label = "Total", gap = 4, tip = "Show totals" },
    { key = "rate", label = "/sec", tip = "Show per second" },
    { key = "current", label = "Fight", gap = 4, tip = "This fight" },
    { key = "overall", label = "All", tip = "Everything since the last reset" },
    { key = "reset", label = "Reset", gap = 4, tip = "Clear the numbers" },
}
local strip
local function Boxed() return ns.embeddedIn == "BoxerUI" end
local function Shown() local db = DB(); return db and db.meterMetric or "dps" end
local function IsRate() local m = Shown(); return m == "dps" or m == "hps" end

-- right-click on the Damage or Healing tab: every list the meter has, its own two first
local OTHERS = { { "taken", "Damage taken" }, { "interrupts", "Interrupts" }, { "dispels", "Dispels" }, { "deaths", "Deaths" } }
local TABMENU = { damage = { { "damage", "Damage done" }, { "dps", "Damage per second" } },
                  healing = { { "healing", "Healing done" }, { "hps", "Healing per second" } } }
local tabMenus = {}
local function TabMenu(key, owner)
    local m = tabMenus[key]
    if not m then
        local list = {}
        for _, c in ipairs(TABMENU[key]) do list[#list + 1] = c end
        for _, c in ipairs(OTHERS) do list[#list + 1] = c end
        m = CreateFrame("Frame", NAMES .. "MeterTabMenu" .. key, UIParent)
        m:SetSize(190, #list * 22 + 12)
        m:SetFrameStrata("FULLSCREEN_DIALOG")
        m:SetClampedToScreen(true)
        m:EnableMouse(true)
        local bg = m:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); if EverydayKit and EverydayKit.Soften then EverydayKit.Soften(bg) end bg:SetColorTexture(0.04, 0.07, 0.10, 0.97)
        m.rows = {}
        for i, choice in ipairs(list) do
            local b = CreateFrame("Button", nil, m)
            b:SetSize(178, 22)
            b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 22)
            local lit = b:CreateTexture(nil, "HIGHLIGHT"); lit:SetAllPoints(); lit:SetColorTexture(0.2, 0.84, 0.75, 0.2)
            local text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight"); text:SetPoint("LEFT", 8, 0); text:SetText(choice[2])
            b:SetScript("OnClick", function() m:Hide(); addon.MeterPick(choice[1]) end)
            m.rows[i] = { text = text, key = choice[1] }
        end
        local away = 0
        m:SetScript("OnShow", function() away = 0 end)
        m:SetScript("OnUpdate", function(self, dt)
            if self:IsMouseOver() then away = 0 else away = away + dt; if away > 2 then self:Hide() end end
        end)
        m:Hide()
        tabMenus[key] = m
    end
    for other, o in pairs(tabMenus) do if other ~= key then o:Hide() end end
    if m:IsShown() then m:Hide(); return end
    for _, row in ipairs(m.rows) do
        local on = Shown() == row.key
        row.text:SetTextColor(1, on and 0.82 or 1, on and 0 or 1)
    end
    m:ClearAllPoints()
    m:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 2)
    GameTooltip:Hide()
    m:Show()
end

local function TabClick(key)
    if key == "damage" then addon.MeterPick(IsRate() and "dps" or "damage")
    elseif key == "healing" then addon.MeterPick(IsRate() and "hps" or "healing")
    elseif key == "total" then
        if IsRate() then addon.MeterPick(Shown() == "dps" and "damage" or "healing") end
    elseif key == "rate" then
        local rate = { damage = "dps", healing = "hps" }
        if rate[Shown()] then addon.MeterPick(rate[Shown()]) end
    elseif key == "reset" then addon.MeterAskReset()
    else addon.MeterShow(key) end
end

-- the same rounded plate the chat tabs wear (from the chat module's picture)
local ROUND = "Interface\\AddOns\\" .. ADDON .. "\\" .. "media\\gabby\\chat_round"      -- (split, so the build leaves the path alone)
local function Pill(b, inset, layer)
    local set, r = {}, 12 - inset
    local function Piece(l, rt)
        local x = b:CreateTexture(nil, "BACKGROUND", nil, layer)
        x:SetTexture(ROUND); x:SetTexCoord(l, rt, 0, 1); set[#set + 1] = x
        return x
    end
    local left, mid, right = Piece(0, 0.5), Piece(0.5, 0.5), Piece(0.5, 1)
    left:SetPoint("TOPLEFT", inset, -inset); left:SetPoint("BOTTOMLEFT", inset, inset); left:SetWidth(r)
    right:SetPoint("TOPRIGHT", -inset, -inset); right:SetPoint("BOTTOMRIGHT", -inset, inset); right:SetWidth(r)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT"); mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    return set
end
local function Tint(set, r, g, b, a) for _, x in ipairs(set) do x:SetVertexColor(r, g, b, a or 1) end end

local function UpdateStrip()
    if not (Boxed() and frame) then return end
    if not strip then
        strip = CreateFrame("Frame", NAMES .. "MeterButtons", frame)
        strip.tabs = {}
        local x = 0
        for _, spec in ipairs(TABS) do
            local b = CreateFrame("Button", nil, strip)
            b.spec = spec
            b.rim, b.fill = Pill(b, 0, 1), Pill(b, 1, 2)
            b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            local wide = math.floor(#spec.label * 6.5 + 12)
            if spec.tex then
                wide = wide + 20
                b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(16, 16); b.icon:SetPoint("LEFT", 6, 0)
                b.icon:SetTexture(spec.tex); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b.label:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
            else b.label:SetPoint("CENTER") end
            b:SetSize(wide, 24)
            x = x + (spec.gap or 0)
            b:SetPoint("LEFT", strip, "LEFT", x, 0)
            x = x + wide + 3
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(self, button)
                if button == "RightButton" and TABMENU[self.spec.key] then TabMenu(self.spec.key, self) else TabClick(self.spec.key) end
            end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(self.spec.tip)
                if TABMENU[self.spec.key] then GameTooltip:AddLine("Right-click for more lists", 0.6, 0.6, 0.6) end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            strip.tabs[#strip.tabs + 1] = b
        end
        strip:SetSize(x, 26)
    end
    local panel = _G.BoxerUIRightPanel
    strip:ClearAllPoints()
    if panel and panel.IsShown and panel:IsShown() then strip:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", 8, 3)
    else strip:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 2) end
    local metric, overall = Shown(), DB().meterSegment == "overall"
    for _, b in ipairs(strip.tabs) do
        local key = b.spec.key
        local on = (key == "damage" and (metric == "damage" or metric == "dps"))
            or (key == "healing" and (metric == "healing" or metric == "hps"))
            or (key == "total" and not IsRate()) or (key == "rate" and IsRate())
            or (key == "current" and not overall) or (key == "overall" and overall)
        if on then Tint(b.rim, 0.35, 0.96, 0.86); Tint(b.fill, 0.07, 0.34, 0.33)
        else Tint(b.rim, 0.13, 0.42, 0.40); Tint(b.fill, 0.05, 0.10, 0.13, 0.9) end
        b.label:SetText((key == "reset" and "|cffff7777Reset|r") or b.spec.label)
    end
end

-- returns the lines to show, or nil with a reason when the numbers are hidden (in combat)
local function BuildLines()
    local s, err, metric = GetSession()
    if not s then return nil, err or "no data" end
    local list = s.combatSources
    if type(list) ~= "table" then return nil, "no data yet" end
    local db = DB()
    -- one hidden entry must not blank the whole list: skip just that one (and say so); only when none can be read is it "hidden"
    local rows, hiddenCount = {}, 0
    for _, src in ipairs(list) do
        if type(src) ~= "table" then
            hiddenCount = hiddenCount + 1
        elseif IsSecret(src.name) or IsSecret(src.totalAmount) or type(src.totalAmount) ~= "number" then
            hiddenCount = hiddenCount + 1
        else
            if IsSecret(src.amountPerSecond) then src.amountPerSecond = nil end
            if IsSecret(src.classFilename) then src.classFilename = nil end
            rows[#rows + 1] = src
        end
    end
    if #rows == 0 and hiddenCount > 0 then return nil, "the numbers are hidden while you fight" end
    local isRate = (metric.enum == "Dps" or metric.enum == "Hps")
    local function Value(r) return tonumber(isRate and r.amountPerSecond or (not isRate and r.totalAmount)) or 0 end
    table.sort(rows, function(a, b) return Value(a) > Value(b) end)
    local maxAmount = (rows[1] and Value(rows[1])) or 0
    -- the group total: the game's number when it can be read, else the sum of the rows shown
    local total = 0
    if not isRate and not IsSecret(s.totalAmount) and type(s.totalAmount) == "number" then
        total = s.totalAmount
    else
        for _, r in ipairs(rows) do total = total + Value(r) end
    end
    local seg = (db.meterSegment == "overall") and "Overall" or "Current fight"
    local dur = (not IsSecret(s.durationSeconds)) and tonumber(s.durationSeconds) or 0
    local lines = { string.format("|cffffd100%s|r  |cff888888%s, %d:%02d|r", metric.label, seg, math.floor(dur / 60), math.floor(dur % 60)) }
    local maxRows = math.min(20, math.max(3, tonumber(db.meterRows) or 8))
    -- never more than the tab can show, or the choices at the top would be pushed out of sight
    local height, size = frame and frame.GetHeight and frame:GetHeight(), nil
    if frame and frame.GetFont then local _, s2 = frame:GetFont(); size = tonumber(s2) end
    if tonumber(height) and size and size > 0 then maxRows = math.min(maxRows, math.max(1, math.floor(height / (size + 1)) - 2)) end
    -- the tooltip rows belong to THIS list only (an old list's players must never show under a new list's names)
    for k in pairs(rowInfo) do rowInfo[k] = nil end
    -- the players to list: the top ones, and me at the bottom when I am further down (like Details)
    local order = {}
    scroll = math.max(0, math.min(scroll, #rows - maxRows))
    for i = 1, math.min(maxRows, #rows) do order[i] = scroll + i end
    local more = ""
    if scroll > 0 then
        more = string.format("  |cff888888%d-%d of %d|r", scroll + 1, scroll + #order, #rows)
    elseif #rows > maxRows then
        more = string.format("  |cff888888%d players, scroll|r", #rows)
    end
    if Fits(lines[1] .. more) then
        lines[1] = lines[1] .. more
    else                    -- a narrow tab: drop the fight's length before the count
        lines[1] = string.format("|cffffd100%s|r", metric.label)
        if Fits(lines[1] .. more) then lines[1] = lines[1] .. more end
    end
    if scroll == 0 and #rows > maxRows then
        for i = maxRows + 1, #rows do
            if rows[i].isLocalPlayer then order[maxRows] = i; break end
        end
    end
    local cards = {}
    for slot, i in ipairs(order) do
        local src = rows[i]
        local amount = Value(src)
        local r, g, b, hex = ClassColour(src.classFilename)
        -- a Details-style bar: the class colour for the share of the top player, a dark track for the rest

        -- the class icon in front
        local icon = ""
        local tc = _G.CLASS_ICON_TCOORDS and src.classFilename and _G.CLASS_ICON_TCOORDS[src.classFilename]
        if tc then
            icon = string.format("|TInterface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES:14:14:0:0:256:256:%d:%d:%d:%d|t ",
                math.floor(tc[1] * 256), math.floor(tc[2] * 256), math.floor(tc[3] * 256), math.floor(tc[4] * 256))
        end
        local name = tostring(src.name or "?"):match("^([^%-]+)") or tostring(src.name or "?")
        local pct = (total > 0) and math.floor(amount / total * 100 + 0.5) or 0
        local per = tonumber(src.amountPerSecond)
        local extra = ""        -- "total (per second, percent)" like Details; a rate metric has no separate per second
        -- the name is a link, so hovering it gives the tooltip (guid and creature id are only used when readable)
        local guid = (not IsSecret(src.sourceGUID)) and src.sourceGUID or nil
        local linkName = name
        if guid or src.sourceCreatureID then
            rowInfo[i] = { guid = guid, creatureID = (not IsSecret(src.sourceCreatureID)) and src.sourceCreatureID or nil, name = name,
                class = src.classFilename, amount = amount, total = total, per = per, label = metric.label,
                st = (db.meterSegment == "overall") and Enum.DamageMeterSessionType.Overall or Enum.DamageMeterSessionType.Current,
                mt = Enum.DamageMeterType[metric.enum] }
            linkName = string.format("|Haddon:flmeter:%d|h%s|h", i, name)
        end
        local detail
        if per and per > 0 and not isRate then detail = string.format("%s, %d%%", Short(per), pct) else detail = string.format("%d%%", pct) end
        local nameCol = src.isLocalPlayer and "ffd100" or hex
        local head = string.format("%s%d. |cff%s%s|r", icon, i, nameCol, linkName)
        local tail = string.format("%s |cff999999(%s)|r", Short(amount), detail)
        cards[#cards + 1] = { head = head, tail = tail, short = Short(amount), amount = amount, r = r, g = g, b = b }
    end
    -- One player, one line. Every bar is the same width, so they can be compared: whatever the longest row leaves over.
    local BARW, room = 90, TabWidth()
    local function Room(tail)
        local least
        for _, c in ipairs(cards) do
            local used = TextWidth(c.head .. "   " .. (tail and c.tail or c.short))
            if used then least = math.min(least or 1000, math.floor(room - used - 6)) end
        end
        return least
    end
    local detailed = true
    if room then
        local left = Room(true)
        if left and left < 60 then detailed, left = false, Room(false) end       -- the bar matters more than the percent
        if left then BARW = math.min(90, left) end
    end
    for _, c in ipairs(cards) do
        local bar = ""
        if BARW >= 16 then
            local width = (maxAmount and maxAmount > 0) and math.max(2, math.floor(BARW * c.amount / maxAmount)) or 2
            bar = string.format("|TInterface\\Buttons\\WHITE8X8:10:%d:0:0:8:8:0:8:0:8:%d:%d:%d|t", width, c.r, c.g, c.b)
            if width < BARW then
                bar = bar .. string.format("|TInterface\\Buttons\\WHITE8X8:10:%d:0:0:8:8:0:8:0:8:50:50:55|t", BARW - width)
            end
            bar = bar .. "  "
        end
        lines[#lines + 1] = c.head .. " " .. bar .. (detailed and c.tail or c.short)
    end
    if #rows == 0 then lines[#lines + 1] = "|cff888888nothing recorded yet|r" end
    if hiddenCount > 0 then lines[#lines + 1] = string.format("|cff888888(%d hidden while you fight)|r", hiddenCount) end
    local function Choice(segment, words)
        local on = ((db.meterSegment == "overall") and "overall" or "current") == segment
        return string.format("|Haddon:flmeter:show:%s|h|cff%s[%s]|r|h", segment, on and "ffd100" or "888888", words)
    end
    -- the choices sit at the top, above the heading: what to show is a drop-down, then which fight
    local short = { dps = "DPS", damage = "Damage", hps = "HPS", healing = "Healing" }
    local showing = short[db.meterMetric or "dps"] or metric.label
    local drop = "|Haddon:flmeter:menu|h|cff7fd4ff[" .. showing .. " |TInterface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up:14:14|t]|r|h"
    local reset = "|Haddon:flmeter:reset|h|cffff7777[Reset]|r|h"
    local top = drop .. "  " .. Choice("current", "This fight") .. "  " .. Choice("overall", "Everything") .. "   " .. reset
    if not Fits(top) then top = drop .. " " .. Choice("current", "Fight") .. " " .. Choice("overall", "All") .. " " .. reset end
    if not Boxed() then table.insert(lines, 1, top) end      -- (BoxerUI has them as buttons above)
    return lines
end

-- the list is written from the bottom up: blank lines under it carry it to the top of the panel
local function PushUp(f, used)
    local height = f.GetHeight and tonumber(f:GetHeight())
    local _, size
    if f.GetFont then _, size = f:GetFont() end
    size = tonumber(size)
    if not (height and size and size > 0) then return end
    for _ = used + 1, math.floor(height / (size + 1)) do f:AddMessage(" ", 1, 1, 1) end
end

local function Draw(lines, note)
    local f = EnsureFrame()
    if not f then return end
    HookTooltips(f)
    -- same picture as before: leave it alone, a redraw would reset the hover and the tooltip
    local key = (lines and table.concat(lines, "\n") or "") .. "|" .. tostring(note)
    if key == lastDrawn then return end
    lastDrawn = key
    unchecked = true
    -- a chat frame can go bad under us (closed while we draw): never let that throw
    local ok = pcall(function()
        if f.Clear then f:Clear() elseif f.ClearAllMessages then f:ClearAllMessages() end
        if lines then
            for _, l in ipairs(lines) do f:AddMessage(l, 1, 1, 1) end
            if note then f:AddMessage("|cff888888" .. note .. "|r", 1, 1, 1) end
            if Boxed() then PushUp(f, #lines + (note and 1 or 0)) end
        else
            f:AddMessage(L("|cffffd100Forever Lazy meter|r"), 1, 1, 1)
            f:AddMessage("|cff888888" .. tostring(note or "waiting") .. "|r", 1, 1, 1)
        end
    end)
    if not ok then lastDrawn = nil; frame = nil; usingTab = nil end       -- next time: find or make the tab again
end

local function Refresh()
    local db = DB()
    if not db or db.meterOn ~= true then return end
    if hovering then return end
    CheckWraps()
    if Boxed() and EnsureFrame() then pcall(UpdateStrip) end
    local lines, why = BuildLines()
    if lines then
        lastLines = lines
        Draw(lines)
    elseif lastLines and inCombat then
        Draw(lastLines, "(" .. tostring(why) .. "; the last picture is shown)")
    else
        Draw(nil, why)
    end
end

--------------------------------------------------------------------------------
-- Live bars in a fight (optional: /lazy meter live on)
--------------------------------------------------------------------------------
-- In a fight the game hides the numbers from addons, so the Meter tab can only keep its last picture. A game bar can still be handed
-- a hidden number and draw it, so for the length of a fight a window of real bars sits over the Meter tab. It goes away when the
-- fight ends and the tab shows the full list again. The order is the game's own (highest first): hidden numbers cannot be sorted.
local ROWH = 16
local live
local liveWhy = "not tried yet"

local function LiveFrame()
    if live then return live end
    if not frame then return nil end
    local f = CreateFrame("Frame", NAMES .. "MeterLive", frame)
    f:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 4)
    f:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -4)
    f:EnableMouse(false)
    LookPanel(f)
    f.head = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.head:SetPoint("TOPLEFT", 6, -3)
    f.bars = {}
    f:Hide()
    live = f
    return f
end

local function LiveRow(f, i)
    local r = f.bars[i]
    if r then return r end
    r = CreateFrame("StatusBar", nil, f)
    r:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    r:SetHeight(ROWH)
    r:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -18 - (i - 1) * (ROWH + 1))
    r:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints(); r.bg:SetColorTexture(0.2, 0.2, 0.22, 0.8)
    r.rank = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.rank:SetPoint("LEFT", 3, 0)
    r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.val:SetPoint("RIGHT", -3, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 18, 0); r.name:SetPoint("RIGHT", r.val, "LEFT", -4, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    f.bars[i] = r
    return r
end

local function HideLive()
    if live then live:Hide() end
end

function addon.MeterLiveOff() HideLive() end

local function LiveOn()
    local db = DB()
    return db and db.meterOn == true and db.meterLive ~= false
end

local function UpdateLive()
    if not (LiveOn() and inCombat) then HideLive(); return end
    local f = LiveFrame()
    if not f then liveWhy = "no Meter tab or window to sit over"; return end
    local s, err, metric = GetSession()
    if not s or type(s.combatSources) ~= "table" then liveWhy = tostring(err or "no data yet"); HideLive(); return end
    local db = DB()
    local list = s.combatSources
    local fit = math.max(1, math.floor(((f:GetHeight() or 120) - 22) / (ROWH + 1)))
    local n = math.min(#list, fit, math.min(20, math.max(3, tonumber(db.meterRows) or 8)))
    local drawn, failed = 0, 0
    local field = (metric.enum == "Dps" or metric.enum == "Hps") and "amountPerSecond" or "totalAmount"
    -- the mouse wheel goes through a raid here too, with my own bar kept in sight at the bottom
    scroll = math.max(0, math.min(scroll, #list - n))
    local order = {}
    for i = 1, n do order[i] = scroll + i end
    for at = scroll + n + 1, #list do
        local ok, mine = pcall(function() return list[at].isLocalPlayer == true end)
        if ok and mine then order[n] = at; break end
    end
    for i = 1, n do
        local place = order[i]
        local src, row = list[place], LiveRow(f, i)
        local ok = pcall(function()
            -- the biggest number sets the bar length: the game's own maximum, else the first player (the list comes highest first)
            if field == "totalAmount" then row:SetMinMaxValues(0, s.maxAmount or list[1].totalAmount)
            else row:SetMinMaxValues(0, list[1][field]) end
            row:SetValue(src[field])
            row.name:SetText(src.name)
            local text = src[field]
            if _G.AbbreviateNumbers then text = _G.AbbreviateNumbers(src[field]) end
            row.val:SetText(text)
        end)
        if ok then
            -- the class colour, when the class can be read (it can be hidden too)
            local okC = pcall(function()
                local c = RAID_CLASS_COLORS[src.classFilename]
                row:SetStatusBarColor(c.r, c.g, c.b)
            end)
            if not okC then row:SetStatusBarColor(0.35, 0.55, 0.9) end
            row.rank:SetText(tostring(place))
            row:Show()
            drawn = drawn + 1
        else
            failed = failed + 1
            row:Hide()
        end
    end
    for i = n + 1, #f.bars do f.bars[i]:Hide() end
    if drawn == 0 then
        -- nothing could be drawn live on this client: step aside so the tab shows its last picture
        liveWhy = failed > 0 and "this client would not draw the hidden numbers on a bar" or "nobody to show yet"
        HideLive()
        return
    end
    liveWhy = string.format("drawing %d bars (%d could not be drawn)", drawn, failed)
    f.head:SetText((metric and metric.label or "") .. "  |cff888888live" .. (#list > n and string.format(", %d-%d of %d", scroll + 1, scroll + n, #list) or "") .. "|r")
    f:Show()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "DAMAGE_METER_COMBAT_SESSION_UPDATED",
                     "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_RESET" }) do
    pcall(ev.RegisterEvent, ev, e)
end

-- forget everything drawn: the next refresh starts from the game's data again
local function ForgetPicture()
    lastLines = nil
    lastDrawn = nil
    hovering = false
    for k in pairs(rowInfo) do rowInfo[k] = nil end
    if GameTooltip then GameTooltip:Hide() end
end

local lastInstanceKey
ev:SetScript("OnEvent", function(_, event)
    local db = DB()
    if event == "DAMAGE_METER_RESET" then
        -- the game cleared its data (reset button, /lazy meter reset, another addon): no old picture or tooltip survives
        ForgetPicture()
        if db and db.meterOn == true and C_Timer then C_Timer.After(0.3, function() pcall(Refresh) end) end
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- zoning: a stale picture and a stuck hover go away; a NEW dungeon or raid starts a fresh meter (switch off: /lazy meter autoreset off)
        inCombat = false
        HideLive()
        ForgetPicture()
        if db then
            local name, itype, _, instId
            if GetInstanceInfo then name, itype, _, _, _, _, _, instId = GetInstanceInfo() end
            local key = (itype == "party" or itype == "raid") and (tostring(instId or name)) or nil
            if key and key ~= lastInstanceKey and lastInstanceKey ~= nil and db.meterAutoReset ~= false and db.meterOn == true
                and C_DamageMeter and C_DamageMeter.ResetAllCombatSessions and not (InCombatLockdown and InCombatLockdown()) then
                pcall(C_DamageMeter.ResetAllCombatSessions)
                Print(L("meter: new ") .. tostring(name) .. L(", so the meter starts fresh (/lazy meter autoreset off to keep old numbers)"))
            end
            if key then lastInstanceKey = key elseif lastInstanceKey == nil then lastInstanceKey = "" end
            if db.meterOn == true and C_Timer then C_Timer.After(2, function() pcall(Refresh) end) end
        end
        return
    elseif event == "PLAYER_LOGIN" then
        if db then db.meterMetric = db.meterMetric or "dps"; db.meterSegment = db.meterSegment or "current" end
        if db and db.meterOn == true and C_Timer then C_Timer.After(5, function() pcall(Refresh) end) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        if LiveOn() then pcall(UpdateLive) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        HideLive()
        if C_Timer then C_Timer.After(0.6, function() pcall(Refresh) end) end
    elseif db and db.meterOn == true and C_Timer then
        C_Timer.After(0.3, function() pcall(Refresh) end)
        if inCombat then pcall(UpdateLive) end
    end
end)

local acc, liveAcc = 0, 0
ev:SetScript("OnUpdate", function(_, dt)
    liveAcc = liveAcc + dt
    if liveAcc >= 0.25 then liveAcc = 0; if inCombat and LiveOn() then pcall(UpdateLive) end end
    acc = acc + dt
    if acc < 1.5 then return end
    acc = 0
    local db = DB()
    if db and db.meterOn == true then pcall(Refresh) end
end)

function addon.MeterScroll(by)
    scroll = math.max(0, scroll + by)
    hovering = false
    if GameTooltip then GameTooltip:Hide() end
    Refresh()
    if inCombat then pcall(UpdateLive) end
end

-- picked by clicking it in the tab
function addon.MeterShow(segment)
    local db = DB()
    if not db or (segment ~= "current" and segment ~= "overall") then return end
    db.meterSegment = segment
    scroll = 0
    hovering, lastDrawn, lastLines = false, nil, nil
    if GameTooltip then GameTooltip:Hide() end
    Refresh()
    if addon.RefreshOptions then addon.RefreshOptions() end
end

function addon.MeterReset()
    if C_DamageMeter and C_DamageMeter.ResetAllCombatSessions then
        pcall(C_DamageMeter.ResetAllCombatSessions)
        hovering, lastDrawn, lastLines = false, nil, nil
        if GameTooltip then GameTooltip:Hide() end
        Print(L("the game's damage meter data was cleared"))
        Refresh()
    else
        Print(L("this client has no damage meter to reset"))
    end
end

-- the drop-down under the first choice in the tab: damage or healing, total or per second
local DROP = { { "damage", "Damage done" }, { "dps", "Damage per second" }, { "healing", "Healing done" }, { "hps", "Healing per second" } }
local menu

function addon.MeterPick(key)
    local db = DB()
    if not db or not METRICS[key] then return end
    db.meterMetric = key
    scroll = 0
    hovering, lastDrawn, lastLines = false, nil, nil
    if menu then menu:Hide() end
    Refresh()
    if addon.RefreshOptions then addon.RefreshOptions() end
end

local function BuildMenu()
    local f = CreateFrame("Frame", NAMES .. "MeterMenu", UIParent)
    f:SetSize(190, #DROP * 22 + 12)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); if EverydayKit and EverydayKit.Soften then EverydayKit.Soften(bg) end bg:SetColorTexture(0.06, 0.09, 0.14, 0.96)
    f.rows = {}
    for i, choice in ipairs(DROP) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(178, 22)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 22)
        local lit = b:CreateTexture(nil, "HIGHLIGHT")
        lit:SetAllPoints(); lit:SetColorTexture(1, 1, 1, 0.12)
        local text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("LEFT", 8, 0)
        text:SetText(choice[2])
        b:SetScript("OnClick", function() addon.MeterPick(choice[1]) end)
        f.rows[i] = { text = text, key = choice[1] }
    end
    -- goes away by itself once the mouse has been off it for a moment
    local away = 0
    f:SetScript("OnShow", function() away = 0 end)
    f:SetScript("OnUpdate", function(self, dt)
        if self:IsMouseOver() then away = 0 else away = away + dt; if away > 2 then self:Hide() end end
    end)
    f:Hide()
    return f
end

function addon.MeterMenu()
    local db = DB()
    if not db then return end
    menu = menu or BuildMenu()
    if menu:IsShown() then menu:Hide(); return end
    for _, row in ipairs(menu.rows) do
        local on = (db.meterMetric or "dps") == row.key
        row.text:SetTextColor(1, on and 0.82 or 1, on and 0 or 1)
    end
    local x, y = 0, 0
    if GetCursorPosition then x, y = GetCursorPosition() end
    local scale = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale - 20, y / scale - 8)
    menu:Show()
end

-- clicking Reset in the tab asks first: there is no getting the numbers back
local ASK = NAMES .. "METER_RESET"
if StaticPopupDialogs then
    StaticPopupDialogs[ASK] = {
        text = L("Are you sure you want to reset the damage meter? All its numbers will be cleared."),
        button1 = YES or "Yes",
        button2 = NO or "No",
        OnAccept = function() addon.MeterReset() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end
function addon.MeterAskReset() if StaticPopup_Show then StaticPopup_Show(ASK) end end

--------------------------------------------------------------------------------
-- On, off, and the commands
--------------------------------------------------------------------------------
function addon.MeterSet(on)
    local db = DB()
    lastDrawn = nil
    db.meterOn = on and true or false
    if on then
        local f = EnsureFrame()
        Print(usingTab and L("the damage meter is on: look for the Meter tab in your chat window")
            or L("the damage meter is on, in a small window (a chat tab could not be made") .. (problems.tab and (": " .. problems.tab) or "") .. ")")
        Refresh()
    else
        if frame and not usingTab then frame:Hide() end
        if frame and usingTab and frame.Clear then frame:Clear(); frame:AddMessage(L("|cff888888Forever Lazy meter is off (/lazy meter)|r"), 1, 1, 1) end
        Print(L("the damage meter is off"))
    end
    if addon.RefreshOptions then addon.RefreshOptions() end
end

local function Debug()
    local DM = _G.C_DamageMeter
    Print(L("meter debug: C_DamageMeter ") .. (DM and "present" or "MISSING") .. L(", tab frame ") .. (FindTab() and "found" or "not found")
        .. L(", drawing in ") .. (frame and (usingTab and "a chat tab" or "the fallback window") or "nothing yet"))
    if problems.tab then Print(L("  tab problem: ") .. problems.tab) end
    Print(L("  live bars in combat: ") .. (LiveOn() and "on" or "off") .. " (" .. tostring(liveWhy) .. ")")
    local s, err = GetSession()
    if not s then Print(L("  session: ") .. tostring(err)); return end
    local list = s.combatSources
    Print(string.format(L("  session: %d sources, total %s, max %s, duration %s"), type(list) == "table" and #list or -1,
        IsSecret(s.totalAmount) and "hidden" or tostring(s.totalAmount), IsSecret(s.maxAmount) and "hidden" or tostring(s.maxAmount),
        IsSecret(s.durationSeconds) and "hidden" or tostring(s.durationSeconds)))
    if type(list) == "table" and list[1] then
        local a = list[1]
        Print(string.format(L("  first source: name %s, total %s, per second %s, class %s"), IsSecret(a.name) and "hidden" or tostring(a.name),
            IsSecret(a.totalAmount) and "hidden" or tostring(a.totalAmount), IsSecret(a.amountPerSecond) and "hidden" or tostring(a.amountPerSecond),
            tostring(a.classFilename)))
    end
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "meter" then
        local db = DB()
        local a = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
        if a == "" or a == "on" then addon.MeterSet(true)
        elseif a == "off" then addon.MeterSet(false)
        elseif a == "debug" then Debug()
        elseif a == "live on" or a == "live" then db.meterLive = true; Print(L("meter: live bars in a fight are on (a window of bars over the Meter tab while you fight; it goes away when the fight ends)"))
        elseif a == "live off" then db.meterLive = false; HideLive(); Print(L("meter: live bars in a fight are off"))
        elseif a:match("^autoreset") then
            local v = a:match("^autoreset%s+(%a+)")
            if v == "off" then db.meterAutoReset = false elseif v == "on" then db.meterAutoReset = nil end
            Print(L("meter: a new dungeon or raid ") .. ((db.meterAutoReset == false) and "keeps the old numbers" or "starts the meter fresh") .. L(" (/lazy meter autoreset on|off)"))
        elseif a == "reset" then
            if C_DamageMeter and C_DamageMeter.ResetAllCombatSessions then pcall(C_DamageMeter.ResetAllCombatSessions); lastLines = nil; Print(L("the game's damage meter data was cleared")); Refresh()
            else Print(L("this client has no damage meter to reset")) end
        elseif a == "current" or a == "overall" then
            db.meterSegment = a; Print(L("meter: showing ") .. (a == "overall" and "everything since the last reset" or "the current fight")); Refresh()
        elseif METRICS[a] then
            db.meterMetric = a; Print(L("meter: showing ") .. METRICS[a].label:lower()); Refresh()
        elseif a:match("^rows%s*(%d+)$") then
            db.meterRows = tonumber(a:match("^rows%s*(%d+)$")); Print(L("meter: listing ") .. db.meterRows .. L(" players")); Refresh()
        else
            Print(L("/lazy meter on|off|reset|debug|live on|live off, dps|damage|healing|hps|taken|interrupts|dispels|deaths, current|overall, rows <n>"))
        end
        if addon.RefreshOptions then addon.RefreshOptions() end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Meter.lua"] = true end end
