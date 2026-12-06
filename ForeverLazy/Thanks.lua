-- Manners: when someone outside my party or raid buffs me, /thank them. Off until I turn it on (autoThank).
--   /lazy thank on|off     the automatic thank
--   /lazy thank test       say every buff I get, who the game says cast it, and what was done about it (until typed again)
-- If the game will not let an addon do the emote by itself, a small button asks me to click instead (thankByButton).
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local Print = addon.Print

local function DB() return addon.GetDB() end

local LONG = 120          -- seconds: a real buff, not a heal over time or a shield
local AGAIN = 300         -- seconds before the same person is thanked again

--------------------------------------------------------------------------------
-- The rules (no game needed: tests/thanks.lua)
--------------------------------------------------------------------------------
-- b: { duration, name (of the caster, nil when the game did not say), isPlayer, isMe, inGroup, combat, instance }
-- thanked: caster name -> when. Returns true, or false and why not.
function addon.ThankVerdict(b, thanked, now)
    if (b.duration or 0) < LONG then return false, "too short to be a buff" end
    if not b.name then return false, "the game did not say who cast it" end
    if b.isMe then return false, "that was me" end
    if not b.isPlayer then return false, "not a player" end
    if b.inGroup then return false, "in my group" end
    if b.combat then return false, "in combat" end
    if b.instance then return false, "in a dungeon or battleground" end
    if thanked[b.name] and now - thanked[b.name] < AGAIN then return false, "thanked them a moment ago" end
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

local function Emote(who)
    local fn = _G.DoEmote or (C_ChatInfo and C_ChatInfo.PerformEmote)
    if not fn then return false end
    return pcall(fn, "THANK", who)
end

local button
local function AskByButton(name)
    if not button then
        button = LookSkin(CreateFrame("Button", "ForeverLazyThankButton", UIParent, "UIPanelButtonTemplate"))
        button:SetSize(200, 28)
        button:SetPoint("CENTER", 0, -160)
        button:RegisterForClicks("AnyUp")
        button:SetScript("OnClick", function(self, which)
            if which ~= "RightButton" and self.who then Emote(self.who) end
            self:Hide()
        end)
    end
    button.who = name
    button:SetText(string.format(L("Thank %s"), name))
    button:Show()
    local shown = GetTime()
    button.shown = shown
    if C_Timer then C_Timer.After(20, function() if button.shown == shown then button:Hide() end end) end
end

local function Thank(name, unit)
    if DB().thankByButton == true then AskByButton(name); return "button shown" end
    trying, blocked = true, false
    local ok = Emote(unit or name)
    trying = false
    if blocked or not ok then
        DB().thankByButton = true
        Print(L("the game will not let me thank by myself, so from now on a button asks you to click"))
        AskByButton(name)
        return "button shown"
    end
    return "thanked"
end

local function Look()
    local db = DB()
    if not (db and (db.autoThank == true or verbose)) then had = nil; return end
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
            done = Thank(b.name, src)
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
    local a = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
    local db = DB()
    if a == "test" then
        verbose = not verbose
        thanked, had = {}, nil
        if verbose then db.thankByButton = nil; addon.NewBuffs(ReadBuffs()) end
        Print(L("thank test: ") .. (verbose and "on. Ask someone outside your group to buff you." or "off"))
        return true
    end
    if a == "on" then db.autoThank = true elseif a == "off" then db.autoThank = nil end
    had = nil
    if db.autoThank then addon.NewBuffs(ReadBuffs()) end
    Print(L("thank people who buff me: ") .. (db.autoThank == true and "on" or "OFF") .. L("  (/lazy thank on|off|test)"))
    if addon.RefreshOptions then addon.RefreshOptions() end
    return true
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Thanks.lua"] = true end end
