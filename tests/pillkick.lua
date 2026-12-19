-- Pillbox's interrupt icon on the target's cast bar (no game needed): lua tests/pillkick.lua
local heard, class, known, shielded, hostile, boss = {}, "ROGUE", {}, false, true, false
local SECRET = setmetatable({}, { __name = "secret" })
local NAME = { [1766] = "Kick", [1767] = "Kick", [6552] = "Pummel", [72] = "Shield Bash", [853] = "Hammer of Justice" }
local icon
local function Thing()
    local t = { shown = true }
    return setmetatable(t, { __index = function(_, k)
        if k == "SetAlpha" then return function(self, v) self.alpha = v end end
        if k == "SetAlphaFromBoolean" then return function(self, v, yes, no) self.fromBoolean = { v, yes, no } end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "CreateTexture" then return function() return Thing() end end
        if k:find("^%u") then return function() end end
    end })
end
CreateFrame = function(kind, name) local f = Thing(); if name then icon = f end return f end
UnitClass = function() return class, class end
UnitCanAttack = function() return hostile end
UnitClassification = function() return boss and "worldboss" or "normal" end
UnitCastingInfo = function() return "Shadow Bolt", "", 1, 0, 1, false, "x", shielded end
UnitChannelInfo = function() return "Drain Life", "", 1, 0, 1, false, shielded end
C_Spell = { GetSpellName = function(id) return NAME[id] end, IsSpellUsable = function(id) return id ~= 6552 end }
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #known } end,
    GetSpellBookItemInfo = function(i) return { spellID = known[i] } end,
}
local db = { interrupt = false }
local F = { DB = function() return db end, Hidden = function(v) return v == SECRET end, On = function(e, fn) heard[e] = fn end }
assert(loadfile("PillboxUF/Kick.lua"))("PillboxUF", { F = F })
local cast = Thing()

known = { 1767 }
F.Kick.Show(cast); assert(not icon, "off until ticked")
db.interrupt = true; F.Kick.Show(cast); assert(icon.shown and icon.alpha == 1 and icon.spell == 1767, "my rank of Kick")
shielded = true; F.Kick.Show(cast); assert(icon.alpha == 0, "cannot be stopped: nothing to see")
shielded = SECRET; F.Kick.Show(cast, true)
assert(icon.fromBoolean[1] == SECRET and icon.fromBoolean[2] == 0 and icon.fromBoolean[3] == 1, "the game decides a hidden answer")
shielded, hostile = false, false; F.Kick.Show(cast); assert(not icon.shown, "not on a friend")
hostile, known = true, {}; F.Kick.Show(cast); assert(not icon.shown, "not learned yet")
class, known = "WARRIOR", { 6552, 72 }; assert(F.Kick.Spell() == 72, "the one my stance allows")
class, known, boss = "PALADIN", { 853 }, true; F.Kick.Show(cast); assert(not icon.shown, "no stun on a raid boss")
boss = false; F.Kick.Show(cast); assert(icon.shown and icon.spell == 853)
class = "HUNTER"; assert(F.Kick.Spell() == nil)
print("ok    the interrupt icon: my own spell, only when the cast can be stopped")