-- Made from PillboxUF\Core.lua by tools/sync_pillbox.ps1: change it there, not here.
-- Shared by every kind of frame (raid now, unit frames later): settings, what the game will tell about a unit, events and
-- commands. The game may hide some values from addons (health above all): those are only ever handed straight to the
-- widgets that can draw them, never added up or compared.
--   /pillbox           options (/pbuf and /pb do the same)
--   /pillbox test [n]      preview with n sample players (5, 10, 25, 40); /pillbox test off
--   /pillbox lock          lock the frames in place, or let them be dragged again
--   /pillbox reset         put the frames back in the middle
--   /pillbox swing         the melee swing timer on or off
--   /pillbox mana          tell the party about low mana, on or off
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
    if host and host.Boxer and host.Boxer("pillbox") then return false end      -- BoxerUI draws the unit frames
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
    mana = true, rangeFade = true, aggroTint = true, tankMode = false, threatLine = false, mainTanks = false, classColor = true, solo = false, heals = true, group = true, hideGame = true, locked = false, skin = "classic", barTexture = "flat",
    player = true, player3d = true, playerLively = true, playerXP = true, playerXPRing = false, playerBuffs = true, playerDebuffs = true, playerFlip = false, playerTick = true, playerResting = true, playerLevelReady = true, playerCast = true, playerFlight = true, hideGameCast = true, targetFlip = false, totFlip = false, totBuffs = true, totDebuffs = true, hideGamePlayer = true, playerX = -330, playerY = -140,
    cureButtons = true, cureMouseOnly = false, target = true, targettarget = true, targetDebuffs = true, targetBuffs = true, targetDispel = true, hideGameTarget = true,
    targetX = 90, targetY = -140, totX = 340, totY = -152,
    focus = true, focusBuffs = true, focusDebuffs = true, focusFlip = false, focusX = 440, focusY = -260, hideGameFocus = true,
    -- the extras, off to start with
    swing = false, swingX = -100, swingY = -205,
    manaCall = false, manaCallAt = 60,
    missingBuffs = false, targetCast = false, interrupt = false, combo = false, pet = false, resComing = false, energyTick = false,
    petBuffs = true, petDebuffs = true, petFlip = false, petX = -330, petY = -232, hideGamePet = true,
    spots = { border = "dispel", center = "debuff", topleft = "aggro", topright = "mark", bottomleft = "leader", bottomright = "ready" },
}
F.DEFAULTS = DEFAULTS

-- the looks for the unit frames. Classic is the plain pill; the others have pictures (tools/make_pill_skins.ps1)
F.SKINS = {
    { key = "classic", name = "Classic" }, { key = "capsule", name = "Liquid capsule" }, { key = "royal", name = "Royal gryphon" },
    { key = "dragon", name = "Dragonfire" }, { key = "tavern", name = "Tavern oak" }, { key = "frost", name = "Frostbound" },
    { key = "arcane", name = "Arcane" }, { key = "glass", name = "Glass" },
}
local function SkinAt(key)
    for i, s in ipairs(F.SKINS) do if s.key == key then return i end end
    return 1
end
function F.SkinName(key) return F.SKINS[SkinAt(key)].name end
function F.NextSkin(key, back) return F.SKINS[(SkinAt(key) - 1 + (back and -1 or 1)) % #F.SKINS + 1].key end

-- what the health bars are made of (tools/build_pillbox_bars.py draws them)
F.BARS = {
    { key = "flat", name = "Flat" }, { key = "liquid", name = "Liquid glass" }, { key = "steel", name = "Brushed steel" },
    { key = "scale", name = "Dragon scale" }, { key = "ice", name = "Cracked ice" }, { key = "leather", name = "Stitched leather" },
    { key = "wood", name = "Oak grain" }, { key = "lava", name = "Molten rock" },
}
local function BarAt(key)
    for i, b in ipairs(F.BARS) do if b.key == key then return i end end
    return 1
end
function F.BarName(key) return F.BARS[BarAt(key)].name end
function F.NextBar(key, back) return F.BARS[(BarAt(key) - 1 + (back and -1 or 1)) % #F.BARS + 1].key end
function F.BarFile(key)
    local bar = F.BARS[BarAt(key)]
    if bar.key == "flat" then return "Interface\\Buttons\\WHITE8X8" end
    return "Interface\\AddOns\\" .. ADDON .. "\\media\\bar_" .. bar.key
end

-- every health bar, so a new choice reaches all of them at once. The picture is changed on the bar's own fill, so its
-- round-ended mask, its colour and whatever hangs off it stay as they are
local textured = setmetatable({}, { __mode = "k" })
local function Dress(bar)
    local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if fill and fill.SetTexture then fill:SetTexture(F.BarFile(F.DB().barTexture)) end
end
function F.TextureBar(bar) textured[bar] = true; Dress(bar) end
function F.ApplyBarTexture() for bar in pairs(textured) do Dress(bar) end end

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
-- Long class buffs someone is going without
--------------------------------------------------------------------------------
-- who casts it, and the spells that count (every rank of a spell shares its name). not: classes it is no use to
F.BUFFS = {
    { class = "PRIEST", ids = { 1243, 21562 }, names = { "Power Word: Fortitude", "Prayer of Fortitude" } },
    { class = "MAGE", ids = { 1459, 23028 }, names = { "Arcane Intellect", "Arcane Brilliance" }, no = { WARRIOR = true, ROGUE = true } },
    { class = "DRUID", ids = { 1126, 21849 }, names = { "Mark of the Wild", "Gift of the Wild" } },
    { class = "PALADIN", ids = { 19740, 25782, 19742, 25894, 20217, 25898, 1038, 25895, 19977, 25890, 20911, 25899 },
      names = { "Blessing of Might", "Greater Blessing of Might", "Blessing of Wisdom", "Greater Blessing of Wisdom",
                "Blessing of Kings", "Greater Blessing of Kings", "Blessing of Salvation", "Greater Blessing of Salvation",
                "Blessing of Light", "Greater Blessing of Light", "Blessing of Sanctuary", "Greater Blessing of Sanctuary" } },
}

local function SpellName(id, english)
    return (C_Spell and Plain(C_Spell.GetSpellName, id)) or Plain(GetSpellInfo, id) or english
end

-- the classes in my group, me included
function F.GroupClasses()
    local out = {}
    local function Add(unit)
        if not UnitClass then return end
        local ok, _, class = pcall(UnitClass, unit)
        if ok and class and not Hidden(class) then out[class] = true end
    end
    Add("player")
    local raid = IsInRaid and IsInRaid()
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do Add((raid and "raid" or "party") .. i) end
    return out
end

-- the icons of the buffs this unit lacks, or nil: nothing missing, or no telling (too far off, or the game hides the names)
function F.Missing(unit, class, present)
    if Plain(UnitIsVisible, unit) == false or Plain(UnitIsConnected, unit) == false then return nil end
    local have = {}
    for i = 1, 40 do
        local a = Aura(unit, i, "HELPFUL")
        if not a then break end
        if Hidden(a.name) then return nil end
        if a.name then have[a.name] = true end
    end
    local out = {}
    for _, buff in ipairs(F.BUFFS) do
        if present[buff.class] and not (buff.no and class and buff.no[class]) then
            local got = false
            for n, id in ipairs(buff.ids) do
                if have[SpellName(id, buff.names[n])] then got = true; break end
            end
            if not got then
                local icon = (C_Spell and Plain(C_Spell.GetSpellTexture, buff.ids[1])) or Plain(GetSpellTexture, buff.ids[1])
                out[#out + 1] = icon or "Interface\\Icons\\INV_Misc_QuestionMark"
            end
        end
    end
    if out[1] then return out end
end

--------------------------------------------------------------------------------
-- Ready checks. The game forgets the answers the moment the check ends: they are kept up a few seconds longer, and
-- whoever never answered counts as not ready
--------------------------------------------------------------------------------
local answers, showUntil = {}, nil

local function Clock() return GetTime and GetTime() or 0 end

function F.ReadyStatus(unit)
    local now = Plain(GetReadyCheckStatus, unit)
    if now then
        answers[unit] = now
        return now
    end
    if showUntil and Clock() < showUntil then
        local last = answers[unit]
        return last == "waiting" and "notready" or last
    end
    return nil
end

function F.ReadyBegin() answers, showUntil = {}, nil end
function F.ReadyEnd() showUntil = Clock() + 5.9 end

--------------------------------------------------------------------------------
-- How close a unit is to pulling the mob I am on (or that my friendly target is on): 100 is aggro. The game may hide the
-- figure; it is then only handed to the bar, which draws it anyway
--------------------------------------------------------------------------------
function F.ThreatOn() local db = F.DB(); return db.threatLine == true or db.tankMode == true end

function F.Threat(unit)
    if not (UnitDetailedThreatSituation and UnitCanAttack) then return nil end
    local ok, can = pcall(UnitCanAttack, "player", "target")
    local mob = ok and (Hidden(can) or can) and "target" or "targettarget"
    local done, _, _, percent = pcall(UnitDetailedThreatSituation, unit, mob)
    if done then return percent end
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
    d.res = d.dead and Plain(UnitHasIncomingResurrection, unit) and true or false     -- someone is already raising them
    local threat = Plain(UnitThreatSituation, unit)
    d.aggro = threat ~= nil and threat >= 2
    if F.ThreatOn() then d.threat = F.Threat(unit) end
    d.me = unit == "player" or (UnitIsUnit and Plain(UnitIsUnit, unit, "player")) and true or false
    d.mark = Plain(GetRaidTargetIndex, unit)
    d.ready = F.ReadyStatus(unit)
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

-- registered here, ahead of the frames, so they find the answers already sorted when they redraw
F.On("READY_CHECK", F.ReadyBegin)
F.On("READY_CHECK_FINISHED", F.ReadyEnd)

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
    Say("heals on the way", UnitGetIncomingHeals, unit)
    local a = Aura(unit, 1, "HARMFUL")
    if not a then F.Print("debuff kind: no debuff on them right now")
    else F.Print("debuff kind: " .. (Hidden(a.dispelName) and "HIDDEN from addons" or tostring(a.dispelName))) end
end

-- /pillbox heals: for half a minute, say what the game tells me about heals on the way, to see why a bar does not show
local HEAL_WATCH = 30
local watch = { till = 0, news = 0 }

local function Watching() return GetTime ~= nil and GetTime() < watch.till end

local function HealWord(unit)
    if not UnitGetIncomingHeals then return "the game has no such call" end
    local ok, v = pcall(UnitGetIncomingHeals, unit)
    if not ok then return "refused" end
    if Hidden(v) then return "an amount, hidden from addons" end
    return tostring(v)
end

-- the pale bar only has room where health is missing
local function RoomWord(unit)
    local hp, most = Plain(UnitHealth, unit), Plain(UnitHealthMax, unit)
    if not (hp and most) then return "health hidden" end
    return hp >= most and "FULL health, so no room for the bar" or ("missing " .. (most - hp))
end

local function HealLine(unit) return unit .. ": " .. HealWord(unit) .. " (" .. RoomWord(unit) .. ")" end

local function WatchHeals()
    watch.till, watch.news = (GetTime and GetTime() or 0) + HEAL_WATCH, 0
    F.Print("watching heals for " .. HEAL_WATCH .. " seconds: cast a heal that has a cast time on someone who is hurt")
    F.Print("heals setting: " .. (F.DB().heals ~= false and "on" or "OFF") .. "; " .. HealLine("player"))
    if C_Timer then C_Timer.After(HEAL_WATCH, function()
        F.Print("done watching: the game sent " .. watch.news .. " heal notices")
    end) end
end

F.On("UNIT_HEAL_PREDICTION", function(_, unit)
    if not (Watching() and unit) then return end
    if not (unit == "player" or unit == "target" or unit:find("^party") or unit:find("^raid")) then return end
    watch.news = watch.news + 1
    if watch.news <= 8 then F.Print("heal notice, " .. HealLine(unit)) end
end)

-- asked in the middle of my cast too, in case the game never sends a notice
F.On("UNIT_SPELLCAST_START", function(_, unit)
    if unit ~= "player" or not (Watching() and C_Timer) then return end
    C_Timer.After(0.3, function()
        F.Print("mid-cast, " .. HealLine("player"))
        if UnitExists and UnitExists("target") then F.Print("mid-cast, " .. HealLine("target")) end
    end)
end)

-- /pillbox healtest: for ten seconds, draw my frame as if at three quarters health with half a bar on the way (so a
-- quarter of it is overheal), in made-up numbers
local function HealTest()
    local f = F.Units and F.Units.frames and F.Units.frames.player
    if not f then F.Print("switch the player frame on first"); return end
    f.health:SetMinMaxValues(0, 100)
    f.health:SetValue(75)
    F.ShowHeals(f.health, 50, 100)
    F.Print("for 10 seconds your frame should show three quarters health, green to the end, and a red overheal mark there")
    -- what the game made of it, in case nothing green turns up
    local b = f.health.heal
    local function Of(method) local ok, v = pcall(function() return b[method](b) end); return not ok and "?" or (Hidden(v) and "hidden" or tostring(v)) end
    F.Print("heal bar: shown " .. Of("IsVisible") .. ", width " .. Of("GetWidth") .. ", height " .. Of("GetHeight") .. ", level " .. Of("GetFrameLevel"))
    if C_Timer then C_Timer.After(10, F.Units.UpdateAll) end
end

--------------------------------------------------------------------------------
-- Share your setup: the settings that differ from the start, as one line of text. It is read as plain words and numbers,
-- never run, and only settings Pillbox knows, with values it allows, are taken.
--------------------------------------------------------------------------------
local TAG = "PillboxUF1:"
local LIMITS = { width = { 40, 160 }, height = { 20, 100 }, spacing = { 0, 30 }, manaCallAt = { 0, 100 } }

local function Leaves(t, path, out)
    for k, v in pairs(t) do
        local here = path == "" and tostring(k) or (path .. "." .. tostring(k))
        if type(v) == "table" then Leaves(v, here, out) else out[#out + 1] = here end
    end
    return out
end

-- the table a path ends in, and its last key
local function Walk(root, path)
    local parts = {}
    for part in path:gmatch("[^.]+") do parts[#parts + 1] = tonumber(part) or part end
    for i = 1, #parts - 1 do
        root = type(root) == "table" and root[parts[i]] or nil
    end
    if type(root) ~= "table" then return nil end
    return root, parts[#parts]
end

local function Allowed(key, path, text, default)
    if type(default) == "boolean" then
        if text == "true" then return true elseif text == "false" then return false end
    elseif type(default) == "number" then
        local n = tonumber(text)
        if not n or n ~= n or n < -100000 or n > 100000 then return nil end
        local low, high = unpack(LIMITS[key] or { -4000, 4000 })
        return math.max(low, math.min(high, n))
    elseif key == "skin" then
        for _, s in ipairs(F.SKINS) do if s.key == text then return text end end
    elseif key == "barTexture" then
        for _, b in ipairs(F.BARS) do if b.key == text then return text end end
    elseif path:match("^spots%.") then
        for _, s in ipairs(F.STATUSES or {}) do if s.id == text then return text end end
    end
end

function F.Export()
    local db, out = F.DB(), {}
    local paths = Leaves(DEFAULTS, "", {})
    table.sort(paths)
    for _, path in ipairs(paths) do
        local dt, dk = Walk(DEFAULTS, path)
        local t, k = Walk(db, path)
        local v = t and t[k]
        if v ~= nil and v ~= dt[dk] then out[#out + 1] = path .. "=" .. tostring(v) end
    end
    return TAG .. table.concat(out, ";")
end

-- returns true, or false and why
function F.Import(text)
    text = (text or ""):gsub("%s+", "")
    if text:sub(1, #TAG) ~= TAG then return false, "that is not a Pillbox setup" end
    if InCombatLockdown and InCombatLockdown() then return false, "wait until the fight is over" end
    local body, got, count = text:sub(#TAG + 1), {}, 0
    local known = {}
    for _, path in ipairs(Leaves(DEFAULTS, "", {})) do known[path] = true end
    for path, value in body:gmatch("([%w_.]+)=([^;]*)") do
        if known[path] then
            local t, k = Walk(DEFAULTS, path)
            local v = Allowed(k, path, value, t[k])
            if v ~= nil then got[path], count = v, count + 1 end
        end
    end
    if body ~= "" and count == 0 then return false, "nothing in it could be read" end
    local db, before = F.DB(), F.Export()
    for path in pairs(known) do
        local dt, dk = Walk(DEFAULTS, path)
        local t, k = Walk(db, path)
        if t then
            if got[path] ~= nil then t[k] = got[path] else t[k] = dt[dk] end
        end
    end
    db.beforeShare = before
    F.ApplyBarTexture()
    if F.Apply then F.Apply() end
    return true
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
        for _, k in ipairs({ "playerX", "playerY", "targetX", "targetY", "totX", "totY", "focusX", "focusY", "petX", "petY", "swingX", "swingY" }) do db[k] = DEFAULTS[k] end
        if F.Apply then F.Apply() end
    elseif cmd == "skin" then
        local found, names = nil, {}
        for _, s in ipairs(F.SKINS) do
            names[#names + 1] = s.key
            if rest ~= "" and (s.key == rest or s.name:lower() == rest) then found = s end
        end
        if found then
            db.skin = found.key
            F.Print("skin: " .. found.name)
            if F.Apply then F.Apply() end
        else
            F.Print("skin: " .. F.SkinName(db.skin) .. ". /pillbox skin <" .. table.concat(names, "|") .. ">")
        end
    elseif cmd == "texture" then
        local found, names = nil, {}
        for _, b in ipairs(F.BARS) do
            names[#names + 1] = b.key
            if rest ~= "" and (b.key == rest or b.name:lower() == rest) then found = b end
        end
        if found then
            db.barTexture = found.key
            F.ApplyBarTexture()
            F.Print("health bars: " .. found.name)
        else
            F.Print("health bars: " .. F.BarName(db.barTexture) .. ". /pillbox texture <" .. table.concat(names, "|") .. ">")
        end
    elseif cmd == "share" and F.ShareWindow then
        F.ShareWindow()
    elseif cmd == "tank" then
        db.tankMode = not db.tankMode
        F.Print(db.tankMode and "tank mode on: whoever pulls a mob off you turns red. Middle-click their square to taunt what they are targeting." or "tank mode off")
        if InCombatLockdown and InCombatLockdown() then F.Print("the taunt click changes when the fight is over") end
        if F.Apply then F.Apply() end
    elseif cmd == "kick" and F.Kick then
        F.Kick.Command(rest)
    elseif cmd == "mt" and (rest == "add" or rest == "remove") then
        if F.TargetTank then F.TargetTank(rest == "add") end
    elseif cmd == "mt" then
        db.mainTanks = not db.mainTanks
        F.Print(db.mainTanks and "main tank frames on: Alt + right-click a Pillbox square (or /pb mt add with them targeted). Raid main tanks and the Tank role show by themselves." or "main tank frames off")
        if F.Apply then F.Apply() end
    elseif cmd == "threat" then
        db.threatLine = not db.threatLine
        F.Print(db.threatLine and "threat line on: a line along the top of each square fills as that player closes on the aggro of your target" or (db.tankMode and "threat line stays up while tank mode is on" or "threat line off"))
        if F.Apply then F.Apply() end
    elseif cmd == "swing" then
        db.swing = not db.swing
        if F.Swing then F.Swing.Preview() end
        if not db.swing then F.Print("swing timer off") end
    elseif cmd == "mana" and rest == "why" and F.Mana then
        F.Mana.Why()
    elseif cmd == "mana" and rest == "test" and F.Mana then
        F.Mana.Test()
    elseif cmd == "mana" then
        db.manaCall = not db.manaCall
        F.Print(db.manaCall and "mana call-out on: your party is told when you drink or run short of mana. /pillbox mana why shows the measure." or "mana call-out off")
    elseif cmd == "check" then
        Check()
    elseif cmd == "heals" then
        WatchHeals()
    elseif cmd == "healtest" then
        HealTest()
    elseif F.ToggleOptions then
        F.ToggleOptions()
    end
end

local function AddCommands()
    SLASH_PILLBOXUF1 = "/pillbox"
    SLASH_PILLBOXUF2 = "/pbuf"
    SLASH_PILLBOXUF3 = "/pb"
    SlashCmdList = SlashCmdList or {}
    SlashCmdList.PILLBOXUF = Command
end
if F.embedded then F.On("PLAYER_LOGIN", AddCommands) else AddCommands() end
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Core.lua"] = true end end
