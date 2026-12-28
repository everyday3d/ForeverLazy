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
function F.Offset(place, db, room)
    local across, down = place.g, place.n
    if db.horizontal then across, down = place.n, place.g end
    room = room or 0                                        -- the party's dispel buttons: right of a column, or under a row
    return across * (db.width + db.spacing + (db.horizontal and 0 or room)), -down * (db.height + db.spacing + (db.horizontal and room or 0))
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

--------------------------------------------------------------------------------
-- Dispels. Ctrl + right-click a square (or my own frame) to take a debuff off: Shift + right-click for the second removal,
-- plain right-click for the menu. In a party, and by my frame, there is a button too: a faint slot until that player has
-- something my spells remove, then it lights up with the debuff ("Shift" on it: that one needs the second removal). A
-- raid has no room for buttons. A key can be set as well. All of it is set up out of combat: in a fight only looks change.
--------------------------------------------------------------------------------
-- by class: a slot per removal, the better spell first
local CURES = {
    PRIEST = { { { 527, "Magic" } }, { { 552, "Disease" }, { 528, "Disease" } } },        -- Dispel Magic; Abolish / Cure Disease
    PALADIN = { { { 4987, "Magic", "Poison", "Disease" }, { 1152, "Poison", "Disease" } } },   -- Cleanse, else Purify
    SHAMAN = { { { 526, "Poison" } }, { { 2870, "Disease" } } },                          -- Cure Poison; Cure Disease
    DRUID = { { { 2782, "Curse" } }, { { 2893, "Poison" }, { 8946, "Poison" } } },        -- Remove Curse; Abolish / Cure Poison
    MAGE = { { { 475, "Curse" } } },                                                      -- Remove Lesser Curse
    WARLOCK = { { { 19505, "Magic", pet = true } } },                                     -- Devour Magic (felhunter)
}
local CURE_COLOR = { Magic = { 0.2, 0.6, 1 }, Curse = { 0.6, 0.2, 1 }, Disease = { 0.65, 0.45, 0.1 }, Poison = { 0.1, 0.7, 0.2 } }
local CURE_WIDE, CURE_LOW = 28, 20          -- the button beside a column of squares, or under a row of them

local function Safe(fn, ...)
    if not fn then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

-- my removals as { { name, icon, kinds }, ... }: the first is the left button, the second the right
function F.Cures()
    local class = UnitClass and select(2, UnitClass("player"))
    local out = {}
    local info = C_Spell and C_Spell.GetSpellInfo
    for _, slot in ipairs(class and CURES[class] or {}) do
        for _, s in ipairs(slot) do
            local found = info and Safe(info, s[1])
            local name = (found and found.name) or (not info and Safe(GetSpellInfo, s[1]))
            local mine
            if name then
                if s.pet then mine = Safe(IsSpellKnown, s[1], true)
                elseif info then mine = Safe(info, name)          -- asked by name, only what is in my spellbook answers
                else mine = Safe(GetSpellInfo, name) end
            end
            if mine then
                local kinds = {}
                for i = 2, #s do kinds[s[i]] = true end
                out[#out + 1] = { name = name, icon = (found and found.iconID) or Safe(GetSpellTexture, s[1]), kinds = kinds }
                break
            end
        end
    end
    return out
end

-- my taunt, or nil: Warrior Taunt, Druid Growl, Paladin Hand of Reckoning
local TAUNTS = { 355, 6795, 62124 }
function F.Taunt()
    local info = C_Spell and C_Spell.GetSpellInfo
    for _, id in ipairs(TAUNTS) do
        local found = info and Safe(info, id)
        local name = (found and found.name) or (not info and Safe(GetSpellInfo, id))
        if name then
            local mine
            if info then mine = Safe(info, name) else mine = Safe(GetSpellInfo, name) end
            if mine then return name end
        end
    end
end

local function Debuff(unit, i, filter)
    return C_UnitAuras and Safe(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
end

-- what on this unit I can take off: { icon, kind, which = 1 or 2 }, or nil. which and kind are nil when the game hides
-- what kind of debuff it is
function F.CurePick(unit, cures)
    if not (cures and cures[1]) then return nil end
    local unreadable
    for i = 1, 40 do
        local a = Debuff(unit, i, "HARMFUL")
        if not a then break end
        local kind = a.dispelName
        if F.Hidden(kind) then unreadable = true
        elseif kind then
            for slot, cure in ipairs(cures) do
                if cure.kinds[kind] then return { icon = a.icon, kind = kind, which = slot } end
            end
        end
    end
    local a = unreadable and Debuff(unit, 1, "HARMFUL|RAID")
    if a then return { icon = a.icon } end
end

local function CureOn(db) return db.cureButtons and F.cures and F.cures[1] and true or false end

-- the room the party's buttons need between squares
function F.CureRoom(db)
    if not CureOn(db) then return 0 end
    return (db.horizontal and CURE_LOW or CURE_WIDE) + 2
end

local function CureLook(f)
    f.back = f:CreateTexture(nil, "BACKGROUND")
    f.back:SetAllPoints()
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("CENTER")
    f.letter = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.letter:SetPoint("BOTTOMRIGHT", -1, 1)
end

local function CurePaint(f, pick)
    local cure = F.cures and F.cures[1]
    if not cure then return end
    if pick then
        local c = CURE_COLOR[pick.kind or ""] or { 0.9, 0.2, 0.2 }
        f.back:SetColorTexture(c[1], c[2], c[3], 0.95)
        f.icon:SetTexture(pick.icon)
        f.letter:SetText(pick.which == 2 and "Shift" or "")
        f.back:SetAlpha(1); f.icon:SetAlpha(1)
    else
        f.back:SetColorTexture(0.1, 0.1, 0.12, 0.8)
        f.icon:SetTexture(cure.icon)
        f.letter:SetText("")
        f.back:SetAlpha(0.3); f.icon:SetAlpha(0.3)     -- the textures, not the button: what the game draws on it stays bright
    end
end
F.PaintCure = CurePaint

-- put a button (or a preview's stand-in) by its square
local function CurePlace(f, square, db)
    local side = db.horizontal and CURE_LOW - 4 or CURE_WIDE - 4
    f:ClearAllPoints()
    if db.horizontal then
        f:SetSize(db.width, CURE_LOW)
        f:SetPoint("TOPLEFT", square, "BOTTOMLEFT", 0, -2)
    else
        f:SetSize(CURE_WIDE, db.height)
        f:SetPoint("TOPLEFT", square, "TOPRIGHT", 2, 0)
    end
    f.icon:SetSize(side, side)
end

function F.MakeCure(parent, name, unit)
    local c = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    c:RegisterForClicks("LeftButtonUp", "LeftButtonDown", "RightButtonUp", "RightButtonDown")
    c:SetAttribute("unit", unit)
    CureLook(c)
    c:SetScript("OnEnter", function(self)
        if not (GameTooltip and F.cures and F.cures[1]) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Dispel", 1, 0.82, 0)
        GameTooltip:AddLine("Click: " .. F.cures[1].name, 1, 1, 1)
        if F.cures[2] then GameTooltip:AddLine("Shift + click: " .. F.cures[2].name, 1, 1, 1) end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return c
end

local function Cast(f, key, spell)
    f:SetAttribute(key:format("type"), spell and "spell" or nil)
    f:SetAttribute(key:format("spell"), spell)
end

-- In a fight the game hides debuffs from addons, so CurePick goes blind there. It will still draw them itself: an aura
-- container on the button, with a slot for each removal, shows the debuff that removal takes off. Out of combat only.
local function CureSlot(c, ab, slot)
    ab:EnableMouse(false)
    ab:ClearAllPoints()
    ab:SetAllPoints(c)
    ab:SetFrameLevel(c:GetFrameLevel() + 4 - slot)       -- the first removal on top
    local cure = F.cures and F.cures[slot]
    local colour = cure and CURE_COLOR[next(cure.kinds) or ""] or { 0.9, 0.2, 0.2 }
    local back = ab:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(colour[1], colour[2], colour[3], 0.95)
    local icon = ab:CreateTexture(nil, "ARTWORK")
    local side = c.icon:GetWidth()
    side = (side and side > 0) and side or 16
    icon:SetSize(side, side)
    icon:SetPoint("CENTER")
    ab:SetIcon(icon)
    if slot == 2 then
        local letter = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        letter:SetPoint("BOTTOMRIGHT", -1, 1)
        letter:SetText("Shift")
    end
end

local function CureKinds(slot)
    local cure = F.cures and F.cures[slot]
    local kinds = {}
    for kind in pairs(cure and cure.kinds or {}) do kinds[kind] = true end
    return { includeDispelTypes = kinds }
end

function F.CureWatch(c)
    if c.watch then
        for slot = 1, 2 do pcall(c.watch.SetAuraSlotCandidateFilters, c.watch, "PillboxCure" .. slot, CureKinds(slot)) end
        return
    end
    local ok, box = pcall(CreateFrame, "AuraContainer", nil, c, "CustomAuraContainerTemplate")
    if not (ok and box and box.AddAuraSlot) then return end       -- a client without them: the button lights out of combat
    box:SetAllPoints(c)
    pcall(box.EnableMouse, box, false)                              -- the click belongs to the button under it
    for slot = 2, 1, -1 do
        pcall(box.AddAuraSlot, box, "PillboxCure" .. slot, "HARMFUL", {
            sortMethod = 0, sortDirection = 0,
            candidateFilters = CureKinds(slot),
            initializeFrame = function(ab) CureSlot(c, ab, slot) end,
        })
    end
    pcall(box.SetUnit, box, c:GetAttribute("unit"))
    box:Show()
    pcall(box.SetEnabled, box, true)
    c.watch = box
end

-- out of combat only. The dispel button: either mouse button casts, Shift for the second removal
function F.ArmCure(c, on)
    if not (on and F.cures and F.cures[1]) then c:Hide(); return false end
    local one, two = F.cures[1].name, (F.cures[2] or F.cures[1]).name
    c:SetAttribute("useOnKeyDown", false)
    for button = 1, 2 do
        Cast(c, "%s" .. button, one)
        Cast(c, "shift-%s" .. button, two)
    end
    c:Show()
    F.CureWatch(c)
    return true
end

-- a square, or my own frame: Ctrl + right-click casts. Plain right-click stays the menu (the "*type2" every one has): the game
-- only opens a unit menu for an unmodified click, so the menu cannot sit on Ctrl.
function F.ArmSquare(f, on)
    f:SetAttribute("useOnKeyDown", false)      -- cast when the button is let go, the clicks these frames hear
    local one, two = F.cures and F.cures[1], F.cures and F.cures[2]
    Cast(f, "%s2", nil)
    Cast(f, "ctrl-%s2", on and one and one.name or nil)
    Cast(f, "shift-%s2", on and two and two.name or nil)
    -- tank mode: middle-click taunts whatever that player is targeting (a mob cannot be picked by who it is hitting)
    local unit = f.GetAttribute and f:GetAttribute("unit")
    local taunt = unit and F.DB().tankMode and F.Taunt() or nil
    f:SetAttribute("type3", taunt and "macro" or nil)
    f:SetAttribute("macrotext3", taunt and ("/cast [@" .. unit .. "target,harm,nodead] " .. taunt) or nil)
end

local function CureArm(b, db, inRaid)
    F.ArmSquare(b, CureOn(db))
    if b.cure and F.ArmCure(b.cure, not inRaid and CureOn(db)) then CurePlace(b.cure, b, db) end
end

-- the key: whoever is under the mouse, else my friendly target, else me. Or only whoever is under the mouse
local keys
function F.ApplyCureKey()
    if not (SetOverrideBindingClick and ClearOverrideBindings) or (InCombatLockdown and InCombatLockdown()) then return end
    local db = F.DB()
    if not keys then
        if not db.cureKey then return end
        keys = CreateFrame("Frame", nil, UIParent)
        for i = 1, 2 do
            keys[i] = CreateFrame("Button", "PillboxUF_DispelKey" .. i, keys, "SecureActionButtonTemplate")
            keys[i]:RegisterForClicks("AnyUp", "AnyDown")
            keys[i]:SetAttribute("type", "macro")
        end
    end
    ClearOverrideBindings(keys)
    if not (db.cureKey and CureOn(db)) then return end
    for i = 1, 2 do
        local cure = F.cures[i]
        local key = db.cureKey
        if i == 2 then                                      -- the same key with Shift, mods in the game's order: ALT CTRL SHIFT
            if key:find("SHIFT-", 1, true) then key = nil
            else
                local mods = (key:find("ALT-", 1, true) and "ALT-" or "") .. (key:find("CTRL-", 1, true) and "CTRL-" or "")
                key = mods .. "SHIFT-" .. key:sub(#mods + 1)
            end
        end
        if cure and key then
            local rest = db.cureMouseOnly and "" or "[@target,help,nodead][@player]"
            keys[i]:SetAttribute("macrotext", "/cast [@mouseover,help,nodead]" .. rest .. " " .. cure.name)
            SetOverrideBindingClick(keys, true, key, "PillboxUF_DispelKey" .. i)
        end
    end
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
    if b.cure and b.cure:IsShown() then CurePaint(b.cure, F.CurePick(unit, F.cures)) end
end

local function UpdateAll()
    for unit in pairs(buttons) do Update(unit) end
end
Raid.UpdateAll = UpdateAll

local TankClick             -- written with the main tank frames, further down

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
    TankClick(b)
    if unit:sub(1, 4) ~= "raid" then b.cure = F.MakeCure(b, "PillboxUF_Cure_" .. unit, unit) end
    RegisterUnitWatch(b)
    buttons[unit] = b
    return b
end

--------------------------------------------------------------------------------
-- Layout
--------------------------------------------------------------------------------
local function Place(units, container, group, db, inRaid)
    local spot = F.Layout(#units, group)
    for i, unit in ipairs(units) do
        local b = buttons[unit]
        b:SetSize(db.width, db.height)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", container, "TOPLEFT", F.Offset(spot[i], db, not inRaid and F.CureRoom(db) or 0))
        F.SizeFace(b.face, db)
        CureArm(b, db, inRaid)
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

--------------------------------------------------------------------------------
-- Main tank frames: up to four tanks, each with what they are targeting beside them. A tank is who I picked from the
-- right-click menu, then who the raid made Main Tank, then who took the Tank role
--------------------------------------------------------------------------------
local MT_MAX = 4
local mt            -- { anchor, rows = { { tank, target }, ... } }

local function NameOf(unit)
    local name = UnitName and Safe(UnitName, unit)
    if not F.Hidden(name) and name then return name end
end

function F.IsMainTank(name) return name ~= nil and F.DB().tankNames ~= nil and F.DB().tankNames[name] == true end

function F.MainTanks()
    local db = F.DB()
    local raidOn = IsInRaid and IsInRaid()
    local units = {}
    if raidOn then for i = 1, 40 do units[#units + 1] = "raid" .. i end
    else units = { "player", "party1", "party2", "party3", "party4" } end
    local picked, given, role, seen = {}, {}, {}, {}
    for _, unit in ipairs(units) do
        local name = (not UnitExists or Safe(UnitExists, unit)) and NameOf(unit)
        if name and not seen[name] then
            seen[name] = true
            if F.IsMainTank(name) then picked[#picked + 1] = unit
            elseif GetPartyAssignment and Safe(GetPartyAssignment, "MAINTANK", unit) == true then given[#given + 1] = unit
            elseif UnitGroupRolesAssigned and Safe(UnitGroupRolesAssigned, unit) == "TANK" then role[#role + 1] = unit end
        end
    end
    local out = {}
    for _, list in ipairs({ picked, given, role }) do
        for _, unit in ipairs(list) do
            if #out < MT_MAX then out[#out + 1] = unit end
        end
    end
    return out
end

function F.SetMainTank(name, on)
    if not name then return end
    local db = F.DB()
    db.tankNames = db.tankNames or {}
    db.tankNames[name] = on and true or nil
    if on then db.mainTanks = true end
    F.Print(name .. (on and " is a main tank" or " is no longer picked as main tank"))
    if InCombat() then F.Print("the main tank frames change when the fight is over") end
    F.Apply()
end

-- Alt + right-click on one of my squares picks that player, or unpicks them. The game's own menu is left alone, so
-- nothing of mine can taint it
TankClick = function(b)
    b:SetAttribute("alt-type2", "pillboxtank")       -- a kind the game does not know: it does nothing itself, so no menu
    b:HookScript("PostClick", function(self, button)
        if button ~= "RightButton" or not (IsAltKeyDown and IsAltKeyDown()) then return end
        if (IsControlKeyDown and IsControlKeyDown()) or (IsShiftKeyDown and IsShiftKeyDown()) then return end
        local name = NameOf(self:GetAttribute("unit"))
        if name then F.SetMainTank(name, not F.IsMainTank(name)) end
    end)
end

-- /pb mt add and remove: whoever I am targeting
function F.TargetTank(on)
    local name = (not UnitIsPlayer or Safe(UnitIsPlayer, "target")) and NameOf("target")
    if not name then F.Print("target a player first"); return end
    F.SetMainTank(name, on)
end

local function MTSquare(unit)
    local b = CreateFrame("Button", nil, mt.anchor, "SecureUnitButtonTemplate")
    b:SetAttribute("unit", unit)
    b:SetAttribute("*type1", "target")
    b:SetAttribute("*type2", "togglemenu")
    b:RegisterForClicks("AnyUp")
    b.face = F.MakeFace(b)
    F.Draggable(b, mt.anchor, function(x, y) local db = F.DB(); db.mtX, db.mtY = x, y end)
    TankClick(b)
    ClickCastFrames = ClickCastFrames or {}
    ClickCastFrames[b] = true
    b:Hide()
    return b
end

local function MTPaint(b, db, isTarget)
    local unit = b:GetAttribute("unit")
    if not (unit and b:IsVisible()) then return end
    local d = F.Read(unit, myClass)
    if isTarget then d.aggro, d.threat, d.missing = false, nil, nil end
    F.Paint(b.face, d, db)
    if isTarget then
        -- what a tank is on: red when it can be attacked
        local can = UnitCanAttack and Safe(UnitCanAttack, "player", unit)
        if not F.Hidden(can) and can then b.face.health:SetStatusBarColor(0.6, 0.12, 0.1) end
    else
        F.Range(b.face, unit, db)
    end
end

local function MTUpdate()
    if not mt then return end
    local db = F.Cfg(F.ActiveSize())
    for _, row in ipairs(mt.rows) do
        MTPaint(row.tank, db, false)
        MTPaint(row.target, db, true)
    end
end

-- out of combat only: who stands in which square
local function MTApply()
    if InCombat() then return end
    local db = F.DB()
    local list = (db.mainTanks and db.group ~= false) and F.MainTanks() or {}
    if not mt then
        if not list[1] then return end
        mt = { anchor = CreateFrame("Frame", "PillboxUFTanks", UIParent), rows = {} }
        mt.anchor:SetSize(10, 10)
        mt.anchor:SetMovable(true)
        mt.anchor:SetClampedToScreen(true)
    end
    local cfg = F.Cfg(F.ActiveSize())
    mt.anchor:ClearAllPoints()
    mt.anchor:SetPoint("TOPLEFT", UIParent, "CENTER", db.mtX or 180, db.mtY or 80)
    for i = 1, MT_MAX do
        local unit, row = list[i], mt.rows[i]
        if unit and not row then
            row = { tank = MTSquare(unit), target = MTSquare(unit .. "target") }
            mt.rows[i] = row
        end
        if row then
            for n, b in ipairs({ row.tank, row.target }) do
                if unit then
                    b:SetAttribute("unit", n == 1 and unit or unit .. "target")
                    b:SetSize(cfg.width, cfg.height)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", mt.anchor, "TOPLEFT", (n - 1) * (cfg.width + 4), -(i - 1) * (cfg.height + (cfg.spacing or 3)))
                    F.SizeFace(b.face, cfg)
                    RegisterUnitWatch(b)
                    if n == 1 then F.ArmSquare(b, CureOn(db)) end
                else
                    UnregisterUnitWatch(b)
                    b:Hide()
                end
            end
        end
    end
    MTUpdate()
end
Raid.MainTankApply = MTApply

function Raid.Apply()
    if not anchor then return end
    if InCombat() then pending = true; return end
    pending = false
    if F.DB().group == false then testCount = 0 end
    F.cures = F.Cures()
    local cfg = F.Cfg(F.ActiveSize())
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "CENTER", cfg.x, cfg.y)
    Place(PARTY_UNITS, party, { 1, 1, 1, 1, 1 }, cfg)
    Place(RAID_UNITS, raid, RaidGroups(), cfg, true)
    Drivers()
    Raid.Placer()
    Raid.Preview()
    UpdateAll()
    MTApply()
    F.ApplyCureKey()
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
    d.aggro = i == 1 or (i == 4 and F.DB().tankMode == true)
    d.leader = i == 1
    if F.ThreatOn() then d.threat = ({ 100, 35, 60, 92, 15 })[(i - 1) % 5 + 1] end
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
            s:SetPoint("TOPLEFT", anchor, "TOPLEFT", F.Offset(spot[i], db, testCount <= 5 and F.CureRoom(db) or 0))
            F.SizeFace(s.face, db)
            local sample = F.Sample(i)
            F.Paint(s.face, sample, db)
            if testCount <= 5 and F.CureRoom(db) > 0 then           -- the preview of a party shows the buttons
                if not s.cure then s.cure = CreateFrame("Frame", nil, s); CureLook(s.cure) end
                CurePlace(s.cure, s, db)
                CurePaint(s.cure, sample.dispel and { icon = sample.dispel.icon, kind = sample.dispel.kind, which = 1 })
                s.cure:Show()
            elseif s.cure then
                s.cure:Hide()
            end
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
    local threatShown
    anchor:SetScript("OnUpdate", function(_, elapsed)
        for unit in pairs(dirty) do Update(unit); dirty[unit] = nil end
        since = since + elapsed
        if since < 0.3 then return end
        since = 0
        local now = F.DB()
        for unit, b in pairs(buttons) do
            if b:IsVisible() then F.Range(b.face, unit, now) end
        end
        MTUpdate()      -- a tank's target has no events of its own
        -- threat climbs without an event for every step, and follows my target
        local on = F.ThreatOn()
        if on or threatShown then
            threatShown = on
            for unit, b in pairs(buttons) do
                if b:IsVisible() then F.PaintThreat(b.face, on and F.Threat(unit) or nil) end
            end
        end
    end)
    Raid.Apply()
end

F.On("PLAYER_LOGIN", function()
    if InCombat() then pending = true; return end
    Build()
    HideGameFrames()
end)
F.On("PLAYER_ROLES_ASSIGNED", function() if anchor then MTApply() end end)
F.On("PLAYER_REGEN_ENABLED", function()
    if not anchor then Build(); HideGameFrames() elseif pending then Raid.Apply() end
end)
F.On("GROUP_ROSTER_UPDATE", function() Raid.classes = nil; Raid.Apply(); UpdateAll() end)
F.On("SPELLS_CHANGED", function()                  -- a cure just learned (or a new pet's)
    local function Names(list)
        local out = {}
        for i, cure in ipairs(list or {}) do out[i] = cure.name end
        return table.concat(out, ",")
    end
    local taunt = F.DB().tankMode and F.Taunt() or nil
    if Names(F.Cures()) ~= Names(F.cures) or taunt ~= Raid.taunt then Raid.taunt = taunt; F.Apply() end
end)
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
