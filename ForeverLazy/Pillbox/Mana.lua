-- Made from PillboxUF\Mana.lua by tools/sync_pillbox.ps1: change it there, not here.
-- Telling the party about my mana, by itself: a word when a fight leaves me low or I sit down to drink, and another
-- when I am done drinking. Off until ticked in the options (or /pillbox mana).
-- The game hides my mana number from addons (a bar can draw it, nothing can read it). It does say whether I am short
-- of mana for a spell, so "low" means: not enough for one more of the spell I pick (my class's big heal to start).
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local Mana = {}
F.Mana = Mana

local DRINK = 430                -- the first rank of Drink: its name in this game's language
local told = false               -- I have said "wait" and owe them a "go"
local sipping = false            -- I have been seen drinking since I said it

local function Fighting() return (InCombatLockdown and InCombatLockdown()) and true or false end
local function Dead() return (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) and true or false end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

local function MaxMana()
    local top = UnitPowerMax and UnitPowerMax("player", 0)
    if not F.Hidden(top) and type(top) == "number" and top > 0 then return top end
end

local function Cost(id)
    local read = C_Spell and C_Spell.GetSpellPowerCost or GetSpellPowerCost
    if not read then return nil end
    local ok, list = pcall(read, id)
    if not ok or type(list) ~= "table" then return nil end
    for _, c in ipairs(list) do
        if (c.type == nil or c.type == 0) and not F.Hidden(c.cost) and type(c.cost) == "number" and c.cost > 0 then return c.cost end
    end
end

local function MySpells()
    local ids, book = {}, C_SpellBook
    if not (book and book.GetNumSpellBookSkillLines) then return ids end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    for line = 1, book.GetNumSpellBookSkillLines() or 0 do
        local info = book.GetSpellBookSkillLineInfo(line)
        if info then
            for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = book.GetSpellBookItemInfo(i, bank)
                if item and item.spellID and not item.isPassive then ids[#ids + 1] = item.spellID end
            end
        end
    end
    return ids
end

-- the big heal "low" is measured by, the best one I have first. Given as first ranks: their names in this language
local HEALS = {
    PALADIN = { 635 },                  -- Holy Light
    PRIEST = { 2060, 2054, 2050 },      -- Greater Heal, Heal, Lesser Heal
    SHAMAN = { 331 },                   -- Healing Wave
    DRUID = { 5185 },                   -- Healing Touch
}

local function Class() return UnitClass and select(2, UnitClass("player")) or "?" end

-- every spell of mine that costs mana, each name once at its dearest rank, dearest first
function Mana.Choices()
    local top, byName, list = MaxMana(), {}, {}
    if not top then return list end
    for _, id in ipairs(MySpells()) do
        local cost, name = Cost(id), SpellName(id)
        if cost and cost <= top and name and not F.Hidden(name) then
            local c = byName[name]
            if not c then
                c = { id = id, name = name, cost = cost, percent = math.floor(cost / top * 100) }
                byName[name], list[#list + 1] = c, c
            elseif cost > c.cost then
                c.id, c.cost, c.percent = id, cost, math.floor(cost / top * 100)
            end
        end
    end
    table.sort(list, function(a, b) if a.cost ~= b.cost then return a.cost > b.cost end return a.name < b.name end)
    return list
end

-- the spell "low" is measured by: the one I picked, else my class's big heal; nil when there is neither.
-- Also its place in the list
function Mana.Yardstick()
    local list, db = Mana.Choices(), F.DB()
    local function Find(name)
        for i, c in ipairs(list) do if c.name == name then return c, i end end
    end
    local picked = db.manaSpell and db.manaSpell[Class()]
    if picked and Find(picked) then return Find(picked) end
    for _, first in ipairs(HEALS[Class()] or {}) do
        local name = SpellName(first)
        if name and Find(name) then return Find(name) end
    end
end

-- the options button: on to the next spell, or back to the one before. Kept for each class
function Mana.NextSpell(back)
    local list, db = Mana.Choices(), F.DB()
    if #list == 0 then return end
    local _, at = Mana.Yardstick()
    local next = at and (at - 1 + (back and -1 or 1)) % #list + 1 or 1
    db.manaSpell = db.manaSpell or {}
    db.manaSpell[Class()] = list[next].name
end
-- true or false: am I short of mana for it; nil when the game will not say
function Mana.Short(yard)
    local usable = C_Spell and C_Spell.IsSpellUsable or IsUsableSpell
    if not (yard and usable) then return nil end
    local ok, _, short = pcall(usable, yard.id)
    if not ok or F.Hidden(short) then return nil end
    return short and true or false
end
-- a five man party only: in a raid every healer doing this would bury the chat
local function Channel()
    if IsInRaid and IsInRaid() then return nil end
    if _G.LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(_G.LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

local last                        -- what happened the last time I might have spoken, for /pillbox mana why

-- kept in the saved settings, newest last, so it can still be read after logging out
local function Note(what)
    last = what
    local db = F.DB()
    db.manaLog = db.manaLog or {}
    table.insert(db.manaLog, (date and (date("%d %b %H:%M:%S") .. "  ") or "") .. what)
    while #db.manaLog > 20 do table.remove(db.manaLog, 1) end
end

local function Say(line)
    local channel = Channel()
    if not channel then return false end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    return (pcall(send, line, channel))
end

local function Speak(line, needShort)
    local db = F.DB()
    if not db.manaCall then return end
    local yard = needShort and Mana.Yardstick()
    local short = needShort and Mana.Short(yard)
    local quiet = told and "I already said wait"
        or needShort and not yard and "no spell is picked to measure by: choose one in /pillbox"
        or Fighting() and "you were still in combat"
        or Dead() and "you were dead"
        or needShort and short == nil and "the game would not say whether you are short of mana"
        or needShort and not short and string.format("you still had mana for %s (%d)", yard.name, yard.cost)
        or not Channel() and "you were not in a five man party"
    if quiet then Note("stayed quiet: " .. quiet); return end
    if Say(line) then told, sipping = true, false; Note("sent to the party: " .. line)
    else Note("the game refused the party message") end
end
-- the game drops a blocked message without an error, and only says so through this event
function Mana.Blocked(who, what)
    if who ~= ADDON or not tostring(what):find("SendChatMessage") then return end
    told = false
    Note("the game BLOCKED the party message")
    F.Print("the game blocked my party message")
end

-- the mana check's own window; without frames (the tests) the lines go to chat
local window
local function Show(lines)
    if not (CreateFrame and UIParent) then
        for _, line in ipairs(lines) do F.Print(line) end
        return
    end
    if not window then
        window = CreateFrame("Frame", "PillboxUFManaWindow", UIParent)
        window:SetSize(420, 220)
        window:SetPoint("CENTER", 0, 120)
        window:SetFrameStrata("DIALOG")
        window:SetClampedToScreen(true)
        window:EnableMouse(true)
        window:SetMovable(true)
        window:RegisterForDrag("LeftButton")
        window:SetScript("OnDragStart", window.StartMoving)
        window:SetScript("OnDragStop", window.StopMovingOrSizing)
        local back = window:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.05, 0.07, 0.09, 0.94)
        local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("Pillbox UF: mana call-out")
        local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)
        window.text = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        window.text:SetPoint("TOPLEFT", 14, -42)
        window.text:SetWidth(392)
        window.text:SetJustifyH("LEFT")
        window.text:SetSpacing(3)
        if UISpecialFrames then table.insert(UISpecialFrames, "PillboxUFManaWindow") end     -- Esc closes it
    end
    window.text:SetText(table.concat(lines, "\n"))
    window:SetHeight(math.max(120, (window.text:GetStringHeight() or 0) + 60))
    window:Show()
end

local function Status(lines)
    local db, yard = F.DB(), Mana.Yardstick()
    lines[#lines + 1] = "mana call-out is " .. (db.manaCall and "on" or "OFF")
    if yard then
        local short = Mana.Short(yard)
        lines[#lines + 1] = string.format("low means: not enough for %s (%d mana, %d%% of yours)", yard.name, yard.cost, yard.percent)
        lines[#lines + 1] = "short of it now: " .. (short == nil and "the game will not say" or short and "YES" or "no")
    else
        lines[#lines + 1] = "low means: nothing yet, pick a spell in /pillbox. Drinking is still called out"
    end
    lines[#lines + 1] = "party chat: " .. (Channel() or "none")
    lines[#lines + 1] = "last time: " .. (last or "no fight ending or drink seen since you logged in")
    local log = db.manaLog or {}
    for i = math.max(1, #log - 4), #log do lines[#lines + 1] = "  " .. log[i] end
    return lines
end

-- /pillbox mana test: sends from a timer, the same way the real call-out does. Without a party it only shows the
-- window, so the measure of "low" can be checked alone.
function Mana.Test()
    if not Channel() then
        Show(Status({ "No party, so only you see this. Your party would get: Low mana, hold up", "" }))
        return
    end
    Show(Status({ "Sending a test line to your party in 2 seconds. If it does not show in party chat, the game dropped it.", "" }))
    local function Send()
        Note("test: asked the game to send")
        if not Say("Mana call-out test, ignore me") then Note("test: the game refused it") end
    end
    if C_Timer and C_Timer.After then C_Timer.After(2, Send) else Send() end
end

-- /pillbox mana why
function Mana.Why() Show(Status({})) end

local drinkName
local function DrinkName()
    drinkName = drinkName or SpellName(DRINK) or "Drink"
    return drinkName
end

-- is the drinking buff on me; nil when the game will not say
local function Sipping()
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok then return nil end
        if not a then return false end
        if F.Hidden(a.name) then return nil end
        if a.name == DrinkName() then return true end
    end
    return false
end

function Mana.Drinking() Speak("Drinking, hold up", false) end
function Mana.FightOver() Speak("Low mana, hold up", true) end
function Mana.FightStarts() told, sipping = false, false end      -- too late to say anything: no "go" after this one
function Mana.Watch()
    if not told then return end
    if not F.DB().manaCall or Dead() then told = false; return end
    local drinking = Sipping()
    if drinking then sipping = true
    elseif drinking == false and sipping and not Fighting() then
        told, sipping = false, false
        Say("Done drinking, go")
    end
end

function Mana.Cast(spellId)
    if type(spellId) ~= "number" or F.Hidden(spellId) then return end
    local name = SpellName(spellId)
    if name and not F.Hidden(name) and name == DrinkName() then Mana.Drinking() end
end
F.On("ADDON_ACTION_BLOCKED", function(_, who, what) Mana.Blocked(who, what) end)
F.On("ADDON_ACTION_FORBIDDEN", function(_, who, what) Mana.Blocked(who, what) end)
F.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellId) if unit == "player" then Mana.Cast(spellId) end end)
-- a moment after the fight, so a drink started straight away is what gets said
F.On("PLAYER_REGEN_ENABLED", function()
    if C_Timer and C_Timer.After then C_Timer.After(1.5, Mana.FightOver) else Mana.FightOver() end
end)
F.On("PLAYER_REGEN_DISABLED", function() Mana.FightStarts() end)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, function() Mana.Watch() end) end
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Mana.lua"] = true end end
