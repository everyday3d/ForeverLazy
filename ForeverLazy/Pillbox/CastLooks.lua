-- Made from PillboxUF\CastLooks.lua by tools/sync_pillbox.ps1: change it there, not here.
-- The themed cast bar: my casts and channels with a moving pattern and drifting bits. Every spell with a cast time has a look of its own
-- it; anything else wears my spec's. It sits over the mana bar of my frame, taller than the bar it covers; by choice it
-- stands on its own instead, bigger, with the spell's picture, and is dragged while the options are open and the frames
-- are unlocked. Untick the looks to have the plain cast bar in the mana bar again. The shapes: tools/make_cast_shapes.ps1.
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local OWN_W, OWN_H, ICON = 360, 36, 36          -- the bar standing on its own
local IN_H = 30                                 -- the bar on my frame (the mana bar it covers is about half that)
local SHAPES, GAP = 12, 38

F.DEFAULTS.castFancy, F.DEFAULTS.castApart, F.DEFAULTS.castX, F.DEFAULTS.castY = true, false, -180, -232

-- a look: dark ground, pattern colour, bright colour (all hex), the big shape in the pattern, the small bit, how bits move
local function L(dark, mid, hi, shape, bit, move) return { dark = dark, mid = mid, hi = hi, shape = shape, bit = bit, move = move } end

local SPEC = {
    WARRIOR = { L("3b1d14", "b4553a", "ffd9c2", "slash", "dot", "twinkle"), L("4a0505", "d0201c", "ffb070", "flame", "dot", "rise"), L("1c2733", "5d7690", "e6f1ff", "shield", "dot", "twinkle") },
    PALADIN = { L("6e4a00", "e0a812", "fff6c9", "ray", "star", "twinkle"), L("14305e", "3f79c8", "ffe58a", "shield", "star", "twinkle"), L("5c1a10", "d8632a", "ffe08a", "hammer", "dot", "rise") },
    HUNTER = { L("3a2208", "a8651c", "ffd99a", "paw", "dot", "rise"), L("0f3326", "2f8f6a", "d8ffd0", "arrow", "dot", "twinkle"), L("23300a", "66801c", "e6ff8a", "thorn", "leaf", "fall") },
    ROGUE = { L("12280a", "4d8f1e", "b6ff5a", "drop", "drop", "fall"), L("33280a", "a8871c", "fff0a0", "slash", "dot", "twinkle"), L("0d0d1c", "38386a", "a9a9ff", "smoke", "dot", "rise") },
    PRIEST = { L("233a52", "6fa6d6", "ffffff", "ring", "star", "twinkle"), L("66561c", "d8c25a", "ffffff", "ray", "star", "rise"), L("16051f", "58207c", "d28cff", "smoke", "dot", "rise") },
    SHAMAN = { L("071a4a", "2257d6", "c6f0ff", "bolt", "dot", "twinkle"), L("07313a", "178a9a", "aef6ff", "paw", "dot", "rise"), L("043a34", "0f9a86", "c9fff0", "wave", "dot", "rise") },
    MAGE = { L("32106a", "8f43e0", "f2c6ff", "rune", "star", "twinkle"), L("6e1204", "ef5a12", "ffd25a", "flame", "dot", "rise"), L("082a62", "2b8ad8", "d9f6ff", "shard", "flake", "fall") },
    WARLOCK = { L("1a0b2c", "5b2e8c", "9dff6a", "drop", "dot", "fall"), L("2a0733", "8a1f86", "ff8ae0", "skull", "dot", "rise"), L("123004", "4ea80c", "e8ff5a", "flame", "dot", "rise") },
    DRUID = { L("101a52", "3b4fb8", "fff3b0", "star", "star", "twinkle"), L("43230a", "c56a16", "ffd9a0", "slash", "dot", "twinkle"), L("0b3a18", "2c9a48", "d2ff9a", "leaf", "leaf", "rise") },
}
local PLAIN_TREE = { MAGE = 3, PRIEST = 2, PALADIN = 1, SHAMAN = 1, DRUID = 1 }

-- every spell with a cast bar, each with a look of its own:
-- { rank 1's id (the game gives the name in my language), the English name, dark, mid, bright, shape, bit, movement }
local SPELLS = {
    -- warrior, and anyone shooting or throwing
    { 1464, "Slam", "3b1d14", "b4553a", "ffd9c2", "crack", "crack", "twinkle" },
    { 2480, "Shoot Bow", "2e2410", "8a7430", "ffe9a8", "arrow", "dot", "fly" },
    { 7918, "Shoot Gun", "26201c", "7a6a5c", "ffc070", "smoke", "dot", "fly" },
    { 7919, "Shoot Crossbow", "1f2418", "66764a", "e8f0c0", "target", "arrow", "fly" },
    { 2764, "Throw", "24262e", "70788c", "e8eeff", "slash", "star", "fly" },
    -- paladin
    { 635, "Holy Light", "6e4a00", "e0a812", "fff6c9", "ray", "star", "rise" },
    { 19750, "Flash of Light", "7a6410", "f2cc3a", "ffffff", "star", "star", "twinkle" },
    { 2812, "Holy Wrath", "6e3400", "e07a12", "fff0b0", "ray", "ray", "twinkle" },
    { 24275, "Hammer of Wrath", "5c3a08", "d8962a", "fff2b8", "hammer", "hammer", "fly" },
    { 2878, "Turn Undead", "4a4430", "b8ac6c", "fffbe0", "skull", "ray", "rise" },
    { 7328, "Redemption", "5c3050", "d0709c", "fff0c0", "ray", "cross", "rise" },
    { 13819, "Summon Warhorse", "4c3c12", "b89838", "ffeaa0", "hoof", "star", "fly" },
    { 23214, "Summon Charger", "14305e", "3f79c8", "ffe58a", "hoof", "ray", "fly" },
    -- hunter
    { 19434, "Aimed Shot", "0f3326", "2f8f6a", "d8ffd0", "arrow", "target", "spin" },
    { 2643, "Multi-Shot", "3a2a0c", "a07c24", "fff0b8", "arrow", "arrow", "fly" },
    { 1510, "Volley", "22300c", "6c8a22", "f0ffc0", "thorn", "arrow", "storm" },
    { 982, "Revive Pet", "143a20", "3f9a5a", "dcffd0", "paw", "cross", "rise" },
    { 2641, "Dismiss Pet", "2a2620", "807460", "e8dcc8", "paw", "smoke", "rise" },
    { 1515, "Tame Beast", "4a2408", "c8701c", "ffe0a0", "chain", "paw", "fly" },
    { 136, "Mend Pet", "0c3a30", "1f9a78", "c9ffe0", "wave", "paw", "rise" },
    { 1002, "Eyes of the Beast", "3a1a06", "b05a14", "ffd060", "eye", "paw", "twinkle" },
    { 1513, "Scare Beast", "3c0e0e", "a83030", "ffc0a0", "paw", "skull", "rise" },
    { 6197, "Eagle Eye", "12304a", "3a80b8", "e8f8ff", "eye", "ring", "spin" },
    -- rogue
    { 1804, "Pick Lock", "2c2606", "8c7c1c", "fff08a", "key", "star", "twinkle" },
    { 1842, "Disarm Trap", "1c2430", "506480", "d0e4ff", "target", "crack", "spin" },
    -- priest
    { 2050, "Lesser Heal", "5a5630", "b8b070", "fffff0", "cross", "dot", "rise" },
    { 2054, "Heal", "66561c", "d8c25a", "ffffff", "cross", "star", "rise" },
    { 2061, "Flash Heal", "6c6838", "ece27c", "ffffff", "star", "cross", "twinkle" },
    { 2060, "Greater Heal", "6c4c10", "e0b030", "fffbe8", "ray", "cross", "rise" },
    { 596, "Prayer of Healing", "665a2c", "d8cc7a", "ffffff", "ring", "cross", "pulse" },
    { 2006, "Resurrection", "5c4a14", "c8a83a", "fffbe0", "ray", "ray", "rise" },
    { 585, "Smite", "5a4a28", "c8a850", "ffffd8", "ray", "bolt", "fall" },
    { 14914, "Holy Fire", "7a3c00", "f09018", "fff6b0", "flame", "star", "rise" },
    { 8092, "Mind Blast", "1c0830", "6a2a9c", "e0a0ff", "crack", "smoke", "pulse" },
    { 15407, "Mind Flay", "16051f", "7a2ea8", "e6a8ff", "wave", "swirl", "fly" },
    { 605, "Mind Control", "2a0636", "90208c", "ff9ae8", "eye", "swirl", "spin" },
    { 2096, "Mind Vision", "1a1446", "4a40b0", "c8c0ff", "eye", "star", "twinkle" },
    { 8129, "Mana Burn", "0a1a54", "3050d0", "ff9a60", "flame", "bolt", "rise" },
    { 9484, "Shackle Undead", "3c3a20", "98924c", "fff8c0", "chain", "skull", "pulse" },
    { 10797, "Starshards", "181048", "5a48c0", "fff0ff", "star", "comet", "fall" },
    -- shaman
    { 403, "Lightning Bolt", "071a4a", "2257d6", "c6f0ff", "bolt", "dot", "twinkle" },
    { 421, "Chain Lightning", "10106a", "4a3ae8", "d6f6ff", "bolt", "bolt", "fly" },
    { 331, "Healing Wave", "043a34", "0f9a86", "c9fff0", "wave", "drop", "rise" },
    { 8004, "Lesser Healing Wave", "06454c", "18aab4", "e0ffff", "wave", "star", "twinkle" },
    { 1064, "Chain Heal", "0a3c20", "1c9c50", "d8ffe0", "chain", "drop", "fly" },
    { 2008, "Ancestral Spirit", "123c44", "4aa0a8", "e8ffff", "smoke", "ray", "rise" },
    { 2645, "Ghost Wolf", "20303c", "68889c", "e8f8ff", "paw", "smoke", "rise" },
    { 6196, "Far Sight", "0c2c40", "20709c", "c0ecff", "eye", "dot", "fly" },
    { 556, "Astral Recall", "241458", "6a50d0", "d0f0ff", "swirl", "star", "spin" },
    -- mage
    { 133, "Fireball", "6e1204", "ef5a12", "ffd25a", "flame", "comet", "fly" },
    { 116, "Frostbolt", "082a62", "2b8ad8", "d9f6ff", "shard", "flake", "fly" },
    { 2948, "Scorch", "581400", "d83c08", "ffb040", "flame", "dot", "rise" },
    { 11366, "Pyroblast", "7a1c00", "ff6a10", "ffe880", "orb", "orb", "pulse" },
    { 2120, "Flamestrike", "5c1000", "ff7a18", "ffe08a", "flame", "flame", "storm" },
    { 10, "Blizzard", "082a62", "1d5ea8", "ffffff", "wave", "flake", "storm" },
    { 5143, "Arcane Missiles", "32106a", "8f43e0", "f2c6ff", "wave", "comet", "fly" },
    { 12051, "Evocation", "14246e", "4a6ae8", "cfe0ff", "rune", "orb", "spin" },
    { 118, "Polymorph", "4a1d5c", "c066c8", "ffd6f4", "swirl", "star", "spin" },
    { 587, "Conjure Food", "4a2c08", "b87a24", "ffe4a8", "bread", "star", "twinkle" },
    { 5504, "Conjure Water", "083454", "1c84c0", "d0f4ff", "drop", "drop", "rise" },
    { 759, "Conjure Mana Agate", "0c3c48", "20a0b0", "e0ffff", "gem", "star", "twinkle" },
    { 3552, "Conjure Mana Jade", "0a3c24", "1ca060", "e0ffe8", "gem", "star", "twinkle" },
    { 10053, "Conjure Mana Citrine", "4c3406", "d09018", "fff4c0", "gem", "star", "twinkle" },
    { 10054, "Conjure Mana Ruby", "4c0818", "c81c48", "ffd0dc", "gem", "star", "twinkle" },
    { 3561, "Teleport: Stormwind", "0b2350", "2f7ad8", "e6d27a", "swirl", "star", "spin" },
    { 3562, "Teleport: Ironforge", "401008", "b0442c", "ffcf8a", "swirl", "hammer", "spin" },
    { 3565, "Teleport: Darnassus", "241050", "7a48c0", "c8ffc8", "swirl", "leaf", "spin" },
    { 3567, "Teleport: Orgrimmar", "4a0c04", "c82c14", "ffb060", "swirl", "flame", "spin" },
    { 3563, "Teleport: Undercity", "14240c", "4c7c2c", "d0a0ff", "swirl", "skull", "spin" },
    { 3566, "Teleport: Thunder Bluff", "3c2a10", "a07c40", "d8ff9a", "swirl", "paw", "spin" },
    { 10059, "Portal: Stormwind", "0b2350", "2f7ad8", "e6d27a", "ring", "ring", "spin" },
    { 11416, "Portal: Ironforge", "401008", "b0442c", "ffcf8a", "ring", "hammer", "spin" },
    { 11419, "Portal: Darnassus", "241050", "7a48c0", "c8ffc8", "ring", "leaf", "spin" },
    { 11417, "Portal: Orgrimmar", "4a0c04", "c82c14", "ffb060", "ring", "flame", "spin" },
    { 11418, "Portal: Undercity", "14240c", "4c7c2c", "d0a0ff", "ring", "skull", "spin" },
    { 11420, "Portal: Thunder Bluff", "3c2a10", "a07c40", "d8ff9a", "ring", "paw", "spin" },
    { 0, "Read Leyline", "0a2a4c", "2a9ac8", "d8b0ff", "wave", "rune", "fly" },          -- new in this game: found by its name
    { -1, "Frostfire Bolt", "0c2a60", "f06010", "c8f4ff", "flame", "flake", "fly" },      -- fire with frost riding it
    -- warlock
    { 686, "Shadow Bolt", "14061f", "54207a", "c47cff", "smoke", "orb", "fly" },
    { 348, "Immolate", "3a1c00", "d86a08", "c8ff50", "flame", "drop", "rise" },
    { 6353, "Soul Fire", "1c0a30", "7020a0", "c8ff5a", "flame", "orb", "pulse" },
    { 5676, "Searing Pain", "4c0400", "c01808", "ff9060", "crack", "flame", "twinkle" },
    { 172, "Corruption", "10200a", "3a6c1c", "d090ff", "drop", "smoke", "fall" },
    { 5782, "Fear", "200a34", "5c2890", "ffb0ff", "skull", "smoke", "pulse" },
    { 5484, "Howl of Terror", "2c0828", "80186c", "ff90d0", "skull", "ring", "fly" },
    { 710, "Banish", "1c1c48", "5050b0", "c0ffc0", "chain", "rune", "spin" },
    { 1098, "Enslave Demon", "2c0c10", "8c2438", "ffa0c0", "chain", "eye", "pulse" },
    { 1120, "Drain Soul", "1a0b2c", "6a32a8", "e0b8ff", "wave", "orb", "fly" },
    { 689, "Drain Life", "12280a", "3f8f2e", "b6ff8a", "wave", "drop", "fly" },
    { 5138, "Drain Mana", "081c48", "2458c0", "a0e0ff", "wave", "drop", "fly" },
    { 755, "Health Funnel", "3c0810", "a81c30", "ffa8a8", "wave", "cross", "fly" },
    { 5740, "Rain of Fire", "123004", "4ea80c", "e8ff5a", "wave", "comet", "storm" },
    { 1949, "Hellfire", "3c1400", "d85410", "c8ff5a", "flame", "flame", "rise" },
    { 698, "Ritual of Summoning", "2a0733", "8a1f86", "ff8ae0", "rune", "rune", "spin" },
    { 18540, "Ritual of Doom", "300404", "8c1010", "ff7040", "rune", "skull", "spin" },
    { 688, "Summon Imp", "3c1800", "c05c0c", "ffd060", "rune", "flame", "rise" },
    { 697, "Summon Voidwalker", "0c0c34", "303090", "90a8ff", "rune", "smoke", "rise" },
    { 712, "Summon Succubus", "3c0830", "b0207c", "ffb0dc", "rune", "drop", "rise" },
    { 691, "Summon Felhunter", "142808", "448018", "d0ff70", "rune", "paw", "rise" },
    { 1122, "Inferno", "1c2c00", "68a000", "f4ff60", "orb", "comet", "fall" },
    { 126, "Eye of Kilrogg", "103018", "288c40", "c0ff90", "eye", "smoke", "rise" },
    { 6201, "Create Healthstone", "083c14", "1ca434", "d0ffc8", "gem", "cross", "twinkle" },
    { 693, "Create Soulstone", "24083c", "7428b8", "f0c0ff", "gem", "orb", "pulse" },
    { 6366, "Create Firestone", "441000", "d04800", "ffd070", "gem", "flame", "rise" },
    { 2362, "Create Spellstone", "0c2448", "2868c0", "c8e8ff", "gem", "rune", "spin" },
    { 5784, "Summon Felsteed", "0c2c14", "287838", "b0ff80", "hoof", "smoke", "fly" },
    { 23161, "Summon Dreadsteed", "34040c", "980c24", "ffb040", "hoof", "flame", "fly" },
    -- druid
    { 5176, "Wrath", "2c4408", "7cac18", "f4ff90", "orb", "leaf", "fly" },
    { 2912, "Starfire", "101a52", "3b4fb8", "fff3b0", "star", "comet", "fall" },
    { 5185, "Healing Touch", "0b3a18", "2c9a48", "d2ff9a", "leaf", "leaf", "rise" },
    { 8936, "Regrowth", "1c4008", "54a41c", "eaffb0", "leaf", "cross", "pulse" },
    { 20484, "Rebirth", "1f3f10", "6ab02a", "fff6a0", "ray", "leaf", "rise" },
    { 740, "Tranquility", "0b3a2c", "2c9a70", "e6ffd0", "wave", "leaf", "fall" },
    { 16914, "Hurricane", "0d2b36", "2f7f8a", "d8fbff", "swirl", "swirl", "fly" },
    { 339, "Entangling Roots", "2c1c08", "7c5418", "c8e870", "thorn", "leaf", "rise" },
    { 2637, "Hibernate", "14183c", "3c4890", "d0d8ff", "moon", "star", "rise" },
    { 2908, "Soothe Animal", "183c38", "409088", "e0fff0", "moon", "paw", "pulse" },
    { 18960, "Teleport: Moonglade", "102840", "307090", "e0ffd8", "moon", "leaf", "spin" },
    -- anyone
    { 8690, "Hearthstone", "0c3450", "2a8ab0", "c8f4ff", "ring", "star", "spin" },
    { 7620, "Fishing", "06283c", "10688c", "b8ecff", "wave", "fish", "fly" },
    { 8342, "Defibrillate", "2c2a04", "c8b010", "a0f4ff", "bolt", "cross", "pulse" },         -- goblin jumper cables
    { 746, "First Aid", "3c3434", "a08888", "ffffff", "cross", "cross", "pulse" },
}

local byName
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, id); if ok and n then return n end end
    if GetSpellInfo then local ok, n = pcall(GetSpellInfo, id); if ok then return n end end
end

local function MySpec()
    local class = UnitClass and select(2, UnitClass("player")) or "MAGE"
    local tree, best = nil, 0
    for i = 1, (GetNumTalentTabs and GetTalentTabInfo and GetNumTalentTabs() or 0) do
        local ok, _, _, points = pcall(GetTalentTabInfo, i)
        points = ok and tonumber(points) or 0
        if points > best then tree, best = i, points end
    end
    local list = SPEC[class] or SPEC.MAGE
    return list[tree or PLAIN_TREE[class] or 1] or list[1]
end

-- the look for a spell by name: its own, else my spec's
function F.CastLook(name)
    if not byName then
        byName = {}
        for _, s in ipairs(SPELLS) do
            local own = L(s[3], s[4], s[5], s[6], s[7], s[8])
            byName[s[2]] = own
            local mine = SpellName(s[1])
            if mine then byName[mine] = own end
        end
    end
    local look = name and byName[name]
    if look then return look end
    -- "Create Healthstone (Minor)" and its kin, and any portal or teleport not listed
    local stem = name and name:match("^(.-)%s*%(")
    if stem and byName[stem] then return byName[stem] end
    if name and (name:find("^Portal") or name:find("^Teleport")) then return byName.Hearthstone end
    return MySpec()
end

function F.FancyCast()
    local db = F.DB()
    return db.castFancy ~= false and db.playerCast ~= false and db.player ~= false
end

local function RGB(hex)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

--------------------------------------------------------------------------------
-- The bar
--------------------------------------------------------------------------------
local bar, state          -- state: { start, finish, channel, preview, gone (interrupted: when to go) }

local function Art(parent, layer, shape)
    local t = parent:CreateTexture(nil, layer)
    if shape then t:SetTexture(MEDIA .. "cast_" .. shape .. ".tga") end
    return t
end

local function Plate(parent, size)
    local back = parent:CreateTexture(nil, "ARTWORK")
    back:SetColorTexture(0.02, 0.03, 0.04, 0.28)          -- faint: the art has to show through; the letters carry their own edge
    local words = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local font = words:GetFont()
    if font then words:SetFont(font, size, "THICKOUTLINE") end
    words:SetShadowColor(0, 0, 0, 1)
    words:SetShadowOffset(1, -1)
    back:SetPoint("TOPLEFT", words, "TOPLEFT", -4, 2)
    back:SetPoint("BOTTOMRIGHT", words, "BOTTOMRIGHT", 4, -2)
    return words, back
end

-- a bar with a dark ground, a moving pattern, drifting bits, a bright edge and two lines of words. The other themed bars
-- (BarArt.lua) are made of this too.
local function Make(globalName)
    local b = CreateFrame("Frame", globalName, UIParent, "BackdropTemplate")
    b:SetClampedToScreen(true)
    b:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    b:SetBackdropColor(0.08, 0.11, 0.14, 0.95)

    local icon = CreateFrame("Frame", nil, b, "BackdropTemplate")
    icon:SetSize(ICON + 4, ICON + 4)
    icon:SetPoint("RIGHT", b, "LEFT", -2, 0)
    icon:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
    icon.picture = icon:CreateTexture(nil, "ARTWORK")
    icon.picture:SetPoint("TOPLEFT", 3, -3)
    icon.picture:SetPoint("BOTTOMRIGHT", -3, 3)
    icon.picture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon = icon

    -- the fill: a window that widens, over a pattern that stays put behind it
    local fill = CreateFrame("Frame", nil, b)
    fill:SetPoint("TOPLEFT", 3, -3)
    if fill.SetClipsChildren then fill:SetClipsChildren(true) end
    fill.ground = fill:CreateTexture(nil, "BACKGROUND")
    fill.ground:SetAllPoints()
    fill.shapes, fill.bits = {}, {}
    for i = 1, SHAPES do fill.shapes[i] = Art(fill, "ARTWORK") end
    for i = 1, 12 do fill.bits[i] = Art(fill, "OVERLAY") end
    b.fill = fill

    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    b.top = top
    b.spark = top:CreateTexture(nil, "ARTWORK", nil, 2)          -- over the shades, under the words
    b.glow = Art(top, "BACKGROUND", "dot")
    b.glow:SetPoint("CENTER", b.spark, "CENTER")
    b.name, b.nameBack = Plate(top, 14)
    b.name:SetWordWrap(false)
    b.time, b.timeBack = Plate(top, 12)
    return b
end

local function Fit(b, w, h)
    b.w, b.h, b.iw, b.ih = w, h, w - 6, h - 6
    b:SetSize(w, h)
    b.fill:SetSize(1, b.ih)
    for _, s in ipairs(b.fill.shapes) do s:SetSize(b.ih - 2, b.ih - 2) end
    b.spark:SetSize(4, h + 4)
    b.glow:SetSize(26, h + 14)
    local base = b:GetFrameLevel()          -- the layers inside keep their order over the bar, wherever it has just been put
    b.fill:SetFrameLevel(base + 1)
    b.icon:SetFrameLevel(base + 1)
    b.top:SetFrameLevel(base + 4)
end

local function Words(b, name, room)
    b.name:SetWidth(0)
    b.name:SetText(name)
    if (b.name:GetStringWidth() or 0) > room then b.name:SetWidth(room) end
end

local function Build()
    if bar then return bar end
    bar = Make("PillboxUF_CastBar")
    bar:SetScript("OnEnter", function(self) if self.flight and F.FlightTip then F.FlightTip(self) end end)
    bar:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    if F.Draggable then
        F.Draggable(bar, bar, "castX", "castY")
        local go = bar:GetScript("OnDragStart")
        bar:SetScript("OnDragStart", function(self, ...)
            local db = F.DB()
            if db.locked or (InCombatLockdown and InCombatLockdown()) then return end
            if not bar.apart then F.CastLooksPull() end          -- pulled off the frame: it stands on its own from here
            if go then go(self, ...) end
        end)
    end
    bar:Hide()
    return bar
end
-- where the bar stands and how big it is: over my mana bar, or on its own (also when my frame is not there)
local function Layout()
    local db = F.DB()
    local frames = F.Units and F.Units.frames
    local f = db.castApart ~= true and frames and frames.player or nil
    local apart = not (f and f.power and f.spec)
    local w, h
    if apart then
        w, h = OWN_W, OWN_H
        bar:SetParent(UIParent)
        bar:SetFrameStrata("MEDIUM")
        if not bar.moving then
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", UIParent, "CENTER", db.castX, db.castY)
        end
    else
        local edge = f.spec.height - f.spec.bodyX + 2          -- clear of the portrait
        w, h = f.spec.bodyW - edge, IN_H
        bar:SetParent(f.body or f)
        bar:SetFrameLevel(f.power:GetFrameLevel() + 4)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", f.power, "TOPLEFT", edge, 1)
    end
    bar.apart = apart
    Fit(bar, w, h)    bar.icon:SetShown(apart)
    bar.name:ClearAllPoints(); bar.name:SetPoint("LEFT", bar, "LEFT", apart and 14 or 10, 0)
    bar.time:ClearAllPoints(); bar.time:SetPoint("RIGHT", bar, "RIGHT", apart and -12 or -9, 0)
end

-- take the bar off my frame, leaving it where it is on screen
function F.CastLooksPull()
    local db = F.DB()
    local left, top = bar:GetLeft(), bar:GetTop()
    local cx, cy = UIParent:GetCenter()
    if left and top and cx then
        local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
        db.castX, db.castY = math.floor(left * scale - cx + 0.5), math.floor(top * scale - cy + 0.5)
    end
    db.castApart = true
    Layout()
end

local function Wear(bar, look)
    local fill = bar.fill
    bar.look = look
    local r, g, b = RGB(look.dark)
    fill.ground:SetColorTexture(r, g, b, 1)
    r, g, b = RGB(look.mid)
    bar:SetBackdropBorderColor(r, g, b, 1)
    bar.icon:SetBackdropBorderColor(r, g, b, 1)
    local hr, hg, hb = RGB(look.hi)          -- between the two colours, so the pictures stand out from the dark
    for _, t in ipairs(fill.shapes) do t:SetTexture(MEDIA .. "cast_" .. look.shape .. ".tga"); t:SetVertexColor((r + hr) / 2, (g + hg) / 2, (b + hb) / 2, 0.85) end
    r, g, b = RGB(look.hi)
    for _, t in ipairs(fill.bits) do t:SetTexture(MEDIA .. "cast_" .. look.bit .. ".tga"); t:SetVertexColor(r, g, b, 1) end
    bar.spark:SetColorTexture(r, g, b, 1)
    bar.glow:SetVertexColor(r, g, b, 0.8)
end

-- where bit i is at time t: x, y from the fill's bottom left, how strong it shows, and its size
local function Bit(move, i, t, INNER_W, INNER_H)
    local phase = (t * 0.7 + i * 0.137) % 1
    local x, y = (i * 67) % INNER_W, 4 + (i * 11) % (INNER_H - 8)
    local size = 9 + (i % 3) * 3
    local shine = math.sin(phase * math.pi)
    if move == "rise" then y = phase * INNER_H
    elseif move == "fall" then y = (1 - phase) * INNER_H; x = x + math.sin(t * 2 + i) * 5
    elseif move == "storm" then phase = (t * 1.3 + i * 0.137) % 1; y = (1 - phase) * INNER_H; x = x - phase * 26; shine = 1
    elseif move == "fly" then x = (x + t * 90) % INNER_W; shine = 1
    elseif move == "spin" then x = x + math.cos(t * 3 + i) * 5; y = y + math.sin(t * 3 + i) * 4; size = size + 3; shine = 0.85
    elseif move == "pulse" then local beat = 0.5 + 0.5 * math.sin(t * 5 - x / 24); size = size + beat * 6; shine = 0.3 + 0.7 * beat
    else shine = 0.15 + 0.85 * math.abs(math.sin(t * 2.6 + i)) end
    -- only what drifts in or out may cross an edge (it is faint there): the rest stays whole
    if move ~= "rise" and move ~= "fall" and move ~= "storm" then
        size = math.min(size, INNER_H - 2)
        y = math.max(size / 2, math.min(INNER_H - size / 2, y))
    end
    return x, y, shine, size
end

local function Draw(bar, share, now)
    local fill, look = bar.fill, bar.look
    local wide = math.max(1, bar.iw * share)
    fill:SetWidth(wide)
    for i, s in ipairs(fill.shapes) do
        local x = ((i - 1) * GAP + now * 24) % (SHAPES * GAP) - 36
        s:ClearAllPoints()
        s:SetPoint("LEFT", fill, "LEFT", x, 0)
    end
    for i, s in ipairs(fill.bits) do
        local x, y, shine, size = Bit(look.move, i, now, bar.iw, bar.ih)
        s:ClearAllPoints()
        s:SetPoint("CENTER", fill, "BOTTOMLEFT", x, y)
        s:SetSize(size, size)
        s:SetAlpha(shine)
    end
    bar.spark:ClearAllPoints()
    bar.spark:SetPoint("CENTER", bar, "LEFT", 3 + wide, 0)
end

local function Step()
    if not state then bar:Hide(); return end
    local now = GetTime()
    if state.gone then
        if now >= state.gone then state = nil; bar:Hide() end
        return
    end
    local share, left, clock = 1, nil, nil
    if state.flight then
        local ride = state.flight
        local gone = now - ride.start
        if ride.total then
            share = gone / ride.total
            clock = ride.total - gone > 1 and F.Clock(ride.total - gone) or ""
        else clock = F.Clock(gone) end          -- a route not flown before: the sky runs full and counts up
    elseif state.preview then
        share = state.channel and 1 - (now % 4) / 4 or (now % 4) / 4
        left = 4 - now % 4
    elseif state.finish then
        if now >= state.finish then state = nil; bar:Hide(); return end
        local whole = math.max(0.01, state.finish - state.start)
        left = state.finish - now
        share = state.channel and left / whole or (now - state.start) / whole
    end
    local said = clock or (left and string.format("%.1f", left)) or ""
    bar.time:SetText(said)
    bar.timeBack:SetShown(said ~= "")
    Draw(bar, math.max(0, math.min(1, share)), now)
    if F.CraftDraw then F.CraftDraw(bar, math.max(0, math.min(1, share)), now) end
end

local function Begin(name, picture, start, finish, channel, preview, made)
    Build()
    Layout()
    local trade = F.CraftLook and F.CraftLook(name, made)          -- a profession's own (CraftLooks.lua)
    Wear(bar, trade or F.CastLook(name))
    if F.CraftWear then F.CraftWear(bar, trade and trade.craft) end
    bar.flight = nil
    bar.icon.picture:SetTexture(picture or "Interface\\Icons\\INV_Misc_QuestionMark")
    Words(bar, name, bar.w - (bar.apart and 80 or 56))          -- the rest is the time's
    state = { start = start, finish = finish, channel = channel, preview = preview }
    bar:EnableMouse(preview and true or false)
    bar:SetScript("OnUpdate", Step)
    bar:Show()
    Step()
end

local function Visible(v) return v ~= nil and not F.Hidden(v) end

-- the sky a flight is drawn on, coloured for where it goes
local SKIES = {
    { "Stormwind", "0b2a5c", "4a90e0", "fff2c0" }, { "Ironforge", "3c1810", "c0603c", "ffe0b0" },
    { "Darnassus", "241452", "8a5cd0", "d8ffd8" }, { "Orgrimmar", "4a1404", "e0581c", "ffe0a0" },
    { "Undercity", "142410", "5c9030", "e0c0ff" }, { "Thunder Bluff", "3c2c10", "b89050", "f0ffc0" },
}
local function Sky(dest)
    for _, s in ipairs(SKIES) do
        if dest and dest:find(s[1], 1, true) then return L(s[2], s[3], s[4], "cloud", "wing", "fly") end
    end
    return L("0c3460", "5ca8e0", "ffffff", "cloud", "wing", "fly")
end

-- a flight takes the themed bar (Units.lua says when it starts, changes and ends)
function F.CastFlight(ride)
    if not ride then
        if state and state.flight then state = nil; bar:Hide() end
        if bar then bar.flight = nil end
        return
    end
    Build()
    Layout()
    Wear(bar, Sky(ride.dest))
    if F.CraftWear then F.CraftWear(bar, nil) end
    local horde = UnitFactionGroup and UnitFactionGroup("player") == "Horde"
    bar.icon.picture:SetTexture("Interface\\Icons\\Ability_Mount_" .. (horde and "Wyvern_01" or "Gryphon_01"))
    Words(bar, ride.dest and ("Flying to " .. ride.dest) or "Flying", bar.w - (bar.apart and 80 or 56))
    bar.flight = ride
    state = { flight = ride }
    bar:EnableMouse(true)          -- the details on the mouse-over
    bar:SetScript("OnUpdate", Step)
    bar:Show()
    Step()
end

-- what I am casting right now, onto the bar; nothing being cast clears it
local function Cast()
    if not (F.FancyCast() and F.running ~= false) then
        state = nil
        if bar then bar:Hide() end
        return
    end
    local ok, name, _, picture, start, finish, made = false
    local channel = false
    if UnitCastingInfo then ok, name, _, picture, start, finish, made = pcall(UnitCastingInfo, "player") end
    if not (ok and type(name) ~= "nil") and UnitChannelInfo then ok, name, _, picture, start, finish = pcall(UnitChannelInfo, "player"); channel, made = true, nil end
    if not (ok and type(name) ~= "nil") then
        if state and not state.gone and not state.preview and not state.flight then state = nil; bar:Hide() end
        return
    end
    if not Visible(name) then return end
    local timed = Visible(start) and Visible(finish)
    Begin(name, picture, timed and start / 1000 or nil, timed and finish / 1000 or nil, channel, nil, made)
end
F.CastLooksRefresh = Cast

local function Interrupted()
    if not (state and bar and bar:IsShown()) or state.preview then return end
    -- another spell pressed mid-cast reports this too, while my cast carries on
    for _, ask in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        local ok, name = pcall(ask, "player")
        if ok and type(name) ~= "nil" then return end
    end
    state.gone = GetTime() + 0.6
    if F.CraftWear then F.CraftWear(bar, nil) end
    bar.fill.ground:SetColorTexture(0.55, 0.04, 0.04, 1)
    for _, t in ipairs(bar.fill.shapes) do t:SetVertexColor(0.8, 0.1, 0.1, 0.6) end
    bar.name:SetText(INTERRUPTED or "Interrupted")
end

for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
                     "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_FAILED" }) do
    F.On(e, function(_, unit)
        if unit ~= "player" then return end
        if state and state.gone and not e:find("START") then return end      -- the red flash has its moment
        Cast()
    end)
end
F.On("UNIT_SPELLCAST_INTERRUPTED", function(_, unit) if unit == "player" then Interrupted() end end)

F.ArtKit = { Bit = Bit, Make = Make, Fit = Fit, Wear = Wear, Draw = Draw, Words = Words, Look = L, RGB = RGB, MEDIA = MEDIA }

-- while the frames are being arranged, a stand-in cast shows, to be dragged
local since = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, elapsed)
    since = since + (elapsed or 0)
    if since < 0.3 then return end
    since = 0
    local arranging = F.running ~= false and F.OptionsOpen and F.OptionsOpen() and not F.DB().locked and F.FancyCast()
    if arranging and not state then
        Begin("Blizzard", "Interface\\Icons\\Spell_Frost_IceStorm", nil, nil, true, true)
    elseif arranging and state.preview and not bar.moving then
        Layout()                    -- the "on its own" switch shows at once
    elseif not arranging and state and state.preview and not (bar and bar.moving) then
        state = nil
        bar:Hide()
    end
end)
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\CastLooks.lua"] = true end end
