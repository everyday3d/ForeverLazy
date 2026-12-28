-- Paladin blessings, simply: ONE button buffs the next party member who needs a blessing, and for every class in the group you
-- choose which blessing it should get (click a class to change it).
--   /lazy blessings on|off   show or hide the panel     /lazy blessings debug   what the addon sees (spells, buffs, range)
--   /lazy blessings solo     also show it when you are alone (type it again to undo)
--   /lazy blessings reset    back to the usual choices (Might for fighters, Wisdom for casters)
-- It only shows for a paladin who is in a group. The button casts by clicking it (a game rule: a spell needs a click), and its target
-- changes between fights, never during one.
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local function LookClose(b) return addon.Look and addon.Look.SkinClose(b) or b end
local Print = addon.Print

local function DB() return addon.GetDB() end
local function On()
    local d = DB()
    return d and d.blessPanel == true          -- off until I turn it on
end

-- This file is shared with the ForeverLazy Blessings addon (tools/sync_blessings.ps1 copies it). ForeverLazy Blessings steps aside while
-- Forever Lazy is installed (addon.blessQuiet says so) and names its frames its own way (addon.blessFrameNames).
local function Quiet() return addon.blessQuiet ~= nil and addon.blessQuiet() == true end
local NAMES = addon.blessFrameNames or { panel = "ForeverLazyBlessings", button = "ForeverLazyBlessButton" }

local REFRESH = 90            -- seconds left on a blessing before it counts as running out

-- what a class gets unless I choose otherwise (the short name of the blessing)
local DEFAULT = {
    WARRIOR = "Might", ROGUE = "Might", HUNTER = "Might", PALADIN = "Might", DEATHKNIGHT = "Might",
    PRIEST = "Wisdom", MAGE = "Wisdom", WARLOCK = "Wisdom", SHAMAN = "Wisdom", DRUID = "Wisdom",
}
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local ORDER = { "Might", "Wisdom", "Kings", "Salvation", "Light", "Sanctuary" }       -- the usual order in the choices

--------------------------------------------------------------------------------
-- The blessings this paladin knows, from the spellbook
--------------------------------------------------------------------------------
local function SpellsKnown()
    local out = {}               -- spell name -> true
    local function Add(name) if name then out[name] = true end end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local li = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if li then
                for i = li.itemIndexOffset + 1, li.itemIndexOffset + li.numSpellBookItems do
                    local si = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    if si and si.name and not si.isPassive then Add(si.name) end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, num = GetSpellTabInfo(tab)
            for i = (offset or 0) + 1, (offset or 0) + (num or 0) do
                local ok, name = pcall(GetSpellBookItemName, i, "spell")
                if ok then Add(name) end
            end
        end
    end
    return out
end
addon.SpellsKnown = SpellsKnown          -- the shaman helpers read the spellbook the same way

-- the blessings (full spell names) I can cast, in the usual order. "Blessing of Might", or "Greater Blessing of Might" when that is what I have
function addon.BlessingsAvailable(known)
    known = known or SpellsKnown()
    local list, seen = {}, {}
    for _, short in ipairs(ORDER) do
        for _, prefix in ipairs({ "Blessing of ", "Greater Blessing of " }) do
            local full = prefix .. short
            if known[full] and not seen[short] then list[#list + 1] = full; seen[short] = true end
        end
    end
    -- any other blessing this client has
    local extra = {}
    for name in pairs(known) do
        local short = name:match("^Blessing of (.+)$") or name:match("^Greater Blessing of (.+)$")
        if short and not seen[short] and short ~= "Freedom" and short ~= "Protection" and short ~= "Sacrifice" then extra[#extra + 1] = name end
    end
    table.sort(extra)
    for _, n in ipairs(extra) do list[#list + 1] = n end
    return list
end

local function Short(full)
    if not full then return "-" end
    return (full:gsub("^Greater Blessing of ", ""):gsub("^Blessing of ", ""))
end
addon.BlessingShort = Short

-- PallyPower (the paladin addon many raids use): when I follow it, what the group's leader assigns me there wins over my own choices.
-- Its messages (prefix PLPWR): "ASSIGN name classNumber blessingNumber", "MASSIGN name blessingNumber" and "CLEAR".
local PP_PREFIX = "PLPWR"
local PP_BLESSING = { "Wisdom", "Might", "Kings", "Salvation", "Light", "Sanctuary", "Sacrifice" }          -- PallyPower's numbers 1 to 7
local PP_CLASS = { "WARRIOR", "ROGUE", "PRIEST", "DRUID", "PALADIN", "HUNTER", "MAGE", "WARLOCK", "SHAMAN" }   -- its class numbers 1 to 9
local pp = {}                  -- CLASS -> blessing short name, or "none": what PallyPower assigned me (kept for this session only)
function addon.BlessFollowPP()
    local db = DB()
    return db ~= nil and db.blessFollowPP == true and IsInGroup ~= nil and IsInGroup() == true
end

-- the blessing a class gets: my choice, else the usual one when I have it, else none
function addon.BlessingFor(class, available)
    local db = DB()
    local viaPP = pp[class]
    if viaPP and addon.BlessFollowPP() then
        if viaPP == "none" then return nil end
        for _, full in ipairs(available or {}) do if Short(full) == viaPP then return full end end
        return nil
    end
    local mine = db and db.blessings and db.blessings[class]
    if mine == "none" then return nil end
    if mine then return mine end
    local want = DEFAULT[class]
    for _, full in ipairs(available or {}) do if Short(full) == want then return full end end
    return nil
end

-- By player instead of by class (ForeverLazy Blessings offers this: addon.blessPlayersOption). For a party or on my own; a raid has
-- too many names for the panel, so it stays by class there.
function addon.BlessByPlayer()
    local db = DB()
    return addon.blessPlayersOption == true and db ~= nil and db.blessByPlayer == true and not (IsInRaid and IsInRaid())
end

-- the blessing one group member gets: in by-player mode my choice for that name, else what their class gets
function addon.BlessingForMember(m, available)
    if addon.BlessByPlayer() and not (pp[m.class] and addon.BlessFollowPP()) then
        local db = DB()
        local mine = m.name and db.blessPlayers and db.blessPlayers[m.name]
        if mine == "none" then return nil end
        if mine then return mine end
    end
    return addon.BlessingFor(m.class, available)
end

--------------------------------------------------------------------------------
-- Who needs what (pure logic, tested offline)
--------------------------------------------------------------------------------
-- members: { { unit =, class =, name =, alive =, connected = , inRange = }, ... } (me first)
-- buffsOf(unit) -> list of { name =, left = seconds (or nil for no end) } ; a unit whose buffs cannot be read returns nil
-- returns the member who is next, the blessing to cast on them, and how many still need one
-- skip(class, shortName) -> true when another paladin gives that blessing to that class (see BlessCovered)
-- recent(member, shortName) -> true when I cast that blessing on that player a moment ago (the new buff may not show yet)
function addon.BlessNext(members, available, buffsOf, skip, recent)
    local pick, pickBless, count = nil, nil, 0
    for _, m in ipairs(members) do
        if m.alive ~= false and m.connected ~= false then
            local bless = addon.BlessingForMember(m, available)
            if bless and skip and skip(m.class, Short(bless), m) then bless = nil end
            if bless then
                local short = Short(bless)
                local buffs = buffsOf(m.unit)
                if buffs then
                    local has = false
                    for _, b in ipairs(buffs) do
                        local bs = b.name and Short(b.name)
                        if bs == short and (b.left == nil or b.left > REFRESH) then has = true; break end
                    end
                    if not has and recent and recent(m, short) then has = true end
                    if not has then
                        count = count + 1
                        if not pick and m.inRange ~= false then pick, pickBless = m, bless end
                    end
                end
            end
        end
    end
    return pick, pickBless, count
end

-- How one class is doing: of the group members of that class who can be blessed, how many need the blessing (none, or about to run out),
-- and the shortest time left on the ones who have it. Same rule as BlessNext. Returns total, missing, minLeft (seconds or nil).
function addon.BlessClassState(members, class, short, buffsOf, recent)
    local total, missing, minLeft = 0, 0, nil
    for _, m in ipairs(members) do
        if m.class == class and m.alive ~= false and m.connected ~= false then
            local buffs = buffsOf(m.unit)
            if buffs then
                total = total + 1
                local has, left = false, nil
                for _, b in ipairs(buffs) do
                    if b.name and Short(b.name) == short then
                        if b.left == nil or b.left > REFRESH then has = true; left = b.left; break end
                    end
                end
                if not has and recent and recent(m, short) then has = true end
                if not has then missing = missing + 1
                elseif left and (not minLeft or left < minLeft) then minLeft = left end
            end
        end
    end
    return total, missing, minLeft
end

function addon.BlessTimeText(left)
    if not left then return "" end
    if left >= 60 then return string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60)) end
    return string.format("%ds", math.max(0, math.floor(left)))
end

--------------------------------------------------------------------------------
-- Sharing with the other paladins (pure logic, tested offline)
--------------------------------------------------------------------------------
-- What I give each class, as a small text for the other paladins: "DRUID=Wisdom;WARRIOR=Might"
function addon.BlessEncode(map)
    local classes = {}
    for c in pairs(map or {}) do classes[#classes + 1] = c end
    table.sort(classes)
    local parts = {}
    for _, c in ipairs(classes) do parts[#parts + 1] = c .. "=" .. map[c] end
    return table.concat(parts, ";")
end

function addon.BlessDecode(text)
    local map = {}
    for class, bless in tostring(text or ""):gmatch("(%u+)=(%a+)") do map[class] = bless end
    return map
end

-- Choices made name by name, as a second small text: "Anna:Might,Bort:none". It goes in a message of its own, so paladins with
-- an older version (classes only) never see it and keep what they know.
function addon.BlessEncodeNames(map)
    local names = {}
    for n in pairs(map or {}) do names[#names + 1] = n end
    table.sort(names)
    local parts = {}
    for _, n in ipairs(names) do parts[#parts + 1] = n .. ":" .. map[n] end
    return table.concat(parts, ",")
end

function addon.BlessDecodeNames(text)
    local map = {}
    for name, bless in tostring(text or ""):gmatch("([^,:|]+):(%a+)") do map[name] = bless end
    return map
end

-- what another paladin gives one player: what they said for that name, else what they give the class
function addon.BlessTheyGive(o, class, player)
    local named = player and o.players and o.players[player]
    if named then
        if named == "none" then return nil end
        return named
    end
    return o.map and o.map[class]
end

-- Two paladins who both give the same blessing to a class would only waste mana, so the one who comes first in the alphabet
-- casts it and the other skips that class. Both clients work this out the same way, so no talking is needed.
-- others: { [name] = { map = { CLASS = "Might" }, players = { Name = "Might" }, byName = they understand names } }
-- player: whom it is for, when known. wholeClass == false: I give this to that player but not to their whole class, which a
-- paladin who only understands classes can not know; they will cast it anyway, so I leave it to them.
-- Returns the name of the paladin who covers it, or nil when I cast it.
function addon.BlessCovered(class, short, me, others, player, wholeClass)
    local mine = (me or ""):lower()
    local best
    for name, o in pairs(others or {}) do
        local n = name:lower()
        -- a paladin who is dead, offline or too far away can not do it: then I cast it (o.active == false)
        local first = n < mine or (wholeClass == false and not o.byName)
        if o.active ~= false and first and addon.BlessTheyGive(o, class, player) == short and (not best or n < best:lower()) then best = name end
    end
    return best
end

-- The blessing to give a class so it does not repeat what the other paladins already give it.
-- shorts: the blessings I can cast (short names, in my usual order); taken: { Might = true, ... } for that class; want: the usual one.
function addon.BlessSplitFor(shorts, taken, want)
    taken = taken or {}
    local function Free(s) return s and not taken[s] end
    local has = {}
    for _, s in ipairs(shorts) do has[s] = true end
    if has[want] and Free(want) then return want end
    for _, s in ipairs({ "Kings", "Might", "Wisdom", "Light", "Sanctuary", "Salvation" }) do
        if has[s] and Free(s) then return s end
    end
    for _, s in ipairs(shorts) do if Free(s) then return s end end
    return nil
end

--------------------------------------------------------------------------------
-- Reading the group
--------------------------------------------------------------------------------
local function BuffsOf(unit)
    local out = {}
    local now = GetTime and GetTime() or 0
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
        for i = 1, 40 do
            local a = C_UnitAuras.GetBuffDataByIndex(unit, i)
            if not a then break end
            if issecretvalue and (issecretvalue(a.name) or issecretvalue(a.expirationTime)) then return nil end
            local left = (a.expirationTime and a.expirationTime > 0) and (a.expirationTime - now) or nil
            out[#out + 1] = { name = a.name, left = left, source = a.sourceUnit }
        end
    elseif UnitBuff then
        for i = 1, 40 do
            local name, _, _, _, duration, expires, source = UnitBuff(unit, i)
            if not name then break end
            local left = (expires and expires > 0) and (expires - now) or nil
            out[#out + 1] = { name = name, left = left, source = source }
        end
    else
        return nil
    end
    return out
end

local function Members(spellForRange)
    local list = {}
    local function Add(unit)
        if UnitExists(unit) then
            local _, class = UnitClass(unit)
            local inRange = true
            if unit ~= "player" and spellForRange then
                local r
                if C_Spell and C_Spell.IsSpellInRange then r = C_Spell.IsSpellInRange(spellForRange, unit)
                elseif IsSpellInRange then r = IsSpellInRange(spellForRange, unit) end
                if r == false or r == 0 then inRange = false end
            end
            list[#list + 1] = { unit = unit, class = class, name = UnitName(unit),
                alive = not UnitIsDeadOrGhost(unit), connected = UnitIsConnected(unit) ~= false, inRange = inRange }
        end
    end
    Add("player")
    if IsInRaid and IsInRaid() then
        for i = 1, math.min(40, GetNumGroupMembers and GetNumGroupMembers() or 0) do Add("raid" .. i) end
    else
        for i = 1, 4 do Add("party" .. i) end
    end
    -- in a raid "raidN" includes me: keep one entry for me
    local seen, out = {}, {}
    for _, m in ipairs(list) do
        local key = m.name or m.unit
        if not seen[key] then seen[key] = true; out[#out + 1] = m end
    end
    return out
end

--------------------------------------------------------------------------------
-- The panel
--------------------------------------------------------------------------------
local frame, button, rows = nil, nil, {}
local waiting = false
local lastSig = ""

local function ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end
local function ClassColor(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function Cycle(class, step)
    local db = DB()
    db.blessings = db.blessings or {}
    local avail = addon.BlessingsAvailable()
    local cur = db.blessings[class] or addon.BlessingFor(class, avail) or "none"
    local list = { "none" }
    for _, f in ipairs(avail) do list[#list + 1] = f end
    local idx = 1
    for i, v in ipairs(list) do if v == cur then idx = i end end
    idx = ((idx - 1 + step) % #list) + 1
    db.blessings[class] = list[idx]
    lastSig = ""
    if addon.BlessSend then addon.BlessSend("U") end                 -- tell the other paladins what I changed
    if addon.BlessingsRefresh then addon.BlessingsRefresh() end
end

local function CyclePlayer(name, class, step)
    local db = DB()
    db.blessPlayers = db.blessPlayers or {}
    local avail = addon.BlessingsAvailable()
    local cur = db.blessPlayers[name] or addon.BlessingFor(class, avail) or "none"
    local list = { "none" }
    for _, f in ipairs(avail) do list[#list + 1] = f end
    local idx = 1
    for i, v in ipairs(list) do if v == cur then idx = i end end
    idx = ((idx - 1 + step) % #list) + 1
    db.blessPlayers[name] = list[idx]
    lastSig = ""
    if addon.BlessSend then addon.BlessSend("U") end
    if addon.BlessingsRefresh then addon.BlessingsRefresh() end
end

--------------------------------------------------------------------------------
-- The soft pill look, the usual one (the option blessPlain brings back the old look): a rounded gold-edged panel, rounded button and rows, class-coloured round marks, and a
-- red row where a blessing is missing. The shapes are made of plain rectangles and the game's round portrait mask.
--------------------------------------------------------------------------------
local DISC, WHITE = "Interface\\CharacterFrame\\TempPortraitAlphaMask", "Interface\\Buttons\\WHITE8X8"
local function PillLook()
    local d = DB()
    return d ~= nil and d.blessPlain ~= true
end
-- the usual look folds away against the left edge, in glass, behind a slim tab (blessFold = false keeps it floating)
local function Fold()
    local d = DB()
    return d ~= nil and d.blessPlain ~= true and d.blessFold ~= false
end
local TEAL = { 0.31, 0.82, 0.77 }
local function Glass(f, alpha)
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.04, 0.05, 0.08, alpha)
    f:SetBackdropBorderColor(TEAL[1], TEAL[2], TEAL[3], 0.8)
end
local function Shape(parts)
    return {
        Colour = function(r, g, b) for _, t in ipairs(parts) do t:SetVertexColor(r, g, b, 1) end end,
        Shown = function(on) for _, t in ipairs(parts) do t:SetShown(on) end end,
    }
end
local function Piece(f, sub, texture)
    local t = f:CreateTexture(nil, "BACKGROUND", nil, sub)
    t:SetTexture(texture)
    return t
end
-- a bar with round ends, h high, across the whole of f
local function Capsule(f, h)
    local left, right, middle = Piece(f, -6, DISC), Piece(f, -6, DISC), Piece(f, -6, WHITE)
    left:SetSize(h, h); left:SetPoint("LEFT")
    right:SetSize(h, h); right:SetPoint("RIGHT")
    middle:SetPoint("TOPLEFT", h / 2, 0); middle:SetPoint("BOTTOMRIGHT", -h / 2, 0)
    return Shape({ left, right, middle })
end
-- a rounded rectangle around f, grown by that many pixels
local function Rounded(f, radius, grow, sub)
    local parts = {}
    local across, down = Piece(f, sub, WHITE), Piece(f, sub, WHITE)
    across:SetPoint("TOPLEFT", -grow, grow - radius); across:SetPoint("BOTTOMRIGHT", grow, radius - grow)
    down:SetPoint("TOPLEFT", radius - grow, grow); down:SetPoint("BOTTOMRIGHT", grow - radius, -grow)
    parts[1], parts[2] = across, down
    for _, c in ipairs({ { "TOPLEFT", -1, 1 }, { "TOPRIGHT", 1, 1 }, { "BOTTOMLEFT", -1, -1 }, { "BOTTOMRIGHT", 1, -1 } }) do
        local corner = Piece(f, sub, DISC)
        corner:SetSize(radius * 2, radius * 2)
        corner:SetPoint(c[1], f, c[1], c[2] * grow, c[3] * grow)
        parts[#parts + 1] = corner
    end
    return Shape(parts)
end

local function StylePanel(f, pill)
    local glass = Fold()
    if glass then
        if not _G.BoxerUIDrawer then Glass(f, 0.92) elseif f.SetBackdrop then f:SetBackdrop(nil) end
        if f.edge then f.edge.Shown(false); f.fill.Shown(false) end
        if f.back then f.back:SetShown(false) end
        if f.title then
            f.title:ClearAllPoints(); f.title:SetPoint("CENTER", 0, -1)
            f.title:SetTextColor(TEAL[1], TEAL[2], TEAL[3])
        end
        return
    end
    if f.SetBackdrop then f:SetBackdrop(nil) end
    if pill and not f.edge then
        f.edge, f.fill = Rounded(f, 14, 2, -8), Rounded(f, 12, 0, -7)
        f.edge.Colour(0.42, 0.35, 0.16)
        f.fill.Colour(0.08, 0.08, 0.10)
    end
    if f.edge then f.edge.Shown(pill); f.fill.Shown(pill) end
    if f.back then f.back:SetShown(not pill) end
    if f.title then
        f.title:ClearAllPoints()
        if pill then f.title:SetPoint("CENTER", 0, -1) else f.title:SetPoint("LEFT", 6, 0) end
    end
end
local function StyleButton(b, pill)
    if pill and not b.capsule then b.capsule = Capsule(b, 26) end
    if b.capsule then b.capsule.Shown(pill) end
    if b.bg then b.bg:SetShown(not pill) end
    if pill then b.capsule.Colour(b.ready and 0.11 or 0.17, b.ready and 0.30 or 0.17, b.ready and 0.14 or 0.19) end
    if b.icon then
        b.icon:ClearAllPoints()
        b.icon:SetPoint("LEFT", pill and 4 or 2, 0)
        if pill and not b.round and b.CreateMaskTexture then
            local mask = b:CreateMaskTexture()
            if mask and b.icon.AddMaskTexture then
                mask:SetTexture(DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                mask:SetAllPoints(b.icon)
                b.round = mask
            end
        end
        if b.round then
            if pill and not b.rounded then b.icon:AddMaskTexture(b.round); b.rounded = true
            elseif not pill and b.rounded then b.icon:RemoveMaskTexture(b.round); b.rounded = false end
        end
    end
end
local function StyleRow(r, pill)
    if pill and not r.capsule then
        r.capsule = Capsule(r, 18)
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.dot:SetTexture(DISC); r.dot:SetSize(14, 14); r.dot:SetPoint("LEFT", 3, 0)
        r.letter = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.letter:SetPoint("CENTER", r.dot, "CENTER", 0, 0)
        r.letter:SetTextColor(0.05, 0.05, 0.05)
        r.letter:SetShadowOffset(0, 0)
    end
    if r.bg then r.bg:SetShown(not pill) end
    if r.capsule then
        r.capsule.Shown(pill)
        r.dot:SetShown(pill); r.letter:SetShown(pill)
    end
    r.cls:ClearAllPoints(); r.cls:SetPoint("LEFT", pill and 21 or 4, 0)
    r.bless:ClearAllPoints(); r.bless:SetPoint("RIGHT", pill and -8 or -4, 0)
    if not pill then return end
    if r.missing then r.capsule.Colour(0.27, 0.12, 0.12) else r.capsule.Colour(0.14, 0.14, 0.17) end
    local cr, cg, cb = ClassColor(r.class)
    r.dot:SetVertexColor(cr, cg, cb, 1)
    -- the first letter, whole even when it is not a plain one
    r.letter:SetText((tostring(r.name or ""):match("^[%z\1-\127\194-\244][\128-\191]*")) or "")
end

local function Build()
    local f = CreateFrame("Frame", NAMES.panel, UIParent, "SecureHandlerBaseTemplate,BackdropTemplate")
    f:SetSize(190, 60)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); if EverydayKit and EverydayKit.Soften then EverydayKit.Soften(bg) end bg:SetColorTexture(0, 0, 0, 0.5)
    f.back = bg
    local title = CreateFrame("Button", nil, f)
    title:SetPoint("TOPLEFT"); title:SetPoint("TOPRIGHT"); title:SetHeight(16)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart", function() if not DB().locked and not Fold() and not InCombatLockdown() then f:StartMoving() end end)
    title:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, _, x, y = f:GetPoint()
        DB().pos = DB().pos or {}
        DB().pos.bless = { point = point, x = x, y = y }
    end)
    f.title = title:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("LEFT", 6, 0)
    f.title:SetText(L("Blessings"))
    local close = LookClose(CreateFrame("Button", nil, f, "UIPanelCloseButton"))
    close:SetSize(18, 18); close:SetPoint("TOPRIGHT", 1, 1)
    close:SetScript("OnClick", function()
        if InCombatLockdown() then Print(L("blessings: it can be closed after the fight")); return end
        DB().blessPanel = false
        f:Hide()
        if addon.BlessFoldOff then addon.BlessFoldOff() end
        Print(L("blessings: panel closed. /lazy blessings brings it back."))
    end)
    -- the one button (secure: its target is set between fights)
    local b = CreateFrame("Button", NAMES.button, f, "SecureActionButtonTemplate")
    b:SetSize(180, 26)
    b:SetPoint("TOPLEFT", 5, -18)
    -- secure buttons fire on the key-down or key-up edge depending on the ActionButtonUseKeyDown setting, so listen for both
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "spell")
    b:SetAttribute("type1", "spell")
    b:SetAttribute("useOnKeyDown", false)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints(); b.bg:SetColorTexture(0.1, 0.35, 0.1, 0.9)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(22, 22); b.icon:SetPoint("LEFT", 2, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 5, 0); b.text:SetPoint("RIGHT", -4, 0)
    b.text:SetJustifyH("LEFT")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L("One button for the whole group"), 1, 0.82, 0)
        GameTooltip:AddLine(L("Click: bless the next player who needs it."), 1, 1, 1)
        GameTooltip:AddLine(addon.BlessByPlayer() and L("Click a name below to bless that player; right-click a name to choose their blessing.")
            or L("Click a class below to bless it; right-click a class to choose its blessing."), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- after the click (the cast itself is the secure part): remember who was just blessed and move on to the next person
    -- ONLY on the release: one click runs these scripts for the press and again for the release, and the spell goes out on the
    -- release with whatever the button holds then. Moving on at the press emptied the button (or put the next player on it) first.
    b:HookScript("PostClick", function(self, _, down)
        if down then return end
        if addon.BlessNoteCast then addon.BlessNoteCast(self:GetAttribute("unit"), self:GetAttribute("spell")) end
    end)
    b:HookScript("OnClick", function(self, _, down)
        -- only after /lazy blessings debug, and only until the next reload
        if addon.blessClickDebug and not down then
            local macro = self:GetAttribute("macrotext")
            Print("blessings click: " .. (macro and ("casts: " .. macro) or "nothing to cast (everyone is blessed, or nobody can be reached)"))
        end
    end)
    button = b
    f:Hide()
    return f
end

local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
    r:SetSize(180, 18)
    r:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -46 - (i - 1) * 19)
    r:RegisterForClicks("AnyUp", "AnyDown")
    r:SetAttribute("useOnKeyDown", false)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, 0.07)
    r.cls = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.cls:SetPoint("LEFT", 4, 0)
    r.bless = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.bless:SetPoint("RIGHT", -4, 0)
    r:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    -- left-click is the secure cast set up in Refresh; right-click (on the release only) cycles the blessing, shift-right-click goes back
    r:HookScript("OnClick", function(self, mouse, down)
        if down or mouse ~= "RightButton" then return end
        local step = IsShiftKeyDown() and -1 or 1
        if self.player then CyclePlayer(self.player, self.class, step)
        elseif self.class then Cycle(self.class, step) end
    end)
    r:HookScript("PostClick", function(self, mouse, down)
        if mouse == "LeftButton" and not down and addon.BlessNoteCast then addon.BlessNoteCast(self:GetAttribute("pickunit"), self:GetAttribute("pickspell")) end
    end)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.player then
            GameTooltip:AddLine(self.shiftTarget and string.format(L("Click: bless %s."), self.shiftTarget) or string.format(L("No blessing from you for %s right now."), self.player), 0.6, 1, 0.6, true)
            GameTooltip:AddLine(L("Right-click: the next blessing for this player. Shift-right-click: the one before."), 1, 1, 1, true)
        else
            GameTooltip:AddLine(self.shiftTarget and string.format(L("Click: bless %s (the next of this class who needs it)."), self.shiftTarget) or L("Click: bless the next of this class who needs it (nobody does right now)."), 0.6, 1, 0.6, true)
            GameTooltip:AddLine(L("Right-click: the next blessing for this class. Shift-right-click: the one before."), 1, 1, 1, true)
        end
        -- what the other paladins in the group give this class
        local o = addon.BlessLastOthers and addon.BlessLastOthers() or {}
        for name, e in pairs(o) do
            local b = self.class and addon.BlessTheyGive(e, self.class, self.player)
            GameTooltip:AddLine(string.format("%s: %s", name, b or L("none")), 0.6, 0.8, 1)
        end
        if self.coveredBy then
            GameTooltip:AddLine(string.format(self.player and L("%s gives this blessing to their class, so your button skips them.") or L("%s gives this blessing to this class, so your button skips them."), self.coveredBy), 0.8, 0.8, 0.5, true)
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
end

--------------------------------------------------------------------------------
-- Folding away at the left edge.
-- The panel holds spell buttons, so in a fight only the game's secure code may show or hide it: the tab does that with a
-- small secure snippet (point at it: open; move away: closed). Out of a fight it slides, and a click on the tab pins it.
--------------------------------------------------------------------------------
local DOCK, SLIDE = 24, 0.18
local tab, slide, away          -- slide = { t, out }
local function Height() local p = DB().pos and DB().pos.fold; return p or 60 end
local function Dock(x)
    local at = x or (_G.BoxerUIDrawer and 16 or DOCK)
    frame:ClearAllPoints()
    frame:SetPoint("LEFT", UIParent, "LEFT", at, Height())
    if not tab then return end
    tab:ClearAllPoints(); tab:SetPoint("LEFT", UIParent, "LEFT", 0, Height())
    if not (tab.shape and frame.shape) then return end
    local tall = (tonumber(frame:GetHeight()) or 60) + 28
    tab:SetSize(16, tall)
    tab.shape.place(Height(), tall, 16)
    frame.shape.place(Height(), tall, at + (tonumber(frame:GetWidth()) or 190) + 8)
end
local function FoldTick(_, dt)
    if tab and tab.shape and frame then
        local gone = not frame:IsShown()
        tab.shape.shown(gone); tab.icon:SetShown(gone)
        if tab.dot then tab.dot:SetShown(gone) end
    end
    if not (frame and tab and Fold()) or InCombatLockdown() or not frame:IsShown() then slide, away = nil, 0; return end
    if slide then
        slide.t = slide.t + (dt or 0)
        local k = math.min(1, slide.t / SLIDE)
        local open = slide.out and (1 - k) or k
        Dock((_G.BoxerUIDrawer and 16 or DOCK) - (1 - open) * 214)
        frame:SetAlpha(open)
        if k >= 1 then
            local out = slide.out
            slide = nil
            if out then frame:Hide() end
            frame:SetAlpha(1); Dock()          -- always left in its place, ready for a fight
        end
    end
    if DB().blessKeepOut then return end
    if frame:IsMouseOver(14, -14, -16, 8) or tab:IsMouseOver() then
        away = 0
        if slide and slide.out then slide = { t = SLIDE - math.min(slide.t, SLIDE), out = false } end
    else
        away = (away or 0) + (dt or 0)
        if away > 0.6 and not slide then slide = { t = 0, out = true } end
    end
end
local function BuildTab()
    tab = CreateFrame("Button", NAMES.panel .. "Tab", UIParent, "SecureHandlerEnterLeaveTemplate,BackdropTemplate")
    tab:SetSize(22, 58)
    tab:SetFrameStrata("MEDIUM")
    Glass(tab, 0.92)
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetSize(16, 16); tab.icon:SetPoint("CENTER", 0, 8); tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tab.dot = tab:CreateTexture(nil, "OVERLAY")
    tab.dot:SetTexture(DISC); tab.dot:SetSize(10, 10); tab.dot:SetPoint("CENTER", 0, -14)
    if _G.BoxerUIDrawer then
        if tab.SetBackdrop then tab:SetBackdrop(nil) end
        tab.shape, frame.shape = _G.BoxerUIDrawer(tab, false), _G.BoxerUIDrawer(frame, true)
        tab.icon:SetSize(11, 11)
    end
    if tab.SetFrameRef then tab:SetFrameRef("panel", frame) end
    tab:SetAttribute("_onenter", [==[
        if not PlayerInCombat() then return end
        local p = self:GetFrameRef("panel")
        if not p then return end
        p:Show()
        if PlayerInCombat() and not self:GetAttribute("pinned") then
            p:RegisterAutoHide(1)
            p:AddToAutoHide(self)
        else
            p:UnregisterAutoHide()
        end
    ]==])
    tab:HookScript("OnEnter", function() if not InCombatLockdown() then frame:Show() end end)
    tab:RegisterForClicks("RightButtonUp")          -- right-click keeps it out, as on the quest tracker
    tab:SetScript("OnClick", function(self)
        if InCombatLockdown() then return end
        DB().blessKeepOut = not DB().blessKeepOut or nil
        self:SetAttribute("pinned", DB().blessKeepOut)
        if DB().blessKeepOut then frame:Show() end
        Print(DB().blessKeepOut and L("blessings: pinned open") or L("blessings: folds away again"))
    end)
    tab:RegisterForDrag("LeftButton")
    tab:SetScript("OnDragStart", function(self)
        if DB().locked or InCombatLockdown() then return end
        self:SetScript("OnUpdate", function()
            if InCombatLockdown() or not GetCursorPosition then return end
            local _, y = GetCursorPosition()
            DB().pos = DB().pos or {}
            DB().pos.fold = math.floor(y / UIParent:GetEffectiveScale() - UIParent:GetHeight() / 2)
            Dock()
        end)
    end)
    tab:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    frame:HookScript("OnShow", function() if Fold() and not InCombatLockdown() and not DB().blessKeepOut then slide, away = { t = 0 }, 0 end end)
    local ticker = CreateFrame("Frame")
    ticker:SetScript("OnUpdate", FoldTick)
    -- a fight is about to start (the last moment an addon may touch it): put it away, or in its place if pinned
    ticker:RegisterEvent("PLAYER_REGEN_DISABLED")
    ticker:RegisterEvent("PLAYER_REGEN_ENABLED")
    ticker:SetScript("OnEvent", function(_, event)
        if not (frame and Fold()) then return end
        if event == "PLAYER_REGEN_ENABLED" then          -- the fight's own tuck-away is over: the slide takes charge again
            if SecureHandlerExecute then SecureHandlerExecute(tab, [==[local p = self:GetFrameRef("panel"); if p then p:UnregisterAutoHide() end]==]) end
            return
        end
        slide = nil
        frame:SetAlpha(1); Dock()
        if not DB().blessKeepOut then frame:Hide() end
    end)
end
function addon.BlessFoldOff() if tab and not InCombatLockdown() then tab:Hide() end end

local function Place()
    if not frame then return end
    frame:SetClampedToScreen(not Fold())
    if Fold() then if not slide then Dock() end return end
    local p = DB().pos and DB().pos.bless or { point = "LEFT", x = 20, y = 60 }
    frame:ClearAllPoints()
    frame:SetPoint(p.point, UIParent, p.point, p.x, p.y)
end

local function IsPaladin()
    local _, class = UnitClass("player")
    return class == "PALADIN"
end

--------------------------------------------------------------------------------
-- Talking to the other paladins in the group
--------------------------------------------------------------------------------
local PREFIX = "FLBLS"
local NAMES_PREFIX = "FLBLSP"     -- choices by player name; sent by everyone who understands them, empty when going by class
local others = {}                 -- paladin name -> { map = { CLASS = "Might" }, t = time heard }
local lastOthers = {}             -- the ones that are in the group right now (set by Refresh)

-- A blessing I just cast counts as given for a few seconds: the buff takes a moment to show on the player, and until it does the
-- button would point at the same person again (and a quick second click would bless them twice). It also lets the button move on
-- to the next person when a cast did not land (out of sight, out of range) instead of hanging on one player.
local recent = {}
local RECENT = 8
local lastCast                     -- { key, t }: the cast I just started, so a failure can be pinned on that player
local SKIP_AFTER_FAIL = 30        -- seconds the button leaves a player alone after a cast on them failed (out of sight, out of range)
-- A cast that failed or was interrupted did not bless anyone: step past that player for a while instead of trying them over and over.
function addon.BlessCastFailed()
    if not (lastCast and GetTime() - lastCast.t < 3) then return end
    recent[lastCast.key] = GetTime() + (SKIP_AFTER_FAIL - RECENT)          -- counts as recent for the full skip time
    lastCast = nil
    if addon.BlessingsRefresh then pcall(addon.BlessingsRefresh) end
end
function addon.BlessRecently(m, short)
    local t = recent[tostring(m.name or m.unit) .. ":" .. tostring(short)]
    return t ~= nil and GetTime() - t < RECENT
end
function addon.BlessNoteCast(unit, spell)
    if not (unit and spell) then return end
    local name = UnitName and UnitName(unit)
    if not name then return end
    local key = name .. ":" .. Short(spell)
    recent[key] = GetTime()
    lastCast = { key = key, t = GetTime() }
    if addon.BlessingsRefresh then pcall(addon.BlessingsRefresh) end          -- point the button at the next person at once
end
function addon.BlessLastOthers() return lastOthers end

local function MyClaims(avail)
    local map = {}
    for class in pairs(DEFAULT) do
        local b = addon.BlessingFor(class, avail)
        if b then map[class] = Short(b) end
    end
    if addon.BlessByPlayer() then
        local gets, mixed = {}, {}
        for _, m in ipairs(Members(avail[1])) do
            if m.class then
                local b = addon.BlessingForMember(m, avail)
                local s = b and Short(b) or "none"
                if gets[m.class] and gets[m.class] ~= s then mixed[m.class] = true end
                gets[m.class] = s
            end
        end
        for class, s in pairs(gets) do map[class] = (not mixed[class] and s ~= "none") and s or nil end
    end
    return map
end

local function MyNameClaims(avail)
    local map = {}
    if addon.BlessByPlayer() then
        for _, m in ipairs(Members(avail[1])) do
            if m.name then
                local b = addon.BlessingForMember(m, avail)
                map[m.name] = b and Short(b) or "none"
            end
        end
    end
    return map
end

-- kind "H": hello (I joined or the group changed, please tell me yours); "U": here is mine
function addon.BlessSend(kind)
    local db = DB()
    if Quiet() or not db or db.blessShare == false then return end
    if not IsPaladin() or not (IsInGroup and IsInGroup()) then return end
    if not addon.SendCommMessage then return end
    local avail = addon.BlessingsAvailable()
    if #avail == 0 then return end
    local channel = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
    pcall(addon.SendCommMessage, addon, PREFIX, "1|" .. kind .. "|" .. addon.BlessEncode(MyClaims(avail)), channel)
    pcall(addon.SendCommMessage, addon, NAMES_PREFIX, "1|" .. addon.BlessEncodeNames(MyNameClaims(avail)), channel)
end

function addon:OnBlessSync(prefix, message, distribution, sender)
    if prefix ~= PREFIX or type(message) ~= "string" or #message > 250 then return end
    local who = (sender or "?"):match("^([^%-]+)") or sender
    if who == UnitName("player") then return end
    local ver, kind, body = message:match("^(%d+)|(%a)|(.*)$")
    if not ver then return end
    local o = others[who] or {}
    o.map, o.t = addon.BlessDecode(body), GetTime and GetTime() or 0
    others[who] = o
    if kind == "H" then addon.BlessSend("U") end
    if addon.BlessingsRefresh then pcall(addon.BlessingsRefresh) end
end
if addon.RegisterComm then pcall(addon.RegisterComm, addon, PREFIX, "OnBlessSync") end

function addon:OnBlessNames(prefix, message, distribution, sender)
    if prefix ~= NAMES_PREFIX or type(message) ~= "string" or #message > 250 then return end
    local who = (sender or "?"):match("^([^%-]+)") or sender
    if who == UnitName("player") then return end
    local body = message:match("^%d+|(.*)$")
    if not body then return end
    local o = others[who] or { map = {}, t = GetTime and GetTime() or 0 }
    o.players, o.byName = addon.BlessDecodeNames(body), true
    others[who] = o
    if addon.BlessingsRefresh then pcall(addon.BlessingsRefresh) end
end
if addon.RegisterComm then pcall(addon.RegisterComm, addon, NAMES_PREFIX, "OnBlessNames") end

-- What PallyPower's leader assigned to me. Only the group leader or an assistant counts, and only lines naming me.
function addon.BlessReadPP(message, sender)
    local me = UnitName and UnitName("player")
    local who = (sender or ""):match("^([^%-]+)") or sender
    if not (me and who and who ~= me and type(message) == "string") then return false end
    if not ((UnitIsGroupLeader and UnitIsGroupLeader(who)) or (UnitIsGroupAssistant and UnitIsGroupAssistant(who))) then return false end
    local function Mine(name) return name ~= nil and (name:match("^([^%-]+)") or name) == me end
    local function Blessing(n) n = tonumber(n); if n == 0 then return "none" end; return n and PP_BLESSING[n] end
    local changed
    local name, class, skill = message:match("^ASSIGN (%S+) (%d+) (%d+)$")
    if name then
        local c, b = PP_CLASS[tonumber(class)], Blessing(skill)
        if Mine(name) and c and b then pp[c] = b; changed = true end
    else
        name, skill = message:match("^MASSIGN (%S+) (%d+)$")
        if name then
            local b = Blessing(skill)
            if Mine(name) and b then for _, c in ipairs(PP_CLASS) do pp[c] = b end; changed = true end
        elseif message:match("^CLEAR") and next(pp) then
            pp = {}; changed = true
        end
    end
    if changed then
        if addon.BlessingsRefresh then pcall(addon.BlessingsRefresh) end
        if addon.BlessSend then addon.BlessSend("U") end
    end
    return changed == true
end

function addon:OnBlessPP(prefix, message, distribution, sender)
    if prefix ~= PP_PREFIX or type(message) ~= "string" or #message > 250 or Quiet() then return end
    if not addon.BlessFollowPP() then return end
    addon.BlessReadPP(message, sender)
end
if addon.RegisterComm then pcall(addon.RegisterComm, addon, PP_PREFIX, "OnBlessPP") end
function addon.BlessPPAssignments() return pp end

local helloPending
local function HelloSoon()
    if helloPending or not (C_Timer and C_Timer.After) then return end
    helloPending = true
    C_Timer.After(4, function() helloPending = false; addon.BlessSend("H") end)
end

-- the other paladins that are really in my group now (anyone who left is forgotten)
local function OthersNow(members)
    local out = {}
    local db = DB()
    if db and db.blessShare == false then return out end
    for _, m in ipairs(members) do
        local o = m.class == "PALADIN" and m.name and others[m.name]
        if o and m.name ~= UnitName("player") then
            -- active: alive, online and near enough to reach people with me (if not, the blessing falls back to my button)
            out[m.name] = { map = o.map, players = o.players, byName = o.byName, t = o.t,
                active = m.alive ~= false and m.connected ~= false and m.inRange ~= false }
        end
    end
    return out
end

-- one click: for every class in the group (or every player, by player), take a blessing the other paladins are not giving it
function addon.BlessSplit()
    local db = DB()
    if not db then return false end
    local avail = addon.BlessingsAvailable()
    if #avail == 0 then return false end
    local shorts, fullOf = {}, {}
    for _, f in ipairs(avail) do local s = Short(f); shorts[#shorts + 1] = s; fullOf[s] = f end
    local byPlayer = addon.BlessByPlayer()
    local members = Members(avail[1])
    local changed = 0
    -- what the others give this class, or this one player
    local function Taken(class, only)
        local taken = {}
        for _, o in pairs(lastOthers) do
            if only then
                local s = addon.BlessTheyGive(o, class, only)
                if s then taken[s] = true end
            else
                if o.map and o.map[class] then taken[o.map[class]] = true end
                for _, m in ipairs(members) do
                    local s = m.class == class and addon.BlessTheyGive(o, class, m.name)
                    if s then taken[s] = true end
                end
            end
        end
        return taken
    end
    local function Take(store, key, class, only)
        local pickShort = addon.BlessSplitFor(shorts, Taken(class, only), DEFAULT[class])
        if pickShort and fullOf[pickShort] and store[key] ~= fullOf[pickShort] then
            store[key] = fullOf[pickShort]
            changed = changed + 1
        end
    end
    if byPlayer then
        db.blessPlayers = db.blessPlayers or {}
        for _, m in ipairs(members) do
            -- someone I give nothing stays that way
            if m.class and m.name and addon.BlessingForMember(m, avail) then Take(db.blessPlayers, m.name, m.class, m.name) end
        end
    else
        db.blessings = db.blessings or {}
        local done = {}
        for _, m in ipairs(members) do
            local class = m.class
            if class and not done[class] and db.blessings[class] ~= "none" then
                done[class] = true
                Take(db.blessings, class, class)
            end
        end
    end
    if addon.BlessSend then addon.BlessSend("U") end
    if addon.BlessingsRefresh then addon.BlessingsRefresh() end
    return changed
end
local function Refresh()
    local db = DB()
    if not db then return end
    addon.blessWhy = nil
    if Quiet() then
        addon.blessWhy = "Forever Lazy is installed, so its own blessing panel is in charge"
        if frame and not InCombatLockdown() then frame:Hide() end
        addon.BlessFoldOff()
        return
    end
    if not On() then addon.blessWhy = "the panel is switched off (/lazy blessings turns it on)"
    elseif not IsPaladin() then addon.blessWhy = "you are not a paladin"
    elseif not (IsInGroup and IsInGroup() or db.blessSolo == true) then addon.blessWhy = "you are not in a group (/lazy blessings solo shows it when you are alone)" end
    -- it used to be on by itself: say once, to a paladin in a group who never chose, how to get it back
    if db.blessPanel == nil and not db.blessOffNoted and IsPaladin() and IsInGroup and IsInGroup() then
        db.blessOffNoted = true
        Print(L("the paladin blessing panel is now off until you turn it on: /lazy blessings on (or the options, My class)"))
    end
    if addon.blessWhy then
        if frame and not InCombatLockdown() then frame:Hide() end
        addon.BlessFoldOff()
        return
    end
    if InCombatLockdown() then waiting = true; addon.blessWhy = "you are in combat, it shows after the fight"; return end
    waiting = false
    local avail = addon.BlessingsAvailable()
    if #avail == 0 then
        addon.blessWhy = "no blessing spells were found in your spellbook (/lazy blessings debug lists what it sees)"
        if frame then frame:Hide() end
        return
    end
    if not frame then frame = Build(); Place() end
    local members = Members(avail[1])
    lastOthers = OthersNow(members)
    local myName = UnitName("player")
    local myClasses = MyClaims(avail)
    local function Covered(m, short) return addon.BlessCovered(m.class, short, myName, lastOthers, m.name, myClasses[m.class] == short) end
    local function Skip(_, short, m) return Covered(m, short) ~= nil end
    local pick, bless, count = addon.BlessNext(members, avail, BuffsOf, Skip, addon.BlessRecently)
    -- the class rows: the classes that are in the group
    local present, seen = {}, {}
    for _, m in ipairs(members) do if m.class and not seen[m.class] then seen[m.class] = true end end
    for _, c in ipairs(CLASS_ORDER) do if seen[c] then present[#present + 1] = c end end
    for c in pairs(seen) do local known = false; for _, p in ipairs(present) do if p == c then known = true end end; if not known then present[#present + 1] = c end end
    -- one row for each class in the group, or for each player in by-player mode
    local byPlayer = addon.BlessByPlayer()
    local lines = {}
    if byPlayer then
        for _, m in ipairs(members) do if m.class and m.name then lines[#lines + 1] = { class = m.class, member = m } end end
    else
        for _, c in ipairs(present) do lines[#lines + 1] = { class = c } end
    end
    for i = 1, math.max(#lines, #rows) do
        local r = lines[i] and Row(i) or rows[i]
        if r then
            if lines[i] then
                local class, one = lines[i].class, lines[i].member
                r.class = class
                r.player = one and one.name or nil
                local cr, cg, cb = ClassColor(class)
                r.name, r.missing = one and one.name or ClassName(class), false
                r.cls:SetText(r.name)
                r.cls:SetTextColor(cr, cg, cb)
                local b
                if one then b = addon.BlessingForMember(one, avail) else b = addon.BlessingFor(class, avail) end
                -- a class row is another paladin's only when every one of that class is
                local who, ofClass = nil, {}
                if one then who = b and Covered(one, Short(b))
                else
                    local all = true
                    for _, m in ipairs(members) do
                        if m.class == class then
                            ofClass[#ofClass + 1] = m
                            local by = b and Covered(m, Short(b))
                            if by then who = who or by else all = false end
                        end
                    end
                    if not all then who = nil end
                end
                r.coveredBy = who
                r.shiftTarget = nil
                r:SetAttribute("type1", nil); r:SetAttribute("macrotext1", nil); r:SetAttribute("pickunit", nil); r:SetAttribute("pickspell", nil)
                if who then
                    r.bless:SetText("|cff888888" .. Short(b) .. " (" .. who .. ")|r")           -- another paladin gives this one
                elseif b then
                    -- how this class is doing: who needs it, else the shortest time left
                    local short = Short(b)
                    local total, missing, minLeft = addon.BlessClassState(one and { one } or members, class, short, BuffsOf, addon.BlessRecently)
                    local extra = ""
                    r.missing = missing > 0
                    if missing > 0 then extra = one and string.format("  |cffff6060%s|r", L("needed")) or string.format("  |cffff6060%d %s|r", missing, L("need it"))
                    elseif total > 0 and minLeft then extra = string.format("  |cff%s%s|r", minLeft <= 120 and "ffcc33" or "66dd66", addon.BlessTimeText(minLeft)) end
                    r.bless:SetText(short .. extra)
                    -- left-click casts it on the next of this class who needs it
                    -- a player's row always casts on that player, so I can renew a blessing early
                    local cp, cb
                    if one then cp, cb = one, b
                    else cp, cb = addon.BlessNext(ofClass, avail, BuffsOf, Skip, addon.BlessRecently) end
                    if cp and cb then
                        r:SetAttribute("type1", "macro")
                        r:SetAttribute("macrotext1", "/cast [@" .. tostring(cp.unit) .. ",help,nodead] " .. cb)
                        r:SetAttribute("pickunit", cp.unit); r:SetAttribute("pickspell", cb)
                        r.shiftTarget = tostring(cp.name or cp.unit)
                    end
                else
                    r.bless:SetText(L("none"))
                end
                r:Show()
            else
                r:Hide()
            end
        end
    end
    local hasOthers = next(lastOthers) ~= nil
    local canSplit = hasOthers
    frame:SetHeight(48 + #lines * 19 + (canSplit and 22 or 0) + (PillLook() and 4 or 0))
    -- with another paladin in the group: one click gives every class a blessing the others are not giving
    if canSplit then
        if not frame.split then
            local sb = LookSkin(CreateFrame("Button", nil, frame, "UIPanelButtonTemplate"))
            sb:SetSize(180, 18)
            sb:SetText(L("Split with the other paladins"))
            sb:SetScript("OnClick", function()
                local n = addon.BlessSplit()
                Print(n and n > 0 and string.format(addon.BlessByPlayer() and L("blessings: %d players changed so you do not repeat the other paladins") or L("blessings: %d classes changed so you do not repeat the other paladins"), n) or L("blessings: nothing to change, you already give different blessings"))
            end)
            sb:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(addon.BlessByPlayer() and L("Picks, for each player, a blessing the other paladins are not giving them.") or L("Picks, for each class, a blessing the other paladins are not giving it."), 1, 1, 1, true)
                GameTooltip:Show()
            end)
            sb:SetScript("OnLeave", function() GameTooltip:Hide() end)
            frame.split = sb
        end
        frame.split:ClearAllPoints()
        frame.split:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -48 - #lines * 19)
        frame.split:Show()
    elseif frame.split then
        frame.split:Hide()
    end
    -- the button
    if pick and bless then
        -- a macro cast is the most dependable way to aim a spell at a unit from a secure button
        button:SetAttribute("type", "macro")
        button:SetAttribute("type1", "macro")
        button:SetAttribute("macrotext", "/cast [@" .. tostring(pick.unit) .. ",help,nodead] " .. bless)
        button:SetAttribute("spell", bless)
        button:SetAttribute("unit", pick.unit)
        local icon = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(bless)) or (GetSpellTexture and GetSpellTexture(bless))
        button.icon:SetTexture(icon or "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings")
        button.icon:SetShown(true)
        button.text:SetText(string.format("%s: %s", Short(bless), tostring(pick.name or pick.unit)) .. (count > 1 and string.format("  (+%d)", count - 1) or ""))
        button.bg:SetColorTexture(0.1, 0.35, 0.1, 0.9)
        button.ready = true
    else
        -- nobody to bless: the cast command has to go too, or the next click blesses the last player again
        button:SetAttribute("macrotext", nil)
        button:SetAttribute("spell", nil)
        button:SetAttribute("unit", nil)
        button.icon:SetShown(false)
        -- "everyone is blessed" is only true when somebody has a blessing chosen: with every class set to none there is nothing to do
        local assigned, covered = 0, 0
        for _, m in ipairs(members) do
            local b = addon.BlessingForMember(m, avail)
            if b then
                if Covered(m, Short(b)) then covered = covered + 1 else assigned = assigned + 1 end
            end
        end
        if assigned == 0 and covered > 0 then button.text:SetText(L("the other paladins have everyone"))
        elseif assigned == 0 then button.text:SetText(byPlayer and L("no blessing chosen: right-click a name below") or L("no blessing chosen: right-click a class below"))
        else button.text:SetText(count > 0 and L("someone is out of range") or L("everyone is blessed")) end
        button.bg:SetColorTexture(0.2, 0.2, 0.2, 0.9)
        button.ready = false
    end
    local pill = PillLook()
    StylePanel(frame, pill)
    StyleButton(button, pill)
    for _, r in ipairs(rows) do StyleRow(r, pill) end
    Place()
    if Fold() then
        if not tab then BuildTab() end
        tab.icon:SetTexture((button.ready and button.icon.GetTexture and button.icon:GetTexture()) or "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings")
        if button.ready then tab.dot:SetVertexColor(1, 0.35, 0.35, 1) else tab.dot:SetVertexColor(0.3, 0.85, 0.4, 1) end
        tab:SetAttribute("pinned", DB().blessKeepOut)
        tab:Show()
        if DB().blessKeepOut then frame:Show() end
        Dock()
    else
        addon.BlessFoldOff()
        frame:Show()
    end
end
addon.BlessingsRefresh = Refresh
-- is there anything of it on screen to keep up to date?
local function Watching() return (frame and frame:IsShown()) or (tab and tab:IsShown()) or false end

--------------------------------------------------------------------------------
-- Keeping it fresh
--------------------------------------------------------------------------------
local pending
local function Soon()
    if pending or not C_Timer or not C_Timer.After then pcall(Refresh); return end
    pending = true
    C_Timer.After(0.4, function() pending = false; pcall(Refresh) end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "UNIT_AURA",
                     "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, unit)
    if event:find("^UNIT_SPELLCAST_") then
        if unit == "player" and addon.BlessCastFailed then addon.BlessCastFailed() end
        return
    end
    if event == "UNIT_AURA" then
        if not unit or not (unit == "player" or unit:find("^party") or unit:find("^raid")) then return end
        if not Watching() then return end
    end
    if event == "PLAYER_REGEN_ENABLED" and not waiting then Soon(); return end
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then HelloSoon() end       -- ask the other paladins for theirs
    Soon()
end)
local acc = 0
ev:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 2 then return end
    acc = 0
    if Watching() then Soon() end          -- blessings run out
end)

--------------------------------------------------------------------------------
-- /lazy blessings
--------------------------------------------------------------------------------
function addon.BlessingsDebug()
    local lines = {}
    local function Add(s) lines[#lines + 1] = s end
    local _, class = UnitClass("player")
    Add("Class: " .. tostring(class) .. "   in a group: " .. tostring(IsInGroup and IsInGroup()))
    local known = SpellsKnown()
    local names = {}
    for name in pairs(known) do
        if name:find("Blessing") or name:find("Aura") or name:find("Seal") or name:find("Righteous Fury") or name:find("Salvation") then names[#names + 1] = name end
    end
    table.sort(names)
    Add("Blessing, aura and seal spells in the spellbook (" .. #names .. "): " .. table.concat(names, ", "))
    local avail = addon.BlessingsAvailable(known)
    Add("Blessings the panel offers: " .. (#avail > 0 and table.concat(avail, ", ") or "none"))
    Add("")
    Add("Aura reading: C_UnitAuras.GetBuffDataByIndex=" .. tostring(C_UnitAuras and C_UnitAuras.GetBuffDataByIndex ~= nil) .. "  UnitBuff=" .. tostring(UnitBuff ~= nil)
        .. "  C_Spell.IsSpellInRange=" .. tostring(C_Spell and C_Spell.IsSpellInRange ~= nil))
    Add("")
    for _, m in ipairs(Members(avail[1])) do
        local b = addon.BlessingForMember(m, avail)
        Add(string.format("%s (%s, %s): gets %s, in range %s", tostring(m.name), tostring(m.class), m.alive and "alive" or "dead", b and Short(b) or "none", tostring(m.inRange)))
        local buffs = BuffsOf(m.unit)
        if not buffs then Add("     buffs cannot be read")
        else
            local parts = {}
            for i = 1, math.min(12, #buffs) do
                local x = buffs[i]
                parts[#parts + 1] = string.format("%s%s", tostring(x.name), x.left and string.format(" (%ds)", x.left) or "")
            end
            Add("     buffs: " .. (#parts > 0 and table.concat(parts, ", ") or "none"))
        end
    end
    Add("")
    Add("Following PallyPower: " .. ((DB() and DB().blessFollowPP == true) and "on" or "off"))
    Add("Sharing with other paladins: " .. ((DB() and DB().blessShare == false) and "OFF" or "on"))
    local any = false
    for name, e in pairs(lastOthers) do
        any = true
        Add("   " .. name .. " gives: " .. addon.BlessEncode(e.map))
        if e.players and next(e.players) then Add("   " .. name .. " by player: " .. addon.BlessEncodeNames(e.players)) end
        if not e.byName then Add("   " .. name .. " has a version that shares by class only") end
    end
    if not any then Add("   no other paladin has told us what they give (they need Forever Lazy too)") end
    addon.ReportWindow(L("Forever Lazy: blessings"), lines)
end

-- /lazy blessings team: every paladin's blessing for every class, in one table
function addon.BlessTeam()
    local avail = addon.BlessingsAvailable()
    local members = Members(avail[1])
    local others = OthersNow(members)
    local lines = {}
    local names = { UnitName("player") }
    local rowsBy = { [UnitName("player")] = MyClaims(avail) }
    for name, o in pairs(others) do names[#names + 1] = name; rowsBy[name] = o.map end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    local seen, classes = {}, {}
    for _, m in ipairs(members) do if m.class and not seen[m.class] then seen[m.class] = true; classes[#classes + 1] = m.class end end
    lines[#lines + 1] = "Paladins: " .. table.concat(names, ", ") .. ((#names == 1) and "   (no other paladin has told us theirs)" or "")
    lines[#lines + 1] = ""
    -- one line a class, or one a player when anybody is choosing by name
    local byName = addon.BlessByPlayer()
    for _, o in pairs(others) do if o.players and next(o.players) then byName = true end end
    local entries = {}
    if byName then
        for _, m in ipairs(members) do if m.class and m.name then entries[#entries + 1] = { label = m.name, class = m.class, member = m } end end
    else
        for _, class in ipairs(classes) do entries[#entries + 1] = { label = ClassName(class), class = class } end
    end
    for _, e in ipairs(entries) do
        local parts, gaps = {}, true
        for _, n in ipairs(names) do
            local b
            if others[n] then b = addon.BlessTheyGive(others[n], e.class, e.member and e.member.name)
            elseif e.member then local full = addon.BlessingForMember(e.member, avail); b = full and Short(full)
            else b = rowsBy[n] and rowsBy[n][e.class] end
            if b then gaps = false end
            parts[#parts + 1] = n .. ": " .. (b or "-")
        end
        lines[#lines + 1] = string.format("%-12s %s%s", e.label, table.concat(parts, "    "), gaps and "     <- nobody blesses them" or "")
    end
    addon.ReportWindow(L("Forever Lazy: paladin blessings in the group"), lines)
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    local c = (cmd or ""):lower()
    if c == "blessings" or c == "bless" then
        local a = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
        local db = DB()
        if a == "debug" then db.blessDebug = nil; addon.blessClickDebug = true; addon.BlessingsDebug(); return true end
        if a == "on" then db.blessPanel = true; Print(L("blessings: panel on (it shows for a paladin in a group, or when alone after /lazy blessings solo)"))
        elseif a == "off" then db.blessPanel = false; Print(L("blessings: panel off"))
        elseif a == "players" and addon.blessPlayersOption then
            db.blessByPlayer = not db.blessByPlayer or nil
            Print(db.blessByPlayer and L("blessings: a blessing for each player (a raid still goes by class)") or L("blessings: a blessing for each class"))
            if addon.BlessSend then addon.BlessSend("U") end
        elseif a == "pallypower" or a == "pp" or a == "pallypower on" or a == "pp on" then db.blessFollowPP = true; Print(L("blessings: following the group leader's PallyPower assignments for you (the leader's PallyPower sends them; when it is cleared, your own choices are back)")); addon.BlessSend("H")
        elseif a == "pallypower off" or a == "pp off" then db.blessFollowPP = nil; Print(L("blessings: not following PallyPower; your own choices are used")); if addon.BlessingsRefresh then pcall(addon.BlessingsRefresh) end
        elseif a == "pill" or a == "pill on" or a == "pill off" then
            if a == "pill on" then db.blessPlain = nil elseif a == "pill off" then db.blessPlain = true else db.blessPlain = not db.blessPlain or nil end
            Print(db.blessPlain and L("blessings: the old look") or L("blessings: the soft pill look"))
            if addon.BlessingsRefresh then pcall(addon.BlessingsRefresh) end
        elseif a == "fold" then db.blessFold = db.blessFold == false
            Print(db.blessFold == false and L("blessings: floating panel") or L("blessings: folds away at the left edge"))
        elseif a == "reset" then db.blessings = nil; db.blessPlayers = nil; Print(L("blessings: back to the usual choices (Might for fighters, Wisdom for casters)"))
        elseif a == "share off" then db.blessShare = false; Print(L("blessings: not sharing with other paladins (each paladin then casts what they chose)"))
        elseif a == "share on" or a == "share" then db.blessShare = nil; Print(L("blessings: sharing with other paladins who have Forever Lazy (the one first in the alphabet casts a blessing two paladins both chose)")); addon.BlessSend("H")
        elseif a == "split" then
            local n = addon.BlessSplit()
            Print(n and n > 0 and string.format(addon.BlessByPlayer() and L("blessings: %d players changed so you do not repeat the other paladins") or L("blessings: %d classes changed so you do not repeat the other paladins"), n) or L("blessings: nothing to change (no other paladin has told us theirs, or you already give different blessings)"))
        elseif a == "team" then addon.BlessTeam(); return true
        elseif a == "solo" then db.blessSolo = not db.blessSolo or nil; Print(L("blessings: the panel also shows when you are alone: ") .. tostring(db.blessSolo == true))
        else
            db.blessPanel = db.blessPanel ~= true
            if db.blessPanel == false then Print(L("blessings: panel hidden")) else Print(L("blessings: panel on (it shows for a paladin in a group)")) end
        end
        if addon.RefreshOptions then addon.RefreshOptions() end
        local ok, err = pcall(Refresh)
        if not ok then Print(L("blessings: an error stopped the panel: ") .. tostring(err))
        elseif addon.blessWhy then Print(L("blessings: the panel is not showing because ") .. addon.blessWhy)
        elseif Watching() then Print(L("blessings: point at the tab on the left edge to open it; right-click the tab to keep it out")) end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Blessings.lua"] = true end end
