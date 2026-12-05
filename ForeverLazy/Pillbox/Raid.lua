-- Made from PillboxUF\Raid.lua by tools/sync_pillbox.ps1: change it there, not here.
-- The party and raid grid. One secure button for every unit there can be, each fixed to its unit, so nothing has to be
-- re-wired in combat and no secure script snippets are needed: the game shows and hides each button by itself. Where
-- they sit is only changed out of combat.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local Raid = {}
F.Raid = Raid

local PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }
local RAID_UNITS = {}
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end

--------------------------------------------------------------------------------
-- Where each square goes (no game needed: tests/frames.lua)
--------------------------------------------------------------------------------
-- count: how many squares there can be; group[i]: the raid group (1-8) of unit i, nil when nobody is there.
-- Returns spot[i] = { g = group 0-7, n = place in the group 0-4 }. Empty units get the places left over, so someone
-- who joins in combat still shows up somewhere free.
function F.Layout(count, group)
    local used, spot = {}, {}
    for g = 0, 7 do used[g] = 0 end
    local function put(i, g)
        spot[i] = { g = g, n = used[g] }
        used[g] = used[g] + 1
    end
    local rest = {}
    for i = 1, count do
        local g = group[i] and group[i] - 1
        if g and g >= 0 and g <= 7 and used[g] < 5 then put(i, g) else rest[#rest + 1] = i end
    end
    local g = 0
    for _, i in ipairs(rest) do
        while g < 7 and used[g] >= 5 do g = g + 1 end
        put(i, g)
    end
    return spot
end

-- the top left of a square, counted from the grid's top left
function F.Offset(place, db)
    local across, down = place.g, place.n
    if db.horizontal then across, down = place.n, place.g end
    return across * (db.width + db.spacing), -down * (db.height + db.spacing)
end

--------------------------------------------------------------------------------
-- Buttons
--------------------------------------------------------------------------------
local anchor, party, raid
local buttons = {}             -- unit -> button
local myClass
local pending = false          -- a layout wanted while in combat
local testCount = 0

local function InCombat() return InCombatLockdown and InCombatLockdown() end

--------------------------------------------------------------------------------
-- 10, 25 and 40: which of the three layouts is on show
--------------------------------------------------------------------------------
local GROUPS = { [10] = 2, [25] = 5, [40] = 8 }
F.editing = 25                 -- the size the options and the preview are working on

function F.Bracket(count)
    if count <= 10 then return 10 end
    return count <= 25 and 25 or 40
end

-- a raid zone says how big it is; anywhere else the head count does
function F.GroupSize()
    if GetInstanceInfo then
        local _, kind, _, _, most = GetInstanceInfo()
        if kind == "raid" and most and most > 0 then return F.Bracket(most) end
    end
    return F.Bracket(GetNumGroupMembers and GetNumGroupMembers() or 0)
end

function F.ActiveSize()
    if testCount > 0 or (F.OptionsOpen and F.OptionsOpen()) then return F.editing end
    return F.GroupSize()
end

-- one size's squares and place, with everything else read from the settings shared by all sizes
function F.Cfg(size)
    local db = F.DB()
    local profile = db.sizes[size]
    return setmetatable({}, { __index = function(_, k)
        if profile[k] ~= nil then return profile[k] end
        return db[k]
    end })
end

local function SavePlace(x, y)
    local profile = F.DB().sizes[F.ActiveSize()]
    profile.x, profile.y = x, y
end

local function Update(unit)
    local b = buttons[unit]
    if not (b and b:IsVisible()) then return end
    local db = F.DB()
    local d = F.Read(unit, myClass)
    if db.missingBuffs then
        Raid.classes = Raid.classes or F.GroupClasses()
        d.missing = F.Missing(unit, d.class, Raid.classes)
    end
    F.Paint(b.face, d, db)
    F.Range(b.face, unit, db)
end

local function UpdateAll()
    for unit in pairs(buttons) do Update(unit) end
end
Raid.UpdateAll = UpdateAll

local function Button(parent, unit)
    local b = CreateFrame("Button", "PillboxUF_" .. unit, parent, "SecureUnitButtonTemplate")
    b:SetAttribute("unit", unit)
    b:SetAttribute("*type1", "target")
    b:SetAttribute("*type2", "togglemenu")
    b:RegisterForClicks("AnyUp")
    b.face = F.MakeFace(b)
    b:SetScript("OnShow", function() Update(unit) end)
    b:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
            GameTooltip:SetUnit(unit)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- click-casting addons (Clique) look for this list
    ClickCastFrames = ClickCastFrames or {}
    ClickCastFrames[b] = true
    F.Draggable(b, anchor, SavePlace)
    RegisterUnitWatch(b)
    buttons[unit] = b
    return b
end

--------------------------------------------------------------------------------
-- Layout
--------------------------------------------------------------------------------
local function Place(units, container, group, db)
    local spot = F.Layout(#units, group)
    for i, unit in ipairs(units) do
        local b = buttons[unit]
        b:SetSize(db.width, db.height)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", container, "TOPLEFT", F.Offset(spot[i], db))
        F.SizeFace(b.face, db)
    end
end

local function RaidGroups()
    local group = {}
    if GetRaidRosterInfo then
        for i = 1, 40 do
            local name, _, subgroup = GetRaidRosterInfo(i)
            if name then group[i] = subgroup end
        end
    end
    return group
end

local function Drivers()
    local db = F.DB()
    local partyRule = "[group:raid] hide; [group:party] show; " .. (db.solo and "show" or "hide")
    local raidRule = "[group:raid] show; hide"
    -- a preview, or the game's own party and raid frames wanted instead
    if testCount > 0 or db.group == false then partyRule, raidRule = "hide", "hide" end
    RegisterStateDriver(party, "visibility", partyRule)
    RegisterStateDriver(raid, "visibility", raidRule)
end

--------------------------------------------------------------------------------
-- The gray box: the room a full raid takes, with the first group (where my party sits) marked. Up while the options are
-- open and nothing is locked; dragging it moves the grid, so the frames can be placed with nobody in the group.
--------------------------------------------------------------------------------
local box

-- the width and height of so many groups of five
function F.Footprint(groups, db)
    local x, y = F.Offset({ g = db.horizontal and 0 or (groups - 1), n = db.horizontal and 0 or 4 }, db)
    if db.horizontal then x, y = F.Offset({ g = groups - 1, n = 4 }, db) end
    return x + db.width, -y + db.height
end

local function Box()
    if box then return box end
    box = CreateFrame("Frame", "PillboxUFPlacer", anchor)
    box:SetPoint("TOPLEFT", anchor, "TOPLEFT")
    box:SetFrameLevel(math.max(0, anchor:GetFrameLevel() - 1))     -- under the preview squares
    box:EnableMouse(true)
    local all = box:CreateTexture(nil, "BACKGROUND")
    all:SetAllPoints()
    all:SetColorTexture(0.5, 0.5, 0.5, 0.45)
    box.party = box:CreateTexture(nil, "BORDER")
    box.party:SetPoint("TOPLEFT")
    box.party:SetColorTexture(0.75, 0.75, 0.75, 0.45)
    box.text = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    box.text:SetPoint("CENTER")
    F.Draggable(box, anchor, SavePlace)
    return box
end

function Raid.Placer()
    local db = F.DB()
    local show = db.group ~= false and not db.locked and F.OptionsOpen and F.OptionsOpen()
    if not show then if box then box:Hide() end return end
    local b = Box()
    local size = F.ActiveSize()
    local cfg = F.Cfg(size)
    b:SetSize(F.Footprint(GROUPS[size], cfg))
    b.party:SetSize(F.Footprint(1, cfg))
    b.text:SetText(size .. "-man raid goes here\nlighter part: your party\ndrag to move")
    b:Show()
end

function Raid.Apply()
    if not anchor then return end
    if InCombat() then pending = true; return end
    pending = false
    if F.DB().group == false then testCount = 0 end
    local cfg = F.Cfg(F.ActiveSize())
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "CENTER", cfg.x, cfg.y)
    Place(PARTY_UNITS, party, { 1, 1, 1, 1, 1 }, cfg)
    Place(RAID_UNITS, raid, RaidGroups(), cfg)
    Drivers()
    Raid.Placer()
    Raid.Preview()
    UpdateAll()
end
F.Apply = Raid.Apply

--------------------------------------------------------------------------------
-- Preview: sample players on plain frames, so the look can be set up alone
--------------------------------------------------------------------------------
local samples = {}
local CLASSES = { "WARRIOR", "PALADIN", "PRIEST", "MAGE", "DRUID", "SHAMAN", "ROGUE", "HUNTER", "WARLOCK" }
local ICON = "Interface\\Icons\\Spell_Shadow_CurseOfTounges"

function F.Sample(i)
    local d = { name = "Player " .. i, class = CLASSES[(i - 1) % #CLASSES + 1], hpMax = 100, hp = 100 - (i * 17) % 70 }
    if d.class ~= "WARRIOR" and d.class ~= "ROGUE" then d.mpMax, d.mp = 100, 100 - (i * 29) % 60 end
    if i % 7 == 2 then d.dispel = { icon = ICON, kind = "Magic" } end
    if i % 7 == 5 then d.debuff = { icon = ICON } end
    d.aggro = i == 1
    d.leader = i == 1
    d.mark = i == 3 and 8 or nil
    d.ready = i % 4 == 0 and "ready" or (i == 6 and "notready") or nil
    if i % 3 == 0 then d.heals = 20 end
    if i % 5 == 1 then d.missing = { "Interface\\Icons\\Spell_Holy_WordFortitude" } end
    d.dead = i == 9
    d.res = i == 9
    d.offline = i == 10
    d.role = i == 1 and "TANK" or (d.class == "PRIEST" and "HEALER") or "DAMAGER"
    return d
end

function Raid.Preview()
    if not anchor then return end
    local db = F.Cfg(F.ActiveSize())
    local group = {}
    for i = 1, testCount do group[i] = math.floor((i - 1) / 5) + 1 end
    local spot = F.Layout(testCount, group)
    for i = 1, math.max(testCount, #samples) do
        local s = samples[i]
        if i <= testCount then
            if not s then
                s = CreateFrame("Frame", nil, anchor)
                s.face = F.MakeFace(s)
                s:EnableMouse(true)
                F.Draggable(s, anchor, SavePlace)
                samples[i] = s
            end
            s:SetSize(db.width, db.height)
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", anchor, "TOPLEFT", F.Offset(spot[i], db))
            F.SizeFace(s.face, db)
            F.Paint(s.face, F.Sample(i), db)
            s:Show()
        elseif s then
            s:Hide()
        end
    end
end

function F.SetTest(n)
    if InCombat() then F.Print("the preview waits until combat is over"); return end
    if (n or 0) > 0 and F.DB().group == false then F.Print("Pillbox's party and raid frames are switched off"); return end
    testCount = math.max(0, math.min(40, math.floor(n or 0)))
    if testCount > 0 then F.editing = F.Bracket(testCount) end
    Raid.Apply()
    F.Print(testCount > 0 and ("preview of " .. testCount .. " players (/pillbox test off ends it)") or "preview off")
end

function F.TestCount() return testCount end

-- the options switch which size is being set up; a running preview follows it
function F.EditSize(size)
    if InCombat() then F.Print("changing the size waits until combat is over"); return end
    F.editing = size
    if testCount > 0 then testCount = size end
    Raid.Apply()
end

--------------------------------------------------------------------------------
-- The game's own party and raid frames
--------------------------------------------------------------------------------
local function HideGameFrames()
    local db = F.DB()
    if db.group == false or not db.hideGame or InCombat() or not RegisterStateDriver then return end
    for _, name in ipairs({ "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer", "CompactRaidFrameManager",
                            "PartyMemberFrame1", "PartyMemberFrame2", "PartyMemberFrame3", "PartyMemberFrame4" }) do
        local f = _G[name]
        if f then RegisterStateDriver(f, "visibility", "hide") end
    end
end

--------------------------------------------------------------------------------
-- Start and events
--------------------------------------------------------------------------------
local function Container(name)
    local c = CreateFrame("Frame", name, anchor)
    c:SetPoint("TOPLEFT")
    c:SetSize(1, 1)
    return c
end

local function Build()
    if anchor then return end
    local db = F.DB()
    if UnitClass then myClass = select(2, UnitClass("player")) end
    anchor = CreateFrame("Frame", "PillboxUFAnchor", UIParent)
    anchor:SetSize(80, 12)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)

    party = Container("PillboxUFParty")
    raid = Container("PillboxUFRaid")
    for _, unit in ipairs(PARTY_UNITS) do Button(party, unit) end
    for _, unit in ipairs(RAID_UNITS) do Button(raid, unit) end

    -- range has no event to listen for; debuff news is gathered up and drawn once a frame
    local since, dirty = 0, {}
    Raid.dirty = dirty
    anchor:SetScript("OnUpdate", function(_, elapsed)
        for unit in pairs(dirty) do Update(unit); dirty[unit] = nil end
        since = since + elapsed
        if since < 0.3 then return end
        since = 0
        local now = F.DB()
        for unit, b in pairs(buttons) do
            if b:IsVisible() then F.Range(b.face, unit, now) end
        end
    end)
    Raid.Apply()
end

F.On("PLAYER_LOGIN", function()
    if InCombat() then pending = true; return end
    Build()
    HideGameFrames()
end)
F.On("PLAYER_REGEN_ENABLED", function()
    if not anchor then Build(); HideGameFrames() elseif pending then Raid.Apply() end
end)
F.On("GROUP_ROSTER_UPDATE", function() Raid.classes = nil; Raid.Apply(); UpdateAll() end)
F.On("PLAYER_REGEN_ENABLED", UpdateAll)          -- buff names the game hid in the fight can be read again
F.On("PLAYER_ENTERING_WORLD", function() Raid.Apply(); UpdateAll() end)     -- a raid zone sets the size

for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_AURA",
                     "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_THREAT_SITUATION_UPDATE" }) do
    F.On(e, function(_, unit)
        if unit and buttons[unit] and Raid.dirty then Raid.dirty[unit] = true end
    end)
end
for _, e in ipairs({ "INCOMING_RESURRECT_CHANGED", "RAID_TARGET_UPDATE", "READY_CHECK", "READY_CHECK_CONFIRM", "PARTY_LEADER_CHANGED", "PLAYER_ROLES_ASSIGNED" }) do
    F.On(e, UpdateAll)
end
F.On("READY_CHECK_FINISHED", function()
    UpdateAll()
    if C_Timer then C_Timer.After(6, UpdateAll) end
end)
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Raid.lua"] = true end end
