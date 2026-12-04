-- Made from PillboxUF\Core.lua by tools/sync_pillbox.ps1: change it there, not here.
-- Shared by every kind of frame (raid now, unit frames later): settings, what the game will tell about a unit, events and
-- commands. The game may hide some values from addons (health above all): those are only ever handed straight to the
-- widgets that can draw them, never added up or compared.
--   /pillbox           options (/pbuf does the same)
--   /pillbox test [n]      preview with n sample players (5, 10, 25, 40); /pillbox test off
--   /pillbox lock          lock the frames in place, or let them be dragged again
--   /pillbox reset         put the frames back in the middle
--   /pillbox check         say which values this client hides from addons
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox

local F = {}
ns.F = F

-- Inside Forever Lazy (ns.embedded) it is an option, off to start with, and keeps its own saved settings. The standalone
-- addon, when installed, is the one that runs.
F.embedded = ns.embedded == true
local DBNAME = F.embedded and "ForeverLazyPillboxDB" or "PillboxUFDB"

-- asked once, as the game logs me in: ticking or unticking the option takes a /reload
function F.Wanted()
    if not F.embedded then return true end
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if loaded and loaded("PillboxUF") then return false end
    local host = ns.host and ns.host.addon
    local db = host and host.GetDB and host.GetDB()
    return db ~= nil and db.pillbox == true
end

local DEFAULTS = {
    -- each raid size keeps its own square size and place; a party uses the 10-man one
    -- horizontal: groups run down (false) or across (true)
    sizes = {
        [10] = { width = 90, height = 48, spacing = 3, horizontal = false, x = -300, y = 80 },
        [25] = { width = 72, height = 42, spacing = 3, horizontal = false, x = -300, y = 80 },
        [40] = { width = 64, height = 36, spacing = 3, horizontal = false, x = -300, y = 80 },
    },
    mana = true, rangeFade = true, aggroTint = true, classColor = true, solo = false, heals = true, group = true, hideGame = true, locked = false,
    player = true, player3d = true, playerXP = true, playerBuffs = true, playerDebuffs = true, playerFlip = false, playerTick = true, playerResting = true, playerCast = true, hideGameCast = true, targetFlip = false, totFlip = false, totBuffs = true, totDebuffs = true, hideGamePlayer = true, playerX = -330, playerY = -140,
    target = true, targettarget = true, targetDebuffs = true, targetBuffs = true, targetDispel = true, hideGameTarget = true,
    targetX = 90, targetY = -140, totX = 340, totY = -152,
    spots = { border = "dispel", center = "debuff", topleft = "aggro", topright = "mark", bottomleft = "leader", bottomright = "ready" },
}
F.DEFAULTS = DEFAULTS

local function Fill(into, from)
    for k, v in pairs(from) do
        if type(v) == "table" then
            into[k] = type(into[k]) == "table" and into[k] or {}
            Fill(into[k], v)
        elseif into[k] == nil then
            into[k] = v
        end
    end
    return into
end
F.Fill = Fill

F.SIZES = { 10, 25, 40 }

-- settings saved when there was one size for every raid: start all three from it
local ONE_SIZE = { "width", "height", "spacing", "horizontal", "x", "y" }
local function SplitSizes(db)
    if db.sizes then return end
    db.sizes = {}
    for _, size in ipairs(F.SIZES) do
        db.sizes[size] = {}
        for _, k in ipairs(ONE_SIZE) do db.sizes[size][k] = db[k] end
    end
    for _, k in ipairs(ONE_SIZE) do db[k] = nil end
end

function F.DB()
    if not F.db then
        local saved = _G[DBNAME] or {}
        _G[DBNAME] = saved
        SplitSizes(saved)
        Fill(saved, DEFAULTS)
        -- hiding the game's own frames became the default: switch it on once for settings saved before that
        if not saved.hideDefaulted then
            saved.hideGame, saved.hideGamePlayer, saved.hideGameTarget = true, true, true
            saved.hideDefaulted = true
        end
        F.db = saved
    end
    return F.db
end

function F.Print(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffPillbox UF:|r " .. tostring(msg)) end
end

--------------------------------------------------------------------------------
-- Values the game may hide
--------------------------------------------------------------------------------
local function Hidden(v) return issecretvalue ~= nil and issecretvalue(v) and true or false end
F.Hidden = Hidden

-- the value, or nil when it is hidden or the call failed
local function Plain(fn, ...)
    if not fn then return nil end
    local ok, a = pcall(fn, ...)
    if not ok or Hidden(a) then return nil end
    return a
end

-- the value as it is, hidden or not, for a widget to draw
local function Raw(fn, ...)
    if not fn then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

--------------------------------------------------------------------------------
-- Debuffs
--------------------------------------------------------------------------------
local CAN_DISPEL = {
    PRIEST = { Magic = true, Disease = true }, PALADIN = { Magic = true, Disease = true, Poison = true },
    SHAMAN = { Disease = true, Poison = true }, DRUID = { Curse = true, Poison = true }, MAGE = { Curse = true },
}
F.CAN_DISPEL = CAN_DISPEL

local function Aura(unit, i, filter)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
    if ok then return a end
end

-- returns: the debuff I can remove ({ icon, kind } or nil), any debuff ({ icon } or nil)
function F.Debuffs(unit, myClass)
    local can = CAN_DISPEL[myClass]
    local any, mine, unreadable
    for i = 1, 40 do
        local a = Aura(unit, i, "HARMFUL")
        if not a then break end
        any = any or { icon = a.icon }
        if Hidden(a.dispelName) then unreadable = true
        elseif can and a.dispelName and can[a.dispelName] then mine = { icon = a.icon, kind = a.dispelName }; break end
    end
    -- when the kind is hidden, ask the game for "debuffs I can remove" instead
    if not mine and unreadable and can then
        local a = Aura(unit, 1, "HARMFUL|RAID")
        if a then mine = { icon = a.icon } end
    end
    return mine, any
end

--------------------------------------------------------------------------------
-- Everything a frame draws, for one unit
--------------------------------------------------------------------------------
function F.Read(unit, myClass)
    local d = { unit = unit }
    d.name = Raw(UnitName, unit)
    if UnitClass then local ok, _, class = pcall(UnitClass, unit); if ok and not Hidden(class) then d.class = class end end
    d.hp, d.hpMax = Raw(UnitHealth, unit), Raw(UnitHealthMax, unit)
    d.heals = Raw(UnitGetIncomingHeals, unit)       -- everyone's heals on the way, mine included
    if Plain(UnitPowerType, unit) == 0 then
        d.mp, d.mpMax = Raw(UnitPower, unit, 0), Raw(UnitPowerMax, unit, 0)
    end
    d.dead = Plain(UnitIsDeadOrGhost, unit) and true or false
    d.offline = Plain(UnitIsConnected, unit) == false
    local threat = Plain(UnitThreatSituation, unit)
    d.aggro = threat ~= nil and threat >= 2
    d.mark = Plain(GetRaidTargetIndex, unit)
    d.ready = Plain(GetReadyCheckStatus, unit)
    d.leader = Plain(UnitIsGroupLeader, unit) and true or false
    d.role = Plain(UnitGroupRolesAssigned, unit)
    d.dispel, d.debuff = F.Debuffs(unit, myClass)
    return d
end

--------------------------------------------------------------------------------
-- Events: each kind of frame says what it wants to hear
--------------------------------------------------------------------------------
local listeners = {}
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
    -- switched off, nothing at all happens: no frames, no hidden game frames, no commands
    if F.embedded then
        if F.running == nil and (event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD") then
            -- Forever Lazy reads its settings as I log in: should it not have yet, ask again as the world comes up
            local host = ns.host and ns.host.addon
            if host and host.GetDB and host.GetDB() then
                F.running = F.Wanted()
                if F.running and event ~= "PLAYER_LOGIN" then
                    for _, fn in ipairs(listeners.PLAYER_LOGIN or {}) do fn("PLAYER_LOGIN") end
                end
            end
        end
        if not F.running then return end
    end
    for _, fn in ipairs(listeners[event] or {}) do fn(event, ...) end
end)

function F.On(event, fn)
    if not listeners[event] then
        listeners[event] = {}
        pcall(frame.RegisterEvent, frame, event)
    end
    table.insert(listeners[event], fn)
end

--------------------------------------------------------------------------------
-- Dragging: grab any frame itself, unless locked (and never in combat)
--------------------------------------------------------------------------------
-- frame: what is grabbed; mover: what moves; x, y: the settings that remember where (or x alone, a function told the place)
function F.Draggable(frame, mover, x, y)
    mover:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function()
        if F.DB().locked or (InCombatLockdown and InCombatLockdown()) then return end
        mover.moving = true
        mover:StartMoving()
    end)
    frame:SetScript("OnDragStop", function()
        if not mover.moving then return end
        mover.moving = false
        mover:StopMovingOrSizing()
        if mover.SetUserPlaced then mover:SetUserPlaced(false) end     -- the place is kept in my own settings
        local left, top = mover:GetLeft(), mover:GetTop()
        local cx, cy = UIParent:GetCenter()
        local db = F.DB()
        if left and cx then
            local px, py = math.floor(left - cx + 0.5), math.floor(top - cy + 0.5)
            if type(x) == "function" then x(px, py) else db[x], db[y] = px, py end
        end
        if F.Apply then F.Apply() end
    end)
end

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------
local function Check()
    local function Say(label, fn, ...)
        if not fn then F.Print(label .. ": the game has no such call"); return end
        local ok, v = pcall(fn, ...)
        F.Print(label .. ": " .. (not ok and "refused" or (Hidden(v) and "HIDDEN from addons" or tostring(v))))
    end
    local unit = UnitExists and UnitExists("party1") and "party1" or "player"
    F.Print("checking " .. unit .. (InCombatLockdown and InCombatLockdown() and " (in combat)" or " (out of combat)"))
    Say("health", UnitHealth, unit)
    Say("mana", UnitPower, unit, 0)
    Say("in range", UnitInRange, unit)
    Say("threat", UnitThreatSituation, unit)
    local a = Aura(unit, 1, "HARMFUL")
    if not a then F.Print("debuff kind: no debuff on them right now")
    else F.Print("debuff kind: " .. (Hidden(a.dispelName) and "HIDDEN from addons" or tostring(a.dispelName))) end
end

local function Command(text)
    local cmd, rest = (text or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    local db = F.DB()
    if cmd == "test" then
        if F.SetTest then F.SetTest(rest == "off" and 0 or tonumber(rest) or 25) end
    elseif cmd == "lock" then
        db.locked = not db.locked
        F.Print(db.locked and "frames locked" or "frames unlocked: drag them where you want them")
        if F.Apply then F.Apply() end
    elseif cmd == "reset" then
        for _, size in ipairs(F.SIZES) do db.sizes[size].x, db.sizes[size].y = DEFAULTS.sizes[size].x, DEFAULTS.sizes[size].y end
        for _, k in ipairs({ "playerX", "playerY", "targetX", "targetY", "totX", "totY" }) do db[k] = DEFAULTS[k] end
        if F.Apply then F.Apply() end
    elseif cmd == "check" then
        Check()
    elseif F.ToggleOptions then
        F.ToggleOptions()
    end
end

local function AddCommands()
    SLASH_PILLBOXUF1 = "/pillbox"
    SLASH_PILLBOXUF2 = "/pbuf"
    SlashCmdList = SlashCmdList or {}
    SlashCmdList.PILLBOXUF = Command
end
if F.embedded then F.On("PLAYER_LOGIN", AddCommands) else AddCommands() end
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Core.lua"] = true end end
