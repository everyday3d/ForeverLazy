-- Made from PillboxUF\Kick.lua by tools/sync_pillbox.ps1: change it there, not here.
-- My interrupt on the target's cast bar: its icon sits beside the bar while the target casts something I can stop.
-- Off until ticked in the options. The game may keep "can this be interrupted" from addons; it still lets that hidden
-- yes or no decide whether the icon shows, which is all this needs.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local Kick = {}
F.Kick = Kick

local SIZE = 28
local STUN = 853                   -- Hammer of Justice stops a cast by stunning: nothing to a raid boss
-- first ranks, in the order I would reach for them; their names in this language come from the game
local MINE = {
    ROGUE = { 1766 },              -- Kick
    WARRIOR = { 6552, 72 },        -- Pummel, Shield Bash
    MAGE = { 2139 },               -- Counterspell
    SHAMAN = { 8042 },             -- Earth Shock
    PRIEST = { 15487 },            -- Silence
    DRUID = { 16979, 5211 },       -- Feral Charge, Bash
    PALADIN = { STUN },
    WARLOCK = { 19244 },           -- Spell Lock, the Felhunter's
}

local function Class() return UnitClass and select(2, UnitClass("player")) end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- the spells in my book, by name: name -> the id I have
local function Book()
    local have, book = {}, C_SpellBook
    if not (book and book.GetNumSpellBookSkillLines) then return have end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    for line = 1, book.GetNumSpellBookSkillLines() or 0 do
        local info = book.GetSpellBookSkillLineInfo(line)
        if info then
            for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = book.GetSpellBookItemInfo(i, bank)
                local name = item and item.spellID and SpellName(item.spellID)
                if name and not F.Hidden(name) then have[name] = item.spellID end
            end
        end
    end
    return have
end

local function Usable(id)
    local usable = C_Spell and C_Spell.IsSpellUsable or IsUsableSpell
    if not usable then return false end
    local ok, can = pcall(usable, id)
    return ok and not F.Hidden(can) and can and true or false
end

-- the one to show: the first I know that my stance or form allows, else the first I know. id, first rank
function Kick.Spell()
    local have, first, firstRank = Book(), nil, nil
    for _, rank1 in ipairs(MINE[Class() or ""] or {}) do
        local name = SpellName(rank1)
        local id = name and have[name]
        if not id and IsSpellKnown and IsSpellKnown(rank1, true) then id = rank1 end     -- a pet's spell
        if not id and IsPlayerSpell and IsPlayerSpell(rank1) then id = rank1 end         -- mine, if the book did not say
        if id then
            if Usable(id) then return id, rank1 end
            if not first then first, firstRank = id, rank1 end
        end
    end
    return first, firstRank
end

-- the game's yes or no about this cast: may be hidden
local function Shielded(channel)
    local read = channel and UnitChannelInfo or UnitCastingInfo
    if not read then return nil end
    local got = { pcall(read, "target") }
    if got[1] then return got[(channel and 7 or 8) + 1] end
end

local function Sweep(icon)
    local cd, id = icon.cd, icon.spell
    if not (cd and id) then return end
    local timing = C_Spell and C_Spell.GetSpellCooldownDuration
    if timing and cd.SetCooldownFromDurationObject then
        local ok, duration = pcall(timing, id)
        if ok and duration and pcall(cd.SetCooldownFromDurationObject, cd, duration) then return end
    end
    local info = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
    if info and not F.Hidden(info.startTime) and not F.Hidden(info.duration) then cd:SetCooldown(info.startTime, info.duration) end
end

--------------------------------------------------------------------------------
-- The kick list: enemy casts worth stopping first. It starts with boss casts that stopped this way in Classic (from
-- ForeverDB's first dungeon guide); /pb kick add and remove make it mine. English names, kept in small letters.
--------------------------------------------------------------------------------
Kick.LIST = { ["immolate"] = "Immolate", ["molten metal"] = "Molten Metal", ["cookie's cooking"] = "Cookie's Cooking", ["healing touch"] = "Healing Touch" }

local function Key(name)
    return (tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
end

function Kick.Listed(name)
    if F.Hidden(name) or not name then return false end
    local mine = F.DB().kickList
    local k = Key(name)
    if mine and mine[k] ~= nil then return mine[k] == true end
    return Kick.LIST[k] ~= nil
end

-- what the target is casting now, or nil: nothing, or the game keeps the name from me
local function CastName(channel)
    local read = channel and UnitChannelInfo or UnitCastingInfo
    if not read then return nil end
    local ok, name = pcall(read, "target")
    if ok and not F.Hidden(name) and name then return name end
end

-- /pb kick, /pb kick add [spell], /pb kick remove <spell>
function Kick.Command(rest)
    local word, name = Key(rest):match("^(%S*)%s*(.-)$")
    local db = F.DB()
    if word == "add" or word == "remove" then
        if name == "" then name = Key(CastName(false) or CastName(true) or "") end
        if name == "" then F.Print("name the spell: /pb kick " .. word .. " <spell>"); return end
        db.kickList = db.kickList or {}
        db.kickList[name] = word == "add"
        F.Print(name .. (word == "add" and " is on the interrupt list" or " is off the interrupt list"))
        return
    end
    local all = {}
    for k in pairs(Kick.LIST) do if Kick.Listed(k) then all[#all + 1] = k end end
    for k, on in pairs(db.kickList or {}) do if on and not Kick.LIST[k] then all[#all + 1] = k end end
    table.sort(all)
    F.Print("interrupt first: " .. (all[1] and table.concat(all, ", ") or "nothing"))
    F.Print("/pb kick add <spell> (or while your target casts it), /pb kick remove <spell>")
end

local heard, heardAt = nil, -10
-- a listed cast: a red rim round the icon, KICK over it and one sound
local function Mark(icon, name, shielded)
    local listed = Kick.Listed(name)
    if listed and not icon.rim then
        icon.rim = icon:CreateTexture(nil, "BACKGROUND")
        icon.rim:SetPoint("TOPLEFT", -5, 5)
        icon.rim:SetPoint("BOTTOMRIGHT", 5, -5)
        icon.rim:SetColorTexture(1, 0.08, 0.05, 1)
        icon.word = icon:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        icon.word:SetPoint("BOTTOM", icon, "TOP", 0, 7)
        icon.word:SetText("INTERRUPT!")
        icon.word:SetTextColor(1, 0.25, 0.2)
    end
    if icon.rim then icon.rim:SetShown(listed); icon.word:SetShown(listed) end
    -- no sound for a cast known to be unstoppable
    if not listed or (not F.Hidden(shielded) and shielded) or not PlaySound then return end
    local now = GetTime and GetTime() or 0
    if heard == name and now - heardAt < 3 then return end
    heard, heardAt = name, now
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
end

local icon                          -- the one icon, a child of the target's cast bar so it goes when the bar goes
function Kick.Show(cast, channel)
    local id, rank1
    if F.DB().interrupt and UnitCanAttack and UnitCanAttack("player", "target") then id, rank1 = Kick.Spell() end
    if rank1 == STUN and UnitClassification and UnitClassification("target") == "worldboss" then id = nil end
    if not id then
        if icon then icon:Hide() end
        return
    end
    if not icon then
        icon = CreateFrame("Frame", "PillboxUFInterrupt", cast)
        icon:SetSize(SIZE, SIZE)
        icon:SetPoint("LEFT", cast, "RIGHT", 6, 0)
        icon.art = icon:CreateTexture(nil, "ARTWORK")
        icon.art:SetAllPoints()
        icon.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon.cd = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
        icon.cd:SetAllPoints()
    end
    icon.spell = id
    local art = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) or (GetSpellTexture and GetSpellTexture(id))
    icon.art:SetTexture(art)
    icon:Show()
    Sweep(icon)
    local shielded = Shielded(channel)
    if F.Hidden(shielded) then
        if icon.SetAlphaFromBoolean then icon:SetAlphaFromBoolean(shielded, 0, 1) else icon:SetAlpha(0) end
    else
        icon:SetAlpha(shielded and 0 or 1)
    end
    Mark(icon, CastName(channel), shielded)
end

F.On("SPELL_UPDATE_COOLDOWN", function() if icon and icon:IsShown() then Sweep(icon) end end)
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Kick.lua"] = true end end
