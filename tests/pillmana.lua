-- Pillbox's mana call-out (no game needed): lua tests/pillmana.lua
local said, heard, printed = {}, {}, {}
local short, fighting, grouped, raid, drinking = true, false, true, false, false
UnitPower = function() error("my mana number is hidden: do not read it") end
UnitPowerMax = function() return 3590 end
InCombatLockdown = function() return fighting end
IsInGroup = function(category) return grouped and category == nil end
IsInRaid = function() return raid end
UnitIsDeadOrGhost = function() return false end
SendChatMessage = function(m, c) said[#said + 1] = c .. ": " .. m end
local COST = { [10] = 580, [11] = 115, [12] = 387 }
local NAME = { [10] = "Holy Light", [11] = "Flash of Light", [12] = "Holy Wrath", [430] = "Drink", [1133] = "Drink" }
C_Spell = {
    GetSpellName = function(id) return NAME[id] end,
    GetSpellPowerCost = function(id) return COST[id] and { { type = 0, cost = COST[id] } } or {} end,
    IsSpellUsable = function() return not short, short end,
}
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 3 } end,
    GetSpellBookItemInfo = function(i) return { spellID = 9 + i } end,
}
C_UnitAuras = { GetAuraDataByIndex = function(_, i) if i == 1 and drinking then return { name = "Drink" } end end }
UnitClass = function() return "Paladin", "PALADIN" end
NAME[635] = "Holy Light"
local db = { manaCall = false }
local F = { DB = function() return db end, Hidden = function() return false end, On = function(e, fn) heard[e] = fn end,
    Print = function(m) printed[#printed + 1] = m end }
assert(loadfile("PillboxUF/Mana.lua"))("PillboxUF", { F = F })
local function Cast(id) heard.UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", "x", id) end

local yard = F.Mana.Yardstick()
assert(yard.name == "Holy Light" and yard.cost == 580 and yard.percent == 16, "a paladin is measured by Holy Light")
-- every healer class by its own heal; a priest without Greater Heal yet falls back to Heal
for class, case in pairs({ PRIEST = { 2054, "Heal" }, SHAMAN = { 331, "Healing Wave" }, DRUID = { 5185, "Healing Touch" } }) do
    UnitClass = function() return class, class end
    NAME[case[1]], NAME[12] = case[2], case[2]
    if class == "PRIEST" then NAME[2060], NAME[2050] = "Greater Heal", "Lesser Heal" end
    assert(F.Mana.Yardstick() and F.Mana.Yardstick().name == case[2], class)
end
UnitClass = function() return "Mage", "MAGE" end
assert(F.Mana.Yardstick() == nil, "a mage has no heal to start with")
F.Mana.NextSpell(); assert(F.Mana.Yardstick() and db.manaSpell.MAGE, "but can pick one")
UnitClass = function() return "Paladin", "PALADIN" end
NAME[12] = "Holy Wrath"
-- picking: dearest first, both ways round, remembered per class
F.Mana.NextSpell(); assert(F.Mana.Yardstick().name == "Holy Wrath", F.Mana.Yardstick().name)
F.Mana.NextSpell(); assert(F.Mana.Yardstick().name == "Flash of Light")
F.Mana.NextSpell(); assert(F.Mana.Yardstick().name == "Holy Light", "round again")
F.Mana.NextSpell(true); assert(F.Mana.Yardstick().name == "Flash of Light" and db.manaSpell.PALADIN == "Flash of Light")
db.manaSpell.PALADIN = "A spell I forgot"; assert(F.Mana.Yardstick().name == "Holy Light", "an unknown pick falls back")
db.manaSpell = nil
F.Mana.FightOver(); assert(#said == 0, "off until ticked")
db.manaCall = true
short = false; F.Mana.FightOver(); assert(#said == 0, "enough mana: quiet")
short = true; F.Mana.FightOver(); assert(said[1] == "PARTY: Low mana, hold up", said[1])
F.Mana.FightOver(); Cast(1133); assert(#said == 1, "once is enough")
F.Mana.Watch(); assert(#said == 1, "not drunk yet")
drinking = true; F.Mana.Watch(); drinking = false; F.Mana.Watch(); F.Mana.Watch()
assert(#said == 2 and said[2] == "PARTY: Done drinking, go", said[2])
short = false; Cast(1133); assert(said[3] == "PARTY: Drinking, hold up", "a drink speaks whatever the measure says")
heard.PLAYER_REGEN_DISABLED(); drinking = true; F.Mana.Watch(); drinking = false; F.Mana.Watch(); assert(#said == 3, "no go once the fight has started")
fighting = true; Cast(1133); assert(#said == 3, "quiet in combat")
fighting, raid = false, true; Cast(1133); assert(#said == 3, "quiet in a raid")
raid, grouped = false, false; Cast(1133); assert(#said == 3, "quiet alone")
F.Mana.Why(); assert(table.concat(printed, "\n"):find("low means: not enough for Holy Light (580 mana, 16% of yours)", 1, true))
grouped = true; F.Mana.Test(); assert(said[4] == "PARTY: Mana call-out test, ignore me")
heard.ADDON_ACTION_BLOCKED("ADDON_ACTION_BLOCKED", "PillboxUF", "UNKNOWN() SendChatMessage")
assert(db.manaLog[#db.manaLog]:find("BLOCKED"), "the block is kept")
print("ok    the mana call-out: short of mana or drinking, once, then go")