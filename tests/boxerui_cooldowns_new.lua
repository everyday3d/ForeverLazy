-- the cooldown line on a client with only the newer spellbook, and with the numbers hidden in a fight
local hidden, shown = {}, {}
local frame = setmetatable({}, { __index = function() return function() end end })
local function Make() return setmetatable({ CreateTexture = Make, CreateFontString = Make, Show = function() end, SetTexture = function(_, t) if t then shown[t] = true end end }, { __index = frame }) end
CreateFrame = Make
UIParent = Make()
function GetTime() return 100 end
function issecretvalue(v) return v == hidden end
local cd = { startTime = 90, duration = 60, isEnabled = true }
C_Spell = { GetSpellCooldown = function() return cd end }
function GetSpellBaseCooldown() return 60000 end
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 1 } end,
    GetSpellBookItemInfo = function() return { name = "Bash", iconID = 132114, spellID = 5211 } end,
}
local db = {}
local B = { DB = function() return db end, Print = function() end }
assert(loadfile("BoxerUI/Cooldowns.lua"))("BoxerUI", { B = B })
B.SetCooldowns(true)
assert(shown[132114], "FAIL Bash on cooldown is shown")
B.SetCooldowns(false); shown = {}; cd = { startTime = hidden, duration = hidden }
B.SetCooldowns(true)
assert(not shown[132114])
B.CooldownCast(5211)
assert(shown[132114], "FAIL a cast with hidden numbers is shown")
print("ok    cooldown line: newer spellbook, and hidden numbers")
