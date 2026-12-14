-- Manners: when someone buffs me, thank them. Off until I turn it on (autoThank). Shared with ForeverLazy Compass.
--   thank on|off                    the automatic thank
--   thank how emote|custom|whisper  /thank, my own words as an emote, or my own words as a whisper
--   thank text <words>              my own words: %n is their name, %s the buff
--   thank test                      show what would be said, and report every buff I get (until typed again)
-- If the game will not let an addon do it by itself, a small button asks me to click instead (thankByButton).
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local Print = addon.Print

local function DB() return addon.GetDB() end

local CMD = ADDON == "ForeverLazyCompass" and "/fc thank" or "/lazy thank"
local HOWS = { "emote", "custom", "whisper" }
local HOW_NAMES = { emote = "/thank", custom = "my own emote", whisper = "a whisper" }
local WORDS = { custom = "thanks %n for the %s.", whisper = "Thanks for the %s, %n!" }

-- the settings, with what they are until changed
function addon.ThankSettings()
    local db = DB() or {}
    local how = HOW_NAMES[db.thankHow] and db.thankHow or "emote"
    local words = type(db.thankText) == "string" and db.thankText:match("%S") and db.thankText or WORDS[how] or WORDS.whisper
    return { how = how, words = words, wait = tonumber(db.thankWait) or 60, short = tonumber(db.thankShort) or 60,
             skipGroup = db.thankSkipGroup ~= false, note = db.thankNote ~= false }
end
function addon.ThankHowName() return HOW_NAMES[addon.ThankSettings().how] end
function addon.ThankWords(words, name, buff)
    local out = words:gsub("%%([ns])", function(c) return c == "n" and name or buff end)
    return out:sub(1, 250)
end
-- with Forever Lazy installed, its thank-you is the one that speaks: never two thanks for one buff
function addon.ThankQuiet()
    if ADDON == "ForeverLazy" then return false end
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return loaded and loaded("ForeverLazy") and true or false
end

--------------------------------------------------------------------------------
-- The rules (no game needed: tests/thanks.lua)
--------------------------------------------------------------------------------
-- b: { duration, name (of the caster, nil when the game did not say), isPlayer, isMe, inGroup, combat, instance }
-- thanked: caster name -> when. Returns true, or false and why not.
function addon.ThankVerdict(b, thanked, now)
    local set = addon.ThankSettings()
    if (b.duration or 0) < set.short then return false, "too short to be a buff" end
    if not b.name then return false, "the game did not say who cast it" end
    if b.isMe then return false, "that was me" end
    if not b.isPlayer then return false, "not a player" end
    if b.inGroup and set.skipGroup then return false, "in my group" end
    if b.combat then return false, "in combat" end
    if b.instance then return false, "in a dungeon or battleground" end
    if thanked[b.name] and now - thanked[b.name] < set.wait then return false, "thanked them a moment ago" end
    return true
end

--------------------------------------------------------------------------------
-- Which buffs are new
--------------------------------------------------------------------------------
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

local function ReadBuffs()
    local out = {}
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return out end
    for i = 1, 40 do
        local ok, a = pcall(get, "player", i, "HELPFUL")
        if not ok or not a then break end
        if Plain(a.name) and Plain(a.expirationTime) and Plain(a.duration) and a.name then
            out[#out + 1] = { name = a.name, expires = a.expirationTime or 0, duration = a.duration or 0,
                              source = Plain(a.sourceUnit) and a.sourceUnit or nil }
        end
    end
    return out
end

local had          -- buff name -> when it ran out, last time I looked
-- the buffs that were not there before, or have been cast again
function addon.NewBuffs(list)
    local new, now = {}, {}
    for _, b in ipairs(list) do
        now[b.name] = b.expires
        if had and (had[b.name] == nil or b.expires > had[b.name] + 5) then new[#new + 1] = b end
    end
    had = now
    return new
end

--------------------------------------------------------------------------------
-- Saying thanks
--------------------------------------------------------------------------------
local thanked = {}
local verbose = false
local trying, blocked = false, false

-- to: { name =, unit =, buff = }
local function Send(to)
    local set = addon.ThankSettings()
    if set.how == "emote" then
        local fn = _G.DoEmote or (C_ChatInfo and C_ChatInfo.PerformEmote)
        if not fn then return false end
        return pcall(fn, "THANK", to.unit or to.name)
    end
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or _G.SendChatMessage
    if not fn then return false end
    local words = addon.ThankWords(set.words, to.name, to.buff or "buff")
    if set.how == "whisper" then return pcall(fn, words, "WHISPER", nil, to.name) end
    return pcall(fn, words, "EMOTE")
end

local button
local function AskByButton(to)
    if not button then
        button = LookSkin(CreateFrame("Button", ADDON .. "ThankButton", UIParent, "UIPanelButtonTemplate"))
        button:SetSize(200, 28)
        button:SetPoint("CENTER", 0, -160)
        button:RegisterForClicks("AnyUp")
        button:SetScript("OnClick", function(self, which)
            if which ~= "RightButton" and self.to then Send(self.to) end
            self:Hide()
        end)
    end
    button.to = { name = to.name, buff = to.buff }          -- (the nameplate may be someone else by the time it is clicked)
    button:SetText(string.format(L("Thank %s"), to.name))
    button:Show()
    local shown = GetTime()
    button.shown = shown
    if C_Timer then C_Timer.After(20, function() if button.shown == shown then button:Hide() end end) end
end

local function Thank(to)
    if DB().thankByButton == true then AskByButton(to); return "button shown" end
    trying, blocked = true, false
    local ok = Send(to)
    trying = false
    if blocked or not ok then
        DB().thankByButton = true
        Print(L("the game will not let me thank by myself, so from now on a button asks you to click"))
        AskByButton(to)
        return "button shown"
    end
    return "thanked"
end

-- what would be said, on my own screen only
function addon.ThankPreview()
    local set = addon.ThankSettings()
    if set.how == "emote" then Print(L("test: you would /thank Jaina"))
    else Print(string.format(L("test: %s to Jaina: %s"), set.how == "whisper" and L("a whisper") or L("an emote"),
        addon.ThankWords(set.words, "Jaina", "Arcane Intellect"))) end
end

function addon.ThankNextHow()
    local set, db = addon.ThankSettings(), DB()
    for i, how in ipairs(HOWS) do
        if how == set.how then db.thankHow = HOWS[i % #HOWS + 1] break end
    end
    db.thankByButton = nil
end

-- a box to type my own words in
function addon.ThankAskWords()
    if not (StaticPopupDialogs and StaticPopup_Show) then Print(CMD .. " text <words>"); return end
    local key = ADDON:upper() .. "_THANK_WORDS"
    local function Box(popup) return popup.EditBox or popup.editBox end
    StaticPopupDialogs[key] = StaticPopupDialogs[key] or {
        text = L("Your thank-you words. %n is their name, %s is the buff."),
        button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel", hasEditBox = true, editBoxWidth = 280,
        OnShow = function(self) local box = Box(self); if box then box:SetText(addon.ThankSettings().words) end end,
        OnAccept = function(self) local box = Box(self); if box then DB().thankText = box:GetText(); addon.ThankPreview() end end,
        EditBoxOnEnterPressed = function(self) local p = self:GetParent(); DB().thankText = self:GetText(); addon.ThankPreview(); p:Hide() end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopup_Show(key)
end
local function Look()
    local db = DB()
    if not (db and (db.autoThank == true or verbose)) or addon.ThankQuiet() then had = nil; return end
    if not had then addon.NewBuffs(ReadBuffs()); return end
    for _, a in ipairs(addon.NewBuffs(ReadBuffs())) do
        local src = a.source
        local b = { duration = a.duration, combat = UnitAffectingCombat and UnitAffectingCombat("player") and true or false,
                    instance = IsInInstance and (IsInInstance()) and true or false }
        if src and UnitExists(src) then
            local name = GetUnitName and GetUnitName(src, true) or UnitName(src)
            if name and Plain(name) then
                b.name = name
                b.isPlayer = UnitIsPlayer(src) and true or false
                b.isMe = (UnitIsUnit(src, "player") or UnitIsUnit(src, "pet")) and true or false
                b.inGroup = ((UnitInParty and UnitInParty(src)) or (UnitInRaid and UnitInRaid(src))) and true or false
            end
        end
        local yes, why = addon.ThankVerdict(b, thanked, GetTime())
        local done
        if yes then
            thanked[b.name] = GetTime()
            if addon.ThankSettings().note then Print(string.format(L("%s buffed you with %s"), b.name, a.name)) end
            done = Thank({ name = b.name, unit = src, buff = a.name })
        end
        if verbose then
            Print(string.format("thank test: %s, %ds, from %s (%s): %s", a.name, math.floor(a.duration), tostring(b.name), tostring(src), done or why))
        end
    end
end

--------------------------------------------------------------------------------
-- Events and commands
--------------------------------------------------------------------------------
local quietUntil = 0
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do pcall(ev.RegisterEvent, ev, e) end
if ev.RegisterUnitEvent then ev:RegisterUnitEvent("UNIT_AURA", "player") else ev:RegisterEvent("UNIT_AURA") end
ev:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if trying and arg == ADDON then blocked = true end
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- buffs come back after a loading screen: they are not new
        had, quietUntil = nil, GetTime() + 5
    elseif arg == "player" then
        if GetTime() < quietUntil then had = nil; return end
        pcall(Look)
    end
end)

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() ~= "thank" then
        if prev then return prev(self, cmd, rest) end
        return
    end
    local typed = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local a, more = typed:match("^(%S*)%s*(.-)$")
    a = a:lower()
    local db = DB()
    if a == "test" then
        verbose = not verbose
        thanked, had = {}, nil
        if verbose then db.thankByButton = nil; addon.NewBuffs(ReadBuffs()); addon.ThankPreview() end
        Print(L("thank test: ") .. (verbose and "on. Ask someone to buff you." or "off"))
        return true
    end
    if a == "text" then
        if more == "" then addon.ThankAskWords() else db.thankText = more; addon.ThankPreview() end
        return true
    end
    if a == "how" then
        if HOW_NAMES[more:lower()] then db.thankHow, db.thankByButton = more:lower(), nil; addon.ThankPreview()
        else Print(CMD .. " how emote|custom|whisper") end
        if addon.RefreshOptions then addon.RefreshOptions() end
        return true
    end
    if a == "on" then db.autoThank = true elseif a == "off" then db.autoThank = nil end
    had = nil
    if db.autoThank then addon.NewBuffs(ReadBuffs()) end
    Print(L("thank people who buff me: ") .. (db.autoThank == true and "on, with " .. addon.ThankHowName() or "OFF")
        .. "  (" .. CMD .. " on|off|how|text|test)")
    if addon.RefreshOptions then addon.RefreshOptions() end
    return true
end
-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Thanks.lua"] = true end end
