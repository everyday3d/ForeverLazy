-- Made from PillboxUF\Mana.lua by tools/sync_pillbox.ps1: change it there, not here.
-- Telling the party about my mana, by itself: a word when a fight leaves me low or I sit down to drink below my
-- level, and another when I am topped up. Off until ticked in the options (or /pillbox mana).
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local Mana = {}
F.Mana = Mana

local READY = 90                 -- per cent: enough to pull again
local DRINK = 430                -- the first rank of Drink: its name in this game's language
local told = false               -- I have said "wait" and owe them a "go"

local function Fighting() return (InCombatLockdown and InCombatLockdown()) and true or false end
local function Dead() return (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) and true or false end

-- my mana as a percentage, nil when I have none or the game will not say
function Mana.Percent()
    if not (UnitPower and UnitPowerMax) then return nil end
    local now, top = UnitPower("player", 0), UnitPowerMax("player", 0)
    if F.Hidden(now) or F.Hidden(top) or type(now) ~= "number" or type(top) ~= "number" or top <= 0 then return nil end
    return math.floor(now / top * 100)
end

-- a five man party only: in a raid every healer doing this would bury the chat
local function Channel()
    if IsInRaid and IsInRaid() then return nil end
    if _G.LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(_G.LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

local function Say(line)
    local channel = Channel()
    if not channel then return false end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    return (pcall(send, line, channel))
end

local function Low(words)
    local db = F.DB()
    if not db.manaCall or told or Fighting() or Dead() then return end
    local percent = Mana.Percent()
    if not percent or percent >= (db.manaCallAt or 60) then return end
    if Say(string.format(words, percent)) then told = true end
end

function Mana.Drinking() Low("Drinking, hold up (%d%% mana)") end
function Mana.FightOver() Low("Low mana (%d%%), hold up") end
function Mana.FightStarts() told = false end      -- too late to say anything: no "go" after this one
function Mana.Watch()
    if not told then return end
    if not F.DB().manaCall or Dead() then told = false; return end
    local percent = Mana.Percent()
    if percent and percent >= READY and not Fighting() then
        told = false
        Say("Mana's good, go")
    end
end

local drinkName
function Mana.Cast(spellId)
    if type(spellId) ~= "number" or F.Hidden(spellId) then return end
    local function Name(id)
        if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
        if GetSpellInfo then return (GetSpellInfo(id)) end
    end
    drinkName = drinkName or Name(DRINK) or "Drink"
    local name = Name(spellId)
    if name and not F.Hidden(name) and name == drinkName then Mana.Drinking() end
end

-- the options button: the level I call out below
local LEVELS = { 30, 40, 50, 60, 70, 80 }
function Mana.NextLevel(at, back)
    local i = 4
    for n, level in ipairs(LEVELS) do if level == at then i = n end end
    return LEVELS[(i - 1 + (back and -1 or 1)) % #LEVELS + 1]
end

F.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellId) if unit == "player" then Mana.Cast(spellId) end end)
-- a moment after the fight, so a drink started straight away is what gets said
F.On("PLAYER_REGEN_ENABLED", function()
    if C_Timer and C_Timer.After then C_Timer.After(1.5, Mana.FightOver) else Mana.FightOver() end
end)
F.On("PLAYER_REGEN_DISABLED", function() Mana.FightStarts() end)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, function() Mana.Watch() end) end
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Mana.lua"] = true end end
